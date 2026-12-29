// kanaria_zenz.h on ZenzInfer, for comparing with the same bench.cc
#include "kanaria_zenz.h"
#include "zenzinfer.h"
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>
struct KanariaZenz { zenz_engine *e; int max; };
KanariaZenz *kanaria_zenz_create(const char *p, int32_t m, int32_t t) {
  zenz_engine *e = nullptr;
  if (const char *err = zenz_open(p, t, 256, &e)) { fprintf(stderr, "open: %s\n", err); return nullptr; }
  return new KanariaZenz{e, m};
}
void kanaria_zenz_destroy(KanariaZenz *z) { zenz_close(z->e); delete z; }
bool kanaria_zenz_scores(KanariaZenz *z, const char *prompt, const char *const *c, int32_t n, float *out) {
  std::string s(prompt), ctx, in = "\xee\xb8\x80", o = "\xee\xb8\x81", x = "\xee\xb8\x82";
  size_t i = s.find(in), k = s.find(o);
  if (s.compare(0, 3, x) == 0) ctx = s.substr(3, i - 3);
  std::string r = s.substr(i + 3, k - i - 3);
  std::vector<zenz_score_t> v(n);
  if (const char *err = zenz_score(z->e, r.c_str(), ctx.c_str(), c, n, v.data())) { fprintf(stderr, "score: %s\n", err); return false; }
  for (int j = 0; j < n; j++) out[j] = v[j].log_probability;
  return true;
}
