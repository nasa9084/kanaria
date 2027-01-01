// A small C interface to ZenzInfer for zenz, the model that Zenzai uses (called from Swift, Packages/Zenz).
// It only scores candidates; ZenzInfer writes the prompt in the model's format. Everything else stays hidden in the
// library. Not thread-safe: use one serial queue.
#ifndef KANARIA_ZENZ_H_
#define KANARIA_ZENZ_H_

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct KanariaZenz KanariaZenz;

// model_path: the model (gguf). max_candidates: how many texts one call to kanaria_zenz_scores can score.
// threads: how many CPU threads to use. Returns NULL on failure.
KanariaZenz *kanaria_zenz_create(const char *model_path, int32_t max_candidates, int32_t threads);
void kanaria_zenz_destroy(KanariaZenz *zenz);

// Writes to scores[i] how likely the model finds candidates[i] as the conversion of reading (hiragana or katakana) after
// left_context ("" for none), all UTF-8: the sum of the log probabilities of its tokens and of the end token. Higher is
// better. NAN when it was not scored: past max_candidates, empty, or too long for the context together with the others.
// Returns false (and all NAN) when nothing could be scored.
// Full-width letters and digits count as the normal ones: the model only knows those.
// The prompt stays in memory, so the common start of the next prompt is not computed again.
bool kanaria_zenz_scores(KanariaZenz *zenz, const char *reading, const char *left_context,
                         const char *const *candidates, int32_t count, float *scores);

#ifdef __cplusplus
}
#endif

#endif  // KANARIA_ZENZ_H_
