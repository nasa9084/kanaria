// Checks the C interface on the build machine: converts a few readings with mozc.data and prints the candidates.
// Usage: kanaria_mozc_smoke <mozc.data> <profile directory>
#include <chrono>
#include <cstdio>
#include <initializer_list>
#include <string>
#include <string_view>
#include <thread>
#include <utility>
#include <vector>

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
  // The candidates of かんじ before anything is learned
  std::vector<std::string> first;
  for (const char *reading : {"かんじ", "わたしのなまえはなかのです", "ありかとう"}) {
    KanariaMozcCandidates candidates = kanaria_mozc_candidates(mozc, reading);
    std::printf("%s: %d candidates\n", reading, candidates.count);
    for (int i = 0; i < candidates.count && i < 8; ++i) {
      std::printf("  %d. %s (%s, %d)\n", candidates.items[i].id, candidates.items[i].value,
                  candidates.items[i].key, candidates.items[i].key_length);
    }
    for (int i = 0; std::string_view(reading) == "かんじ" && i < candidates.count; ++i) {
      first.push_back(candidates.items[i].value);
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
      // Without the history the candidates are as in the beginning, and choosing one is not learned.
      // With the history again, they are as after what was learned
      const auto values = [&] {
        KanariaMozcCandidates list = kanaria_mozc_candidates(mozc, reading);
        std::vector<std::string> result;
        for (int i = 0; i < list.count; ++i) {
          result.push_back(list.items[i].value);
        }
        kanaria_mozc_free_candidates(list);
        kanaria_mozc_reset(mozc);
        return result;
      };
      const auto check = [&](const char *label, const std::vector<std::string> &now, const std::vector<std::string> &expected) {
        std::printf("history %s: %zu candidates\n", label, now.size());
        if (now == expected) {
          return;
        }
        std::fprintf(stderr, "history %s: not as expected\n", label);
        for (size_t i = 0; i < 10 && i < now.size() && i < expected.size(); ++i) {
          std::fprintf(stderr, "  %zu. %s, expected %s\n", i, now[i].c_str(), expected[i].c_str());
        }
        ++failures;
      };
      const std::vector<std::string> learned = values();
      kanaria_mozc_set_uses_history(mozc, false);
      check("off", values(), first);
      KanariaMozcCandidates list = kanaria_mozc_candidates(mozc, reading);
      if (list.count < 4 || !kanaria_mozc_commit(mozc, list.items[3].id)) {
        std::fprintf(stderr, "history off: could not commit a candidate\n");
        ++failures;
      }
      kanaria_mozc_free_candidates(list);
      kanaria_mozc_reset(mozc);
      check("still off", values(), first);
      kanaria_mozc_set_uses_history(mozc, true);
      check("on again", values(), learned);
    }
  }
  // The reading is taken as typed, not through the multi-tap toggle table, where a repeated character moves on to
  // the next one on its key ("、、" → "。", "、、、" → "？", "かかく" → "きく", "ああ" → "い"). Mozc still reports
  // the typed reading as the key, so look at the values
  struct Case {
    const char *reading;
    const char *value;
    bool expected;
  };
  const auto check = [&](const char *label, std::initializer_list<Case> cases) {
    for (const Case &c : cases) {
      KanariaMozcCandidates candidates = kanaria_mozc_candidates(mozc, c.reading);
      bool found = false;
      for (int i = 0; i < candidates.count; ++i) {
        found = found || std::string_view(candidates.items[i].value) == c.value;
      }
      std::printf("%s: %s %s %s\n", label, c.reading, found ? "has" : "does not have", c.value);
      for (int i = 0; i < candidates.count && i < 5; ++i) {
        std::printf("  %d. %s\n", candidates.items[i].id, candidates.items[i].value);
      }
      if (found != c.expected) {
        std::fprintf(stderr, "%s: unexpected for %s\n", label, c.reading);
        ++failures;
      }
      kanaria_mozc_free_candidates(candidates);
      kanaria_mozc_reset(mozc);
    }
  };
  check("as typed", {{"、、", "。", false}, {"、、、", "？", false}, {"かかく", "価格", true}, {"ああ", "い", false}});
  if (!kanaria_mozc_set_toggle_table(mozc, true)) {
    std::fprintf(stderr, "toggle table: could not turn it on\n");
    ++failures;
  }
  check("toggle table", {{"、、", "。", true}, {"かかく", "菊", true}});
  kanaria_mozc_set_toggle_table(mozc, false);
  check("toggle table off again", {{"かかく", "価格", true}});
  // The part of speech has to reach Mozc: verbs and adjectives inflect. The words are made up, so nothing but the user
  // dictionary gives them. Mozc loads the dictionary on another thread, so wait for it
  if (!kanaria_mozc_set_user_dictionary(mozc,
                                        "かなりあ\tKanaria\t品詞なし\n"
                                        "もちょる\t模猪る\t動詞ラ行五段\n"
                                        "ぬぽえる\t塗穂得る\t動詞一段\n"
                                        "ぴろもい\t比呂模い\t形容詞\n"
                                        "ぽにょせ\t穂丹世\t人名\n"
                                        "よろ\tよろしくお願いします\t短縮よみ\n")) {
    std::fprintf(stderr, "user dictionary failed\n");
    ++failures;
  }
  for (const auto &[reading, word] : std::initializer_list<std::pair<const char *, const char *>>{
           {"かなりあ", "Kanaria"},
           {"もちょった", "模猪った"},
           {"もちょらない", "模猪らない"},
           {"ぬぽえない", "塗穂得ない"},
           {"ぴろもかった", "比呂模かった"},
           {"ぽにょせさん", "穂丹世さん"},
           {"よろ", "よろしくお願いします"},
       }) {
    bool found = false;
    for (int attempt = 0; attempt < 50 && !found; ++attempt) {
      if (attempt > 0) {
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
      }
      KanariaMozcCandidates candidates = kanaria_mozc_candidates(mozc, reading);
      for (int i = 0; i < candidates.count; ++i) {
        found = found || std::string_view(candidates.items[i].value) == word;
      }
      if (!found && attempt == 49) {
        for (int i = 0; i < candidates.count && i < 8; ++i) {
          std::printf("  %d. %s\n", candidates.items[i].id, candidates.items[i].value);
        }
      }
      kanaria_mozc_free_candidates(candidates);
      kanaria_mozc_reset(mozc);
    }
    std::printf("user dictionary: %s %s %s\n", reading, found ? "has" : "does NOT have", word);
    if (!found) {
      ++failures;
    }
  }
  kanaria_mozc_destroy(mozc);
  return failures == 0 ? 0 : 1;
}
