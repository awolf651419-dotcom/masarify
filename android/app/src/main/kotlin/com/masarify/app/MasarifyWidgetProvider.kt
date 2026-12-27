package com.masarify.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class MasarifyWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {
        private const val PREFS_NAME = "masarify_widget_prefs"
        private const val KEY_TODAY = "today_total"
        private const val KEY_MONTH = "month_total"
        private const val KEY_NET = "net_balance"
        private const val KEY_CURRENCY = "currency"
        private const val KEY_PRIVACY = "privacy_mode"
        const val EXTRA_QUICK_ACTION = "masarify_quick_action"

        fun saveSummary(
            context: Context,
            todayTotal: String,
            monthTotal: String,
            netBalance: String,
            currency: String,
            privacyMode: Boolean,
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit()
                .putString(KEY_TODAY, todayTotal)
                .putString(KEY_MONTH, monthTotal)
                .putString(KEY_NET, netBalance)
                .putString(KEY_CURRENCY, currency)
                .putBoolean(KEY_PRIVACY, privacyMode)
                .apply()
            updateAllWidgets(context)
        }

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, MasarifyWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            for (id in ids) {
                updateAppWidget(context, manager, id)
            }
        }

        private fun buildActionIntent(
            context: Context,
            action: String,
            requestCode: Int,
        ): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                this.action = Intent.ACTION_VIEW
                putExtra(EXTRA_QUICK_ACTION, action)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            return PendingIntent.getActivity(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val privacyMode = prefs.getBoolean(KEY_PRIVACY, false)
            val currency = prefs.getString(KEY_CURRENCY, "ج.م") ?: "ج.م"
            val today = if (privacyMode) "••••" else (prefs.getString(KEY_TODAY, "0 $currency") ?: "0 $currency")
            val month = if (privacyMode) "••••" else (prefs.getString(KEY_MONTH, "0 $currency") ?: "0 $currency")
            val net = if (privacyMode) "••••" else (prefs.getString(KEY_NET, "0 $currency") ?: "0 $currency")

            val views = RemoteViews(context.packageName, R.layout.masarify_app_widget)
            views.setTextViewText(R.id.widget_today_value, today)
            views.setTextViewText(R.id.widget_month_value, month)
            views.setTextViewText(R.id.widget_net_value, net)
            views.setTextViewText(
                R.id.widget_privacy_badge,
                if (privacyMode) "وضع الخصوصية" else "ملخص سريع",
            )

            views.setOnClickPendingIntent(
                R.id.widget_root,
                buildActionIntent(context, "daily_balance", 5100 + appWidgetId),
            )
            views.setOnClickPendingIntent(
                R.id.btn_widget_add_expense,
                buildActionIntent(context, "add_expense", 5200 + appWidgetId),
            )
            views.setOnClickPendingIntent(
                R.id.btn_widget_calc_expense,
                buildActionIntent(context, "add_expense_calc", 5300 + appWidgetId),
            )

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
