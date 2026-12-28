package com.haruchip.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// 네이버 로그인 SDK 요구사항: FlutterFragmentActivity 사용
class MainActivity : FlutterFragmentActivity() {
    private var widgetNavChannel: MethodChannel? = null
    private var pendingWidgetRoute: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureWidgetRouteFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val route = extractWidgetRoute(intent)
        if (route != null) {
            if (widgetNavChannel != null) {
                widgetNavChannel?.invokeMethod("openRoute", route)
            } else {
                pendingWidgetRoute = route
            }
        }
    }

    private fun captureWidgetRouteFromIntent(intent: Intent?) {
        val route = extractWidgetRoute(intent)
        if (route != null) {
            pendingWidgetRoute = route
        }
    }

    private fun extractWidgetRoute(intent: Intent?): String? {
        if (intent == null) return null
        val extraRoute = intent.getStringExtra(HaruchipWidgetKeys.EXTRA_HARUCHIP_ROUTE)
        if (!extraRoute.isNullOrBlank()) return extraRoute
        val uri = intent.data
        if (uri != null && uri.scheme == "haruchip" && uri.host == "widget-studio") {
            return HaruchipWidgetKeys.ROUTE_WIDGET_STUDIO
        }
        return null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 1) 영수증 한국어 OCR 채널
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haruchip.app/receipt_ocr")
            .setMethodCallHandler { call, result ->
                if (call.method != "recognize") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                if (path.isNullOrBlank()) {
                    result.error("INVALID_IMAGE", "이미지를 확인해 주세요.", null)
                    return@setMethodCallHandler
                }
                try {
                    val image = InputImage.fromFilePath(this, Uri.fromFile(File(path)))
                    val recognizer = TextRecognition.getClient(KoreanTextRecognizerOptions.Builder().build())
                    recognizer.process(image)
                        .addOnSuccessListener { result.success(it.text) }
                        .addOnFailureListener { result.error("OCR_FAILED", "이미지를 인식하지 못했습니다.", null) }
                        .addOnCompleteListener { recognizer.close() }
                } catch (_: Exception) {
                    result.error("OCR_FAILED", "이미지를 인식하지 못했습니다.", null)
                }
            }

        // 2) 위젯 딥링크(앱에서 더 꾸미기) + 전 위젯 즉시 갱신 채널
        widgetNavChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.haruchip.app/widget_nav",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumePendingRoute" -> {
                        val route = pendingWidgetRoute
                        pendingWidgetRoute = null
                        result.success(route)
                    }
                    "refreshAllWidgets" -> {
                        try {
                            HaruchipWidgetSupport.refreshAllInstalledWidgets(this)
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }
}
