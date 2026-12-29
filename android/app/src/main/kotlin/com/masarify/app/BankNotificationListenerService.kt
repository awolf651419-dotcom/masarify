package com.masarify.app

import android.app.Notification
import android.content.Context
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.util.Locale

/**
 * Local-only Android NotificationListenerService that captures financial
 * notifications from Egyptian banks, InstaPay, Vodafone Cash, and SMS apps
 * into a bounded SharedPreferences queue for review inside Masarify.
 *
 * Non-financial notifications (private chats, social apps, OTP codes) are
 * ignored before storage.
 */
class BankNotificationListenerService : NotificationListenerService() {
    companion object {
        private const val PREFS_NAME = "masarify_notif_capture_prefs"
        private const val KEY_ENABLED = "capture_enabled"
        private const val KEY_QUEUE = "pending_queue"
        private const val KEY_FINGERPRINTS = "recent_fingerprints"
        private const val MAX_QUEUE_SIZE = 100
        private const val MAX_FINGERPRINTS = 100

        private val lock = Any()

        @Volatile
        var liveCallback: (() -> Unit)? = null

        private val knownFinancialPackageHints = listOf(
            "instapay",
            "vodafone",
            "etisalat",
            "orange",
            "wepay",
            "fawry",
            "nbe",
            "ahly",
            "banquemisr",
            "bm.",
            "cib",
            "qnb",
            "alexbank",
            "hsbc",
            "aaib",
            "bdc",
            "telda",
            "valu",
            "klivvr",
            "thndr",
        )

        private val financialSenderHints = listOf(
            "instapay",
            "إنستاباي",
            "انستاباي",
            "انستا باي",
            "vodafone",
            "vf-cash",
            "vfcash",
            "فودافون",
            "etisalat",
            "اتصالات",
            "orange",
            "أورنج",
            "اورنج",
            "we pay",
            "وي باي",
            "nbe",
            "alahly",
            "al ahly",
            "الأهلي",
            "الاهلي",
            "banquemisr",
            "banque misr",
            "بنك مصر",
            "بنك القاهرة",
            "بنك القاهره",
            "cib",
            "qnb",
            "alexbank",
            "hsbc",
            "aaib",
            "fawry",
            "فوري",
            "telda",
            "تيلدا",
            "valu",
            "فاليو",
            "bank",
            "بنك",
        )

        private val transactionKeywords = listOf(
            "تم خصم",
            "خصم",
            "تم دفع",
            "دفع",
            "سداد",
            "شراء",
            "سحب",
            "تم تحويل",
            "حولت",
            "تم استلام",
            "استلام",
            "استلمت",
            "تم إيداع",
            "إيداع",
            "ايداع",
            "استرداد",
            "كاش باك",
            "debited",
            "credited",
            "purchase",
            "purchased",
            "paid",
            "payment",
            "withdrawn",
            "deposited",
            "received",
            "transferred",
            "sent",
            "refund",
            "cashback",
            "egp",
            "ج.م",
            "جنيه",
        )

        private val otpHints = listOf(
            "otp",
            "one-time",
            "one time password",
            "verification code",
            "security code",
            "كود التحقق",
            "رمز التحقق",
            "الرقم السري المتغير",
            "كود التأكيد",
            "رمز التأكيد",
        )

        private val currencyPattern = Regex(
            """(?i)(egp|le|l\.e\.?|usd|eur|sar|aed|ج\.?\s*م\.?|جنيه)""",
        )

        private val digitPattern = Regex("""[\d٠-٩]""")

        fun isListenerGranted(context: Context): Boolean {
            return try {
                val flat = Settings.Secure.getString(
                    context.contentResolver,
                    "enabled_notification_listeners",
                ) ?: return false
                flat.split(":").any { component ->
                    component.startsWith("${context.packageName}/") ||
                        component.contains(context.packageName)
                }
            } catch (_: Exception) {
                false
            }
        }

        fun isCaptureEnabled(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return prefs.getBoolean(KEY_ENABLED, false)
        }

        fun setCaptureEnabled(context: Context, enabled: Boolean) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().putBoolean(KEY_ENABLED, enabled).apply()
        }

        fun drainPendingQueue(context: Context): List<Map<String, Any>> {
            synchronized(lock) {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_QUEUE, null) ?: return emptyList()
                val results = mutableListOf<Map<String, Any>>()
                try {
                    val arr = JSONArray(raw)
                    for (i in 0 until arr.length()) {
                        val obj = arr.optJSONObject(i) ?: continue
                        results.add(
                            mapOf(
                                "id" to obj.optString("id", ""),
                                "packageName" to obj.optString("packageName", ""),
                                "appLabel" to obj.optString("appLabel", ""),
                                "title" to obj.optString("title", ""),
                                "body" to obj.optString("body", ""),
                                "timestampMs" to obj.optLong("timestampMs", 0L),
                            ),
                        )
                    }
                } catch (_: Exception) {
                    // Reset malformed queue safely.
                }
                prefs.edit().remove(KEY_QUEUE).apply()
                return results
            }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val ctx = applicationContext
        if (!isCaptureEnabled(ctx)) return
        if (sbn.packageName == ctx.packageName) return

        val notification = sbn.notification ?: return
        val flags = notification.flags
        if ((flags and Notification.FLAG_ONGOING_EVENT) != 0 ||
            (flags and Notification.FLAG_GROUP_SUMMARY) != 0
        ) {
            return
        }

        val extras = notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
        val normalText = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim().orEmpty()

        val body = when {
            bigText.isNotEmpty() -> bigText
            normalText.isNotEmpty() -> normalText
            else -> subText
        }

        if (title.isEmpty() && body.isEmpty()) return

        val pkg = sbn.packageName.orEmpty()
        val appLabel = resolveAppLabel(pkg)
        if (!looksLikeFinancialNotification(pkg, appLabel, title, body)) {
            return
        }

        val timestampMs = if (sbn.postTime > 0L) sbn.postTime else System.currentTimeMillis()
        val fingerprint = computeFingerprint(pkg, title, body, timestampMs)

        val enqueued = enqueueIfNew(ctx, fingerprint, pkg, appLabel, title, body, timestampMs)
        if (enqueued) {
            liveCallback?.invoke()
        }
    }

    private fun resolveAppLabel(packageName: String): String {
        return try {
            val info = packageManager.getApplicationInfo(packageName, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (_: Exception) {
            packageName
        }
    }

    private fun looksLikeFinancialNotification(
        packageName: String,
        appLabel: String,
        title: String,
        body: String,
    ): Boolean {
        val pkgLower = packageName.lowercase(Locale.ROOT)
        val combinedLower = "$appLabel $title $body".lowercase(Locale.ROOT)

        if (!digitPattern.containsMatchIn(combinedLower)) return false

        val hasOtp = otpHints.any { combinedLower.contains(it) }
        val hasCurrency = currencyPattern.containsMatchIn(combinedLower)
        if (hasOtp && !hasCurrency) return false

        val isKnownPkg = knownFinancialPackageHints.any { pkgLower.contains(it) }
        val hasSenderHint = financialSenderHints.any { combinedLower.contains(it) }
        val hasTxKeyword = transactionKeywords.any { combinedLower.contains(it) }

        if (isKnownPkg && hasTxKeyword) return true
        return hasSenderHint && hasTxKeyword
    }

    private fun computeFingerprint(
        packageName: String,
        title: String,
        body: String,
        timestampMs: Long,
    ): String {
        val bucket = timestampMs / 60_000L
        val raw = "$packageName|$bucket|${title.lowercase(Locale.ROOT)}|${body.take(100).lowercase(Locale.ROOT)}"
        val digest = MessageDigest.getInstance("SHA-256").digest(raw.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }.take(24)
    }

    private fun enqueueIfNew(
        context: Context,
        fingerprint: String,
        packageName: String,
        appLabel: String,
        title: String,
        body: String,
        timestampMs: Long,
    ): Boolean {
        synchronized(lock) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val fpArray = try {
                JSONArray(prefs.getString(KEY_FINGERPRINTS, "[]"))
            } catch (_: Exception) {
                JSONArray()
            }

            for (i in 0 until fpArray.length()) {
                if (fpArray.optString(i) == fingerprint) {
                    return false
                }
            }

            val updatedFps = JSONArray()
            val fpStart = maxOf(0, fpArray.length() - (MAX_FINGERPRINTS - 1))
            for (i in fpStart until fpArray.length()) {
                updatedFps.put(fpArray.optString(i))
            }
            updatedFps.put(fingerprint)

            val queue = try {
                JSONArray(prefs.getString(KEY_QUEUE, "[]"))
            } catch (_: Exception) {
                JSONArray()
            }
            val updatedQueue = JSONArray()
            val qStart = maxOf(0, queue.length() - (MAX_QUEUE_SIZE - 1))
            for (i in qStart until queue.length()) {
                updatedQueue.put(queue.optJSONObject(i))
            }
            updatedQueue.put(
                JSONObject().apply {
                    put("id", fingerprint)
                    put("packageName", packageName)
                    put("appLabel", appLabel)
                    put("title", title)
                    put("body", body)
                    put("timestampMs", timestampMs)
                },
            )

            prefs.edit()
                .putString(KEY_FINGERPRINTS, updatedFps.toString())
                .putString(KEY_QUEUE, updatedQueue.toString())
                .apply()
            return true
        }
    }
}
