package com.papyjarvis.papyjarvis

import android.content.Context
import android.graphics.Color
import android.webkit.JavascriptInterface
import android.webkit.WebView
import android.webkit.WebViewClient
import android.view.View
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.json.JSONObject

/** Factory for the local three.js avatar WebView embedded in the Flutter HUD. */
class PapyAvatarPlatformViewFactory(
    private val messenger: BinaryMessenger
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        return PapyAvatarPlatformView(context, messenger, viewId)
    }
}

private class PapyAvatarPlatformView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int
) : PlatformView {
    private val channel = MethodChannel(messenger, "com.papyjarvis/avatar/$viewId")
    private val pendingScripts = mutableListOf<String>()
    private var pageReady = false
    private val webView = WebView(context)

    init {
        webView.setBackgroundColor(Color.TRANSPARENT)
        webView.isVerticalScrollBarEnabled = false
        webView.isHorizontalScrollBarEnabled = false
        webView.overScrollMode = View.OVER_SCROLL_NEVER
        webView.settings.javaScriptEnabled = true
        webView.settings.domStorageEnabled = false
        webView.settings.allowFileAccess = true
        webView.settings.allowContentAccess = false
        webView.settings.allowFileAccessFromFileURLs = false
        webView.settings.allowUniversalAccessFromFileURLs = false
        webView.addJavascriptInterface(object {
            @JavascriptInterface
            fun postMessage(message: String) {
                if (message == "ready") {
                    webView.post {
                        pageReady = true
                        pendingScripts.toList().forEach(::evaluate)
                        pendingScripts.clear()
                    }
                }
            }
        }, "PapyAvatar")
        webView.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean {
                // The avatar is bundled and must never navigate to arbitrary content.
                return !url.startsWith(AVATAR_URL)
            }
        }
        webView.loadUrl(AVATAR_URL)
        channel.setMethodCallHandler { call, result ->
            val script = when (call.method) {
                "setPhase" -> {
                    val phase = call.argument<String>("phase")
                    if (phase == null) null else "window.PJ&&window.PJ.setPhase(${JSONObject.quote(phase)});"
                }
                "setColor" -> {
                    val color = call.argument<String>("color")
                    if (color == null) null else "window.PJ&&window.PJ.setColor(${JSONObject.quote(color)});"
                }
                "setTilt" -> {
                    val x = call.argument<Number>("x")?.toDouble()
                    val y = call.argument<Number>("y")?.toDouble()
                    if (x == null || y == null || !x.isFinite() || !y.isFinite()) null
                    else "window.PJ&&window.PJ.setTilt($x,$y);"
                }
                else -> null
            }
            if (script == null) {
                result.notImplemented()
            } else {
                if (pageReady) evaluate(script) else pendingScripts.add(script)
                result.success(true)
            }
        }
    }

    private fun evaluate(script: String) {
        webView.evaluateJavascript(script, null)
    }

    override fun getView(): View = webView

    override fun dispose() {
        channel.setMethodCallHandler(null)
        pendingScripts.clear()
        pageReady = false
        webView.stopLoading()
        webView.removeJavascriptInterface("PapyAvatar")
        webView.destroy()
    }

    private companion object {
        const val AVATAR_URL = "file:///android_asset/flutter_assets/assets/avatar/index.html"
    }
}
