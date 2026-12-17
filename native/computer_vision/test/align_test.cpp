#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <opencv2/core.hpp>
#include <opencv2/imgproc.hpp>

#include "reframe_align.h"

static int failures = 0;
#define CHECK(cond)                                       \
  do {                                                    \
    if (!(cond)) {                                        \
      std::printf("FAIL line %d: %s\n", __LINE__, #cond); \
      ++failures;                                         \
    }                                                     \
  } while (0)

// A textured scene built from random shapes; each seed is a different place.
static cv::Mat scene(uint64_t seed) {
  cv::RNG rng(seed);
  cv::Mat img(480, 640, CV_8UC1, cv::Scalar(rng.uniform(60, 190)));
  for (int i = 0; i < 260; ++i) {
    const cv::Point p(rng.uniform(0, 640), rng.uniform(0, 480));
    const cv::Scalar c(rng.uniform(0, 255));
    if (i % 3 == 0) {
      cv::circle(img, p, rng.uniform(4, 28), c, cv::FILLED);
    } else if (i % 3 == 1) {
      cv::rectangle(img, p, p + cv::Point(rng.uniform(6, 60), rng.uniform(6, 40)),
                    c, cv::FILLED);
    } else {
      cv::line(img, p, p + cv::Point(rng.uniform(-60, 60), rng.uniform(-60, 60)),
               c, rng.uniform(1, 4));
    }
  }
  return img;
}

// Moves the content: scale and clockwise rotation about the centre, then shift.
static cv::Mat warp(const cv::Mat& src, double scale, double cw_degrees,
                    double dx, double dy) {
  cv::Mat m = cv::getRotationMatrix2D(
      cv::Point2f(src.cols / 2.f, src.rows / 2.f), -cw_degrees, scale);
  m.at<double>(0, 2) += dx * src.cols;
  m.at<double>(1, 2) += dy * src.rows;
  cv::Mat out;
  cv::warpAffine(src, out, m, src.size(), cv::INTER_LINEAR, cv::BORDER_REFLECT);
  return out;
}

static rf_alignment align(rf_aligner* a, const cv::Mat& img, int rotation = 0,
                          int mirror = 0) {
  rf_alignment r{};
  CHECK(rf_aligner_align(a, img.data, img.cols, img.rows,
                         static_cast<int>(img.step), rotation, mirror, &r) == 1);
  return r;
}

static int reference(rf_aligner* a, const cv::Mat& img) {
  return rf_aligner_set_reference(a, img.data, img.cols, img.rows,
                                  static_cast<int>(img.step));
}

int main() {
  cv::theRNG().state = 1;
  rf_aligner* a = rf_aligner_create();
  CHECK(align(a, scene(1)).status == RF_ALIGN_NO_REFERENCE);

  const cv::Mat flat(480, 640, CV_8UC1, cv::Scalar(128));
  CHECK(reference(a, flat) == 0);

  const cv::Mat base = scene(1);
  CHECK(reference(a, base) > 100);
  auto same = align(a, base);
  CHECK(same.status == RF_ALIGN_OK);
  CHECK(same.score > 98);
  CHECK(align(a, flat).status == RF_ALIGN_TOO_FEW_FEATURES);

  // Known transforms must be recovered.
  struct Case { double scale, rotation, dx, dy; };
  const Case cases[] = {{1, 0, .08, 0},   {1, 0, -.06, .09}, {1.1, 0, 0, 0},
                        {.9, 0, 0, 0},    {1, 9, 0, 0},      {1, -10, 0, 0},
                        {1.08, 6, .05, -.05}};
  for (const auto& c : cases) {
    const auto r = align(a, warp(base, c.scale, c.rotation, c.dx, c.dy));
    CHECK(r.status == RF_ALIGN_OK);
    CHECK(std::abs(r.scale - c.scale) < 0.02);
    CHECK(std::abs(r.rotation_degrees - c.rotation) < 1.0);
    CHECK(std::abs(r.offset_x - c.dx) < 0.015);
    CHECK(std::abs(r.offset_y - c.dy) < 0.015);
    CHECK(r.score < 90);
  }

  // Darker, lower contrast and noisy is still the same place.
  cv::Mat dim, noise(base.size(), CV_8UC1);
  base.convertTo(dim, -1, 0.55, 10);
  cv::randu(noise, 0, 16);
  dim += noise;
  const auto lit = align(a, dim);
  CHECK(lit.status == RF_ALIGN_OK);
  CHECK(lit.score > 90);

  // Frames that arrive sideways or mirrored are made upright first.
  cv::Mat sideways, mirrored;
  cv::rotate(base, sideways, cv::ROTATE_90_COUNTERCLOCKWISE);
  CHECK(align(a, sideways, 90).score > 95);
  cv::flip(base, mirrored, 1);
  CHECK(align(a, mirrored, 0, 1).score > 95);

  // Unrelated scenes must be rejected.
  int accepted = 0;
  const int trials = 300;
  for (int i = 0; i < trials; ++i) {
    accepted += align(a, scene(1000 + i)).status == RF_ALIGN_OK;
  }
  std::printf("unrelated scenes accepted: %d/%d\n", accepted, trials);
  CHECK(accepted <= trials / 100);

  const auto begin = std::chrono::steady_clock::now();
  for (int i = 0; i < 100; ++i) align(a, base);
  std::printf("host align time: %.1f ms\n",
              std::chrono::duration<double, std::milli>(
                  std::chrono::steady_clock::now() - begin).count() / 100);

  rf_aligner_clear(a);
  CHECK(align(a, base).status == RF_ALIGN_NO_REFERENCE);
  rf_aligner_destroy(a);
  std::printf(failures ? "%d FAILURES\n" : "ALL PASSED\n", failures);
  return failures ? EXIT_FAILURE : EXIT_SUCCESS;
}
