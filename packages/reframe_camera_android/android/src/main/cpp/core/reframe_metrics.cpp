#include "reframe_metrics.h"

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <new>
#include <vector>

namespace {
// Frames are box-averaged down to about this width so that scores are
// comparable across sensors and the cost stays bounded.
constexpr int kTargetWidth = 320;
}  // namespace

struct rf_analyzer {
  std::vector<uint8_t> current;
  std::vector<uint8_t> previous;
  int previous_width = 0;
  int previous_height = 0;
};

extern "C" {

rf_analyzer* rf_analyzer_create(void) { return new (std::nothrow) rf_analyzer(); }

void rf_analyzer_destroy(rf_analyzer* analyzer) { delete analyzer; }

void rf_analyzer_reset(rf_analyzer* analyzer) {
  if (analyzer == nullptr) return;
  analyzer->previous_width = 0;
  analyzer->previous_height = 0;
}

int rf_analyzer_process(rf_analyzer* analyzer, const uint8_t* luma, int width,
                        int height, int row_stride, rf_frame_metrics* out) {
  if (analyzer == nullptr || luma == nullptr || out == nullptr || width < 3 ||
      height < 3 || row_stride < width) {
    return 0;
  }
  const int factor = std::max(1, (width + kTargetWidth - 1) / kTargetWidth);
  const int w = width / factor;
  const int h = height / factor;
  if (w < 3 || h < 3) return 0;

  auto& img = analyzer->current;
  img.resize(static_cast<size_t>(w) * h);
  for (int y = 0; y < h; ++y) {
    for (int x = 0; x < w; ++x) {
      unsigned sum = 0;
      for (int dy = 0; dy < factor; ++dy) {
        const uint8_t* row =
            luma + static_cast<size_t>(y * factor + dy) * row_stride + x * factor;
        for (int dx = 0; dx < factor; ++dx) sum += row[dx];
      }
      img[static_cast<size_t>(y) * w + x] =
          static_cast<uint8_t>(sum / (factor * factor));
    }
  }

  const double count = static_cast<double>(img.size());
  double sum = 0, sum_sq = 0;
  size_t shadows = 0, highlights = 0;
  for (uint8_t v : img) {
    sum += v;
    sum_sq += static_cast<double>(v) * v;
    if (v <= 5) ++shadows;
    if (v >= 250) ++highlights;
  }
  const double mean = sum / count;

  double lap_sum = 0, lap_sq = 0;
  for (int y = 1; y < h - 1; ++y) {
    const uint8_t* up = &img[static_cast<size_t>(y - 1) * w];
    const uint8_t* mid = &img[static_cast<size_t>(y) * w];
    const uint8_t* down = &img[static_cast<size_t>(y + 1) * w];
    for (int x = 1; x < w - 1; ++x) {
      const int lap = up[x] + down[x] + mid[x - 1] + mid[x + 1] - 4 * mid[x];
      lap_sum += lap;
      lap_sq += static_cast<double>(lap) * lap;
    }
  }
  const double lap_count = static_cast<double>(w - 2) * (h - 2);
  const double lap_mean = lap_sum / lap_count;

  double difference = -1;
  if (analyzer->previous_width == w && analyzer->previous_height == h) {
    double total = 0;
    for (size_t i = 0; i < img.size(); ++i) {
      total += std::abs(static_cast<int>(img[i]) - analyzer->previous[i]);
    }
    difference = total / count;
  }

  out->sharpness = std::max(0.0, lap_sq / lap_count - lap_mean * lap_mean);
  out->mean_luma = mean;
  out->shadow_clipped = shadows / count;
  out->highlight_clipped = highlights / count;
  out->contrast = std::sqrt(std::max(0.0, sum_sq / count - mean * mean));
  out->frame_difference = difference;

  analyzer->previous.swap(img);
  analyzer->previous_width = w;
  analyzer->previous_height = h;
  return 1;
}

}  // extern "C"
