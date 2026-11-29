package com.smartteach.smart_teach_client

import android.os.Build
import android.os.Bundle
import android.webkit.CookieManager
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val cookieChannelName = "smart_teach/cookies"
    private val predictiveBackChannelName = "smart_teach/predictive_back"
    private var predictiveBackCallback: OnBackInvokedCallback? = null
    private var predictiveBackEnabled = true

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, cookieChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCookies" -> {
                        val url = call.argument<String>("url") ?: ""
                        // 强制同步 WebView 刚写入的 Cookie，再读取（含 HttpOnly 的 flarum_session）
                        val manager = CookieManager.getInstance()
                        manager.flush()
                        val cookies = manager.getCookie(url) ?: ""
                        result.success(cookies)
                    }
                    "clearCookies" -> {
                        CookieManager.getInstance().removeAllCookies(null)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, predictiveBackChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setPredictiveBack" -> {
                        predictiveBackEnabled = call.argument<Boolean>("enabled") ?: true
                        applyPredictiveBack(flutterEngine)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        // 默认开启：Android 13 上必须注册 OnBackInvokedCallback，
        // 否则系统返回手势会直接关闭 Activity 而不是返回上一页。
        applyPredictiveBack(flutterEngine)
    }

    private fun applyPredictiveBack(engine: FlutterEngine) {
        if (Build.VERSION.SDK_INT < 33) return
        if (predictiveBackEnabled) {
            if (predictiveBackCallback == null) {
                val callback = OnBackInvokedCallback {
                    engine.navigationChannel.popRoute()
                }
                predictiveBackCallback = callback
                onBackInvokedDispatcher.registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT,
                    callback
                )
            }
        } else {
            predictiveBackCallback?.let {
                onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it)
                predictiveBackCallback = null
            }
        }
    }
}
