package dev.reframe.camera

import android.app.Activity
import android.content.Context
import android.graphics.BitmapFactory
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.media.ExifInterface
import android.os.Build
import android.view.Surface
import java.io.File
import java.util.UUID

internal typealias Done = (Result<Unit>) -> Unit

/** One implementation per backend. All methods are called on the main thread. */
internal interface CameraEngine {
    val backend: CameraBackend
    fun open(completion: (Result<CameraSession>) -> Unit)
    fun capabilities(): CameraCapabilities
    fun takePicture(completion: (Result<CaptureResult>) -> Unit)
    fun setZoom(ratio: Double, completion: Done)
    fun setTorch(enabled: Boolean, completion: Done)
    fun setFlashMode(mode: FlashMode)
    fun setExposureOffset(ev: Double, completion: Done)
    fun setFocusPoint(x: Double, y: Double, completion: Done)
    fun applyControls(controls: ManualControls, completion: Done)
    val controls: ManualControls
    fun close()
}

/** Locks and manual values, applied identically by both backends. */
internal data class ManualControls(
    val exposureLock: Boolean = false,
    val whiteBalanceLock: Boolean = false,
    val iso: Int? = null,
    val exposureNs: Long? = null,
    val focusPosition: Double? = null,
) {
    /** Capture request values for these controls, clamped to what the sensor supports. */
    fun requestOptions(info: CameraInfoReader): List<Pair<CaptureRequest.Key<*>, Any>> {
        val options = mutableListOf<Pair<CaptureRequest.Key<*>, Any>>()
        if (exposureLock) options += CaptureRequest.CONTROL_AE_LOCK to true
        if (whiteBalanceLock) options += CaptureRequest.CONTROL_AWB_LOCK to true
        if (iso != null && exposureNs != null) {
            options += CaptureRequest.CONTROL_AE_MODE to CameraMetadata.CONTROL_AE_MODE_OFF
            options += CaptureRequest.SENSOR_SENSITIVITY to
                iso.coerceIn(info.isoRange.first, info.isoRange.last)
            options += CaptureRequest.SENSOR_EXPOSURE_TIME to
                exposureNs.coerceIn(info.exposureRange.first, info.exposureRange.last)
        }
        focusPosition?.let {
            options += CaptureRequest.CONTROL_AF_MODE to CameraMetadata.CONTROL_AF_MODE_OFF
            // Lens focus distance is in diopters: 0 is infinity.
            options += CaptureRequest.LENS_FOCUS_DISTANCE to
                (it.coerceIn(0.0, 1.0) * info.minFocusDiopters).toFloat()
        }
        return options
    }
}

/** Static facts from [CameraCharacteristics]. */
internal class CameraInfoReader(val id: String, private val c: CameraCharacteristics) {
    private val available =
        c.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES) ?: IntArray(0)

    val characteristics: CameraCharacteristics get() = c
    val lensDirection: LensDirection = when (c.get(CameraCharacteristics.LENS_FACING)) {
        CameraMetadata.LENS_FACING_FRONT -> LensDirection.FRONT
        CameraMetadata.LENS_FACING_EXTERNAL -> LensDirection.EXTERNAL
        else -> LensDirection.BACK
    }
    val sensorOrientation = c.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 0
    val focalLengths: List<Double> =
        c.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)?.map { it.toDouble() }
            ?: emptyList()
    val hasFlash = c.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
    val minFocusDiopters =
        c.get(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE) ?: 0f

    private val manualSensor =
        CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR in available
    val isoRange: IntRange =
        c.get(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE)
            ?.let { it.lower..it.upper } ?: 0..0
    val exposureRange: LongRange =
        c.get(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE)
            ?.let { it.lower..it.upper } ?: 0L..0L
    val supportsManualExposure = manualSensor && isoRange.last > 0 && exposureRange.last > 0
    val supportsManualFocus = minFocusDiopters > 0f
    val supportsAeLock = c.get(CameraCharacteristics.CONTROL_AE_LOCK_AVAILABLE) == true
    val supportsAwbLock = c.get(CameraCharacteristics.CONTROL_AWB_LOCK_AVAILABLE) == true
    val maxAfRegions = c.get(CameraCharacteristics.CONTROL_MAX_REGIONS_AF) ?: 0

    fun capabilities(
        minZoom: Double, maxZoom: Double, minEv: Double, maxEv: Double, evStep: Double,
    ) = CameraCapabilities(
        minZoom = minZoom,
        maxZoom = maxZoom,
        hasFlash = hasFlash,
        hasTorch = hasFlash,
        supportsFocusPoint = maxAfRegions > 0,
        minExposureOffset = minEv,
        maxExposureOffset = maxEv,
        exposureOffsetStep = evStep,
        supportsExposureLock = supportsAeLock,
        supportsWhiteBalanceLock = supportsAwbLock,
        supportsManualExposure = supportsManualExposure,
        minIso = if (supportsManualExposure) isoRange.first.toLong() else 0,
        maxIso = if (supportsManualExposure) isoRange.last.toLong() else 0,
        minExposureDurationNs = if (supportsManualExposure) exposureRange.first else 0,
        maxExposureDurationNs = if (supportsManualExposure) exposureRange.last else 0,
        supportsManualFocus = supportsManualFocus,
    )

    companion object {
        fun all(context: Context): List<CameraInfoReader> {
            val manager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            return manager.cameraIdList.map {
                CameraInfoReader(it, manager.getCameraCharacteristics(it))
            }
        }
    }
}

@Suppress("DEPRECATION")
internal fun Activity.displayRotation(): Int =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        display?.rotation ?: Surface.ROTATION_0
    } else {
        windowManager.defaultDisplay.rotation
    }

internal fun rotationDegreesOf(surfaceRotation: Int): Int = surfaceRotation * 90

internal fun newCaptureFile(context: Context): File {
    val dir = File(context.filesDir, "reframe_captures").apply { mkdirs() }
    return File(dir, "${UUID.randomUUID()}.jpg")
}

/** Reads metadata without decoding or rewriting the original bytes. */
internal fun describeCapture(file: File, capturedAtMs: Long): CaptureResult {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(file.absolutePath, bounds)
    val exif = ExifInterface(file.absolutePath)
    fun number(tag: String) = exif.getAttributeDouble(tag, 0.0).takeIf { it > 0 }
    val rotated = exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) >= 5
    return CaptureResult(
        path = file.absolutePath,
        width = (if (rotated) bounds.outHeight else bounds.outWidth).toLong(),
        height = (if (rotated) bounds.outWidth else bounds.outHeight).toLong(),
        capturedAtEpochMs = capturedAtMs,
        iso = number(ExifInterface.TAG_ISO_SPEED_RATINGS)?.toLong(),
        exposureDurationNs = number(ExifInterface.TAG_EXPOSURE_TIME)?.let { (it * 1e9).toLong() },
        focalLengthMm = number(ExifInterface.TAG_FOCAL_LENGTH),
        aperture = number(ExifInterface.TAG_F_NUMBER),
    )
}

internal fun cameraError(code: String, message: String) = FlutterError(code, message, null)
