#include "reframe_align.h"

#include <algorithm>
#include <cmath>
#include <new>
#include <opencv2/calib3d.hpp>
#include <opencv2/core.hpp>
#include <opencv2/features2d.hpp>
#include <opencv2/imgproc.hpp>
#include <vector>

namespace {
constexpr int kLongSide = 480;  // working resolution
constexpr int kFeatures = 700;
constexpr int kMinReferenceFeatures = 60;
constexpr int kMinFrameFeatures = 40;
constexpr int kMinInliers = 18;
constexpr double kMinInlierRatio = 0.35;
constexpr float kRatioTest = 0.75f;

// Errors at which the score reaches 0. Uncalibrated starting values.
constexpr double kMaxOffset = 0.25;
constexpr double kMaxLogScale = 0.30;  // about 35 % larger or 26 % smaller
constexpr double kMaxRotation = 25.0;

cv::Mat prepare(const uint8_t* gray, int width, int height, int stride,
                int rotation, int mirror) {
  const cv::Mat view(height, width, CV_8UC1, const_cast<uint8_t*>(gray),
                     static_cast<size_t>(stride));
  cv::Mat image;
  const double factor =
      std::min(1.0, static_cast<double>(kLongSide) / std::max(width, height));
  cv::resize(view, image, cv::Size(), factor, factor, cv::INTER_AREA);
  if (rotation == 90) cv::rotate(image, image, cv::ROTATE_90_CLOCKWISE);
  if (rotation == 180) cv::rotate(image, image, cv::ROTATE_180);
  if (rotation == 270) cv::rotate(image, image, cv::ROTATE_90_COUNTERCLOCKWISE);
  if (mirror) cv::flip(image, image, 1);
  return image;
}

bool valid(const uint8_t* gray, int width, int height, int stride) {
  return gray != nullptr && width >= 32 && height >= 32 && stride >= width;
}
}  // namespace

struct rf_aligner {
  cv::Ptr<cv::ORB> orb = cv::ORB::create(kFeatures);
  std::vector<cv::KeyPoint> keypoints;
  cv::Mat descriptors;
  cv::Size size;
};

extern "C" {

rf_aligner* rf_aligner_create(void) { return new (std::nothrow) rf_aligner(); }

void rf_aligner_destroy(rf_aligner* aligner) { delete aligner; }

void rf_aligner_clear(rf_aligner* aligner) {
  if (aligner == nullptr) return;
  aligner->keypoints.clear();
  aligner->descriptors.release();
}

int rf_aligner_set_reference(rf_aligner* aligner, const uint8_t* gray, int width,
                             int height, int row_stride) {
  if (aligner == nullptr || !valid(gray, width, height, row_stride)) return 0;
  rf_aligner_clear(aligner);
  try {
    const cv::Mat image = prepare(gray, width, height, row_stride, 0, 0);
    aligner->orb->detectAndCompute(image, cv::noArray(), aligner->keypoints,
                                   aligner->descriptors);
    aligner->size = image.size();
  } catch (const cv::Exception&) {
    rf_aligner_clear(aligner);
    return 0;
  }
  const int count = static_cast<int>(aligner->keypoints.size());
  if (count < kMinReferenceFeatures) {
    rf_aligner_clear(aligner);
    return 0;
  }
  return count;
}

int rf_aligner_align(rf_aligner* aligner, const uint8_t* gray, int width,
                     int height, int row_stride, int rotation, int mirror,
                     rf_alignment* out) {
  if (aligner == nullptr || out == nullptr ||
      !valid(gray, width, height, row_stride) || rotation % 90 != 0) {
    return 0;
  }
  *out = rf_alignment{RF_ALIGN_NO_REFERENCE, 0, 0, 0, 1, 0, 0, 0};
  if (aligner->descriptors.empty()) return 1;
  try {
    const cv::Mat image = prepare(gray, width, height, row_stride, rotation, mirror);
    std::vector<cv::KeyPoint> keypoints;
    cv::Mat descriptors;
    aligner->orb->detectAndCompute(image, cv::noArray(), keypoints, descriptors);
    if (static_cast<int>(keypoints.size()) < kMinFrameFeatures) {
      out->status = RF_ALIGN_TOO_FEW_FEATURES;
      return 1;
    }

    std::vector<std::vector<cv::DMatch>> knn;
    cv::BFMatcher(cv::NORM_HAMMING).knnMatch(aligner->descriptors, descriptors, knn, 2);
    // Reference and frame may differ in size; work in the reference's scale.
    const double to_reference =
        static_cast<double>(aligner->size.width) / image.cols;
    std::vector<cv::Point2f> from, to;
    for (const auto& pair : knn) {
      if (pair.size() == 2 && pair[0].distance < kRatioTest * pair[1].distance) {
        from.push_back(aligner->keypoints[pair[0].queryIdx].pt);
        to.push_back(keypoints[pair[0].trainIdx].pt *
                     static_cast<float>(to_reference));
      }
    }
    out->status = RF_ALIGN_NOT_RECOGNISED;
    out->matches = static_cast<int>(from.size());
    if (out->matches < kMinInliers) return 1;

    std::vector<uint8_t> mask;
    const cv::Mat t = cv::estimateAffinePartial2D(from, to, mask, cv::RANSAC, 3.0);
    if (t.empty()) return 1;
    out->inliers = cv::countNonZero(mask);
    if (out->inliers < kMinInliers ||
        out->inliers < kMinInlierRatio * out->matches) {
      return 1;
    }

    const double a = t.at<double>(0, 0), b = t.at<double>(1, 0);
    const double scale = std::hypot(a, b);
    if (!(scale > 0.4 && scale < 2.5)) return 1;
    const double cx = aligner->size.width / 2.0;
    const double cy = aligner->size.height / 2.0;
    const double x = a * cx - b * cy + t.at<double>(0, 2);
    const double y = b * cx + a * cy + t.at<double>(1, 2);

    out->status = RF_ALIGN_OK;
    out->scale = scale;
    out->rotation_degrees = std::atan2(b, a) * 180.0 / CV_PI;
    out->offset_x = (x - cx) / aligner->size.width;
    out->offset_y = (y - cy) / aligner->size.height;
    const double error = std::max(
        {std::hypot(out->offset_x, out->offset_y) / kMaxOffset,
         std::abs(std::log(scale)) / kMaxLogScale,
         std::abs(out->rotation_degrees) / kMaxRotation});
    out->score = 100.0 * std::max(0.0, 1.0 - error);
  } catch (const cv::Exception&) {
    out->status = RF_ALIGN_NOT_RECOGNISED;
  }
  return 1;
}

}  // extern "C"
