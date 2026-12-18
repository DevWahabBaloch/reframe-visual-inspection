#include <jni.h>

#include "reframe_align.h"
#include "reframe_growth.h"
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

JNIEXPORT jlong JNICALL
Java_dev_reframe_camera_NativeAlign_create(JNIEnv*, jobject) {
  return reinterpret_cast<jlong>(rf_aligner_create());
}

JNIEXPORT void JNICALL
Java_dev_reframe_camera_NativeAlign_clear(JNIEnv*, jobject, jlong handle) {
  rf_aligner_clear(reinterpret_cast<rf_aligner*>(handle));
}

JNIEXPORT jint JNICALL Java_dev_reframe_camera_NativeAlign_setReference(
    JNIEnv* env, jobject, jlong handle, jbyteArray gray, jint width, jint height) {
  if (env->GetArrayLength(gray) < static_cast<jlong>(width) * height) return 0;
  jbyte* data = env->GetByteArrayElements(gray, nullptr);
  if (data == nullptr) return 0;
  const int count = rf_aligner_set_reference(
      reinterpret_cast<rf_aligner*>(handle),
      reinterpret_cast<const uint8_t*>(data), width, height, width);
  env->ReleaseByteArrayElements(gray, data, JNI_ABORT);
  return count;
}

JNIEXPORT jboolean JNICALL Java_dev_reframe_camera_NativeAlign_align(
    JNIEnv* env, jobject, jlong handle, jobject buffer, jint width, jint height,
    jint row_stride, jint rotation, jdoubleArray result) {
  auto* data = static_cast<const uint8_t*>(env->GetDirectBufferAddress(buffer));
  if (data == nullptr || height < 1 ||
      env->GetDirectBufferCapacity(buffer) <
          static_cast<jlong>(row_stride) * (height - 1) + width ||
      env->GetArrayLength(result) < 8) {
    return JNI_FALSE;
  }
  rf_alignment a;
  if (!rf_aligner_align(reinterpret_cast<rf_aligner*>(handle), data, width,
                        height, row_stride, rotation, 0, &a)) {
    return JNI_FALSE;
  }
  const jdouble values[8] = {static_cast<jdouble>(a.status), a.score, a.offset_x,
                             a.offset_y, a.scale, a.rotation_degrees,
                             static_cast<jdouble>(a.matches),
                             static_cast<jdouble>(a.inliers)};
  env->SetDoubleArrayRegion(result, 0, 8, values);
  return JNI_TRUE;
}

JNIEXPORT jboolean JNICALL Java_dev_reframe_camera_NativeAlign_growth(
    JNIEnv* env, jobject, jbyteArray ref, jint ref_width, jint ref_height,
    jbyteArray cur, jint cur_width, jint cur_height, jdoubleArray result,
    jbyteArray change) {
  const jlong ref_bytes = static_cast<jlong>(ref_width) * ref_height * 4;
  const jlong cur_bytes = static_cast<jlong>(cur_width) * cur_height * 4;
  if (env->GetArrayLength(ref) < ref_bytes ||
      env->GetArrayLength(cur) < cur_bytes ||
      env->GetArrayLength(result) < 8 ||
      (change != nullptr && env->GetArrayLength(change) < ref_bytes)) {
    return JNI_FALSE;
  }
  jbyte* r = env->GetByteArrayElements(ref, nullptr);
  jbyte* c = env->GetByteArrayElements(cur, nullptr);
  jbyte* out = change != nullptr ? env->GetByteArrayElements(change, nullptr)
                                 : nullptr;
  rf_growth g;
  const int ok = rf_growth_compare(
      reinterpret_cast<const uint8_t*>(r), ref_width, ref_height, ref_width * 4,
      reinterpret_cast<const uint8_t*>(c), cur_width, cur_height, cur_width * 4,
      &g, reinterpret_cast<uint8_t*>(out));
  env->ReleaseByteArrayElements(ref, r, JNI_ABORT);
  env->ReleaseByteArrayElements(cur, c, JNI_ABORT);
  if (out != nullptr) env->ReleaseByteArrayElements(change, out, 0);
  if (!ok) return JNI_FALSE;
  const jdouble values[8] = {static_cast<jdouble>(g.status),
                             g.reference_green_percent,
                             g.current_green_percent,
                             g.change_percent,
                             g.new_percent,
                             g.lost_percent,
                             g.compared_percent,
                             static_cast<jdouble>(g.inliers)};
  env->SetDoubleArrayRegion(result, 0, 8, values);
  return JNI_TRUE;
}

}  // extern "C"
