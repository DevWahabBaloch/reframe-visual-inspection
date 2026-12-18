#include "reframe_growth.h"

#include <algorithm>
#include <opencv2/calib3d.hpp>
#include <opencv2/core.hpp>
#include <opencv2/features2d.hpp>
#include <opencv2/imgproc.hpp>
#include <vector>

namespace {
constexpr int kLongSide = 640;
constexpr int kMinInliers = 25;
constexpr double kMinInlierRatio = 0.3;
constexpr double kMinExcessGreen = 18;  // floor so bare backgrounds stay empty

cv::Mat load(const uint8_t* rgba, int w, int h, int stride) {
  const cv::Mat view(h, w, CV_8UC4, const_cast<uint8_t*>(rgba),
                     static_cast<size_t>(stride));
  cv::Mat small;
  const double f = std::min(1.0, double(kLongSide) / std::max(w, h));
  cv::resize(view, small, cv::Size(), f, f, cv::INTER_AREA);
  return small;
}

// Excess green (2G - R - B) is steady under brightness changes, and picks out
// leaves from soil, pots and walls. Otsu adapts to each photo.
cv::Mat greenMask(const cv::Mat& rgba) {
  std::vector<cv::Mat> c;
  cv::split(rgba, c);
  cv::Mat g16, exg;
  cv::Mat sum = c[0] / 2 + c[2] / 2;  // (R + B) / 2, avoids overflow
  cv::subtract(c[1], sum, exg, cv::noArray(), CV_8U);  // clamps at 0
  cv::Mat scaled;
  exg.convertTo(scaled, CV_8U, 2.0);
  cv::Mat mask;
  const double otsu = cv::threshold(scaled, mask, 0, 255,
                                    cv::THRESH_BINARY | cv::THRESH_OTSU);
  if (otsu < kMinExcessGreen) {
    cv::threshold(scaled, mask, kMinExcessGreen, 255, cv::THRESH_BINARY);
  }
  cv::morphologyEx(mask, mask, cv::MORPH_OPEN,
                   cv::getStructuringElement(cv::MORPH_ELLIPSE, {3, 3}));
  return mask;
}
}  // namespace

extern "C" int rf_growth_compare(const uint8_t* ref_rgba, int ref_width,
                                 int ref_height, int ref_stride,
                                 const uint8_t* cur_rgba, int cur_width,
                                 int cur_height, int cur_stride,
                                 rf_growth* out, uint8_t* change_rgba) {
  if (out == nullptr) return 0;
  *out = rf_growth{RF_GROWTH_BAD_INPUT, 0, 0, 0, 0, 0, 0, 0};
  if (ref_rgba == nullptr || cur_rgba == nullptr || ref_width < 32 ||
      ref_height < 32 || cur_width < 32 || cur_height < 32 ||
      ref_stride < ref_width * 4 || cur_stride < cur_width * 4) {
    return 0;
  }
  try {
    const cv::Mat ref = load(ref_rgba, ref_width, ref_height, ref_stride);
    cv::Mat cur = load(cur_rgba, cur_width, cur_height, cur_stride);
    // Work in the reference's frame, whatever the new photo's size.
    cv::resize(cur, cur, ref.size(), 0, 0, cv::INTER_AREA);

    cv::Mat refGray, curGray;
    cv::cvtColor(ref, refGray, cv::COLOR_RGBA2GRAY);
    cv::cvtColor(cur, curGray, cv::COLOR_RGBA2GRAY);
    auto orb = cv::ORB::create(1500);
    std::vector<cv::KeyPoint> refKeys, curKeys;
    cv::Mat refDesc, curDesc;
    orb->detectAndCompute(refGray, cv::noArray(), refKeys, refDesc);
    orb->detectAndCompute(curGray, cv::noArray(), curKeys, curDesc);

    out->status = RF_GROWTH_NOT_ALIGNED;
    if (refDesc.empty() || curDesc.empty()) return 1;
    std::vector<std::vector<cv::DMatch>> knn;
    cv::BFMatcher(cv::NORM_HAMMING).knnMatch(curDesc, refDesc, knn, 2);
    std::vector<cv::Point2f> from, to;
    for (const auto& pair : knn) {
      if (pair.size() == 2 && pair[0].distance < 0.75f * pair[1].distance) {
        from.push_back(curKeys[pair[0].queryIdx].pt);
        to.push_back(refKeys[pair[0].trainIdx].pt);
      }
    }
    if (from.size() < static_cast<size_t>(kMinInliers)) return 1;
    std::vector<uint8_t> inlier;
    const cv::Mat t =
        cv::estimateAffinePartial2D(from, to, inlier, cv::RANSAC, 3.0);
    if (t.empty()) return 1;
    out->inliers = cv::countNonZero(inlier);
    if (out->inliers < kMinInliers ||
        out->inliers < kMinInlierRatio * from.size()) {
      return 1;
    }

    cv::Mat warped, covered;
    cv::warpAffine(cur, warped, t, ref.size(), cv::INTER_LINEAR);
    cv::warpAffine(cv::Mat(cur.size(), CV_8UC1, cv::Scalar(255)), covered, t,
                   ref.size(), cv::INTER_NEAREST);
    cv::erode(covered, covered, cv::Mat(), cv::Point(-1, -1), 2);

    cv::Mat before = greenMask(ref), now = greenMask(warped);
    before &= covered;
    now &= covered;
    const double area = cv::countNonZero(covered);
    const double a = cv::countNonZero(before), b = cv::countNonZero(now);
    out->compared_percent = 100.0 * area / (ref.cols * ref.rows);
    out->status = RF_GROWTH_NO_PLANT;
    if (area <= 0 || a < 0.002 * area) return 1;

    cv::Mat gained, lost;
    cv::bitwise_and(now, ~before, gained);
    cv::bitwise_and(before, ~now, lost);
    out->status = RF_GROWTH_OK;
    out->reference_green_percent = 100.0 * a / area;
    out->current_green_percent = 100.0 * b / area;
    out->change_percent = 100.0 * (b - a) / a;
    out->new_percent = 100.0 * cv::countNonZero(gained) / area;
    out->lost_percent = 100.0 * cv::countNonZero(lost) / area;

    if (change_rgba != nullptr) {
      cv::Mat overlay(ref_height, ref_width, CV_8UC4, change_rgba);
      cv::Mat small(ref.size(), CV_8UC4, cv::Scalar(0, 0, 0, 0));
      small.setTo(cv::Scalar(60, 220, 120, 200), gained);
      small.setTo(cv::Scalar(255, 93, 77, 200), lost);
      cv::resize(small, overlay, overlay.size(), 0, 0, cv::INTER_NEAREST);
    }
  } catch (const cv::Exception&) {
    out->status = RF_GROWTH_NOT_ALIGNED;
  }
  return 1;
}
