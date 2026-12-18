#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <opencv2/core.hpp>
#include <opencv2/imgproc.hpp>

#include "reframe_change.h"

static int failures = 0;
#define CHECK(cond)                                       \
  do {                                                    \
    if (!(cond)) {                                        \
      std::printf("FAIL line %d: %s\n", __LINE__, #cond); \
      ++failures;                                         \
    }                                                     \
  } while (0)

// A car-like panel: smooth body colour with trim, badges and texture, so that
// the matcher has features and a "dent" can be added.
static cv::Mat panel(uint64_t seed) {
  cv::RNG rng(seed);
  cv::Mat img(480, 640, CV_8UC4, cv::Scalar(170, 40, 40, 255));
  for (int i = 0; i < 200; ++i) {
    const cv::Point p(rng.uniform(0, 640), rng.uniform(0, 480));
    const int v = rng.uniform(30, 230);
    const cv::Scalar c(v, v * 0.8, v * 0.7, 255);
    if (i % 2) cv::circle(img, p, rng.uniform(3, 18), c, cv::FILLED);
    else cv::rectangle(img, p, p + cv::Point(rng.uniform(6, 44), rng.uniform(6, 30)), c, cv::FILLED);
  }
  return img;
}

static cv::Mat moved(const cv::Mat& src, double degrees, double dx, double dy) {
  cv::Mat m = cv::getRotationMatrix2D({src.cols / 2.f, src.rows / 2.f}, degrees, 1.0);
  m.at<double>(0, 2) += dx;
  m.at<double>(1, 2) += dy;
  cv::Mat out;
  cv::warpAffine(src, out, m, src.size(), cv::INTER_LINEAR, cv::BORDER_REFLECT);
  return out;
}

struct Result {
  rf_change c;
  rf_change_region regions[16];
};

static Result compare(const cv::Mat& a, const cv::Mat& b, uint8_t* overlay = nullptr) {
  Result r{};
  CHECK(rf_change_compare(a.data, a.cols, a.rows, static_cast<int>(a.step), b.data,
                          b.cols, b.rows, static_cast<int>(b.step), &r.c, r.regions,
                          16, overlay) == 1);
  return r;
}

int main() {
  const cv::Mat base = panel(3);

  // Identical photos: aligned, nothing changed.
  {
    const Result r = compare(base, base);
    CHECK(r.c.status == RF_CHANGE_OK);
    CHECK(r.c.region_count == 0);
    CHECK(r.c.changed_percent < 0.2);
  }

  // A new mark is found where it was added, and nowhere else.
  {
    cv::Mat marked = base.clone();
    cv::ellipse(marked, {400, 300}, {38, 20}, 20, 0, 360, cv::Scalar(30, 20, 20, 255), cv::FILLED);
    std::vector<uint8_t> overlay(base.total() * 4);
    const Result r = compare(base, marked, overlay.data());
    CHECK(r.c.status == RF_CHANGE_OK);
    CHECK(r.c.region_count >= 1);
    if (r.c.region_count >= 1) {
      const rf_change_region& g = r.regions[0];
      const float cx = g.x + g.width / 2, cy = g.y + g.height / 2;
      CHECK(std::fabs(cx - 400.f / 640) < 0.06f);
      CHECK(std::fabs(cy - 300.f / 480) < 0.06f);
    }
    CHECK(r.c.region_count <= 3);
    int tinted = 0;
    for (size_t i = 3; i < overlay.size(); i += 4) tinted += overlay[i] != 0;
    CHECK(tinted > 500);
    std::printf("mark: %d regions, %.2f%% changed\n", r.c.region_count, r.c.changed_percent);
  }

  // The same mark is found when the second photo is taken a little off.
  {
    cv::Mat marked = base.clone();
    cv::ellipse(marked, {400, 300}, {38, 20}, 20, 0, 360, cv::Scalar(30, 20, 20, 255), cv::FILLED);
    const Result r = compare(base, moved(marked, 4, 14, -9));
    CHECK(r.c.status == RF_CHANGE_OK);
    CHECK(r.c.region_count >= 1 && r.c.region_count <= 4);
    std::printf("mark, moved: %d regions, %.2f%% changed\n", r.c.region_count, r.c.changed_percent);
  }

  // A different exposure or a smooth shadow is not a change.
  {
    cv::Mat brighter;
    base.convertTo(brighter, -1, 1.0, 35);
    const Result a = compare(base, brighter);
    CHECK(a.c.status == RF_CHANGE_OK);
    CHECK(a.c.changed_percent < 1.0);
    cv::Mat shaded = base.clone();
    for (int y = 0; y < shaded.rows; ++y)
      for (int x = 0; x < shaded.cols; ++x) {
        const double k = 1.0 - 0.45 * x / shaded.cols;
        cv::Vec4b& p = shaded.at<cv::Vec4b>(y, x);
        for (int c = 0; c < 3; ++c) p[c] = cv::saturate_cast<uint8_t>(p[c] * k);
      }
    const Result b = compare(base, shaded);
    CHECK(b.c.status == RF_CHANGE_OK);
    CHECK(b.c.changed_percent < 1.5);
    std::printf("exposure: %.2f%%, shadow gradient: %.2f%%\n", a.c.changed_percent, b.c.changed_percent);
  }

  // A different place is refused, never "compared".
  {
    const Result r = compare(base, panel(99));
    CHECK(r.c.status == RF_CHANGE_NOT_ALIGNED);
    CHECK(r.c.region_count == 0);
  }

  // Bad input.
  {
    rf_change c{};
    CHECK(rf_change_compare(nullptr, 0, 0, 0, nullptr, 0, 0, 0, &c, nullptr, 0, nullptr) == 0);
    CHECK(c.status == RF_CHANGE_BAD_INPUT);
  }

  std::printf(failures ? "FAILED\n" : "all change tests passed\n");
  return failures ? 1 : 0;
}
