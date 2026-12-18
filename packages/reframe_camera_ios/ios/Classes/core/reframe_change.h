// Change between two photos of the same view: aligns the new photo to the
// reference, then marks where the two differ. Results are suggestions for a
// person to review, never a finding of damage.
#ifndef REFRAME_CHANGE_H_
#define REFRAME_CHANGE_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
  RF_CHANGE_OK = 0,
  RF_CHANGE_NOT_ALIGNED = 1,  // the photos do not show the same view
  RF_CHANGE_BAD_INPUT = 2,
};

typedef struct {
  int status;
  int inliers;               // feature matches supporting the alignment
  double compared_percent;   // share of the reference both photos cover
  double changed_percent;    // share of the compared area that differs
  int region_count;          // regions written (at most max_regions)
} rf_change;

// A changed area in the reference's frame; coordinates are fractions 0..1.
typedef struct {
  float x, y, width, height;
  float area_percent;  // of the compared area
  float strength;      // 0..1, how different the area looks
} rf_change_region;

// Images are upright 8-bit RGBA. `regions` receives up to `max_regions`
// regions, largest first. `overlay_rgba`, if not null, receives
// ref_width * ref_height * 4 bytes: translucent amber where the photos differ.
int rf_change_compare(const uint8_t* ref_rgba, int ref_width, int ref_height,
                      int ref_stride, const uint8_t* cur_rgba, int cur_width,
                      int cur_height, int cur_stride, rf_change* out,
                      rf_change_region* regions, int max_regions,
                      uint8_t* overlay_rgba);

#ifdef __cplusplus
}
#endif
#endif  // REFRAME_CHANGE_H_
