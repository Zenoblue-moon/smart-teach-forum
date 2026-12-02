package com.smartteach.smart_teach_client

import android.os.Build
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
    private var flutterEngine: FlutterEngine? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        this.flutterEngine = flutterEngine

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
                        applyPredictiveBack()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        // 默认开启：Android 13 上注册 OnBackInvokedCallback，让侧滑返回手势
        // 触发 Flutter 路由 pop（而不是直接关闭 Activity）。
        applyPredictiveBack()
    }

    /**
     * 旧返回路径兜底：当系统回退到 onBackPressed（例如关闭了预测式返回开关，
     * 或系统未走 OnBackInvokedDispatcher）时，统一让 Flutter 处理返回。
     */
    override fun onBackPressed() {
        flutterEngine?.navigationChannel?.popRoute()
    }

    private fun applyPredictiveBack() {
        if (Build.VERSION.SDK_INT < 33) return
        val engine = flutterEngine ?: return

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
