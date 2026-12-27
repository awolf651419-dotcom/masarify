package com.masarify.app

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.print.PrintAttributes
import android.print.PrintManager
import android.provider.Settings
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATER_CHANNEL = "com.masarify.app/updater"
        private const val SECURITY_CHANNEL = "com.masarify.app/security"
        private const val EXPORT_CHANNEL = "com.masarify.app/export"
        private const val REMINDERS_CHANNEL = "com.masarify.app/reminders"
        private const val NOTIFICATION_PERMISSION_REQUEST = 4201
    }

    private var printWebView: WebView? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, UPDATER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppInfo" -> {
                        try {
                            val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                packageManager.getPackageInfo(
                                    packageName,
                                    PackageManager.PackageInfoFlags.of(0),
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.getPackageInfo(packageName, 0)
                            }
                            val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                pkgInfo.longVersionCode.toInt()
                            } else {
                                @Suppress("DEPRECATION")
                                pkgInfo.versionCode
                            }
                            result.success(
                                mapOf(
                                    "versionName" to (pkgInfo.versionName ?: "1.0.0"),
                                    "versionCode" to versionCode,
                                    "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
                                ),
                            )
                        } catch (e: Exception) {
                            result.error("APP_INFO_ERROR", e.localizedMessage, null)
                        }
                    }

                    "getUpdateCacheDir" -> {
                        try {
                            val updatesDir = File(cacheDir, "updates")
                            if (!updatesDir.exists()) {
                                updatesDir.mkdirs()
                            }
                            result.success(updatesDir.absolutePath)
                        } catch (e: Exception) {
                            result.error("CACHE_DIR_ERROR", e.localizedMessage, null)
                        }
                    }

                    "canRequestPackageInstalls" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }

                    "openUnknownSourcesSettings" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val intent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName"),
                                ).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(intent)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_ERROR", e.localizedMessage, null)
                        }
                    }

                    "installApk" -> {
                        val filePath = call.argument<String>("filePath")
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_PATH", "APK file path is empty", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val apkFile = File(filePath)
                            if (!apkFile.exists()) {
                                result.error("FILE_NOT_FOUND", "APK file does not exist", null)
                                return@setMethodCallHandler
                            }
                            val apkUri = FileProvider.getUriForFile(
                                this,
                                "${applicationContext.packageName}.fileprovider",
                                apkFile,
                            )
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(apkUri, "application/vnd.android.package-archive")
                                addFlags(
                                    Intent.FLAG_ACTIVITY_NEW_TASK or
                                        Intent.FLAG_GRANT_READ_URI_PERMISSION,
                                )
                            }
                            startActivity(installIntent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.localizedMessage, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, SECURITY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canCheckBiometrics" -> {
                        try {
                            val available = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                                val bm = getSystemService(Context.BIOMETRIC_SERVICE) as BiometricManager
                                val status = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                    bm.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_WEAK)
                                } else {
                                    @Suppress("DEPRECATION")
                                    bm.canAuthenticate()
                                }
                                status == BiometricManager.BIOMETRIC_SUCCESS
                            } else {
                                false
                            }
                            result.success(available)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    "authenticateBiometric" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val title = call.argument<String>("title") ?: "فتح تطبيق مصاريفي"
                        val subtitle = call.argument<String>("subtitle") ?: ""
                        val cancelText = call.argument<String>("cancelText") ?: "إلغاء"
                        var answered = false
                        val cancellationSignal = CancellationSignal()
                        try {
                            val prompt = BiometricPrompt.Builder(this)
                                .setTitle(title)
                                .setSubtitle(subtitle)
                                .setNegativeButton(cancelText, mainExecutor) { _, _ ->
                                    if (!answered) {
                                        answered = true
                                        result.success(false)
                                    }
                                }
                                .build()

                            prompt.authenticate(
                                cancellationSignal,
                                mainExecutor,
                                object : BiometricPrompt.AuthenticationCallback() {
                                    override fun onAuthenticationSucceeded(
                                        authResult: BiometricPrompt.AuthenticationResult?,
                                    ) {
                                        if (!answered) {
                                            answered = true
                                            result.success(true)
                                        }
                                    }

                                    override fun onAuthenticationError(
                                        errorCode: Int,
                                        errString: CharSequence?,
                                    ) {
                                        if (!answered) {
                                            answered = true
                                            result.success(false)
                                        }
                                    }

                                    override fun onAuthenticationFailed() {
                                        // System UI shows retry prompt; do not finish prematurely.
                                    }
                                },
                            )
                        } catch (_: Exception) {
                            if (!answered) {
                                answered = true
                                result.success(false)
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, EXPORT_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareTextFile" -> {
                        val rawName = call.argument<String>("fileName") ?: "masarify_report.csv"
                        val safeName = rawName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
                        val mimeType = call.argument<String>("mimeType") ?: "text/csv"
                        val content = call.argument<String>("content") ?: ""
                        try {
                            val exportDir = File(cacheDir, "exports")
                            if (!exportDir.exists()) exportDir.mkdirs()
                            val outFile = File(exportDir, safeName)
                            outFile.writeText(content, Charsets.UTF_8)
                            val uri = FileProvider.getUriForFile(
                                this,
                                "${applicationContext.packageName}.fileprovider",
                                outFile,
                            )
                            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                type = mimeType
                                putExtra(Intent.EXTRA_STREAM, uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            val chooser = Intent.createChooser(shareIntent, "مشاركة التقرير").apply {
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(chooser)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("EXPORT_ERROR", e.localizedMessage, null)
                        }
                    }

                    "printHtmlToPdf" -> {
                        val jobName = call.argument<String>("jobName") ?: "تقرير الرصيد اليومي"
                        val htmlContent = call.argument<String>("htmlContent") ?: ""
                        runOnUiThread {
                            try {
                                printWebView?.destroy()
                                val webView = WebView(this)
                                webView.settings.javaScriptEnabled = false
                                printWebView = webView
                                webView.webViewClient = object : WebViewClient() {
                                    override fun shouldOverrideUrlLoading(
                                        view: WebView?,
                                        request: WebResourceRequest?,
                                    ): Boolean = false

                                    override fun onPageFinished(view: WebView?, url: String?) {
                                        val printManager = getSystemService(Context.PRINT_SERVICE) as PrintManager
                                        val adapter = webView.createPrintDocumentAdapter(jobName)
                                        printManager.print(
                                            jobName,
                                            adapter,
                                            PrintAttributes.Builder().build(),
                                        )
                                    }
                                }
                                webView.loadDataWithBaseURL(
                                    null,
                                    htmlContent,
                                    "text/html",
                                    "UTF-8",
                                    null,
                                )
                                result.success(true)
                            } catch (e: Exception) {
                                printWebView?.destroy()
                                printWebView = null
                                result.error("PDF_ERROR", e.localizedMessage, null)
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, REMINDERS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scheduleDailyReminder" -> {
                        val hour = call.argument<Int>("hour") ?: 21
                        val minute = call.argument<Int>("minute") ?: 0
                        val title = call.argument<String>("title") ?: "تذكير الرصيد اليومي"
                        val body = call.argument<String>("body") ?: "لا تنس تسجيل رصيدك اليومي في مصاريفي"
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                    requestPermissions(
                                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                        NOTIFICATION_PERMISSION_REQUEST,
                                    )
                                }
                            }
                            DailyReminderReceiver.schedule(this, hour, minute, title, body)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("REMINDER_ERROR", e.localizedMessage, null)
                        }
                    }

                    "cancelDailyReminder" -> {
                        try {
                            DailyReminderReceiver.cancel(this)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("REMINDER_ERROR", e.localizedMessage, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        printWebView?.destroy()
        printWebView = null
        super.onDestroy()
    }
}
