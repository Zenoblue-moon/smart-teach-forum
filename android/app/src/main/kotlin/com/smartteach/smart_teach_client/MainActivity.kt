package com.smartteach.smart_teach_client

import android.content.ContentValues
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.webkit.CookieManager
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val cookieChannelName = "smart_teach/cookies"
    private val predictiveBackChannelName = "smart_teach/predictive_back"
    private val saveImageChannelName = "smart_teach/save_image"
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

        // 图片保存到系统相册（MediaStore，Android 10+ 无需存储权限）。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, saveImageChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val filename = call.argument<String>("filename") ?: "image.jpg"
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("NO_BYTES", "empty image", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val uri = saveToGallery(bytes, filename)
                            result.success(uri != null)
                        } catch (e: Exception) {
                            result.error("SAVE_FAILED", e.message, null)
                        }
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

    /** 通过 MediaStore 把图片写入系统相册（Pictures/智教联盟）。 */
    private fun saveToGallery(bytes: ByteArray, filename: String): Uri? {
        val resolver = contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, filename)
            put(MediaStore.Images.Media.MIME_TYPE, mimeFor(filename))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/智教联盟")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
        }
        val collection: Uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else {
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        }
        val uri = resolver.insert(collection, values) ?: return null
        resolver.openOutputStream(uri)?.use { it.write(bytes) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        }
        return uri
    }

    private fun mimeFor(filename: String): String {
        val lower = filename.lowercase()
        return when {
            lower.endsWith(".png") -> "image/png"
            lower.endsWith(".gif") -> "image/gif"
            lower.endsWith(".webp") -> "image/webp"
            lower.endsWith(".bmp") -> "image/bmp"
            else -> "image/jpeg"
        }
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
