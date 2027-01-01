//! The C interface in headers/kanaria_zenz.h on ZenzInfer. Built once for CPUs with the SDOT instruction and once
//! without (build.sh); kanaria_zenz.cc picks one, so the names here end in the kind.
const std = @import("std");
const builtin = @import("builtin");
const zenzinfer = @import("zenzinfer");
const Io = std.Io;
const c = std.c;

/// The context window. The reading, the text before it and all candidates of one call share it
const context_length = 512;
/// What zenz-v3.5 has
const short_context_length = 256;

const allocator = std.heap.c_allocator;

const KanariaZenz = struct {
    engine: *zenzinfer.Engine,
    max_candidates: usize,
    texts: [][]const u8,
    /// Where each of `texts` is among the candidates given
    indices: []usize,
    results: []zenzinfer.Score,
    tokens: []zenzinfer.Token,

    fn create(path: []const u8, max_candidates: usize, threads: usize) !*KanariaZenz {
        const self = try allocator.create(KanariaZenz);
        errdefer allocator.destroy(self);
        self.max_candidates = max_candidates;
        self.texts = try allocator.alloc([]const u8, max_candidates);
        errdefer allocator.free(self.texts);
        self.indices = try allocator.alloc(usize, max_candidates);
        errdefer allocator.free(self.indices);
        self.results = try allocator.alloc(zenzinfer.Score, max_candidates);
        errdefer allocator.free(self.results);
        self.tokens = try allocator.alloc(zenzinfer.Token, context_length);
        errdefer allocator.free(self.tokens);
        self.engine = zenzinfer.Engine.create(allocator, platform_io, path, threads, context_length) catch |err| switch (err) {
            error.InvalidContext => try zenzinfer.Engine.create(allocator, platform_io, path, threads, short_context_length),
            else => return err,
        };
        return self;
    }

    fn destroy(self: *KanariaZenz) void {
        self.engine.destroy();
        allocator.free(self.tokens);
        allocator.free(self.results);
        allocator.free(self.indices);
        allocator.free(self.texts);
        allocator.destroy(self);
    }

    fn score(self: *KanariaZenz, reading: []const u8, left_context: []const u8, candidates: []const [*:0]const u8, scores: []f32) !bool {
        var count: usize = 0;
        for (candidates[0..@min(candidates.len, self.max_candidates)], 0..) |candidate, i| {
            const text = std.mem.span(candidate);
            if (text.len == 0) continue;
            self.texts[count] = text;
            self.indices[count] = i;
            count += 1;
        }
        const context: zenzinfer.Context = .{ .before = left_context };
        self.engine.score(reading, self.texts[0..count], context, self.results[0..count]) catch |err| switch (err) {
            // Together they do not fit: leave out the ones that are too long
            error.ContextFull => {
                count = try self.keepThoseThatFit(reading, count);
                try self.engine.score(reading, self.texts[0..count], context, self.results[0..count]);
            },
            else => return err,
        };
        for (self.indices[0..count], self.results[0..count]) |index, result| scores[index] = result.log_probability;
        return count > 0;
    }

    fn keepThoseThatFit(self: *KanariaZenz, reading: []const u8, count: usize) !usize {
        const tokens = self.tokens[0..self.engine.contextSize()];
        // With the two tags of three tokens around the reading
        var total = (try self.engine.tokenize(reading, tokens)).len + 6;
        var kept: usize = 0;
        for (0..count) |i| {
            const length = (self.engine.tokenize(self.texts[i], tokens) catch |err| switch (err) {
                error.ContextFull => continue,
                else => return err,
            }).len;
            if (total + length > tokens.len) continue;
            total += length;
            self.texts[kept] = self.texts[i];
            self.indices[kept] = self.indices[i];
            kept += 1;
        }
        return kept;
    }
};

fn create(model_path: ?[*:0]const u8, max_candidates: i32, threads: i32) callconv(.c) ?*KanariaZenz {
    const path = model_path orelse return null;
    if (max_candidates < 1) return null;
    return KanariaZenz.create(std.mem.span(path), @intCast(max_candidates), @intCast(@max(1, threads))) catch null;
}

fn destroy(zenz: ?*KanariaZenz) callconv(.c) void {
    if (zenz) |z| z.destroy();
}

fn score(
    zenz: *KanariaZenz,
    reading: [*:0]const u8,
    left_context: [*:0]const u8,
    candidates: [*]const [*:0]const u8,
    count: i32,
    scores: [*]f32,
) callconv(.c) bool {
    if (count < 1) return false;
    const length: usize = @intCast(count);
    @memset(scores[0..length], std.math.nan(f32));
    return zenz.score(std.mem.span(reading), std.mem.span(left_context), candidates[0..length], scores[0..length]) catch false;
}

comptime {
    const kind = if (builtin.cpu.has(.aarch64, .dotprod)) "_dotprod" else "_baseline";
    @export(&create, .{ .name = "kanaria_zenz_create" ++ kind });
    @export(&destroy, .{ .name = "kanaria_zenz_destroy" ++ kind });
    @export(&score, .{ .name = "kanaria_zenz_scores" ++ kind });
}

// MARK: - What ZenzInfer needs from the system

// Zig's own Io calls functions that are not public on iOS (__ulock_wait2, __getdirentries64 and others), which the App
// Store does not allow. This one has only what ZenzInfer uses, on public functions. build.sh checks what is called

pub const std_options_debug_threaded_io: ?*Io.Threaded = null;
pub const std_options_debug_io: Io = platform_io;
pub const panic = std.debug.no_panic;
pub const std_options: std.Options = .{ .signal_stack_size = null };

const platform_io: Io = .{ .userdata = null, .vtable = &platform_vtable };

const platform_vtable: Io.VTable = vtable: {
    var vtable = Io.failing.vtable.*;
    vtable.dirOpenFile = openFile;
    vtable.fileLength = fileLength;
    vtable.fileClose = closeFiles;
    vtable.fileMemoryMapCreate = createMemoryMap;
    vtable.fileMemoryMapDestroy = destroyMemoryMap;
    vtable.futexWaitUncancelable = futexWait;
    vtable.futexWake = futexWake;
    vtable.now = now;
    break :vtable vtable;
};

fn openFile(_: ?*anyopaque, _: Io.Dir, path: []const u8, _: Io.Dir.OpenFileOptions) Io.File.OpenError!Io.File {
    var buffer: [c.PATH_MAX]u8 = undefined;
    if (path.len >= buffer.len) return error.NameTooLong;
    @memcpy(buffer[0..path.len], path);
    buffer[path.len] = 0;
    const file = c.open(buffer[0..path.len :0], .{ .ACCMODE = .RDONLY, .CLOEXEC = true });
    if (file < 0) return error.FileNotFound;
    return .{ .handle = file, .flags = .{ .nonblocking = false } };
}

/// Not with fstat: Apple wants a reason for it in the privacy manifest (it also tells the file's dates)
fn fileLength(_: ?*anyopaque, file: Io.File) Io.File.LengthError!u64 {
    const end = c.lseek(file.handle, 0, c.SEEK.END);
    if (end < 0) return error.Streaming;
    return @intCast(end);
}

fn closeFiles(_: ?*anyopaque, files: []const Io.File) void {
    for (files) |file| _ = close(file.handle);
}

/// std.c.close is close$NOCANCEL
extern "c" fn close(file: c.fd_t) c_int;

fn createMemoryMap(_: ?*anyopaque, file: Io.File, options: Io.File.MemoryMap.CreateOptions) Io.File.MemoryMap.CreateError!Io.File.MemoryMap {
    const memory = c.mmap(null, options.len, .{ .READ = true }, .{ .TYPE = .PRIVATE }, file.handle, @intCast(options.offset));
    if (memory == c.MAP_FAILED) return error.OutOfMemory;
    return .{
        .file = file,
        .offset = options.offset,
        .memory = @as([*]align(std.heap.page_size_min) u8, @ptrCast(@alignCast(memory)))[0..options.len],
        .section = null,
    };
}

fn destroyMemoryMap(_: ?*anyopaque, map: *Io.File.MemoryMap) void {
    _ = c.munmap(map.memory.ptr, map.memory.len);
}

// Waiting for a value to change, for the threads with nothing to do. They share one condition: there are only a few
var futex_mutex: c.pthread_mutex_t = .{};
var futex_changed: c.pthread_cond_t = .{};

fn futexWait(_: ?*anyopaque, pointer: *const u32, expected: u32) void {
    _ = c.pthread_mutex_lock(&futex_mutex);
    defer _ = c.pthread_mutex_unlock(&futex_mutex);
    // The value is changed before futexWake takes the mutex, so a change after this check still wakes the thread.
    // Once is enough: whoever waits checks the value again
    if (@atomicLoad(u32, pointer, .acquire) == expected) _ = c.pthread_cond_wait(&futex_changed, &futex_mutex);
}

fn futexWake(_: ?*anyopaque, _: *const u32, _: u32) void {
    _ = c.pthread_mutex_lock(&futex_mutex);
    _ = c.pthread_cond_broadcast(&futex_changed);
    _ = c.pthread_mutex_unlock(&futex_mutex);
}

fn now(_: ?*anyopaque, _: Io.Clock) Io.Timestamp {
    var time: c.timespec = undefined;
    _ = c.clock_gettime(c.CLOCK.MONOTONIC, &time);
    return .{ .nanoseconds = @as(i96, time.sec) * std.time.ns_per_s + time.nsec };
}
