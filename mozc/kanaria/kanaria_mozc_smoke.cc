// Checks the C interface on the build machine: converts a few readings with mozc.data and prints the candidates.
// Usage: kanaria_mozc_smoke <mozc.data> <profile directory>
#include <cstdio>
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
  // Every candidate with its key, attributes and note, to see where candidates of a reading with other dakuten come from
  for (const char *reading : {"てすと", "てす"}) {
    KanariaMozcCandidates candidates = kanaria_mozc_candidates(mozc, reading);
    std::printf("%s: all %d candidates\n", reading, candidates.count);
    for (int i = 0; i < candidates.count; ++i) {
      const KanariaMozcCandidate &item = candidates.items[i];
      std::printf("  %d. %s (%s) attributes=%#x description=%s\n", item.id, item.value, item.key, item.attributes,
                  item.description);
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
