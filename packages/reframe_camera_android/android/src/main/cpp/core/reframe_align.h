// Reference-image alignment (ORB + RANSAC similarity), shared by Android and iOS.
#ifndef REFRAME_ALIGN_H_
#define REFRAME_ALIGN_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
  RF_ALIGN_OK = 0,
  RF_ALIGN_NO_REFERENCE = 1,
  RF_ALIGN_TOO_FEW_FEATURES = 2,  // the current frame has little texture
  RF_ALIGN_NOT_RECOGNISED = 3,    // no consistent geometry with the reference
};

// How the reference's content appears in the current frame.
typedef struct {
  int status;
  double score;             // 0..100, meaningful only when status is OK
  double offset_x;          // + content is right of where it was (fraction of width)
  double offset_y;          // + content is lower (fraction of height)
  double scale;             // > 1 content looks larger (camera is closer)
  double rotation_degrees;  // + content is rotated clockwise
  int matches;              // matches that passed the ratio test
  int inliers;              // matches agreeing with the transform
} rf_alignment;

typedef struct rf_aligner rf_aligner;

// Not thread safe: callers serialise access.
rf_aligner* rf_aligner_create(void);
void rf_aligner_destroy(rf_aligner* aligner);
void rf_aligner_clear(rf_aligner* aligner);

// `gray` must be upright. Returns the feature count, or 0 if the image is not
// usable as a reference.
int rf_aligner_set_reference(rf_aligner* aligner, const uint8_t* gray, int width,
                             int height, int row_stride);

// `rotation` (0, 90, 180, 270, clockwise) makes the frame upright; `mirror`
// then flips it horizontally. Returns 0 only for invalid input.
int rf_aligner_align(rf_aligner* aligner, const uint8_t* gray, int width,
                     int height, int row_stride, int rotation, int mirror,
                     rf_alignment* out);

#ifdef __cplusplus
}
#endif
#endif  // REFRAME_ALIGN_H_
