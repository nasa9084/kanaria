// Checks the C interface on the build machine: converts a few readings with mozc.data and prints the candidates.
// Usage: kanaria_mozc_smoke <mozc.data> <profile directory>
#include <cstdio>
#include <string>
#include <string_view>

#include "kanaria/kanaria_mozc.h"

int main(int argc, char **argv) {
  if (argc < 3) {
    std::fprintf(stderr, "usage: %s <mozc.data> <profile directory>\n", argv[0]);
    return 2;
  }
  KanariaMozc *mozc = kanaria_mozc_create(argv[1], argv[2]);
  if (mozc == nullptr) {
    std::fprintf(stderr, "could not create the engine\n");
    return 1;
  }
  int failures = 0;
  for (const char *reading : {"かんじ", "わたしのなまえはなかのです", "ありかとう"}) {
    KanariaMozcCandidates candidates = kanaria_mozc_candidates(mozc, reading);
    std::printf("%s: %d candidates\n", reading, candidates.count);
    for (int i = 0; i < candidates.count && i < 8; ++i) {
      std::printf("  %d. %s (%s, %d)\n", candidates.items[i].id, candidates.items[i].value,
                  candidates.items[i].key, candidates.items[i].key_length);
    }
    if (candidates.count == 0) {
      ++failures;
    } else if (!kanaria_mozc_commit(mozc, candidates.items[0].id)) {
      std::fprintf(stderr, "commit failed for %s\n", reading);
      ++failures;
    }
    kanaria_mozc_free_candidates(candidates);
  }
  // Learning: a committed candidate that was not first comes first the next time, also after kanaria_mozc_reset
  // (the keyboard calls it when a composition ends)
  {
    const char *reading = "かんじ";
    KanariaMozcCandidates before = kanaria_mozc_candidates(mozc, reading);
    // Not one of the first two (the reading itself and what comes first without learning), and one that covers
    // the whole reading (3 characters)
    int chosen = -1;
    for (int i = 2; i < before.count && chosen < 0; ++i) {
      if (before.items[i].key_length == 3 && std::string_view(before.items[i].value) != reading) {
        chosen = i;
      }
    }
    std::string value;
    if (chosen < 0 || !kanaria_mozc_commit(mozc, before.items[chosen].id)) {
      std::fprintf(stderr, "learning: could not commit a candidate\n");
      ++failures;
    } else {
      value = before.items[chosen].value;
    }
    kanaria_mozc_free_candidates(before);
    kanaria_mozc_reset(mozc);
    if (!value.empty()) {
      KanariaMozcCandidates after = kanaria_mozc_candidates(mozc, reading);
      int place = -1;
      for (int i = 0; i < after.count; ++i) {
        if (value == after.items[i].value) {
          place = i;
          break;
        }
      }
      std::printf("learning: %s was %d, now %d\n", value.c_str(), chosen, place);
      if (place < 0 || place >= chosen) {
        std::fprintf(stderr, "learning: the committed candidate did not move up\n");
        ++failures;
      }
      kanaria_mozc_free_candidates(after);
      kanaria_mozc_reset(mozc);
    }
  }
  // The reading is taken as typed: repeating a character is not a multi-tap toggle ("、、" is not "。",
  // "かかく" is not "きく")
  for (const char *reading : {"、、", "、、、", "かかく", "ああ"}) {
    KanariaMozcCandidates candidates = kanaria_mozc_candidates(mozc, reading);
    bool kept = false;
    for (int i = 0; i < candidates.count; ++i) {
      kept = kept || std::string_view(candidates.items[i].key) == reading;
    }
    std::printf("%s: %s, %d candidates\n", reading, kept ? "kept" : "NOT kept", candidates.count);
    for (int i = 0; i < candidates.count && i < 12; ++i) {
      std::printf("  %d. %s (%s, %d)\n", candidates.items[i].id, candidates.items[i].value,
                  candidates.items[i].key, candidates.items[i].key_length);
    }
    if (!kept) {
      ++failures;
    }
    kanaria_mozc_free_candidates(candidates);
    kanaria_mozc_reset(mozc);
  }
  if (!kanaria_mozc_set_user_dictionary(mozc, "かなりあ\tKanaria\t名詞\n")) {
    std::fprintf(stderr, "user dictionary failed\n");
    ++failures;
  }
  KanariaMozcCandidates candidates = kanaria_mozc_candidates(mozc, "かなりあ");
  bool found = false;
  for (int i = 0; i < candidates.count; ++i) {
    found = found || std::string_view(candidates.items[i].value) == "Kanaria";
  }
  std::printf("user dictionary word %s\n", found ? "found" : "NOT found");
  kanaria_mozc_free_candidates(candidates);
  kanaria_mozc_reset(mozc);
  kanaria_mozc_destroy(mozc);
  return failures == 0 ? 0 : 1;
}
