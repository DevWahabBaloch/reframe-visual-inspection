package dev.reframe.camera

import android.app.Activity
import android.graphics.ImageFormat
import android.util.Size
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraControl
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.CaptureRequestOptions
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.Camera
import androidx.camera.core.CameraControl
import androidx.camera.core.CameraSelector
import androidx.camera.core.CameraState
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.core.SurfaceOrientedMeteringPointFactory
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import com.google.common.util.concurrent.ListenableFuture
import io.flutter.view.TextureRegistry
import java.util.concurrent.Executors

/** Default backend. CameraX handles open/close with the activity lifecycle. */
@OptIn(ExperimentalCamera2Interop::class)
internal class CameraXEngine(
    private val activity: Activity,
    private val producer: TextureRegistry.SurfaceProducer,
    private val configuration: CameraConfiguration,
    private val analyzer: FrameAnalyzer?,
    private val onError: (String, String) -> Unit,
) : CameraEngine {
    override val backend = CameraBackend.CAMERA_X
    override var controls = ManualControls()
        private set

    private val main = ContextCompat.getMainExecutor(activity)
    private val analysisExecutor = Executors.newSingleThreadExecutor()
    private var provider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private lateinit var info: CameraInfoReader
    private var preview: Preview? = null
    private var imageCapture: ImageCapture? = null
    private var imageAnalysis: ImageAnalysis? = null
    private var flashMode = ImageCapture.FLASH_MODE_OFF
    private var surfaceLost = false
    private var closed = false

    private val surfaceProvider = Preview.SurfaceProvider { request ->
        producer.setSize(request.resolution.width, request.resolution.height)
        request.provideSurface(producer.surface, main) {}
    }

    override fun open(completion: (Result<CameraSession>) -> Unit) {
        val future = ProcessCameraProvider.getInstance(activity)
        future.addListener({
            if (closed) {
                completion(Result.failure(cameraError("cancelled", "Camera was disposed")))
                return@addListener
            }
            try {
                completion(Result.success(bind(future.get())))
            } catch (e: Exception) {
                completion(Result.failure(cameraError("initialization_failed", e.toString())))
            }
        }, main)
    }

    private fun bind(cameraProvider: ProcessCameraProvider): CameraSession {
        provider = cameraProvider
        val selector = when (configuration.lensDirection) {
            LensDirection.FRONT -> CameraSelector.DEFAULT_FRONT_CAMERA
            else -> CameraSelector.DEFAULT_BACK_CAMERA
        }
        val fourThree = ResolutionSelector.Builder()
            .setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
        val rotation = activity.displayRotation()

        val preview = Preview.Builder()
            .setResolutionSelector(fourThree.build())
            .setTargetRotation(rotation)
            .build()
        val capture = ImageCapture.Builder()
            .setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY)
            .setResolutionSelector(fourThree.build())
            .setTargetRotation(rotation)
            .setFlashMode(flashMode)
            .build()
        val useCases = mutableListOf(preview, capture)
        if (analyzer != null) {
            val analysis = ImageAnalysis.Builder()
                .setTargetRotation(rotation)
                // Never queue frames: a slow analyser just sees fewer of them.
                .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                .setResolutionSelector(
                    fourThree.setResolutionStrategy(
                        ResolutionStrategy(
                            Size(640, 480),
                            ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER,
                        ),
                    ).build(),
                )
                .build()
            analysis.setAnalyzer(analysisExecutor) { image ->
                image.use {
                    if (it.format == ImageFormat.YUV_420_888) {
                        val plane = it.planes[0]
                        analyzer.process(
                            plane.buffer, it.width, it.height, plane.rowStride,
                            it.imageInfo.timestamp, it.imageInfo.rotationDegrees,
                        )
                    }
                }
            }
            imageAnalysis = analysis
            useCases += analysis
        }

        producer.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
            override fun onSurfaceAvailable() {
                if (surfaceLost) {
                    surfaceLost = false
                    preview.surfaceProvider = surfaceProvider
                }
            }

            override fun onSurfaceCleanup() {
                surfaceLost = true
            }
        })
        preview.surfaceProvider = surfaceProvider

        cameraProvider.unbindAll()
        val bound = cameraProvider.bindToLifecycle(
            activity as LifecycleOwner, selector, *useCases.toTypedArray(),
        )
        camera = bound
        this.preview = preview
        imageCapture = capture
        val id = Camera2CameraInfo.from(bound.cameraInfo).cameraId
        info = CameraInfoReader.all(activity).first { it.id == id }
        bound.cameraInfo.cameraState.observe(activity as LifecycleOwner) { state ->
            state.error?.let { if (it.type == CameraState.ErrorType.CRITICAL) {
                onError("camera_error", "CameraX state error ${it.code}")
            } }
        }
        analyzer?.start()

        val resolution = preview.resolutionInfo?.resolution
            ?: throw IllegalStateException("Preview has no resolution")
        val handled = producer.handlesCropAndRotation()
        return CameraSession(
            textureId = producer.id(),
            previewWidth = resolution.width.toLong(),
            previewHeight = resolution.height.toLong(),
            rotationDegrees =
                if (handled) 0 else bound.cameraInfo.getSensorRotationDegrees(rotation).toLong(),
            // The platform already mirrors front preview when it also rotates it.
            mirrored = !handled && info.lensDirection == LensDirection.FRONT,
            activeBackend = backend,
            cameraId = id,
        )
    }

    private fun requireCamera() = camera ?: throw cameraError("not_initialized", "No camera")

    override fun capabilities(): CameraCapabilities {
        val c = requireCamera()
        val zoom = c.cameraInfo.zoomState.value
        val ev = c.cameraInfo.exposureState
        val step = ev.exposureCompensationStep.toDouble()
        return info.capabilities(
            minZoom = zoom?.minZoomRatio?.toDouble() ?: 1.0,
            maxZoom = zoom?.maxZoomRatio?.toDouble() ?: 1.0,
            minEv = ev.exposureCompensationRange.lower * step,
            maxEv = ev.exposureCompensationRange.upper * step,
            evStep = step,
        )
    }

    override fun takePicture(completion: (Result<CaptureResult>) -> Unit) {
        val capture = imageCapture
            ?: return completion(Result.failure(cameraError("not_initialized", "No camera")))
        capture.targetRotation = activity.displayRotation()
        val file = newCaptureFile(activity)
        val startedAt = System.currentTimeMillis()
        capture.takePicture(
            ImageCapture.OutputFileOptions.Builder(file).build(),
            analysisExecutor,
            object : ImageCapture.OnImageSavedCallback {
                override fun onImageSaved(results: ImageCapture.OutputFileResults) {
                    val result = runCatching { describeCapture(file, startedAt) }
                    main.execute { completion(result) }
                }

                override fun onError(exception: ImageCaptureException) {
                    file.delete()
                    main.execute {
                        completion(
                            Result.failure(
                                cameraError("capture_failed", exception.message ?: "unknown"),
                            ),
                        )
                    }
                }
            },
        )
    }

    /**
     * CameraX cancels a pending request when a newer one replaces it, which
     * happens on every step of a zoom slider. That is not a failure.
     */
    private fun <T> ListenableFuture<T>.finish(completion: Done) {
        addListener({
            completion(
                runCatching { get() }.map {}.recoverCatching { error ->
                    if (error.cause !is CameraControl.OperationCanceledException) throw error
                },
            )
        }, main)
    }

    override fun setZoom(ratio: Double, completion: Done) =
        requireCamera().cameraControl.setZoomRatio(ratio.toFloat()).finish(completion)

    override fun setTorch(enabled: Boolean, completion: Done) =
        requireCamera().cameraControl.enableTorch(enabled).finish(completion)

    override fun setFlashMode(mode: FlashMode) {
        flashMode = when (mode) {
            FlashMode.OFF -> ImageCapture.FLASH_MODE_OFF
            FlashMode.AUTO -> ImageCapture.FLASH_MODE_AUTO
            FlashMode.ON -> ImageCapture.FLASH_MODE_ON
        }
        imageCapture?.flashMode = flashMode
    }

    override fun setExposureOffset(ev: Double, completion: Done) {
        val c = requireCamera()
        val state = c.cameraInfo.exposureState
        val step = state.exposureCompensationStep.toDouble()
        if (!state.isExposureCompensationSupported || step == 0.0) {
            return completion(Result.failure(cameraError("unsupported", "Exposure offset")))
        }
        val index = Math.round(ev / step).toInt().coerceIn(
            state.exposureCompensationRange.lower, state.exposureCompensationRange.upper,
        )
        c.cameraControl.setExposureCompensationIndex(index).finish(completion)
    }

    override fun setFocusPoint(x: Double, y: Double, completion: Done) {
        val c = requireCamera()
        // Metering points are relative to the sensor, so undo the display rotation.
        val degrees = c.cameraInfo.getSensorRotationDegrees(activity.displayRotation())
        val (sx, sy) = uprightToSensor(x, y, degrees)
        val point = SurfaceOrientedMeteringPointFactory(1f, 1f, preview!!)
            .createPoint(sx.toFloat(), sy.toFloat())
        c.cameraControl.startFocusAndMetering(FocusMeteringAction.Builder(point).build())
            .finish(completion)
    }

    /** Manual controls go through Camera2 interop; CameraX keeps owning the device. */
    override fun applyControls(controls: ManualControls, completion: Done) {
        val builder = CaptureRequestOptions.Builder()
        for ((key, value) in controls.requestOptions(info)) {
            @Suppress("UNCHECKED_CAST")
            builder.setCaptureRequestOption(
                key as android.hardware.camera2.CaptureRequest.Key<Any>, value,
            )
        }
        this.controls = controls
        Camera2CameraControl.from(requireCamera().cameraControl)
            .setCaptureRequestOptions(builder.build())
            .finish(completion)
    }

    override fun close() {
        closed = true
        imageAnalysis?.clearAnalyzer()
        provider?.unbindAll()
        camera = null
        analysisExecutor.shutdown()
        analyzer?.close()
    }
}

/** Inverse of rotating the sensor image clockwise by [degrees]. */
internal fun uprightToSensor(x: Double, y: Double, degrees: Int): Pair<Double, Double> =
    when (degrees) {
        90 -> y to 1 - x
        180 -> 1 - x to 1 - y
        270 -> 1 - y to x
        else -> x to y
    }
