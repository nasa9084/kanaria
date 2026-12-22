// Checks the C interface with the real model on the build machine: kanaria_zenz_smoke <model.gguf>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <string>
#include <thread>
#include <vector>

#include "kanaria_zenz.h"

namespace {

int failures = 0;

void Check(bool ok, const char *what) {
  std::printf("%s: %s\n", ok ? "ok" : "FAILED", what);
  failures += !ok;
}

// zenz-v3's prompt (Packages/Zenz writes it in the app)
std::string Prompt(const std::string &context, const std::string &katakana) {
  return (context.empty() ? "" : "\uEE02" + context) + "\uEE00" + katakana + "\uEE01";
}

std::vector<float> Scores(KanariaZenz *zenz, const std::string &prompt, const std::vector<const char *> &candidates) {
  std::vector<float> scores(candidates.size());
  const auto start = std::chrono::steady_clock::now();
  kanaria_zenz_scores(zenz, prompt.c_str(), candidates.data(), static_cast<int32_t>(candidates.size()), scores.data());
  const auto time = std::chrono::steady_clock::now() - start;
  // %.60s: some texts here are long on purpose
  std::printf("%.60s (%lld ms)\n", prompt.c_str(),
              static_cast<long long>(std::chrono::duration_cast<std::chrono::milliseconds>(time).count()));
  for (size_t i = 0; i < candidates.size(); ++i) {
    std::printf("  %.60s %.3f\n", candidates[i], scores[i]);
  }
  return scores;
}

}  // namespace

int main(int argc, char **argv) {
  if (argc != 2) {
    std::fprintf(stderr, "usage: %s <model.gguf>\n", argv[0]);
    return 2;
  }
  Check(kanaria_zenz_create("/nonexistent.gguf", 6, 4) == nullptr, "a missing model gives NULL");
  // As many as the app uses. More threads than free cores make each step wait for the scheduler (seconds, not milliseconds)
  const int threads = std::clamp(static_cast<int>(std::thread::hardware_concurrency()) - 2, 1, 8);
  std::printf("threads: %d\n", threads);
  KanariaZenz *zenz = kanaria_zenz_create(argv[1], 6, threads);
  if (zenz == nullptr) {
    Check(false, "the model loads");
    return 1;
  }

  const std::vector<const char *> kaito = {"回答", "解答", "解凍", "怪盗"};
  const std::vector<float> frozen = Scores(zenz, Prompt("冷凍食品を", "カイトウ"), kaito);
  Check(frozen[2] > frozen[0] && frozen[2] > frozen[1] && frozen[2] > frozen[3], "解凍 comes first after 冷凍食品を");
  const std::vector<float> survey = Scores(zenz, Prompt("アンケートに", "カイトウ"), kaito);
  Check(survey[0] > survey[1] && survey[0] > survey[2] && survey[0] > survey[3], "回答 comes first after アンケートに");

  // The kept prompt and the other candidates must not change a score
  const std::vector<float> again = Scores(zenz, Prompt("冷凍食品を", "カイトウ"), {"解凍"});
  Check(std::fabs(again[0] - frozen[2]) < 0.05, "the same score alone and with others");

  const std::vector<float> many = Scores(zenz, Prompt("", "ア"), {"", "亜", "阿", "吾", "唖", "あ", "ア", "会"});
  Check(std::isnan(many[0]) && !std::isnan(many[1]) && !std::isnan(many[5]), "an empty candidate is not scored");
  Check(std::isnan(many[6]) && std::isnan(many[7]), "candidates past the maximum are not scored");

  std::string longText;
  for (int i = 0; i < 600; ++i) {
    longText += "あ";
  }
  const std::vector<float> tooLong = Scores(zenz, Prompt("", "ア"), {longText.c_str(), "亜"});
  Check(std::isnan(tooLong[0]) && !std::isnan(tooLong[1]), "a candidate that does not fit is not scored");
  Check(std::isnan(Scores(zenz, longText, {"亜"})[0]), "a prompt that does not fit scores nothing");
  Check(!std::isnan(Scores(zenz, Prompt("", "ア"), {"亜"})[0]), "scoring works again after that");

  kanaria_zenz_destroy(zenz);
  return failures == 0 ? 0 : 1;
}
