package dev.reframe.camera

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.SystemClock
import java.nio.ByteBuffer
import kotlin.math.sqrt

internal object NativeMetrics {
    init {
        System.loadLibrary("reframe_camera")
    }

    external fun create(): Long
    external fun destroy(handle: Long)
    external fun process(
        handle: Long, luma: ByteBuffer, width: Int, height: Int, rowStride: Int, out: DoubleArray,
    ): Boolean
}

/** Gyroscope magnitude, used to tell hand shake apart from scene motion. */
internal class MotionSensor(context: Context) : SensorEventListener {
    private val manager = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val gyroscope: Sensor? = manager.getDefaultSensor(Sensor.TYPE_GYROSCOPE)

    @Volatile
    var angularVelocity: Double? = null
        private set

    fun start() {
        gyroscope?.let { manager.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME) }
    }

    fun stop() {
        manager.unregisterListener(this)
        angularVelocity = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        val (x, y, z) = event.values
        angularVelocity = sqrt((x * x + y * y + z * z).toDouble())
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}

/**
 * Rate-limited luma analysis shared by both backends. [process] runs on a camera
 * analysis thread; [close] may be called from any thread.
 */
internal class FrameAnalyzer(
    context: Context,
    private val aligner: Aligner,
    private val emit: (FrameAnalysis) -> Unit,
    private val minIntervalMs: Long = 100,
) {
    private val motion = MotionSensor(context)
    private val values = DoubleArray(6)
    private var handle = NativeMetrics.create()
    private var lastRunMs = 0L
    private var skipped = 0L
    private var alignTurn = false

    fun start() = motion.start()
    fun pause() = motion.stop()

    @Synchronized
    fun process(
        luma: ByteBuffer, width: Int, height: Int, rowStride: Int, timestampNs: Long,
        rotationDegrees: Int,
    ) {
        if (handle == 0L) return
        val now = SystemClock.elapsedRealtime()
        if (now - lastRunMs < minIntervalMs) {
            skipped++
            return
        }
        lastRunMs = now
        val begin = System.nanoTime()
        if (!NativeMetrics.process(handle, luma, width, height, rowStride, values)) return
        val quality = System.nanoTime()
        // Alignment costs far more than the metrics, so it runs at half the rate.
        alignTurn = !alignTurn
        val alignment = if (alignTurn) {
            aligner.align(luma, width, height, rowStride, rotationDegrees)
        } else {
            null
        }
        emit(
            FrameAnalysis(
                timestampNs = timestampNs,
                sharpness = values[0],
                meanLuma = values[1],
                shadowClipped = values[2],
                highlightClipped = values[3],
                contrast = values[4],
                frameDifference = values[5],
                angularVelocity = motion.angularVelocity,
                processingMicros = (quality - begin) / 1000,
                skippedFrames = skipped,
                alignment = alignment,
            ),
        )
        skipped = 0
    }

    @Synchronized
    fun close() {
        motion.stop()
        if (handle != 0L) NativeMetrics.destroy(handle)
        handle = 0
    }
}
