package dev.reframe.camera

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer

/** Compares the plant in two photos on disk. Run off the main thread. */
internal object Growth {
    private class Pixels(val rgba: ByteArray, val width: Int, val height: Int)

    private fun decode(path: String): Pixels? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        val longSide = maxOf(bounds.outWidth, bounds.outHeight)
        if (longSide <= 0) return null
        var sample = 1
        while (longSide / (sample * 2) >= 960) sample *= 2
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
        val upright = Bitmap.createBitmap(
            decoded, 0, 0, decoded.width, decoded.height, matrix, true,
        )
        val bytes = ByteArray(upright.width * upright.height * 4)
        upright.copyPixelsToBuffer(ByteBuffer.wrap(bytes))
        return Pixels(bytes, upright.width, upright.height)
    }

    /** Returns null when a photo cannot be read. */
    fun compare(reference: String, current: String, changePath: String?): GrowthReading? {
        val begin = System.nanoTime()
        val ref = decode(reference) ?: return null
        val cur = decode(current) ?: return null
        val values = DoubleArray(8)
        val change = if (changePath != null) ByteArray(ref.rgba.size) else null
        if (!NativeAlign.growth(
                ref.rgba, ref.width, ref.height, cur.rgba, cur.width, cur.height,
                values, change,
            )
        ) {
            return null
        }
        val status = when (values[0].toInt()) {
            0 -> GrowthStatus.OK
            1 -> GrowthStatus.NOT_ALIGNED
            2 -> GrowthStatus.NO_PLANT
            else -> GrowthStatus.UNREADABLE
        }
        var written: String? = null
        if (status == GrowthStatus.OK && change != null && changePath != null) {
            val bitmap = Bitmap.createBitmap(ref.width, ref.height, Bitmap.Config.ARGB_8888)
            bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(change))
            File(changePath).parentFile?.mkdirs()
            FileOutputStream(changePath).use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
            written = changePath
        }
        return GrowthReading(
            status = status,
            referenceGreenPercent = values[1],
            currentGreenPercent = values[2],
            changePercent = values[3],
            newPercent = values[4],
            lostPercent = values[5],
            comparedPercent = values[6],
            inliers = values[7].toLong(),
            processingMillis = (System.nanoTime() - begin) / 1_000_000,
            changeImagePath = written,
        )
    }
}
