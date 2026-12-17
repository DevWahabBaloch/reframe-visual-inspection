package dev.reframe.camera

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Application
import android.content.Context
import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.SurfaceTexture
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureFailure
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.TotalCaptureResult
import android.hardware.camera2.params.MeteringRectangle
import android.media.ImageReader
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.util.Size
import android.view.Surface
import io.flutter.view.TextureRegistry
import kotlin.math.abs

/**
 * Advanced backend that drives the camera2 pipeline directly: its own threads,
 * session, repeating request, precapture sequence and JPEG reader.
 *
 * All camera state is confined to [handler]'s thread; results hop to main.
 */
internal class Camera2Engine(
    private val activity: Activity,
    private val producer: TextureRegistry.SurfaceProducer,
    private val configuration: CameraConfiguration,
    private val analyzer: FrameAnalyzer?,
    private val onError: (String, String) -> Unit,
) : CameraEngine {
    override val backend = CameraBackend.CAMERA2

    @Volatile
    override var controls = ManualControls()
        private set

    private val manager = activity.getSystemService(Context.CAMERA_SERVICE) as CameraManager
    private val thread = HandlerThread("reframe-camera2").apply { start() }
    private val handler = Handler(thread.looper)
    private val analysisThread = HandlerThread("reframe-camera2-analysis").apply { start() }
    private val analysisHandler = Handler(analysisThread.looper)
    private val main = Handler(activity.mainLooper)

    private val info: CameraInfoReader = run {
        val wanted = configuration.lensDirection
        val all = CameraInfoReader.all(activity)
        all.firstOrNull { it.lensDirection == wanted } ?: all.firstOrNull()
            ?: throw cameraError("no_camera", "This device has no camera")
    }
    private val previewSize: Size
    private val jpegSize: Size
    private val analysisSize: Size

    init {
        val map = info.characteristics.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
            ?: throw cameraError("unsupported", "No stream configuration")
        // Full sensor modes are often slightly off 4:3, e.g. 4080x3072.
        fun Size.isFourByThree() = abs(width * 3.0 / (height * 4.0) - 1) < 0.01
        fun Size.area() = width.toLong() * height
        fun pick(sizes: Array<Size>, maxWidth: Int): Size =
            sizes.filter { it.isFourByThree() && it.width <= maxWidth }.maxByOrNull { it.area() }
                ?: sizes.filter { it.width <= maxWidth }.maxByOrNull { it.area() }
                ?: sizes.minByOrNull { it.area() }!!
        previewSize = pick(map.getOutputSizes(SurfaceTexture::class.java), 1920)
        jpegSize = pick(map.getOutputSizes(ImageFormat.JPEG), Int.MAX_VALUE)
        analysisSize = pick(map.getOutputSizes(ImageFormat.YUV_420_888), 640)
    }

    private var device: CameraDevice? = null
    private var session: CameraCaptureSession? = null
    private var jpegReader: ImageReader? = null
    private var yuvReader: ImageReader? = null
    private var previewSurface: Surface? = null
    private var openCallback: ((Result<CameraSession>) -> Unit)? = null
    private var pending: PendingCapture? = null
    private var zoom = 1.0
    private var exposureIndex = 0
    private var torch = false
    private var flashMode = FlashMode.OFF
    private var afRegion: MeteringRectangle? = null
    private var opening = false
    private var started = true
    private var closed = false
    private var displayDegrees = 0

    private class PendingCapture(
        val completion: (Result<CaptureResult>) -> Unit,
        val startedAt: Long,
    ) {
        var precapturing = false
        var sawPrecapture = false
    }

    private val lifecycle = object : Application.ActivityLifecycleCallbacks {
        override fun onActivityStarted(a: Activity) {
            if (a === activity) handler.post { started = true; openDevice() }
        }

        override fun onActivityStopped(a: Activity) {
            if (a === activity) handler.post { started = false; releaseDevice("backgrounded") }
        }

        override fun onActivityCreated(a: Activity, state: Bundle?) = Unit
        override fun onActivityResumed(a: Activity) = Unit
        override fun onActivityPaused(a: Activity) = Unit
        override fun onActivitySaveInstanceState(a: Activity, out: Bundle) = Unit
        override fun onActivityDestroyed(a: Activity) = Unit
    }

    override fun open(completion: (Result<CameraSession>) -> Unit) {
        displayDegrees = rotationDegreesOf(activity.displayRotation())
        activity.application.registerActivityLifecycleCallbacks(lifecycle)
        producer.setSize(previewSize.width, previewSize.height)
        producer.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
            override fun onSurfaceAvailable() {
                handler.post { openDevice() }
            }

            override fun onSurfaceCleanup() {
                handler.post { releaseDevice("surface lost") }
            }
        })
        analyzer?.start()
        handler.post {
            openCallback = completion
            openDevice()
        }
    }

    @SuppressLint("MissingPermission") // Checked by the plugin before construction.
    private fun openDevice() {
        if (closed || !started || opening || device != null) return
        opening = true
        try {
            manager.openCamera(info.id, object : CameraDevice.StateCallback() {
                override fun onOpened(camera: CameraDevice) {
                    opening = false
                    if (closed || !started) return camera.close()
                    device = camera
                    createSession(camera)
                }

                override fun onDisconnected(camera: CameraDevice) {
                    opening = false
                    releaseDevice("disconnected")
                    camera.close()
                    fail("camera_disconnected", "Camera was taken by another client")
                }

                override fun onError(camera: CameraDevice, error: Int) {
                    opening = false
                    releaseDevice("error")
                    camera.close()
                    fail("camera_error", "Camera2 device error $error")
                }
            }, handler)
        } catch (e: Exception) {
            opening = false
            fail("initialization_failed", e.toString())
        }
    }

    private fun createSession(camera: CameraDevice) {
        try {
            val jpeg = ImageReader.newInstance(
                jpegSize.width, jpegSize.height, ImageFormat.JPEG, 2,
            )
            jpeg.setOnImageAvailableListener(::onJpeg, handler)
            jpegReader = jpeg
            val surface = producer.surface
            previewSurface = surface
            val outputs = mutableListOf(surface, jpeg.surface)
            if (analyzer != null) {
                val yuv = ImageReader.newInstance(
                    analysisSize.width, analysisSize.height, ImageFormat.YUV_420_888, 2,
                )
                yuv.setOnImageAvailableListener({ reader ->
                    // acquireLatestImage drops stale frames, so there is no backlog.
                    reader.acquireLatestImage()?.use {
                        val plane = it.planes[0]
                        analyzer.process(
                            plane.buffer, it.width, it.height, plane.rowStride, it.timestamp,
                            uprightRotation(),
                        )
                    }
                }, analysisHandler)
                yuvReader = yuv
                outputs += yuv.surface
            }
            @Suppress("DEPRECATION")
            camera.createCaptureSession(outputs, object : CameraCaptureSession.StateCallback() {
                override fun onConfigured(configured: CameraCaptureSession) {
                    if (device !== camera) return
                    session = configured
                    try {
                        startPreview()
                        succeedOpen()
                    } catch (e: Exception) {
                        fail("initialization_failed", e.toString())
                    }
                }

                override fun onConfigureFailed(failed: CameraCaptureSession) {
                    fail("initialization_failed", "Capture session configuration failed")
                }
            }, handler)
        } catch (e: Exception) {
            fail("initialization_failed", e.toString())
        }
    }

    /** Clockwise rotation that turns a sensor frame upright on this display. */
    private fun uprightRotation(): Int {
        val front = info.lensDirection == LensDirection.FRONT
        return (info.sensorOrientation +
            (if (front) displayDegrees else -displayDegrees) + 360) % 360
    }

    private fun succeedOpen() {
        val callback = openCallback ?: return
        openCallback = null
        val handled = producer.handlesCropAndRotation()
        val front = info.lensDirection == LensDirection.FRONT
        val rotation = uprightRotation()
        val result = CameraSession(
            textureId = producer.id(),
            previewWidth = previewSize.width.toLong(),
            previewHeight = previewSize.height.toLong(),
            rotationDegrees = if (handled) 0 else rotation.toLong(),
            mirrored = !handled && front,
            activeBackend = backend,
            cameraId = info.id,
        )
        main.post { callback(Result.success(result)) }
    }

    private fun fail(code: String, message: String) {
        val opening = openCallback
        openCallback = null
        finishCapture(Result.failure(cameraError(code, message)))
        main.post {
            if (opening != null) opening(Result.failure(cameraError(code, message)))
            else onError(code, message)
        }
    }

    private fun builder(template: Int): CaptureRequest.Builder {
        val request = device!!.createCaptureRequest(template)
        request.set(CaptureRequest.CONTROL_MODE, CameraMetadata.CONTROL_MODE_AUTO)
        request.set(
            CaptureRequest.CONTROL_AF_MODE,
            if (afRegion != null) CameraMetadata.CONTROL_AF_MODE_AUTO
            else CameraMetadata.CONTROL_AF_MODE_CONTINUOUS_PICTURE,
        )
        afRegion?.let {
            request.set(CaptureRequest.CONTROL_AF_REGIONS, arrayOf(it))
            request.set(CaptureRequest.CONTROL_AE_REGIONS, arrayOf(it))
        }
        request.set(
            CaptureRequest.CONTROL_AE_MODE,
            when (flashMode) {
                FlashMode.OFF -> CameraMetadata.CONTROL_AE_MODE_ON
                FlashMode.AUTO -> CameraMetadata.CONTROL_AE_MODE_ON_AUTO_FLASH
                FlashMode.ON -> CameraMetadata.CONTROL_AE_MODE_ON_ALWAYS_FLASH
            },
        )
        request.set(
            CaptureRequest.FLASH_MODE,
            if (torch) CameraMetadata.FLASH_MODE_TORCH else CameraMetadata.FLASH_MODE_OFF,
        )
        request.set(CaptureRequest.CONTROL_AE_EXPOSURE_COMPENSATION, exposureIndex)
        applyZoom(request)
        for ((key, value) in controls.requestOptions(info)) {
            @Suppress("UNCHECKED_CAST")
            request.set(key as CaptureRequest.Key<Any>, value)
        }
        return request
    }

    private fun activeArray(): Rect =
        info.characteristics.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE)!!

    private fun applyZoom(request: CaptureRequest.Builder) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            request.set(CaptureRequest.CONTROL_ZOOM_RATIO, zoom.toFloat())
        } else if (zoom > 1.0) {
            val a = activeArray()
            val w = (a.width() / zoom).toInt()
            val h = (a.height() / zoom).toInt()
            val left = (a.width() - w) / 2
            val top = (a.height() - h) / 2
            request.set(CaptureRequest.SCALER_CROP_REGION, Rect(left, top, left + w, top + h))
        }
    }

    private fun zoomRange(): Pair<Double, Double> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            info.characteristics.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)?.let {
                return it.lower.toDouble() to it.upper.toDouble()
            }
        }
        val max = info.characteristics
            .get(CameraCharacteristics.SCALER_AVAILABLE_MAX_DIGITAL_ZOOM) ?: 1f
        return 1.0 to max.toDouble()
    }

    private val previewCallback = object : CameraCaptureSession.CaptureCallback() {
        override fun onCaptureCompleted(
            s: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult,
        ) {
            val capture = pending ?: return
            if (!capture.precapturing) return
            val state = result.get(TotalCaptureResult.CONTROL_AE_STATE)
            if (state == null || state == CameraMetadata.CONTROL_AE_STATE_PRECAPTURE) {
                capture.sawPrecapture = true
            } else if (capture.sawPrecapture ||
                state == CameraMetadata.CONTROL_AE_STATE_FLASH_REQUIRED
            ) {
                capture.precapturing = false
                captureStill()
            }
        }
    }

    private fun startPreview() {
        val request = builder(CameraDevice.TEMPLATE_PREVIEW)
        request.addTarget(previewSurface!!)
        yuvReader?.let { request.addTarget(it.surface) }
        session!!.setRepeatingRequest(request.build(), previewCallback, handler)
    }

    override fun takePicture(completion: (Result<CaptureResult>) -> Unit) {
        val degrees = rotationDegreesOf(activity.displayRotation())
        handler.post {
            if (session == null || pending != null) {
                val error = if (pending != null) "capture_in_progress" else "not_initialized"
                main.post { completion(Result.failure(cameraError(error, error))) }
                return@post
            }
            displayDegrees = degrees
            val capture = PendingCapture(completion, System.currentTimeMillis())
            pending = capture
            handler.postDelayed({
                if (pending === capture) {
                    finishCapture(Result.failure(cameraError("capture_failed", "Timed out")))
                }
            }, 8000)
            try {
                if (flashMode != FlashMode.OFF && controls.iso == null) {
                    capture.precapturing = true
                    val trigger = builder(CameraDevice.TEMPLATE_PREVIEW)
                    trigger.addTarget(previewSurface!!)
                    trigger.set(
                        CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER,
                        CameraMetadata.CONTROL_AE_PRECAPTURE_TRIGGER_START,
                    )
                    session!!.capture(trigger.build(), previewCallback, handler)
                } else {
                    captureStill()
                }
            } catch (e: Exception) {
                finishCapture(Result.failure(cameraError("capture_failed", e.toString())))
            }
        }
    }

    private fun captureStill() {
        try {
            val request = builder(CameraDevice.TEMPLATE_STILL_CAPTURE)
            request.addTarget(jpegReader!!.surface)
            val front = info.lensDirection == LensDirection.FRONT
            request.set(
                CaptureRequest.JPEG_ORIENTATION,
                (info.sensorOrientation +
                    (if (front) displayDegrees else -displayDegrees) + 360) % 360,
            )
            request.set(CaptureRequest.JPEG_QUALITY, 95.toByte())
            session!!.capture(
                request.build(),
                object : CameraCaptureSession.CaptureCallback() {
                    override fun onCaptureFailed(
                        s: CameraCaptureSession, r: CaptureRequest, failure: CaptureFailure,
                    ) {
                        finishCapture(
                            Result.failure(
                                cameraError("capture_failed", "Reason ${failure.reason}"),
                            ),
                        )
                    }
                },
                handler,
            )
        } catch (e: Exception) {
            finishCapture(Result.failure(cameraError("capture_failed", e.toString())))
        }
    }

    private fun onJpeg(reader: ImageReader) {
        val image = reader.acquireNextImage() ?: return
        image.use {
            val capture = pending ?: return
            val result = runCatching {
                val buffer = it.planes[0].buffer
                val bytes = ByteArray(buffer.remaining())
                buffer.get(bytes)
                val file = newCaptureFile(activity)
                file.writeBytes(bytes) // The HAL's JPEG, byte for byte.
                describeCapture(file, capture.startedAt)
            }
            finishCapture(result)
        }
    }

    private fun finishCapture(result: Result<CaptureResult>) {
        val capture = pending ?: return
        pending = null
        main.post { capture.completion(result) }
    }

    /** Runs [change] on the camera thread, then restarts the repeating request. */
    private fun update(completion: Done, change: () -> Unit) {
        handler.post {
            val result = runCatching {
                if (session == null) throw cameraError("not_initialized", "No session")
                change()
                startPreview()
            }
            main.post { completion(result) }
        }
    }

    override fun capabilities(): CameraCapabilities {
        val (minZoom, maxZoom) = zoomRange()
        val c = info.characteristics
        val range = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_RANGE)
        val step = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP)?.toDouble() ?: 0.0
        return info.capabilities(
            minZoom, maxZoom,
            (range?.lower ?: 0) * step, (range?.upper ?: 0) * step, step,
        )
    }

    override fun setZoom(ratio: Double, completion: Done) = update(completion) {
        val (min, max) = zoomRange()
        zoom = ratio.coerceIn(min, max)
    }

    override fun setTorch(enabled: Boolean, completion: Done) = update(completion) {
        if (!info.hasFlash) throw cameraError("unsupported", "No torch")
        torch = enabled
    }

    override fun setFlashMode(mode: FlashMode) {
        handler.post { flashMode = if (info.hasFlash) mode else FlashMode.OFF }
    }

    override fun setExposureOffset(ev: Double, completion: Done) = update(completion) {
        val c = info.characteristics
        val range = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_RANGE)
        val step = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP)?.toDouble() ?: 0.0
        if (range == null || step == 0.0) throw cameraError("unsupported", "Exposure offset")
        exposureIndex = Math.round(ev / step).toInt().coerceIn(range.lower, range.upper)
    }

    override fun setFocusPoint(x: Double, y: Double, completion: Done) {
        val degrees = (info.sensorOrientation -
            rotationDegreesOf(activity.displayRotation()) + 360) % 360
        update(completion) {
            if (info.maxAfRegions == 0) throw cameraError("unsupported", "Focus point")
            val (sx, sy) = uprightToSensor(x, y, degrees)
            val a = activeArray()
            val half = a.width() / 20
            val cx = (sx * a.width()).toInt().coerceIn(half, a.width() - half)
            val cy = (sy * a.height()).toInt().coerceIn(half, a.height() - half)
            afRegion = MeteringRectangle(
                cx - half, cy - half, half * 2, half * 2, MeteringRectangle.METERING_WEIGHT_MAX - 1,
            )
            val trigger = builder(CameraDevice.TEMPLATE_PREVIEW)
            trigger.addTarget(previewSurface!!)
            trigger.set(
                CaptureRequest.CONTROL_AF_TRIGGER, CameraMetadata.CONTROL_AF_TRIGGER_START,
            )
            session!!.capture(trigger.build(), null, handler)
        }
    }

    override fun applyControls(controls: ManualControls, completion: Done) = update(completion) {
        this.controls = controls
    }

    private fun releaseDevice(reason: String) {
        finishCapture(Result.failure(cameraError("capture_interrupted", reason)))
        session?.close()
        session = null
        device?.close()
        device = null
        jpegReader?.close()
        jpegReader = null
        yuvReader?.setOnImageAvailableListener(null, null)
        // Close on the reader's own thread so no frame is in use.
        yuvReader?.let { reader -> analysisHandler.post { reader.close() } }
        yuvReader = null
        previewSurface = null
    }

    override fun close() {
        activity.application.unregisterActivityLifecycleCallbacks(lifecycle)
        handler.post {
            closed = true
            releaseDevice("disposed")
            openCallback?.let { callback ->
                main.post { callback(Result.failure(cameraError("cancelled", "Disposed"))) }
            }
            openCallback = null
            analysisThread.quitSafely()
            thread.quitSafely()
            analyzer?.close()
        }
    }
}
