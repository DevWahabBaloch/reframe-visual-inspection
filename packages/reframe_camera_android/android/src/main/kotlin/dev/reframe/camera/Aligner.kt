package dev.reframe.camera

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import java.nio.ByteBuffer

internal object NativeAlign {
    init {
        System.loadLibrary("reframe_camera")
    }

    external fun change(
        reference: ByteArray, referenceWidth: Int, referenceHeight: Int,
        current: ByteArray, currentWidth: Int, currentHeight: Int,
        header: DoubleArray, regions: FloatArray, maxRegions: Int, overlay: ByteArray?,
    ): Boolean

    external fun create(): Long
    external fun clear(handle: Long)
    external fun setReference(handle: Long, gray: ByteArray, width: Int, height: Int): Int
    external fun align(
        handle: Long, luma: ByteBuffer, width: Int, height: Int, rowStride: Int,
        rotationDegrees: Int, out: DoubleArray,
    ): Boolean
}

/** The current reference. Lives as long as the plugin; all access is serialised. */
internal class Aligner {
    private val handle by lazy { NativeAlign.create() }
    private val values = DoubleArray(8)

    @Volatile
    var hasReference = false
        private set

    /** Decodes off the main thread. Returns the feature count, 0 if unusable. */
    fun setReference(path: String): Int {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        val longSide = maxOf(bounds.outWidth, bounds.outHeight)
        if (longSide <= 0) return 0
        var sample = 1
        while (longSide / (sample * 2) >= 960) sample *= 2
        val decoded = BitmapFactory.decodeFile(
            path, BitmapFactory.Options().apply { inSampleSize = sample },
        ) ?: return 0
        val matrix = Matrix()
        when (ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
        }
        val upright = Bitmap.createBitmap(
            decoded, 0, 0, decoded.width, decoded.height, matrix, true,
        )
        val pixels = IntArray(upright.width * upright.height)
        upright.getPixels(pixels, 0, upright.width, 0, 0, upright.width, upright.height)
        val gray = ByteArray(pixels.size) { i ->
            val p = pixels[i]
            ((77 * (p shr 16 and 255) + 150 * (p shr 8 and 255) + 29 * (p and 255)) shr 8)
                .toByte()
        }
        return synchronized(this) {
            val count = NativeAlign.setReference(handle, gray, upright.width, upright.height)
            hasReference = count > 0
            count
        }
    }

    @Synchronized
    fun clear() {
        if (hasReference) NativeAlign.clear(handle)
        hasReference = false
    }

    @Synchronized
    fun align(
        luma: ByteBuffer, width: Int, height: Int, rowStride: Int, rotationDegrees: Int,
    ): AlignmentReading? {
        if (!hasReference) return null
        val begin = System.nanoTime()
        if (!NativeAlign.align(handle, luma, width, height, rowStride, rotationDegrees, values)) {
            return null
        }
        return AlignmentReading(
            status = AlignmentStatus.ofRaw(values[0].toInt()) ?: return null,
            score = values[1],
            offsetX = values[2],
            offsetY = values[3],
            scale = values[4],
            rotationDegrees = values[5],
            matches = values[6].toLong(),
            inliers = values[7].toLong(),
            processingMicros = (System.nanoTime() - begin) / 1000,
        )
    }
}
