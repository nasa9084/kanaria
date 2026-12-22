// A small C interface to llama.cpp for zenz, the model that Zenzai uses (called from Swift, Packages/Zenz).
// It only scores texts after a prompt; the prompt's format is up to the caller, so it changes with the model, not here.
// llama.cpp itself stays hidden in the library: azooKey brings its own copy under the
// same names, and the two must not meet. Not thread-safe: use one serial queue.
#ifndef KANARIA_ZENZ_H_
#define KANARIA_ZENZ_H_

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Everything else in the library is built hidden
#pragma GCC visibility push(default)

typedef struct KanariaZenz KanariaZenz;

// model_path: the model (gguf). max_candidates: how many texts one call to kanaria_zenz_scores can score.
// threads: how many CPU threads to use. Returns NULL on failure.
KanariaZenz *kanaria_zenz_create(const char *model_path, int32_t max_candidates, int32_t threads);
void kanaria_zenz_destroy(KanariaZenz *zenz);

// Writes to scores[i] how likely the model finds candidates[i] (UTF-8), and then the end, after prompt (UTF-8):
// the sum of the log probabilities of its tokens and of the end token. Higher is better.
// NAN when it was not scored: past max_candidates, empty, or too long for the context together with the others.
// Returns false (and all NAN) when nothing could be scored.
// The prompt stays in memory, so the common start of the next prompt is not computed again.
bool kanaria_zenz_scores(KanariaZenz *zenz, const char *prompt, const char *const *candidates, int32_t count,
                         float *scores);

#pragma GCC visibility pop

#ifdef __cplusplus
}
#endif

#endif  // KANARIA_ZENZ_H_
