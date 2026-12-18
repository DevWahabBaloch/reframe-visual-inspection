// Plant growth between two photos of the same place: aligns the new photo to
// the reference, finds green plant material in both, and compares the areas.
#ifndef REFRAME_GROWTH_H_
#define REFRAME_GROWTH_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
  RF_GROWTH_OK = 0,
  RF_GROWTH_NOT_ALIGNED = 1,    // the photos do not show the same place
  RF_GROWTH_NO_PLANT = 2,       // no green material in the reference
  RF_GROWTH_BAD_INPUT = 3,
};

typedef struct {
  int status;
  double reference_green_percent;  // of the compared area
  double current_green_percent;
  double change_percent;           // (current - reference) / reference * 100
  double new_percent;              // of the compared area: green now, not before
  double lost_percent;             // green before, not now
  double compared_percent;         // share of the reference both photos cover
  int inliers;                     // feature matches supporting the alignment
} rf_growth;

// Images are upright 8-bit RGBA. `change_rgba`, if not null, receives
// ref_width * ref_height * 4 bytes: green where plant appeared, red where it
// disappeared, transparent elsewhere (at the reference's resolution).
int rf_growth_compare(const uint8_t* ref_rgba, int ref_width, int ref_height,
                      int ref_stride, const uint8_t* cur_rgba, int cur_width,
                      int cur_height, int cur_stride, rf_growth* out,
                      uint8_t* change_rgba);

#ifdef __cplusplus
}
#endif
#endif  // REFRAME_GROWTH_H_
