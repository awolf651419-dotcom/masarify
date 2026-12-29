package com.masarify.app

import android.Manifest
import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.print.PrintAttributes
import android.print.PrintManager
import android.provider.MediaStore
import android.provider.Settings
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.core.content.FileProvider
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATER_CHANNEL = "com.masarify.app/updater"
        private const val SECURITY_CHANNEL = "com.masarify.app/security"
        private const val EXPORT_CHANNEL = "com.masarify.app/export"
        private const val REMINDERS_CHANNEL = "com.masarify.app/reminders"
        private const val WIDGET_CHANNEL = "com.masarify.app/widget"
        private const val RECEIPTS_CHANNEL = "com.masarify.app/receipts"
        private const val NOTIFICATIONS_CHANNEL = "com.masarify.app/notifications"
        private const val NOTIFICATION_PERMISSION_REQUEST = 4201
        private const val CAPTURE_RECEIPT_REQUEST = 4301
        private const val PICK_RECEIPT_REQUEST = 4302
        private const val EXTRA_QUICK_ACTION = "masarify_quick_action"
        private const val MAX_RECEIPT_DIMENSION = 1600
    }

    private var printWebView: WebView? = null
    private var widgetChannel: MethodChannel? = null
    private var notificationsChannel: MethodChannel? = null
    private var pendingQuickAction: String? = null
    private var pendingReceiptResult: MethodChannel.Result? = null
    private var pendingCaptureFile: File? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleQuickActionIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleQuickActionIntent(intent)
    }

    private fun handleQuickActionIntent(intent: Intent?) {
        val action = intent?.getStringExtra(EXTRA_QUICK_ACTION) ?: return
        if (action.isBlank()) return
        intent.removeExtra(EXTRA_QUICK_ACTION)
        val channel = widgetChannel
        if (channel != null) {
            runOnUiThread {
                channel.invokeMethod("onQuickAction", action)
            }
        } else {
            pendingQuickAction = action
        }
    }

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

        widgetChannel = MethodChannel(messenger, WIDGET_CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateWidgetSummary" -> {
                        val todayTotal = call.argument<String>("todayTotal") ?: "0"
                        val monthTotal = call.argument<String>("monthTotal") ?: "0"
                        val netBalance = call.argument<String>("netBalance") ?: "0"
                        val currency = call.argument<String>("currency") ?: "ج.م"
                        val privacyMode = call.argument<Boolean>("privacyMode") ?: false
                        try {
                            MasarifyWidgetProvider.saveSummary(
                                this,
                                todayTotal,
                                monthTotal,
                                netBalance,
                                currency,
                                privacyMode,
                            )
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("WIDGET_ERROR", e.localizedMessage, null)
                        }
                    }

                    "consumePendingAction" -> {
                        val action = pendingQuickAction
                        pendingQuickAction = null
                        result.success(action)
                    }

                    "requestPinWidget" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val manager = AppWidgetManager.getInstance(this)
                                if (manager.isRequestPinAppWidgetSupported) {
                                    val component = ComponentName(
                                        this,
                                        MasarifyWidgetProvider::class.java,
                                    )
                                    val requested = manager.requestPinAppWidget(component, null, null)
                                    result.success(requested)
                                } else {
                                    result.success(false)
                                }
                            } else {
                                result.success(false)
                            }
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(messenger, RECEIPTS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "captureReceiptImage" -> {
                        if (pendingReceiptResult != null) {
                            result.error("BUSY", "Receipt operation already in progress", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val dir = File(filesDir, "receipts").apply {
                                if (!exists()) mkdirs()
                            }
                            val file = File(dir, "receipt_${System.currentTimeMillis()}.jpg")
                            val uri = FileProvider.getUriForFile(
                                this,
                                "${applicationContext.packageName}.fileprovider",
                                file,
                            )
                            val captureIntent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                                addFlags(
                                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                        Intent.FLAG_GRANT_READ_URI_PERMISSION,
                                )
                            }
                            if (captureIntent.resolveActivity(packageManager) == null) {
                                result.success(null)
                                return@setMethodCallHandler
                            }
                            pendingCaptureFile = file
                            pendingReceiptResult = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(captureIntent, CAPTURE_RECEIPT_REQUEST)
                        } catch (e: Exception) {
                            pendingCaptureFile = null
                            pendingReceiptResult = null
                            result.error("CAPTURE_ERROR", e.localizedMessage, null)
                        }
                    }

                    "pickReceiptImage" -> {
                        if (pendingReceiptResult != null) {
                            result.error("BUSY", "Receipt operation already in progress", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val pickIntent = Intent(Intent.ACTION_GET_CONTENT).apply {
                                type = "image/*"
                                addCategory(Intent.CATEGORY_OPENABLE)
                            }
                            pendingReceiptResult = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(
                                Intent.createChooser(pickIntent, "اختر صورة الفاتورة"),
                                PICK_RECEIPT_REQUEST,
                            )
                        } catch (e: Exception) {
                            pendingReceiptResult = null
                            result.error("PICK_ERROR", e.localizedMessage, null)
                        }
                    }

                    "recognizeText" -> {
                        val imagePath = call.argument<String>("imagePath")
                        if (imagePath.isNullOrBlank()) {
                            result.success("")
                            return@setMethodCallHandler
                        }
                        val file = File(imagePath)
                        if (!file.exists()) {
                            result.success("")
                            return@setMethodCallHandler
                        }
                        var replied = false
                        try {
                            val image = InputImage.fromFilePath(this, Uri.fromFile(file))
                            val recognizer =
                                TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                            recognizer.process(image)
                                .addOnSuccessListener { visionText ->
                                    if (!replied) {
                                        replied = true
                                        result.success(visionText.text)
                                    }
                                    recognizer.close()
                                }
                                .addOnFailureListener {
                                    if (!replied) {
                                        replied = true
                                        result.success("")
                                    }
                                    recognizer.close()
                                }
                        } catch (_: Exception) {
                            if (!replied) {
                                replied = true
                                result.success("")
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        notificationsChannel = MethodChannel(messenger, NOTIFICATIONS_CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "isListenerPermissionGranted" -> {
                        result.success(BankNotificationListenerService.isListenerGranted(this))
                    }

                    "openListenerSettings" -> {
                        try {
                            val settingsIntent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(settingsIntent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_ERROR", e.localizedMessage, null)
                        }
                    }

                    "setCaptureEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        BankNotificationListenerService.setCaptureEnabled(this, enabled)
                        result.success(true)
                    }

                    "drainPendingNotifications" -> {
                        try {
                            result.success(BankNotificationListenerService.drainPendingQueue(this))
                        } catch (e: Exception) {
                            result.error("DRAIN_ERROR", e.localizedMessage, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
        }
        BankNotificationListenerService.liveCallback = {
            runOnUiThread {
                notificationsChannel?.invokeMethod("onNewNotification", null)
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == CAPTURE_RECEIPT_REQUEST || requestCode == PICK_RECEIPT_REQUEST) {
            val callback = pendingReceiptResult
            pendingReceiptResult = null
            if (callback == null) {
                super.onActivityResult(requestCode, resultCode, data)
                return
            }

            if (resultCode != Activity.RESULT_OK) {
                pendingCaptureFile?.takeIf { it.exists() }?.delete()
                pendingCaptureFile = null
                callback.success(null)
                return
            }

            if (requestCode == CAPTURE_RECEIPT_REQUEST) {
                val captured = pendingCaptureFile
                pendingCaptureFile = null
                if (captured == null || !captured.exists() || captured.length() == 0L) {
                    callback.success(null)
                    return
                }
                Thread {
                    val savedPath = downscaleImageToFile(Uri.fromFile(captured), captured)
                    runOnUiThread { callback.success(savedPath) }
                }.start()
            } else {
                val sourceUri = data?.data
                if (sourceUri == null) {
                    callback.success(null)
                    return
                }
                Thread {
                    val dir = File(filesDir, "receipts").apply {
                        if (!exists()) mkdirs()
                    }
                    val dest = File(dir, "receipt_${System.currentTimeMillis()}.jpg")
                    val savedPath = downscaleImageToFile(sourceUri, dest)
                    runOnUiThread { callback.success(savedPath) }
                }.start()
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun downscaleImageToFile(sourceUri: Uri, destFile: File): String? {
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            contentResolver.openInputStream(sourceUri)?.use { stream ->
                BitmapFactory.decodeStream(stream, null, bounds)
            }
            val origW = bounds.outWidth
            val origH = bounds.outHeight
            if (origW <= 0 || origH <= 0) {
                return if (destFile.exists() && destFile.length() > 0L) {
                    destFile.absolutePath
                } else {
                    null
                }
            }

            var sampleSize = 1
            while (max(origW / sampleSize, origH / sampleSize) > MAX_RECEIPT_DIMENSION) {
                sampleSize *= 2
            }

            val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
            val decoded = contentResolver.openInputStream(sourceUri)?.use { stream ->
                BitmapFactory.decodeStream(stream, null, decodeOpts)
            } ?: return if (destFile.exists()) destFile.absolutePath else null

            val maxSide = max(decoded.width, decoded.height)
            val finalBitmap = if (maxSide > MAX_RECEIPT_DIMENSION) {
                val scale = MAX_RECEIPT_DIMENSION.toFloat() / maxSide.toFloat()
                val newW = max(1, (decoded.width * scale).toInt())
                val newH = max(1, (decoded.height * scale).toInt())
                val scaled = Bitmap.createScaledBitmap(decoded, newW, newH, true)
                if (scaled !== decoded) decoded.recycle()
                scaled
            } else {
                decoded
            }

            val tempOut = File(destFile.parentFile, "${destFile.name}.tmp")
            FileOutputStream(tempOut).use { out ->
                finalBitmap.compress(Bitmap.CompressFormat.JPEG, 85, out)
            }
            finalBitmap.recycle()
            if (destFile.exists()) destFile.delete()
            tempOut.renameTo(destFile)
            destFile.absolutePath
        } catch (_: Exception) {
            if (destFile.exists() && destFile.length() > 0L) destFile.absolutePath else null
        }
    }

    override fun onDestroy() {
        widgetChannel = null
        notificationsChannel = null
        BankNotificationListenerService.liveCallback = null
        pendingReceiptResult = null
        printWebView?.destroy()
        printWebView = null
        super.onDestroy()
    }
}
