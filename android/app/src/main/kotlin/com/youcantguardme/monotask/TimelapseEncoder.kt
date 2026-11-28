package com.youcantguardme.monotask

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Turns a list of same-sized JPEG frames into an H.264 MP4 that lasts
 * [durationUs], spacing the frames evenly (so any number of frames becomes
 * a clip of the same length). Uses the hardware encoder via MediaCodec.
 */
object TimelapseEncoder {
    private const val MIME = MediaFormat.MIMETYPE_VIDEO_AVC
    private const val TIMEOUT_US = 10_000L

    fun encode(frames: List<String>, output: String, width: Int, height: Int, durationUs: Long) {
        val n = frames.size
        val fps = max(1, (n * 1_000_000.0 / durationUs).roundToInt())
        val format = MediaFormat.createVideoFormat(MIME, width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            setInteger(MediaFormat.KEY_BIT_RATE, 3_500_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }
        File(output).delete()
        val codec = MediaCodec.createEncoderByType(MIME)
        codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        codec.start()
        val muxer = MediaMuxer(output, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var track = -1
        var muxing = false
        val info = MediaCodec.BufferInfo()
        val argb = IntArray(width * height)
        var next = 0
        var inputDone = false
        var outputDone = false
        try {
            while (!outputDone) {
                if (!inputDone) {
                    val idx = codec.dequeueInputBuffer(TIMEOUT_US)
                    if (idx >= 0) {
                        if (next >= n) {
                            codec.queueInputBuffer(idx, 0, 0, durationUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            val bmp = loadFrame(frames[next], width, height)
                            bmp.getPixels(argb, 0, width, 0, 0, width, height)
                            bmp.recycle()
                            val image = codec.getInputImage(idx) ?: throw IllegalStateException("no input image")
                            fill(image, argb, width, height)
                            val pts = next.toLong() * durationUs / n
                            codec.queueInputBuffer(idx, 0, width * height * 3 / 2, pts, 0)
                            next++
                        }
                    }
                }
                while (true) {
                    val out = codec.dequeueOutputBuffer(info, if (inputDone) TIMEOUT_US else 0)
                    if (out == MediaCodec.INFO_TRY_AGAIN_LATER) break
                    if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        track = muxer.addTrack(codec.outputFormat)
                        muxer.start()
                        muxing = true
                        continue
                    }
                    if (out < 0) continue
                    val buf = codec.getOutputBuffer(out)
                    if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                    if (buf != null && info.size > 0 && muxing) {
                        buf.position(info.offset)
                        buf.limit(info.offset + info.size)
                        muxer.writeSampleData(track, buf, info)
                    }
                    codec.releaseOutputBuffer(out, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                        outputDone = true
                        break
                    }
                }
            }
        } finally {
            try { codec.stop() } catch (_: Throwable) {}
            codec.release()
            try { if (muxing) muxer.stop() } catch (_: Throwable) {}
            muxer.release()
        }
    }

    private fun loadFrame(path: String, width: Int, height: Int): Bitmap {
        val raw = BitmapFactory.decodeFile(path) ?: throw IllegalStateException("cannot read $path")
        if (raw.width == width && raw.height == height) return raw
        val scaled = Bitmap.createScaledBitmap(raw, width, height, true)
        raw.recycle()
        return scaled
    }

    /** ARGB → YUV 4:2:0 (BT.601), honouring each plane's row/pixel stride. */
    private fun fill(image: Image, argb: IntArray, w: Int, h: Int) {
        val planes = image.planes
        val yP = planes[0]; val uP = planes[1]; val vP = planes[2]
        val yBuf = yP.buffer; val uBuf = uP.buffer; val vBuf = vP.buffer
        val yRow = yP.rowStride; val yPix = yP.pixelStride
        val uRow = uP.rowStride; val uPix = uP.pixelStride
        val vRow = vP.rowStride; val vPix = vP.pixelStride
        for (j in 0 until h) {
            val rowOff = j * w
            val yOff = j * yRow
            val chroma = j % 2 == 0
            for (i in 0 until w) {
                val c = argb[rowOff + i]
                val r = (c shr 16) and 0xff
                val g = (c shr 8) and 0xff
                val b = c and 0xff
                yBuf.put(yOff + i * yPix, (((66 * r + 129 * g + 25 * b + 128) shr 8) + 16).toByte())
                if (chroma && i % 2 == 0) {
                    val ci = i / 2
                    val cj = j / 2
                    val u = ((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128
                    val v = ((112 * r - 94 * g - 18 * b + 128) shr 8) + 128
                    uBuf.put(cj * uRow + ci * uPix, u.toByte())
                    vBuf.put(cj * vRow + ci * vPix, v.toByte())
                }
            }
        }
    }
}
