#include "kanaria/kanaria_mozc.h"

#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>

#include "base/file_util.h"
#include "base/system_util.h"
#include "base/util.h"
#include "ios/ios_engine.h"
#include "protocol/candidate_window.pb.h"
#include "protocol/commands.pb.h"
#include "protocol/config.pb.h"

struct KanariaMozc {
  std::unique_ptr<mozc::ios::IosEngine> engine;
  mozc::commands::Command command;
  // Whether Mozc holds a composition (a reading given with kanaria_mozc_candidates and not committed or dropped yet).
  // REVERT is sent only then: with no composition, Mozc takes REVERT as "undo the last commit" and forgets what it
  // learned from it (Session::Revert calls the converter's Revert), so a commit followed by REVERT learned nothing
  bool composing = false;
};

namespace {

// Mozc's keyboard layouts (IosEngine): 12KEYS reads the reading through the multi-tap toggle table
// (toggle_flick-hiragana_intuitive.tsv), where a repeated character moves on to the next one on its key
// ("、、" is "。", "かかく" is "きく"). 12KEYS_FLICKONLY uses the flick table, which keeps the reading as typed
const char *LayoutName(bool toggle_table) { return toggle_table ? "12KEYS" : "12KEYS_FLICKONLY"; }

mozc::config::Config MakeConfig(bool uses_history) {
  mozc::config::Config config;
  mozc::ios::IosEngine::FillMobileConfig(&config);
  config.set_history_learning_level(uses_history ? mozc::config::Config::DEFAULT_HISTORY
                                                 : mozc::config::Config::NO_HISTORY);
  return config;
}

char *CopyString(const std::string &text) {
  char *copy = static_cast<char *>(std::malloc(text.size() + 1));
  std::memcpy(copy, text.data(), text.size());
  copy[text.size()] = '\0';
  return copy;
}

}  // namespace

extern "C" {

KanariaMozc *kanaria_mozc_create(const char *data_path, const char *profile_directory) {
  if (data_path == nullptr || profile_directory == nullptr) {
    return nullptr;
  }
  // Learning and the user dictionary are stored here (must be set before the engine is made)
  mozc::FileUtil::CreateDirectory(profile_directory).IgnoreError();
  mozc::SystemUtil::SetUserProfileDirectory(profile_directory);
  auto mozc = std::make_unique<KanariaMozc>();
  mozc->engine = std::make_unique<mozc::ios::IosEngine>(data_path);
  if (!mozc->engine->SetConfig(MakeConfig(true), &mozc->command) ||
      !mozc->engine->SetMobileRequest(LayoutName(false), &mozc->command) ||
      !mozc->engine->CreateSession(&mozc->command)) {
    return nullptr;
  }
  return mozc.release();
}

void kanaria_mozc_destroy(KanariaMozc *mozc) {
  if (mozc == nullptr) {
    return;
  }
  mozc->engine->DeleteSession(&mozc->command);
  delete mozc;
}

KanariaMozcCandidates kanaria_mozc_candidates(KanariaMozc *mozc, const char *reading) {
  KanariaMozcCandidates result = {0, nullptr};
  if (mozc == nullptr || reading == nullptr) {
    return result;
  }
  mozc::commands::SessionCommand session_command;
  session_command.set_type(mozc::commands::SessionCommand::UPDATE_COMPOSITION);
  auto *event = session_command.add_composition_events();
  event->set_composition_string(reading);
  event->set_probability(1.0);
  if (!mozc->engine->SendSessionCommand(session_command, &mozc->command)) {
    return result;
  }
  mozc->composing = true;
  const auto &words = mozc->command.output().all_candidate_words();
  if (words.candidates_size() == 0) {
    return result;
  }
  result.items = static_cast<KanariaMozcCandidate *>(
      std::calloc(words.candidates_size(), sizeof(KanariaMozcCandidate)));
  for (const auto &word : words.candidates()) {
    // A candidate without its own key covers the whole reading
    const std::string &key = word.has_key() ? word.key() : std::string(reading);
    KanariaMozcCandidate &item = result.items[result.count++];
    item.id = word.id();
    item.value = CopyString(word.value());
    item.key = CopyString(key);
    item.key_length = static_cast<int32_t>(mozc::Util::CharsLen(key));
    for (const int attribute : word.attributes()) {
      item.attributes |= 1u << attribute;
    }
    item.description = CopyString(word.annotation().description());
  }
  return result;
}

void kanaria_mozc_free_candidates(KanariaMozcCandidates candidates) {
  for (int32_t i = 0; i < candidates.count; ++i) {
    std::free(candidates.items[i].value);
    std::free(candidates.items[i].key);
    std::free(candidates.items[i].description);
  }
  std::free(candidates.items);
}

bool kanaria_mozc_commit(KanariaMozc *mozc, int32_t id) {
  if (mozc == nullptr) {
    return false;
  }
  const bool submitted = mozc->engine->SubmitCandidate(id, &mozc->command);
  // A candidate that covers the whole reading ends the composition, and nothing more is sent (see `composing`).
  // After one that covers only a part, or a failed commit, Mozc still holds the rest: drop it, since the keyboard
  // gives the rest as a new reading
  if (submitted && !mozc->command.output().has_preedit()) {
    mozc->composing = false;
  }
  kanaria_mozc_reset(mozc);
  return submitted;
}

void kanaria_mozc_reset(KanariaMozc *mozc) {
  if (mozc == nullptr || !mozc->composing) {
    return;
  }
  mozc->composing = false;
  mozc::commands::SessionCommand session_command;
  session_command.set_type(mozc::commands::SessionCommand::REVERT);
  mozc->engine->SendSessionCommand(session_command, &mozc->command);
}

bool kanaria_mozc_set_toggle_table(KanariaMozc *mozc, bool toggle_table) {
  if (mozc == nullptr) {
    return false;
  }
  // The new table applies to the next composition (the session handler gives it to the open session)
  kanaria_mozc_reset(mozc);
  return mozc->engine->SetMobileRequest(LayoutName(toggle_table), &mozc->command);
}

bool kanaria_mozc_set_user_dictionary(KanariaMozc *mozc, const char *tsv) {
  if (mozc == nullptr || tsv == nullptr) {
    return false;
  }
  return mozc->engine->ImportUserDictionary(tsv, &mozc->command);
}

bool kanaria_mozc_set_uses_history(KanariaMozc *mozc, bool uses_history) {
  if (mozc == nullptr) {
    return false;
  }
  kanaria_mozc_reset(mozc);
  // Mozc reads what it learned again from the files when the config changes. Save it first, or the latest would be lost,
  // and wait until it is read, or the next candidates could come without it
  return mozc->engine->SendInput(mozc::commands::Input::SYNC_DATA, &mozc->command) &&
         mozc->engine->SetConfig(MakeConfig(uses_history), &mozc->command) &&
         mozc->engine->SendInput(mozc::commands::Input::RELOAD_AND_WAIT, &mozc->command);
}

bool kanaria_mozc_clear_history(KanariaMozc *mozc) {
  if (mozc == nullptr) {
    return false;
  }
  return mozc->engine->ClearUserHistory(&mozc->command);
}

}  // extern "C"
