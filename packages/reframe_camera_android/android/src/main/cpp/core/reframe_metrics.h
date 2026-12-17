// Frame quality metrics shared by Android (JNI) and iOS (Swift via C ABI).
#ifndef REFRAME_METRICS_H_
#define REFRAME_METRICS_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
  double sharpness;          // variance of the 4-neighbour Laplacian
  double mean_luma;          // 0..255
  double shadow_clipped;     // fraction of pixels <= 5
  double highlight_clipped;  // fraction of pixels >= 250
  double contrast;           // standard deviation of luma
  double frame_difference;   // mean absolute difference; -1 if no previous frame
} rf_frame_metrics;

typedef struct rf_analyzer rf_analyzer;

rf_analyzer* rf_analyzer_create(void);
void rf_analyzer_destroy(rf_analyzer* analyzer);
void rf_analyzer_reset(rf_analyzer* analyzer);

// Analyses an 8-bit luma plane. Returns 1 on success, 0 on invalid input.
// Not thread safe: use one analyzer per analysis queue.
int rf_analyzer_process(rf_analyzer* analyzer, const uint8_t* luma, int width,
                        int height, int row_stride, rf_frame_metrics* out);

#ifdef __cplusplus
}
#endif
#endif  // REFRAME_METRICS_H_
