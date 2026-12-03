package com.youcantguardme.monotask

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "monotask/timelapse")
            .setMethodCallHandler { call, result ->
                if (call.method == "extractFrames") {
                    val video = call.argument<String>("video")
                    val dir = call.argument<String>("dir")
                    val offsets = call.argument<List<Number>>("offsetsMs")?.map { it.toInt() }
                    val maxSize = call.argument<Int>("maxSize") ?: 1280
                    if (video == null || dir == null || offsets == null) {
                        result.error("bad_args", "extractFrames needs video, dir, offsetsMs", null)
                        return@setMethodCallHandler
                    }
                    val main = Handler(Looper.getMainLooper())
                    Thread {
                        try {
                            val frames = TimelapseFrames.extract(video, dir, offsets, maxSize)
                            main.post { result.success(frames) }
                        } catch (e: Throwable) {
                            main.post { result.error("extract_failed", e.message, null) }
                        }
                    }.start()
                    return@setMethodCallHandler
                }
                if (call.method != "encode") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val frames = call.argument<List<String>>("frames") ?: emptyList()
                val output = call.argument<String>("output")
                val width = call.argument<Int>("width") ?: 576
                val height = call.argument<Int>("height") ?: 1024
                val durationUs = (call.argument<Number>("durationUs") ?: 15_000_000).toLong()
                if (output == null || frames.isEmpty()) {
                    result.error("bad_args", "no frames", null)
                    return@setMethodCallHandler
                }
                val main = Handler(Looper.getMainLooper())
                Thread {
                    try {
                        TimelapseEncoder.encode(frames, output, width, height, durationUs)
                        main.post { result.success(output) }
                    } catch (e: Throwable) {
                        main.post { result.error("encode_failed", e.message, null) }
                    }
                }.start()
            }
    }
}
