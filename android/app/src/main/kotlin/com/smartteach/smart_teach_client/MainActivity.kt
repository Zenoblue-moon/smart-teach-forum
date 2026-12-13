package com.smartteach.smart_teach_client

import android.content.ContentValues
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebSettings
import android.webkit.WebView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val cookieChannelName = "smart_teach/cookies"
    private val saveImageChannelName = "smart_teach/save_image"
    private val webViewChannelName = "smart_teach/webview"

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

        // 正文里的内嵌播放器：网易云音频是 http 直链，播放页却是 https，
        // WebView 默认会把这种混合内容直接拦掉（表现为「点了没声音」）。
        // webview_flutter 2.0.4 没有暴露 mixedContentMode，这里用原生通道放开。
        //
        // 顺带处理 WebView 自身底色：同一个版本没有 setBackgroundColor，
        // 默认白底在深色模式下会先闪一块白，这里按 App 主题色一起设掉。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, webViewChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "allowMixedContent" -> {
                        val color = call.argument<Number>("backgroundColor")?.toInt()
                        relaxWebViews(window?.decorView, color)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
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

    /** 递归找到页面上所有 WebView，放开混合内容与媒体自动播放限制。 */
    private fun relaxWebViews(view: View?, color: Int?) {
        if (view == null) return
        if (view is WebView) {
            val settings = view.settings
            settings.mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
            settings.mediaPlaybackRequiresUserGesture = false
            if (color != null) view.setBackgroundColor(color)
            return
        }
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                relaxWebViews(view.getChildAt(i), color)
            }
        }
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
}
