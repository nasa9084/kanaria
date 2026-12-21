import Foundation
import llama

/// Scores conversion candidates with the Zenzai model (zenz-v3), for engines without azooKey's built-in Zenzai (Mozc).
///
/// The score is how likely the model finds the candidate as the conversion of the reading after the text so far:
/// the sum of the log probabilities of the candidate's tokens and of the end, given the prompt
/// "[context tag] left context [input tag] reading in katakana [output tag]" (zenz-v3's format, as azooKey writes it).
/// Higher is better. Scores are only compared between candidates for the same reading and context.
///
/// The llama.cpp calls follow azooKey's ZenzContext (AzooKeyKanaKanjiConverter 0.11.2, MIT License, Copyright (c) 2023 Miwa / Ensan),
/// which Kanaria cannot call because it is internal to that package.
/// Not thread-safe: use one serial queue (MozcEngine runs on KeyboardState's converter queue).
final class ZenzaiScorer {
    private let model: OpaquePointer
    private let context: OpaquePointer
    private let vocab: OpaquePointer
    /// The prompt now in the KV cache (sequence 0). The common start of the next prompt is not computed again
    private var cachedPrompt: [llama_token] = []

    /// How many characters before the composing text the model reads (the same as AzooKeyEngine)
    static let maxLeftContextLength = 20
    /// The context window. A prompt and a candidate that do not fit are not scored
    private static let contextLength: Int32 = 512

    /// nil when the model cannot be loaded
    init?(modelURL: URL) {
        llama_backend_init()
        var modelParams = llama_model_default_params()
        modelParams.use_mmap = true
        // CPU only, as azooKey's ZenzaiCPU (the keyboard does not use the GPU)
        modelParams.n_gpu_layers = 0
        modelParams.split_mode = LLAMA_SPLIT_MODE_NONE
        guard let model = llama_model_load_from_file(modelURL.path, modelParams) else {
            llama_backend_free()
            return nil
        }
        var contextParams = llama_context_default_params()
        let threads = Int32(max(1, min(8, ProcessInfo.processInfo.processorCount - 2)))
        contextParams.n_ctx = UInt32(Self.contextLength)
        contextParams.n_batch = UInt32(Self.contextLength)
        contextParams.n_threads = threads
        contextParams.n_threads_batch = threads
        contextParams.offload_kqv = false
        // Sequence 0 holds the prompt, the others one candidate each
        contextParams.n_seq_max = UInt32(Self.maxCandidates + 1)
        guard let context = llama_init_from_model(model, contextParams) else {
            llama_model_free(model)
            llama_backend_free()
            return nil
        }
        guard let vocab = llama_model_get_vocab(model) else {
            llama_free(context)
            llama_model_free(model)
            llama_backend_free()
            return nil
        }
        self.model = model
        self.context = context
        self.vocab = vocab
    }

    deinit {
        llama_free(context)
        llama_model_free(model)
        llama_backend_free()
    }

    /// The prompt for a reading (hiragana or katakana) after `leftContext` (zenz-v3, without conditions)
    static func prompt(reading: String, leftContext: String) -> String {
        let inputTag = "\u{EE00}"
        let outputTag = "\u{EE01}"
        let contextTag = "\u{EE02}"
        let katakana = reading.applyingTransform(.hiraganaToKatakana, reverse: false) ?? reading
        let context = String(leftContext.suffix(maxLeftContextLength))
        let body = inputTag + katakana + outputTag
        return preprocess(context.isEmpty ? body : contextTag + context + body)
    }

    /// The model's tokenizer has no space or newline: a space is written as an ideographic space and a newline is dropped
    static func preprocess(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "\u{3000}").replacingOccurrences(of: "\n", with: "")
    }

    /// The score of each candidate (in the same order; nil when it could not be computed).
    /// At most `maxCandidates` are scored (the rest are nil). The prompt is computed once (and kept for the next request,
    /// whose prompt usually starts the same), then all candidates are computed together, each in its own sequence
    func scores(reading: String, leftContext: String, candidates: [String]) -> [Float?] {
        var result = [Float?](repeating: nil, count: candidates.count)
        let prompt = tokenize(Self.prompt(reading: reading, leftContext: leftContext), addBOS: true)
        guard !prompt.isEmpty, let firstTokens = promptLogProbabilities(prompt) else { return result }
        let eos = llama_vocab_eos(vocab)
        // Each candidate's tokens, with the end
        var sequences: [(index: Int, tokens: [llama_token])] = []
        var total = 0
        for (index, candidate) in candidates.enumerated().prefix(Self.maxCandidates) {
            let tokens = tokenize(Self.preprocess(candidate), addBOS: false) + [eos]
            // Only the tokens before the end go into the batch. The prompt and all candidates share the context
            guard tokens.count > 1, prompt.count + total + tokens.count - 1 <= Int(Self.contextLength) else { continue }
            total += tokens.count - 1
            sequences.append((index, tokens))
        }
        guard !sequences.isEmpty else { return result }
        var batch = llama_batch_init(Self.contextLength, 0, 1)
        defer { llama_batch_free(batch) }
        // Where each candidate's first token is in the batch
        var starts: [Int] = []
        for (number, sequence) in sequences.enumerated() {
            let seq = llama_seq_id(number + 1)
            llama_kv_cache_seq_cp(context, 0, seq, -1, -1)
            starts.append(Int(batch.n_tokens))
            for (offset, token) in sequence.tokens.dropLast().enumerated() {
                add(&batch, token, position: prompt.count + offset, sequence: seq, logits: true)
            }
        }
        defer {
            for number in sequences.indices {
                llama_kv_cache_seq_rm(context, llama_seq_id(number + 1), -1, -1)
            }
        }
        guard llama_decode(context, batch) == 0 else { return result }
        let vocabularySize = Int(llama_vocab_n_tokens(vocab))
        for (number, sequence) in sequences.enumerated() {
            var sum = firstTokens[Int(sequence.tokens[0])]
            var failed = false
            for offset in 1..<sequence.tokens.count {
                guard let logits = llama_get_logits_ith(context, Int32(starts[number] + offset - 1)) else {
                    failed = true
                    break
                }
                sum += Self.logProbability(of: Int(sequence.tokens[offset]), logits: UnsafeBufferPointer(start: logits, count: vocabularySize))
            }
            if !failed {
                result[sequence.index] = sum
            }
        }
        return result
    }

    /// How many candidates are scored per request (each needs its own sequence in the context)
    static let maxCandidates = 6

    /// Puts the prompt in sequence 0 (reusing the common start of the previous prompt) and returns the log probabilities
    /// of the token after it. nil when the prompt does not fit or the computation failed
    private func promptLogProbabilities(_ prompt: [llama_token]) -> [Float]? {
        guard prompt.count < Int(Self.contextLength) else { return nil }
        // The last prompt token is always computed again, since its logits are needed
        let reused = min(commonPrefixCount(cachedPrompt, prompt), prompt.count - 1)
        llama_kv_cache_seq_rm(context, -1, llama_pos(reused), -1)
        var batch = llama_batch_init(Self.contextLength, 0, 1)
        defer { llama_batch_free(batch) }
        for index in reused..<prompt.count {
            add(&batch, prompt[index], position: index, sequence: 0, logits: index == prompt.count - 1)
        }
        guard llama_decode(context, batch) == 0, let logits = llama_get_logits_ith(context, -1) else {
            cachedPrompt = []
            llama_kv_cache_seq_rm(context, -1, -1, -1)
            return nil
        }
        cachedPrompt = prompt
        let buffer = UnsafeBufferPointer(start: logits, count: Int(llama_vocab_n_tokens(vocab)))
        return Self.logSoftmax(buffer)
    }

    private func add(_ batch: inout llama_batch, _ token: llama_token, position: Int, sequence: llama_seq_id, logits: Bool) {
        let slot = Int(batch.n_tokens)
        batch.token[slot] = token
        batch.pos[slot] = llama_pos(position)
        batch.n_seq_id[slot] = 1
        batch.seq_id[slot]![0] = sequence
        batch.logits[slot] = logits ? 1 : 0
        batch.n_tokens += 1
    }

    static func logSoftmax(_ logits: UnsafeBufferPointer<Float>) -> [Float] {
        guard let maximum = logits.max() else { return [] }
        var total: Float = 0
        for value in logits {
            total += expf(value - maximum)
        }
        let shift = maximum + logf(total)
        return logits.map { $0 - shift }
    }

    /// log softmax(logits)[token]
    static func logProbability(of token: Int, logits: UnsafeBufferPointer<Float>) -> Float {
        guard token >= 0, token < logits.count, let maximum = logits.max() else { return -.infinity }
        var total: Float = 0
        for value in logits {
            total += expf(value - maximum)
        }
        return logits[token] - maximum - logf(total)
    }

    private func commonPrefixCount(_ a: [llama_token], _ b: [llama_token]) -> Int {
        var count = 0
        while count < a.count, count < b.count, a[count] == b[count] {
            count += 1
        }
        return count
    }

    private func tokenize(_ text: String, addBOS: Bool) -> [llama_token] {
        let byteCount = text.utf8.count
        let capacity = byteCount + (addBOS ? 1 : 0)
        guard capacity > 0 else { return [] }
        var tokens = [llama_token](repeating: 0, count: capacity)
        let count = llama_tokenize(vocab, text, Int32(byteCount), &tokens, Int32(capacity), addBOS, false)
        guard count >= 0 else { return addBOS ? [llama_vocab_bos(vocab)] : [] }
        return Array(tokens.prefix(Int(count)))
    }
}
