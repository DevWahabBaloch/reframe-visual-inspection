#include "reframe_change.h"

#include <algorithm>
#include <opencv2/calib3d.hpp>
#include <opencv2/core.hpp>
#include <opencv2/features2d.hpp>
#include <opencv2/imgproc.hpp>
#include <vector>

namespace {
constexpr int kLongSide = 720;
constexpr int kMinInliers = 25;
constexpr double kMinInlierRatio = 0.3;
constexpr double kMinDifference = 22;     // floor so noise never counts
constexpr double kMinRegionPercent = 0.08;  // of the compared area
constexpr double kHighPassSigma = 14;

cv::Mat load(const uint8_t* rgba, int w, int h, int stride) {
  const cv::Mat view(h, w, CV_8UC4, const_cast<uint8_t*>(rgba),
                     static_cast<size_t>(stride));
  cv::Mat small;
  const double f = std::min(1.0, double(kLongSide) / std::max(w, h));
  cv::resize(view, small, cv::Size(), f, f, cv::INTER_AREA);
  return small;
}

// Per-pixel difference that ignores smooth lighting changes: lightness is
// compared after removing its slow variation (shadows, exposure, gradients),
// colour after matching each photo's average.
cv::Mat difference(const cv::Mat& a, const cv::Mat& b, const cv::Mat& valid) {
  cv::Mat la, lb;
  cv::Mat rgbA, rgbB;
  cv::cvtColor(a, rgbA, cv::COLOR_RGBA2RGB);
  cv::cvtColor(b, rgbB, cv::COLOR_RGBA2RGB);
  cv::cvtColor(rgbA, la, cv::COLOR_RGB2Lab);
  cv::cvtColor(rgbB, lb, cv::COLOR_RGB2Lab);
  cv::Mat fa, fb;
  la.convertTo(fa, CV_32FC3);
  lb.convertTo(fb, CV_32FC3);
  cv::GaussianBlur(fa, fa, {0, 0}, 1.5);
  cv::GaussianBlur(fb, fb, {0, 0}, 1.5);
  std::vector<cv::Mat> ca, cb;
  cv::split(fa, ca);
  cv::split(fb, cb);

  cv::Mat slowA, slowB;
  cv::GaussianBlur(ca[0], slowA, {0, 0}, kHighPassSigma);
  cv::GaussianBlur(cb[0], slowB, {0, 0}, kHighPassSigma);
  cv::Mat dl = cv::abs((ca[0] - slowA) - (cb[0] - slowB));

  cv::Mat dc = cv::Mat::zeros(dl.size(), CV_32F);
  for (int i = 1; i <= 2; ++i) {
    const cv::Scalar ma = cv::mean(ca[i], valid), mb = cv::mean(cb[i], valid);
    dc += cv::abs((ca[i] - ma[0]) - (cb[i] - mb[0]));
  }
  cv::Mat d = dl + 0.5 * dc;
  cv::GaussianBlur(d, d, {0, 0}, 2.0);
  return d;
}
}  // namespace

extern "C" int rf_change_compare(const uint8_t* ref_rgba, int ref_width,
                                 int ref_height, int ref_stride,
                                 const uint8_t* cur_rgba, int cur_width,
                                 int cur_height, int cur_stride, rf_change* out,
                                 rf_change_region* regions, int max_regions,
                                 uint8_t* overlay_rgba) {
  if (out == nullptr) return 0;
  *out = rf_change{RF_CHANGE_BAD_INPUT, 0, 0, 0, 0};
  if (ref_rgba == nullptr || cur_rgba == nullptr || ref_width < 32 ||
      ref_height < 32 || cur_width < 32 || cur_height < 32 ||
      ref_stride < ref_width * 4 || cur_stride < cur_width * 4 ||
      max_regions < 0 || (max_regions > 0 && regions == nullptr)) {
    return 0;
  }
  try {
    const cv::Mat ref = load(ref_rgba, ref_width, ref_height, ref_stride);
    cv::Mat cur = load(cur_rgba, cur_width, cur_height, cur_stride);
    cv::resize(cur, cur, ref.size(), 0, 0, cv::INTER_AREA);

    cv::Mat refGray, curGray;
    cv::cvtColor(ref, refGray, cv::COLOR_RGBA2GRAY);
    cv::cvtColor(cur, curGray, cv::COLOR_RGBA2GRAY);
    // Lighting differences must not stop the photos from matching.
    cv::Ptr<cv::CLAHE> clahe = cv::createCLAHE(3.0, {8, 8});
    clahe->apply(refGray, refGray);
    clahe->apply(curGray, curGray);
    auto orb = cv::ORB::create(2000);
    std::vector<cv::KeyPoint> refKeys, curKeys;
    cv::Mat refDesc, curDesc;
    orb->detectAndCompute(refGray, cv::noArray(), refKeys, refDesc);
    orb->detectAndCompute(curGray, cv::noArray(), curKeys, curDesc);

    out->status = RF_CHANGE_NOT_ALIGNED;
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
    // A homography follows a changed viewpoint better than a similarity; use
    // it only when it has clear support, otherwise fall back to similarity.
    cv::Mat h = cv::findHomography(from, to, cv::RANSAC, 3.0, inlier);
    int support = h.empty() ? 0 : cv::countNonZero(inlier);
    cv::Mat t;
    std::vector<uint8_t> inlierSim;
    t = cv::estimateAffinePartial2D(from, to, inlierSim, cv::RANSAC, 3.0);
    const int simSupport = t.empty() ? 0 : cv::countNonZero(inlierSim);
    const bool useHomography = support > simSupport + 10;
    const int best = useHomography ? support : simSupport;
    if (best < kMinInliers || best < kMinInlierRatio * from.size()) return 1;
    out->inliers = best;

    cv::Mat warped, covered;
    const cv::Mat white(cur.size(), CV_8UC1, cv::Scalar(255));
    if (useHomography) {
      cv::warpPerspective(cur, warped, h, ref.size(), cv::INTER_LINEAR);
      cv::warpPerspective(white, covered, h, ref.size(), cv::INTER_NEAREST);
    } else {
      cv::warpAffine(cur, warped, t, ref.size(), cv::INTER_LINEAR);
      cv::warpAffine(white, covered, t, ref.size(), cv::INTER_NEAREST);
    }
    cv::erode(covered, covered, cv::Mat(), cv::Point(-1, -1), 6);
    const double area = cv::countNonZero(covered);
    out->compared_percent = 100.0 * area / (ref.cols * ref.rows);
    if (area < 0.25 * ref.cols * ref.rows) return 1;  // too little overlap

    const cv::Mat d = difference(ref, warped, covered);
    cv::Mat dm;
    d.copyTo(dm, covered);
    // Threshold from the photo's own noise: median plus several MADs.
    std::vector<float> vals;
    vals.reserve(static_cast<size_t>(area));
    for (int y = 0; y < d.rows; ++y)
      for (int x = 0; x < d.cols; ++x)
        if (covered.at<uint8_t>(y, x)) vals.push_back(d.at<float>(y, x));
    std::nth_element(vals.begin(), vals.begin() + vals.size() / 2, vals.end());
    const float median = vals[vals.size() / 2];
    for (auto& v : vals) v = std::abs(v - median);
    std::nth_element(vals.begin(), vals.begin() + vals.size() / 2, vals.end());
    const float mad = vals[vals.size() / 2];
    const double threshold = std::max<double>(kMinDifference, median + 6 * mad);

    cv::Mat mask = (dm > threshold);
    mask &= covered;
    cv::morphologyEx(mask, mask, cv::MORPH_OPEN,
                     cv::getStructuringElement(cv::MORPH_ELLIPSE, {5, 5}));
    cv::morphologyEx(mask, mask, cv::MORPH_CLOSE,
                     cv::getStructuringElement(cv::MORPH_ELLIPSE, {9, 9}));

    cv::Mat labels, stats, centroids;
    const int n = cv::connectedComponentsWithStats(mask, labels, stats, centroids);
    struct Found {
      cv::Rect box;
      double area;
      double strength;
      int label;
    };
    std::vector<Found> found;
    cv::Mat keep = cv::Mat::zeros(mask.size(), CV_8UC1);
    double changed = 0;
    for (int i = 1; i < n; ++i) {
      const double a = stats.at<int>(i, cv::CC_STAT_AREA);
      if (100.0 * a / area < kMinRegionPercent) continue;
      const cv::Rect box(stats.at<int>(i, cv::CC_STAT_LEFT),
                         stats.at<int>(i, cv::CC_STAT_TOP),
                         stats.at<int>(i, cv::CC_STAT_WIDTH),
                         stats.at<int>(i, cv::CC_STAT_HEIGHT));
      const cv::Scalar m = cv::mean(dm(box), labels(box) == i);
      found.push_back({box, a, std::min(1.0, m[0] / (threshold * 3.0)), i});
      keep.setTo(255, labels == i);
      changed += a;
    }
    std::sort(found.begin(), found.end(),
              [](const Found& a, const Found& b) { return a.area > b.area; });
    out->status = RF_CHANGE_OK;
    out->changed_percent = 100.0 * changed / area;
    const int count = std::min<int>(max_regions, static_cast<int>(found.size()));
    for (int i = 0; i < count; ++i) {
      regions[i] = {static_cast<float>(found[i].box.x) / ref.cols,
                    static_cast<float>(found[i].box.y) / ref.rows,
                    static_cast<float>(found[i].box.width) / ref.cols,
                    static_cast<float>(found[i].box.height) / ref.rows,
                    static_cast<float>(100.0 * found[i].area / area),
                    static_cast<float>(found[i].strength)};
    }
    out->region_count = count;

    if (overlay_rgba != nullptr) {
      cv::Mat overlay(ref_height, ref_width, CV_8UC4, overlay_rgba);
      cv::Mat small(ref.size(), CV_8UC4, cv::Scalar(0, 0, 0, 0));
      small.setTo(cv::Scalar(255, 176, 0, 150), keep);
      cv::resize(small, overlay, overlay.size(), 0, 0, cv::INTER_NEAREST);
    }
  } catch (const cv::Exception&) {
    out->status = RF_CHANGE_NOT_ALIGNED;
  }
  return 1;
}
