#include <jni.h>

#include "reframe_metrics.h"

extern "C" {

JNIEXPORT jlong JNICALL
Java_dev_reframe_camera_NativeMetrics_create(JNIEnv*, jobject) {
  return reinterpret_cast<jlong>(rf_analyzer_create());
}

JNIEXPORT void JNICALL
Java_dev_reframe_camera_NativeMetrics_destroy(JNIEnv*, jobject, jlong handle) {
  rf_analyzer_destroy(reinterpret_cast<rf_analyzer*>(handle));
}

// Reads the luma plane in place (no copy) from a direct ByteBuffer.
JNIEXPORT jboolean JNICALL Java_dev_reframe_camera_NativeMetrics_process(
    JNIEnv* env, jobject, jlong handle, jobject buffer, jint width, jint height,
    jint row_stride, jdoubleArray result) {
  auto* data = static_cast<const uint8_t*>(env->GetDirectBufferAddress(buffer));
  const jlong capacity = env->GetDirectBufferCapacity(buffer);
  // The last row of a plane may omit its padding.
  if (data == nullptr || height < 1 ||
      capacity < static_cast<jlong>(row_stride) * (height - 1) + width ||
      env->GetArrayLength(result) < 6) {
    return JNI_FALSE;
  }
  rf_frame_metrics m;
  if (!rf_analyzer_process(reinterpret_cast<rf_analyzer*>(handle), data, width,
                           height, row_stride, &m)) {
    return JNI_FALSE;
  }
  const jdouble values[6] = {m.sharpness,         m.mean_luma, m.shadow_clipped,
                             m.highlight_clipped, m.contrast,  m.frame_difference};
  env->SetDoubleArrayRegion(result, 0, 6, values);
  return JNI_TRUE;
}

}  // extern "C"
