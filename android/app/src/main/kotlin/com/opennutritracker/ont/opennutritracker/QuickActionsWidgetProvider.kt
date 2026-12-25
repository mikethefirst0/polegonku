package com.opennutritracker.ont.opennutritracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent

/**
 * The quick-actions home-screen widget: two buttons that open the app
 * straight into "take a meal photo" or "log today's weight".
 *
 * It shows no data, so it needs no snapshot and no periodic update. Each
 * button launches [MainActivity] through the `home_widget` plugin's launch
 * intent with a `polegonku://` URI; the Dart side (`quick_flows.dart`)
 * maps the URI to the flow. The two URIs differ in their data, so the two
 * pending intents stay distinct even though they share a request code.
 */
class QuickActionsWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.quick_actions_widget)
            views.setOnClickPendingIntent(
                R.id.quick_actions_photo,
                HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse(PHOTO_URI),
                ),
            )
            views.setOnClickPendingIntent(
                R.id.quick_actions_weight,
                HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse(WEIGHT_URI),
                ),
            )
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private companion object {
        /** Kept in step with `quickActionScheme` and friends in
         * lib/features/lazy/quick_flows.dart. */
        const val PHOTO_URI = "polegonku://photo"
        const val WEIGHT_URI = "polegonku://weight"
    }
}