// A small C interface to Mozc for the Kanaria keyboard (called from Swift).
// Kanaria keeps the text being typed itself; this only turns a reading into candidates,
// learns the chosen candidate, and takes the user dictionary. Not thread-safe: use one serial queue.
#ifndef KANARIA_MOZC_H_
#define KANARIA_MOZC_H_

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct KanariaMozc KanariaMozc;

typedef struct {
  // Pass to kanaria_mozc_commit
  int32_t id;
  // The text to enter (UTF-8)
  char *value;
  // The part of the reading the candidate covers (UTF-8, hiragana)
  char *key;
  // Length of key in Unicode scalars
  int32_t key_length;
  // Mozc's CandidateAttribute values as bits (1 << attribute): USER_DICTIONARY 1, USER_HISTORY 2,
  // SPELLING_CORRECTION 3, TYPING_CORRECTION 4, DELETABLE 5
  uint32_t attributes;
  // Mozc's note on the candidate (UTF-8, may be empty), e.g. the character form
  char *description;
} KanariaMozcCandidate;

typedef struct {
  int32_t count;
  KanariaMozcCandidate *items;
} KanariaMozcCandidates;

// data_path: mozc.data. profile_directory: where learning and the user dictionary are saved
// (created if missing). Returns NULL on failure.
KanariaMozc *kanaria_mozc_create(const char *data_path, const char *profile_directory);
void kanaria_mozc_destroy(KanariaMozc *mozc);

// Candidates for the whole reading (hiragana, UTF-8). Replaces the composition each time.
KanariaMozcCandidates kanaria_mozc_candidates(KanariaMozc *mozc, const char *reading);
void kanaria_mozc_free_candidates(KanariaMozcCandidates candidates);

// Commit the candidate with this id from the last kanaria_mozc_candidates (Mozc learns it),
// then forget the composition.
bool kanaria_mozc_commit(KanariaMozc *mozc, int32_t id);
// Forget the composition without committing anything. Does nothing when there is none
// (after a commit it must not undo what Mozc learned from that commit).
void kanaria_mozc_reset(KanariaMozc *mozc);

// Whether the reading goes through Mozc's multi-tap toggle table, where a repeated character moves on to the next
// one on its key ("、、" becomes "。", "ああ" becomes "い"). Off when created (the reading is kept as typed)
bool kanaria_mozc_set_toggle_table(KanariaMozc *mozc, bool toggle_table);

// Replace the user dictionary. Lines of "reading<TAB>word<TAB>part of speech" (an empty string deletes it).
// The part of speech is a name in Mozc's user_pos.def (名詞サ変, 動詞ラ行五段, ...); any other is taken as 品詞なし
bool kanaria_mozc_set_user_dictionary(KanariaMozc *mozc, const char *tsv);
// Whether what was learned is used for the candidates (true when created). While false, Mozc also learns nothing.
// What it learned before is kept, and used again when turned back on
bool kanaria_mozc_set_uses_history(KanariaMozc *mozc, bool uses_history);
// Forget what was learned.
bool kanaria_mozc_clear_history(KanariaMozc *mozc);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // KANARIA_MOZC_H_
