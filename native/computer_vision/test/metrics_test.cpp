#include <cstdio>
#include <cstdlib>
#include <vector>

#include "reframe_metrics.h"

static int failures = 0;
#define CHECK(cond)                                        \
  do {                                                     \
    if (!(cond)) {                                         \
      std::printf("FAIL line %d: %s\n", __LINE__, #cond);  \
      ++failures;                                          \
    }                                                      \
  } while (0)

using Image = std::vector<uint8_t>;

static rf_frame_metrics run(rf_analyzer* a, const Image& img, int w, int h,
                            int stride) {
  rf_frame_metrics m{};
  CHECK(rf_analyzer_process(a, img.data(), w, h, stride, &m) == 1);
  return m;
}

int main() {
  const int w = 640, h = 480;
  rf_analyzer* a = rf_analyzer_create();

  Image grey(w * h, 128);
  auto m = run(a, grey, w, h, w);
  CHECK(m.sharpness == 0);
  CHECK(m.mean_luma == 128);
  CHECK(m.contrast == 0);
  CHECK(m.frame_difference == -1);  // no previous frame yet
  CHECK(run(a, grey, w, h, w).frame_difference == 0);

  Image black(w * h, 0), white(w * h, 255);
  m = run(a, black, w, h, w);
  CHECK(m.shadow_clipped == 1.0);
  CHECK(m.frame_difference == 128);
  CHECK(run(a, white, w, h, w).highlight_clipped == 1.0);

  // 16px checkerboard, then the same picture box-blurred.
  Image sharp(w * h);
  for (int y = 0; y < h; ++y)
    for (int x = 0; x < w; ++x)
      sharp[y * w + x] = ((x / 16 + y / 16) % 2) ? 200 : 50;
  Image blurred(sharp);
  const int r = 6;
  for (int y = r; y < h - r; ++y)
    for (int x = r; x < w - r; ++x) {
      int s = 0;
      for (int dy = -r; dy <= r; ++dy)
        for (int dx = -r; dx <= r; ++dx) s += sharp[(y + dy) * w + x + dx];
      blurred[y * w + x] = s / ((2 * r + 1) * (2 * r + 1));
    }
  const double s1 = run(a, sharp, w, h, w).sharpness;
  const double s2 = run(a, blurred, w, h, w).sharpness;
  std::printf("sharpness sharp=%.1f blurred=%.1f\n", s1, s2);
  CHECK(s1 > 10 * s2);

  // Row padding must be ignored.
  const int stride = w + 64;
  Image padded(stride * h, 255);
  for (int y = 0; y < h; ++y)
    for (int x = 0; x < w; ++x) padded[y * stride + x] = 77;
  CHECK(run(a, padded, w, h, stride).mean_luma == 77);

  rf_analyzer_reset(a);
  CHECK(run(a, grey, w, h, w).frame_difference == -1);

  rf_frame_metrics out{};
  CHECK(rf_analyzer_process(a, nullptr, w, h, w, &out) == 0);
  CHECK(rf_analyzer_process(a, grey.data(), w, h, w - 1, &out) == 0);
  CHECK(rf_analyzer_process(a, grey.data(), 2, 2, 2, &out) == 0);

  rf_analyzer_destroy(a);
  std::printf(failures ? "%d FAILURES\n" : "ALL PASSED\n", failures);
  return failures ? EXIT_FAILURE : EXIT_SUCCESS;
}
