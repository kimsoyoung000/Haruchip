package com.haruchip.app

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
import es.antonborri.home_widget.HomeWidgetPlugin
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// 네이버 로그인 SDK 요구사항: FlutterFragmentActivity 사용
class MainActivity : FlutterFragmentActivity() {
    private var widgetNavChannel: MethodChannel? = null
    private var pendingWidgetRoutePayload: Map<String, Any>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureWidgetRouteFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = extractWidgetRoutePayload(intent)
        if (payload != null) {
            if (widgetNavChannel != null) {
                widgetNavChannel?.invokeMethod("openRoute", payload)
            } else {
                pendingWidgetRoutePayload = payload
            }
        }
    }

    private fun captureWidgetRouteFromIntent(intent: Intent?) {
        val payload = extractWidgetRoutePayload(intent)
        if (payload != null) {
            pendingWidgetRoutePayload = payload
        }
    }

    private fun extractWidgetRoutePayload(intent: Intent?): Map<String, Any>? {
        if (intent == null) return null
        val extraRoute = intent.getStringExtra(HaruchipWidgetKeys.EXTRA_HARUCHIP_ROUTE)
        val uri = intent.data
        val isStudioRoute = extraRoute == HaruchipWidgetKeys.ROUTE_WIDGET_STUDIO ||
            (uri != null && uri.scheme == "haruchip" && uri.host == "widget-studio")
        if (!isStudioRoute) return null

        val map = mutableMapOf<String, Any>("route" to HaruchipWidgetKeys.ROUTE_WIDGET_STUDIO)
        val extraWidgetId = intent.getIntExtra(
            HaruchipWidgetKeys.EXTRA_WIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        )
        val uriWidgetId = uri?.getQueryParameter("appWidgetId")?.toIntOrNull()
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        val widgetId = if (extraWidgetId > 0) extraWidgetId else uriWidgetId
        if (HaruchipWidgetSupport.isOwnedWidgetId(this, widgetId)) {
            map["appWidgetId"] = widgetId
        }
        val sizeKey = intent.getStringExtra(HaruchipWidgetKeys.EXTRA_WIDGET_SIZE_KEY)
            ?.trim()?.ifBlank { null }
            ?: uri?.getQueryParameter("sizeKey")?.trim()?.ifBlank { null }
        if (sizeKey != null) {
            map["sizeKey"] = HaruchipWidgetKeys.normalizeSizeKey(sizeKey)
        }
        return map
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
                        val payload = pendingWidgetRoutePayload
                        pendingWidgetRoutePayload = null
                        result.success(payload)
                    }
                    "clearWidgetStyleOverride" -> {
                        try {
                            val widgetId = call.argument<Int>("appWidgetId")
                                ?: AppWidgetManager.INVALID_APPWIDGET_ID
                            if (HaruchipWidgetSupport.isOwnedWidgetId(this, widgetId)) {
                                val prefs = HomeWidgetPlugin.getData(this)
                                prefs.edit()
                                    .remove(HaruchipWidgetKeys.widgetStylePrefKey(widgetId))
                                    .remove(HaruchipWidgetKeys.widgetPinnedItemPrefKey(widgetId))
                                    .remove(HaruchipWidgetKeys.widgetMyEventsOnlyPrefKey(widgetId))
                                    .commit()
                                result.success(true)
                            } else {
                                result.success(false)
                            }
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }
                    "clearAllWidgetInstanceData" -> {
                        try {
                            val prefs = HomeWidgetPlugin.getData(this)
                            val editor = prefs.edit()
                            for (key in prefs.all.keys) {
                                if (key.startsWith("widget_instance_") ||
                                    key.startsWith("haruchip_widget_") ||
                                    key.startsWith("widget_style_config_") ||
                                    key.startsWith("pinned_dday_payload_")
                                ) {
                                    editor.remove(key)
                                }
                            }
                            editor.commit()
                            HaruchipWidgetSupport.refreshAllInstalledWidgets(this)
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
                        }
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
