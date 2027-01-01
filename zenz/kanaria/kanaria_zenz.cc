// Picks the build of kanaria_zenz.zig for this CPU: with the SDOT instruction (about three times as fast) where there
// is one, which is every iPhone since the A13. The A12 (iPhone XS and XR) runs iOS 17 but has none
#include "kanaria_zenz.h"

#if defined(__APPLE__)
#include <sys/sysctl.h>
#elif defined(__aarch64__)
#include <asm/hwcap.h>
#include <sys/auxv.h>
#endif

#define KANARIA_ZENZ_BUILD(kind)                                                                               \
  extern "C" KanariaZenz *kanaria_zenz_create_##kind(const char *, int32_t, int32_t);                          \
  extern "C" void kanaria_zenz_destroy_##kind(KanariaZenz *);                                                  \
  extern "C" bool kanaria_zenz_scores_##kind(KanariaZenz *, const char *, const char *, const char *const *,   \
                                             int32_t, float *);

KANARIA_ZENZ_BUILD(baseline)

// KANARIA_ZENZ_ONLY_BASELINE: to try the other build on a CPU with the instruction
#if defined(__aarch64__) && !defined(KANARIA_ZENZ_ONLY_BASELINE)
KANARIA_ZENZ_BUILD(dotprod)

namespace {

bool HasDotProduct() {
#if defined(__APPLE__)
  int value = 0;
  size_t size = sizeof(value);
  return sysctlbyname("hw.optional.arm.FEAT_DotProd", &value, &size, nullptr, 0) == 0 && value != 0;
#else
  return (getauxval(AT_HWCAP) & HWCAP_ASIMDDP) != 0;
#endif
}

}  // namespace

#define KANARIA_ZENZ_CALL(function, ...) \
  (HasDotProduct() ? function##_dotprod(__VA_ARGS__) : function##_baseline(__VA_ARGS__))
#else
#define KANARIA_ZENZ_CALL(function, ...) function##_baseline(__VA_ARGS__)
#endif

KanariaZenz *kanaria_zenz_create(const char *model_path, int32_t max_candidates, int32_t threads) {
  return KANARIA_ZENZ_CALL(kanaria_zenz_create, model_path, max_candidates, threads);
}

void kanaria_zenz_destroy(KanariaZenz *zenz) { KANARIA_ZENZ_CALL(kanaria_zenz_destroy, zenz); }

bool kanaria_zenz_scores(KanariaZenz *zenz, const char *reading, const char *left_context,
                         const char *const *candidates, int32_t count, float *scores) {
  return KANARIA_ZENZ_CALL(kanaria_zenz_scores, zenz, reading, left_context, candidates, count, scores);
}
