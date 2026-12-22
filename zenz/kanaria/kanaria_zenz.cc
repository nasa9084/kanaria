// The llama.cpp calls follow azooKey's ZenzContext (AzooKeyKanaKanjiConverter 0.11.2, MIT License,
// Copyright (c) 2023 Miwa / Ensan)
#include "kanaria_zenz.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <limits>
#include <memory>
#include <string>
#include <vector>

#include "llama.h"

namespace {

// The context window. The prompt and all candidates of one call share it
constexpr int kContextLength = 512;

struct ModelDeleter {
  void operator()(llama_model *model) const { llama_model_free(model); }
};
struct ContextDeleter {
  void operator()(llama_context *context) const { llama_free(context); }
};

// llama.cpp reports every model detail while loading. Keep only the errors
void Log(ggml_log_level level, const char *text, void *) {
  if (level == GGML_LOG_LEVEL_ERROR) {
    std::fputs(text, stderr);
  }
}

class Batch {
 public:
  Batch() : batch_(llama_batch_init(kContextLength, 0, 1)) {}
  ~Batch() { llama_batch_free(batch_); }
  Batch(const Batch &) = delete;
  Batch &operator=(const Batch &) = delete;

  void Add(llama_token token, int position, llama_seq_id sequence, bool logits) {
    const int slot = batch_.n_tokens++;
    batch_.token[slot] = token;
    batch_.pos[slot] = position;
    batch_.n_seq_id[slot] = 1;
    batch_.seq_id[slot][0] = sequence;
    batch_.logits[slot] = logits;
  }
  int size() const { return batch_.n_tokens; }
  const llama_batch &get() const { return batch_; }

 private:
  llama_batch batch_;
};

// logit - LogTotal(logits) is the log probability of a token (log softmax)
float LogTotal(const float *logits, int size) {
  const float maximum = *std::max_element(logits, logits + size);
  float total = 0;
  for (int i = 0; i < size; ++i) {
    total += std::exp(logits[i] - maximum);
  }
  return maximum + std::log(total);
}

}  // namespace

struct KanariaZenz {
  std::unique_ptr<llama_model, ModelDeleter> model;
  // Declared after the model, so it is freed first
  std::unique_ptr<llama_context, ContextDeleter> context;
  const llama_vocab *vocab = nullptr;
  int max_candidates = 0;
  // The prompt now in the KV cache (sequence 0)
  std::vector<llama_token> cached_prompt;

  std::vector<llama_token> Tokenize(const char *text, bool add_bos) const {
    const int length = static_cast<int>(std::strlen(text));
    // A token is at least one byte
    std::vector<llama_token> tokens(length + 1);
    const int count = llama_tokenize(vocab, text, length, tokens.data(), static_cast<int>(tokens.size()), add_bos,
                                     /*parse_special=*/false);
    tokens.resize(std::max(count, 0));
    return tokens;
  }

  // Puts the prompt in sequence 0, reusing the common start of the previous one, and returns the logits of the token
  // after it (valid until the next decode). nullptr when it failed
  const float *DecodePrompt(const std::vector<llama_token> &prompt) {
    const auto common = std::mismatch(cached_prompt.begin(), cached_prompt.end(), prompt.begin(), prompt.end()).first -
                        cached_prompt.begin();
    // The last token is always computed again, since its logits are needed
    const int reused = std::min(static_cast<int>(common), static_cast<int>(prompt.size()) - 1);
    llama_kv_cache_seq_rm(context.get(), -1, reused, -1);
    Batch batch;
    for (int i = reused; i < static_cast<int>(prompt.size()); ++i) {
      batch.Add(prompt[i], i, 0, i + 1 == static_cast<int>(prompt.size()));
    }
    const float *logits =
        llama_decode(context.get(), batch.get()) == 0 ? llama_get_logits_ith(context.get(), -1) : nullptr;
    if (logits == nullptr) {
      cached_prompt.clear();
      llama_kv_cache_seq_rm(context.get(), -1, -1, -1);
      return nullptr;
    }
    cached_prompt = prompt;
    return logits;
  }
};

KanariaZenz *kanaria_zenz_create(const char *model_path, int32_t max_candidates, int32_t threads) {
  if (model_path == nullptr || max_candidates < 1) {
    return nullptr;
  }
  llama_log_set(Log, nullptr);
  llama_backend_init();
  auto zenz = std::make_unique<KanariaZenz>();
  llama_model_params model_params = llama_model_default_params();
  model_params.use_mmap = true;
  // CPU only (the keyboard does not use the GPU)
  model_params.n_gpu_layers = 0;
  zenz->model.reset(llama_model_load_from_file(model_path, model_params));
  if (zenz->model == nullptr) {
    return nullptr;
  }
  llama_context_params context_params = llama_context_default_params();
  context_params.n_ctx = kContextLength;
  context_params.n_batch = kContextLength;
  context_params.n_threads = std::max(1, threads);
  context_params.n_threads_batch = std::max(1, threads);
  context_params.offload_kqv = false;
  // Sequence 0 holds the prompt, the others one candidate each
  context_params.n_seq_max = max_candidates + 1;
  zenz->context.reset(llama_init_from_model(zenz->model.get(), context_params));
  if (zenz->context == nullptr) {
    return nullptr;
  }
  zenz->vocab = llama_model_get_vocab(zenz->model.get());
  zenz->max_candidates = max_candidates;
  return zenz.release();
}

void kanaria_zenz_destroy(KanariaZenz *zenz) { delete zenz; }

bool kanaria_zenz_scores(KanariaZenz *zenz, const char *prompt_text, const char *const *candidates, int32_t count,
                         float *scores) {
  std::fill(scores, scores + count, std::numeric_limits<float>::quiet_NaN());
  llama_context *context = zenz->context.get();
  const std::vector<llama_token> prompt = zenz->Tokenize(prompt_text, /*add_bos=*/true);
  if (prompt.empty() || prompt.size() >= kContextLength) {
    return false;
  }

  struct Candidate {
    int index;
    // With the end token, which is scored but not put in the batch
    std::vector<llama_token> tokens;
    // Where its first token is in the batch
    int start;
  };
  std::vector<Candidate> targets;
  int total = static_cast<int>(prompt.size());
  for (int i = 0; i < std::min(count, zenz->max_candidates); ++i) {
    std::vector<llama_token> tokens = zenz->Tokenize(candidates[i], /*add_bos=*/false);
    const int length = static_cast<int>(tokens.size());
    if (length == 0 || total + length > kContextLength) {
      continue;
    }
    total += length;
    tokens.push_back(llama_vocab_eos(zenz->vocab));
    targets.push_back({i, std::move(tokens), 0});
  }
  if (targets.empty()) {
    return false;
  }

  const int vocabulary = llama_vocab_n_tokens(zenz->vocab);
  const float *logits = zenz->DecodePrompt(prompt);
  if (logits == nullptr) {
    return false;
  }
  // The first tokens, while the prompt's logits are there
  std::vector<float> sums;
  const float prompt_total = LogTotal(logits, vocabulary);
  for (const Candidate &target : targets) {
    sums.push_back(logits[target.tokens[0]] - prompt_total);
  }

  // All candidates are computed together, each continuing the prompt in its own sequence
  Batch batch;
  for (size_t i = 0; i < targets.size(); ++i) {
    const llama_seq_id sequence = static_cast<llama_seq_id>(i) + 1;
    llama_kv_cache_seq_cp(context, 0, sequence, -1, -1);
    targets[i].start = batch.size();
    for (size_t j = 0; j + 1 < targets[i].tokens.size(); ++j) {
      batch.Add(targets[i].tokens[j], static_cast<int>(prompt.size() + j), sequence, true);
    }
  }
  bool scored = llama_decode(context, batch.get()) == 0;
  for (size_t i = 0; scored && i < targets.size(); ++i) {
    const Candidate &target = targets[i];
    for (size_t j = 1; j < target.tokens.size(); ++j) {
      const float *next = llama_get_logits_ith(context, target.start + static_cast<int>(j) - 1);
      if (next == nullptr) {
        scored = false;
        break;
      }
      sums[i] += next[target.tokens[j]] - LogTotal(next, vocabulary);
    }
  }
  for (size_t i = 0; i < targets.size(); ++i) {
    llama_kv_cache_seq_rm(context, static_cast<llama_seq_id>(i) + 1, -1, -1);
    if (scored) {
      scores[targets[i].index] = sums[i];
    }
  }
  return scored;
}
