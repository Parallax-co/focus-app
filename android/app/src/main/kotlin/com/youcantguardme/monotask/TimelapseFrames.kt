package com.youcantguardme.monotask

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Build
import java.io.File
import java.io.FileOutputStream

/**
 * Pulls still frames out of a recorded segment for the timelapse. Returns one
 * map per offset, in order, with "path" set when the frame was saved. Frames
 * come out upright (the retriever applies the video's rotation). Faces are
 * found in Dart with ML Kit on Android, so "faces" is never filled here.
 */
object TimelapseFrames {
    fun extract(video: String, dir: String, offsetsMs: List<Int>, maxSize: Int): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>(offsetsMs.size)
        val r = MediaMetadataRetriever()
        try {
            r.setDataSource(video)
            val durationMs = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            val lastMs = (durationMs - 50).coerceAtLeast(0)
            val w = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: maxSize
            val h = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: maxSize
            val scale = minOf(1.0, maxSize.toDouble() / maxOf(w, h))
            val stamp = System.currentTimeMillis()
            offsetsMs.forEachIndexed { i, off ->
                val us = off.toLong().coerceIn(0L, lastMs) * 1000
                val bmp: Bitmap? = try {
                    if (Build.VERSION.SDK_INT >= 27 && scale < 1.0) {
                        r.getScaledFrameAtTime(us, MediaMetadataRetriever.OPTION_CLOSEST,
                            (w * scale).toInt(), (h * scale).toInt())
                    } else {
                        r.getFrameAtTime(us, MediaMetadataRetriever.OPTION_CLOSEST)
                    }
                } catch (e: Throwable) {
                    null
                }
                if (bmp == null) {
                    out.add(mapOf("path" to null))
                } else {
                    val f = File(dir, "raw_${stamp}_$i.jpg")
                    FileOutputStream(f).use { bmp.compress(Bitmap.CompressFormat.JPEG, 85, it) }
                    bmp.recycle()
                    out.add(mapOf("path" to f.path))
                }
            }
        } finally {
            try { r.release() } catch (_: Throwable) {}
        }
        while (out.size < offsetsMs.size) out.add(mapOf("path" to null))
        return out
    }
}
