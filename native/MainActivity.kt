package com.mohitkanjolia.reporterstudio

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val exporter by lazy { NewsExporter(applicationContext) }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "reporter/export")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "export" -> exporter.start(call.arguments as Map<*, *>, result)
                        "preview" -> exporter.preview(call.arguments as Map<*, *>, result)
                        "progress" -> result.success(exporter.progress())
                        "cancel" -> { exporter.cancel(); result.success(null) }
                        "play" -> {
                            startActivity(Intent(Intent.ACTION_VIEW)
                                .setDataAndType(Uri.parse(call.arguments as String), "video/mp4")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                            result.success(null)
                        }
                        "share" -> {
                            val send = Intent(Intent.ACTION_SEND).setType("video/mp4")
                                .putExtra(Intent.EXTRA_STREAM, Uri.parse(call.arguments as String))
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            startActivity(Intent.createChooser(send, "Share video"))
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("native", e.message, null)
                }
            }
    }
}
