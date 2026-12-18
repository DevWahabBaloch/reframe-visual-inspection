package dev.reframe.camera

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer

/** Finds where one photo differs from another of the same view. Off the main thread. */
internal object Changes {
    private const val MAX_REGIONS = 12

    private class Pixels(val rgba: ByteArray, val width: Int, val height: Int)

    private fun decode(path: String): Pixels? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        val longSide = maxOf(bounds.outWidth, bounds.outHeight)
        if (longSide <= 0) return null
        var sample = 1
        while (longSide / (sample * 2) >= 1000) sample *= 2
        val decoded = BitmapFactory.decodeFile(
            path,
            BitmapFactory.Options().apply {
                inSampleSize = sample
                inPreferredConfig = Bitmap.Config.ARGB_8888
            },
        ) ?: return null
        val matrix = Matrix()
        when (ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
        }
        val upright = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
        val bytes = ByteArray(upright.width * upright.height * 4)
        upright.copyPixelsToBuffer(ByteBuffer.wrap(bytes))
        return Pixels(bytes, upright.width, upright.height)
    }

    /** Returns null when a photo cannot be read. */
    fun compare(reference: String, current: String, overlayPath: String?): ChangeReading? {
        val begin = System.nanoTime()
        val ref = decode(reference) ?: return null
        val cur = decode(current) ?: return null
        val header = DoubleArray(5)
        val regions = FloatArray(MAX_REGIONS * 6)
        val overlay = if (overlayPath != null) ByteArray(ref.rgba.size) else null
        if (!NativeAlign.change(
                ref.rgba, ref.width, ref.height, cur.rgba, cur.width, cur.height,
                header, regions, MAX_REGIONS, overlay,
            )
        ) {
            return null
        }
        val status = when (header[0].toInt()) {
            0 -> ChangeStatus.OK
            1 -> ChangeStatus.NOT_ALIGNED
            else -> ChangeStatus.UNREADABLE
        }
        var written: String? = null
        if (status == ChangeStatus.OK && overlay != null && overlayPath != null) {
            val bitmap = Bitmap.createBitmap(ref.width, ref.height, Bitmap.Config.ARGB_8888)
            bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(overlay))
            File(overlayPath).parentFile?.mkdirs()
            FileOutputStream(overlayPath).use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
            written = overlayPath
        }
        val found = if (status == ChangeStatus.OK) header[4].toInt() else 0
        return ChangeReading(
            status = status,
            inliers = header[1].toLong(),
            comparedPercent = header[2],
            changedPercent = header[3],
            regions = List(found) { i ->
                val o = i * 6
                ChangeRegion(
                    x = regions[o].toDouble(), y = regions[o + 1].toDouble(),
                    width = regions[o + 2].toDouble(), height = regions[o + 3].toDouble(),
                    areaPercent = regions[o + 4].toDouble(), strength = regions[o + 5].toDouble(),
                )
            },
            processingMillis = (System.nanoTime() - begin) / 1_000_000,
            overlayPath = written,
        )
    }
}
