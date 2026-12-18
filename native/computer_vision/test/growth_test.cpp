#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <opencv2/core.hpp>
#include <opencv2/imgproc.hpp>

#include "reframe_growth.h"

static int failures = 0;
#define CHECK(cond)                                       \
  do {                                                    \
    if (!(cond)) {                                        \
      std::printf("FAIL line %d: %s\n", __LINE__, #cond); \
      ++failures;                                         \
    }                                                     \
  } while (0)

// A shelf and wall (brown and grey clutter) with a plant of `leaves` green
// discs growing out of a pot. The plant keeps its leaf positions as it grows.
static cv::Mat room(int leaves, double leafRadius) {
  cv::RNG rng(5);
  cv::Mat img(480, 640, CV_8UC4, cv::Scalar(150, 140, 130, 255));
  for (int i = 0; i < 220; ++i) {
    const cv::Point p(rng.uniform(0, 640), rng.uniform(0, 480));
    const int v = rng.uniform(40, 200);
    const cv::Scalar c(v + 20, v, v - 20, 255);  // warm greys and browns, RGBA
    if (i % 2) cv::circle(img, p, rng.uniform(4, 22), c, cv::FILLED);
    else cv::rectangle(img, p, p + cv::Point(rng.uniform(8, 50), rng.uniform(8, 40)), c, cv::FILLED);
  }
  cv::rectangle(img, {270, 380, 100, 80}, cv::Scalar(120, 80, 60, 255), cv::FILLED);
  cv::RNG leafRng(11);
  for (int i = 0; i < leaves; ++i) {
    const cv::Point p(320 + leafRng.uniform(-110, 110), 360 - leafRng.uniform(0, 170));
    cv::circle(img, p, static_cast<int>(leafRadius * leafRng.uniform(0.7, 1.3)),
               cv::Scalar(40 + leafRng.uniform(0, 30), 150 + leafRng.uniform(0, 50), 50, 255),
               cv::FILLED);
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

static rf_growth compare(const cv::Mat& a, const cv::Mat& b, uint8_t* overlay = nullptr) {
  rf_growth g{};
  CHECK(rf_growth_compare(a.data, a.cols, a.rows, (int)a.step, b.data, b.cols,
                          b.rows, (int)b.step, &g, overlay) == 1);
  return g;
}

int main() {
  const cv::Mat before = room(14, 16), after = room(14, 24);

  auto same = compare(before, before);
  CHECK(same.status == RF_GROWTH_OK);
  CHECK(std::abs(same.change_percent) < 1);
  std::printf("reference green %.1f %%\n", same.reference_green_percent);

  // The same plant, bigger, photographed from a slightly different spot.
  auto grown = compare(before, moved(after, 3, 14, -9));
  CHECK(grown.status == RF_GROWTH_OK);
  std::printf("grown: change %.1f %% new %.1f %% lost %.1f %% inliers %d\n",
              grown.change_percent, grown.new_percent, grown.lost_percent,
              grown.inliers);
  auto direct = compare(before, after);
  CHECK(grown.change_percent > 20);
  CHECK(std::abs(grown.change_percent - direct.change_percent) < 6);
  CHECK(grown.new_percent > grown.lost_percent);

  // Darker light, same plant: no growth.
  cv::Mat dim;
  before.convertTo(dim, -1, 0.6, 0);
  auto dark = compare(before, moved(dim, -2, -10, 6));
  CHECK(dark.status == RF_GROWTH_OK);
  std::printf("dimmer light: change %.1f %%\n", dark.change_percent);
  CHECK(std::abs(dark.change_percent) < 12);

  // Smaller plant: negative change.
  auto shrunk = compare(after, moved(before, 2, 8, 5));
  CHECK(shrunk.status == RF_GROWTH_OK && shrunk.change_percent < -15);

  // The change picture marks new growth.
  std::vector<uint8_t> overlay(before.cols * before.rows * 4);
  compare(before, after, overlay.data());
  int green = 0;
  for (size_t i = 0; i < overlay.size(); i += 4) green += overlay[i + 3] && overlay[i + 1] > overlay[i];
  CHECK(green > 500);

  // A different place is refused, and so is a reference with no plant.
  cv::RNG rng(99);
  cv::Mat other(480, 640, CV_8UC4);
  for (int i = 0; i < 200; ++i)
    cv::rectangle(other, {rng.uniform(0, 600), rng.uniform(0, 440), 40, 30},
                  cv::Scalar(rng.uniform(0, 255), rng.uniform(0, 255), rng.uniform(0, 255), 255), cv::FILLED);
  CHECK(compare(before, other).status == RF_GROWTH_NOT_ALIGNED);
  CHECK(compare(room(0, 1), room(0, 1)).status == RF_GROWTH_NO_PLANT);
  rf_growth bad{};
  CHECK(rf_growth_compare(nullptr, 100, 100, 400, before.data, 640, 480, 2560, &bad, nullptr) == 0);
  CHECK(bad.status == RF_GROWTH_BAD_INPUT);

  std::printf(failures ? "%d FAILURES\n" : "ALL PASSED\n", failures);
  return failures ? EXIT_FAILURE : EXIT_SUCCESS;
}
