package com.omnistreamai.code

import android.content.Context
import android.view.inputmethod.InputMethodManager
import android.webkit.WebView
import android.view.View
import android.view.ViewGroup
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.webkit.ProxyConfig
import androidx.webkit.ProxyController
import androidx.webkit.WebViewFeature
import io.flutter.embedding.android.FlutterActivity
import android.os.Bundle
import android.view.WindowInsets
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT == Build.VERSION_CODES.S_V2 && Build.DEVICE == "gauguinpro") {
            // Let Android animate the IME surface independently. Relaying every
            // intermediate inset to Flutter stalls presentation on this device.
            val flutterView = findViewById<View>(FLUTTER_VIEW_ID)
            flutterView.setWindowInsetsAnimationCallback(null)
            var imeVisible = false
            flutterView.setOnApplyWindowInsetsListener { view, insets ->
                val visible = insets.isVisible(WindowInsets.Type.ime())
                val justHidden = imeVisible && !visible
                imeVisible = visible
                val applied = view.onApplyWindowInsets(insets)
                if (justHidden) {
                    getSystemService(InputMethodManager::class.java).restartInput(view)
                }
                applied
            }
        }
    }

    private var pendingSave: MethodChannel.Result? = null
    private var pendingSaveFile: File? = null
    private val saveRequestCode = 4301

    @Deprecated("Activity result compatibility")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != saveRequestCode) return
        val result = pendingSave ?: return
        val source = pendingSaveFile
        pendingSave = null
        pendingSaveFile = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null || source == null) {
            result.success(null)
            return
        }
        Thread {
            try {
                val output = contentResolver.openOutputStream(uri)
                    ?: throw java.io.IOException("Cannot open destination")
                output.use { target -> source.inputStream().use { it.copyTo(target) } }
                runOnUiThread { result.success(uri.toString()) }
            } catch (error: Exception) {
                runOnUiThread { result.error("SAVE_FAILED", error.message, null) }
            }
        }.start()
    }

    private val updateChannel = "omni_code/app_update"

    private fun configureWebViewProxy(host: String?, result: MethodChannel.Result) {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)) {
            result.success(false)
            return
        }
        val proxy = ProxyConfig.Builder()
            .addDirect()
            .build()
        ProxyController.getInstance().setProxyOverride(proxy, { command -> command.run() }) {
            result.success(true)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updateChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openDeveloperSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
                            // Settings needs its own task so the pairing dialog can stay
                            // visible while the user types into Omni Code in split screen.
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                                intent.addFlags(Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT)
                            }
                            intent.putExtra(":settings:fragment_args_key", "toggle_adb_wireless")
                            startActivity(intent)
                            result.success(null)
                        } catch (error: android.content.ActivityNotFoundException) {
                            result.error("SETTINGS_UNAVAILABLE", null, null)
                        } catch (error: SecurityException) {
                            result.error("SETTINGS_RESTRICTED", null, null)
                        }
                    }
                    "showDesktopKeyboard" -> {
                        fun findWebView(view: View): WebView? {
                            if (view is WebView) return view
                            if (view is ViewGroup) {
                                for (i in 0 until view.childCount) {
                                    findWebView(view.getChildAt(i))?.let { return it }
                                }
                            }
                            return null
                        }
                        val webView = findWebView(window.decorView)
                        if (webView == null) result.success(false)
                        else {
                            webView.requestFocus()
                            webView.post {
                                val ime = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
                                result.success(ime.showSoftInput(webView, InputMethodManager.SHOW_IMPLICIT))
                            }
                        }
                    }
                    "saveDocument" -> {
                        val path = call.argument<String>("path")
                        val name = call.argument<String>("name")
                        if (pendingSave != null) {
                            result.error("SAVE_BUSY", "A save dialog is already open", null)
                        } else if (path == null || !File(path).isFile) {
                            result.error("FILE_NOT_FOUND", "Download file does not exist", null)
                        } else {
                            pendingSave = result
                            pendingSaveFile = File(path)
                            try {
                                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = call.argument<String>("mime") ?: "application/octet-stream"
                                    putExtra(Intent.EXTRA_TITLE, name ?: File(path).name)
                                }
                                startActivityForResult(intent, saveRequestCode)
                            } catch (error: Exception) {
                                pendingSave = null
                                pendingSaveFile = null
                                result.error("SAVE_FAILED", error.message, null)
                            }
                        }
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "APK path is empty", null)
                            return@setMethodCallHandler
                        }
                        installApk(path, result)
                    }
                    "configureWebViewProxy" -> {
                        val host = call.argument<String>("host")
                        if (host !in setOf("10.0.2.2", "localhost", "127.0.0.1")) {
                            result.success(false)
                        } else if (!WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)) {
                            result.success(false)
                        } else {
                            configureWebViewProxy(host, result)
                        }
                    }
                    "clearWebViewProxy" -> {
                        if (!WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)) {
                            result.success(false)
                        } else {
                            ProxyController.getInstance().clearProxyOverride(
                                { command -> command.run() },
                            ) { result.success(true) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun installApk(path: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                data = Uri.parse("package:$packageName")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.error("INSTALL_PERMISSION_REQUIRED", "请允许 Omni Code 安装未知来源应用后重试", null)
            return
        }

        val file = File(path)
        if (!file.exists()) {
            result.error("FILE_NOT_FOUND", "APK file does not exist", null)
            return
        }
        @Suppress("DEPRECATION")
        val archive = packageManager.getPackageArchiveInfo(file.absolutePath, 0)
        if (archive?.packageName != packageName) {
            result.error("INVALID_UPDATE_PACKAGE", null, null)
            return
        }

        val uri = FileProvider.getUriForFile(
            this,
            "$packageName.update_file_provider",
            file,
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(intent)
        result.success(null)
    }
}
