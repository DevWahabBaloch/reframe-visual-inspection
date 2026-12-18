package dev.reframe.camera

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry
import io.flutter.view.TextureRegistry
import java.util.concurrent.Executors

private const val PERMISSION_REQUEST = 0x5246

/** Owns at most one camera engine at a time. */
class ReframeCameraPlugin : FlutterPlugin, ActivityAware, CameraHostApi,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var binding: FlutterPlugin.FlutterPluginBinding
    private lateinit var flutter: CameraFlutterApi
    private var activityBinding: ActivityPluginBinding? = null
    private var permissionCallback: ((Result<Boolean>) -> Unit)? = null
    private var engine: CameraEngine? = null
    private var producer: TextureRegistry.SurfaceProducer? = null
    private val main = Handler(Looper.getMainLooper())
    private val aligner = Aligner()
    private val loader = Executors.newSingleThreadExecutor()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        this.binding = binding
        flutter = CameraFlutterApi(binding.binaryMessenger)
        CameraHostApi.setUp(binding.binaryMessenger, this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        release()
        CameraHostApi.setUp(binding.binaryMessenger, null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onDetachedFromActivity() {
        release()
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
    }

    private val activity: Activity
        get() = activityBinding?.activity ?: throw cameraError("no_activity", "No activity")

    private fun hasPermission() =
        ContextCompat.checkSelfPermission(activity, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED

    override fun requestPermission(callback: (Result<Boolean>) -> Unit) {
        if (hasPermission()) return callback(Result.success(true))
        if (permissionCallback != null) {
            return callback(Result.failure(cameraError("permission_pending", "Already asking")))
        }
        permissionCallback = callback
        ActivityCompat.requestPermissions(
            activity, arrayOf(Manifest.permission.CAMERA), PERMISSION_REQUEST,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray,
    ): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        permissionCallback?.invoke(Result.success(granted))
        permissionCallback = null
        return true
    }

    override fun availableCameras(): List<CameraDescription> =
        CameraInfoReader.all(binding.applicationContext).map {
            CameraDescription(
                id = it.id,
                lensDirection = it.lensDirection,
                sensorOrientation = it.sensorOrientation.toLong(),
                focalLengthsMm = it.focalLengths,
            )
        }

    override fun initialize(
        configuration: CameraConfiguration,
        callback: (Result<CameraSession>) -> Unit,
    ) {
        try {
            val host = activity
            if (!hasPermission()) throw cameraError("permission_denied", "Camera access denied")
            if (configuration.backend == CameraBackend.AV_FOUNDATION) {
                throw cameraError("unsupported", "AVFoundation is not available on Android")
            }
            release()
            val surface = binding.textureRegistry.createSurfaceProducer()
            producer = surface
            val analyzer = if (configuration.enableAnalysis) {
                FrameAnalyzer(host, aligner, { result -> main.post { flutter.onFrameAnalysis(result) {} } })
            } else {
                null
            }
            val onError: (String, String) -> Unit =
                { code, message -> flutter.onCameraError(code, message) {} }
            // Automatic currently means CameraX: it covers every feature we expose,
            // with manual controls supplied through Camera2 interop.
            val created = when (configuration.backend) {
                CameraBackend.CAMERA2 ->
                    Camera2Engine(host, surface, configuration, analyzer, onError)
                else -> CameraXEngine(host, surface, configuration, analyzer, onError)
            }
            engine = created
            created.open { result ->
                if (result.isFailure && engine === created) release()
                callback(result)
            }
        } catch (e: Exception) {
            release()
            callback(Result.failure(e))
        }
    }

    private fun requireEngine() = engine ?: throw cameraError("not_initialized", "No camera")

    /** Routes synchronous failures into the callback so Dart sees the same error type. */
    private fun <T> guarded(callback: (Result<T>) -> Unit, block: (CameraEngine) -> Unit) {
        try {
            block(requireEngine())
        } catch (e: Exception) {
            callback(Result.failure(e))
        }
    }

    override fun capabilities(): CameraCapabilities = requireEngine().capabilities()

    override fun takePicture(callback: (Result<CaptureResult>) -> Unit) =
        guarded(callback) { it.takePicture(callback) }

    override fun setZoom(ratio: Double, callback: (Result<Unit>) -> Unit) =
        guarded(callback) { it.setZoom(ratio, callback) }

    override fun setTorch(enabled: Boolean, callback: (Result<Unit>) -> Unit) =
        guarded(callback) { it.setTorch(enabled, callback) }

    override fun setFlashMode(mode: FlashMode) = requireEngine().setFlashMode(mode)

    override fun setExposureOffset(ev: Double, callback: (Result<Unit>) -> Unit) =
        guarded(callback) { it.setExposureOffset(ev, callback) }

    override fun setFocusPoint(x: Double, y: Double, callback: (Result<Unit>) -> Unit) =
        guarded(callback) { it.setFocusPoint(x, y, callback) }

    override fun setExposureLock(locked: Boolean, callback: (Result<Unit>) -> Unit) =
        control(callback, { it.supportsExposureLock }) { it.copy(exposureLock = locked) }

    override fun setWhiteBalanceLock(locked: Boolean, callback: (Result<Unit>) -> Unit) =
        control(callback, { it.supportsWhiteBalanceLock }) { it.copy(whiteBalanceLock = locked) }

    override fun setManualExposure(
        iso: Long?, durationNs: Long?, callback: (Result<Unit>) -> Unit,
    ) = control(callback, { iso == null || it.supportsManualExposure }) {
        it.copy(
            iso = if (durationNs == null) null else iso?.toInt(),
            exposureNs = if (iso == null) null else durationNs,
        )
    }

    override fun setFocusDistance(position: Double?, callback: (Result<Unit>) -> Unit) =
        control(callback, { position == null || it.supportsManualFocus }) {
            it.copy(focusPosition = position)
        }

    private fun control(
        callback: (Result<Unit>) -> Unit,
        supported: (CameraCapabilities) -> Boolean,
        change: (ManualControls) -> ManualControls,
    ) = guarded(callback) {
        if (!supported(it.capabilities())) {
            throw cameraError("unsupported", "This camera does not support that control")
        }
        it.applyControls(change(it.controls), callback)
    }

    override fun setReference(path: String, callback: (Result<Long>) -> Unit) =
        guarded(callback) {
            loader.execute {
                val result = runCatching { aligner.setReference(path) }
                main.post {
                    val count = result.getOrDefault(0)
                    callback(
                        if (count > 0) Result.success(count.toLong())
                        else Result.failure(
                            cameraError("reference_unusable", "Not enough detail to align to"),
                        ),
                    )
                }
            }
        }

    override fun clearReference() = aligner.clear()

    override fun compareGrowth(
        referencePath: String,
        currentPath: String,
        changeImagePath: String?,
        callback: (Result<GrowthReading>) -> Unit,
    ) {
        loader.execute {
            val result = runCatching {
                Growth.compare(referencePath, currentPath, changeImagePath)
            }
            main.post {
                val reading = result.getOrNull()
                callback(
                    if (reading != null) Result.success(reading)
                    else Result.failure(
                        cameraError("unreadable_photo", "A photo could not be read"),
                    ),
                )
            }
        }
    }

    override fun dispose(callback: (Result<Unit>) -> Unit) {
        release()
        callback(Result.success(Unit))
    }

    private fun release() {
        engine?.close()
        engine = null
        producer?.release()
        producer = null
        aligner.clear()
    }
}
