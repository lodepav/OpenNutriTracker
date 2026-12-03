package com.opennutritracker.ont.opennutritracker.fork

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import com.opennutritracker.ont.opennutritracker.R
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject
import java.text.NumberFormat
import java.time.LocalDateTime

/**
 * OpenBite's home-screen widget (seam S50): today's energy and the three macros, in the app's
 * macro order (D76), against their goals, as the app's Home last saved them (`lib/fork/widget/macro_widget.dart`). Upstream has an
 * iOS widget only. Shows a prompt to open the app while there is nothing saved, or once upstream's
 * calorie snapshot is cleared (a profile wiped or switched away); after the logical day ends it
 * shows nothing eaten against the same goals until the app is opened again. Under
 * [TALL_MIN_HEIGHT] dp high (one launcher row, as between a clock and a weather widget) it lays
 * the three macros side by side under the energy instead of stacking them.
 */
class MacroWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val figures = read(widgetData)
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            PendingIntent.getActivity(
                context,
                0,
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(
                id,
                views(context, figures, open, appWidgetManager.getAppWidgetOptions(id)),
            )
        }
    }

    /** Before Android 12 the layout is picked here by size, so a resize redraws. */
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), HomeWidgetPlugin.getData(context))
    }

    /** Android 12 on picks between the two layouts itself as the widget is resized. */
    private fun views(
        context: Context,
        figures: JSONObject?,
        open: PendingIntent?,
        options: Bundle?,
    ): RemoteViews {
        val tall = fill(context, R.layout.fork_macro_widget, figures, open, compact = false)
        val wide = fill(context, R.layout.fork_macro_widget_wide, figures, open, compact = true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return RemoteViews(
                // The side-by-side row needs WIDE_MIN_WIDTH; narrower, a short
                // widget gets the stack. shortcut: two by one cuts off Fat; add a
                // narrow one-row layout if it is placed so.
                mapOf(
                    SizeF(100f, 40f) to tall,
                    SizeF(WIDE_MIN_WIDTH.toFloat(), 40f) to wide,
                    SizeF(WIDE_MIN_WIDTH.toFloat(), TALL_MIN_HEIGHT.toFloat()) to
                        fill(context, R.layout.fork_macro_widget, figures, open, compact = false),
                ),
            )
        }
        // Portrait height; unknown (0) keeps the stacked layout.
        val height = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0) ?: 0
        val width = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) ?: 0
        return if (height in 1 until TALL_MIN_HEIGHT && width >= WIDE_MIN_WIDTH) wide else tall
    }

    private fun fill(
        context: Context,
        layout: Int,
        figures: JSONObject?,
        open: PendingIntent?,
        compact: Boolean,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, layout)
        open?.let { views.setOnClickPendingIntent(R.id.fork_widget_root, it) }
        if (figures == null) {
            views.setViewVisibility(R.id.fork_widget_figures, View.GONE)
            views.setViewVisibility(R.id.fork_widget_empty, View.VISIBLE)
        } else {
            views.setViewVisibility(R.id.fork_widget_figures, View.VISIBLE)
            views.setViewVisibility(R.id.fork_widget_empty, View.GONE)
            show(views, R.id.fork_widget_energy, R.id.fork_widget_energy_bar,
                figures.getJSONArray("energy"), figures.getString("energyUnit"), "", false)
            // Each slot takes the macro the app's order puts there (D76), and
            // shows the bar in that macro's colour.
            order(figures).forEachIndexed { index, macro ->
                val slot = SLOTS[index]
                for ((other, bar) in slot.bars) {
                    views.setViewVisibility(bar, if (other == macro) View.VISIBLE else View.GONE)
                }
                val name = NAMES.getValue(macro)
                // Only the wide layout names a macro on a line of its own.
                if (compact) views.setTextViewText(slot.label, name)
                show(views, slot.text, slot.bars.getValue(macro),
                    figures.getJSONArray(macro), "g", "$name ", compact)
            }
        }
        return views
    }

    /**
     * The macros in the order the app lists them; figures saved before the order was (or with a
     * broken one) keep the widget's first order, protein, carbs, fat.
     */
    private fun order(figures: JSONObject): List<String> {
        val saved = figures.optJSONArray("order") ?: return DEFAULT_ORDER
        val order = (0 until saved.length()).map { saved.optString(it) }
        return if (order.sorted() == DEFAULT_ORDER.sorted()) order else DEFAULT_ORDER
    }

    /** The saved figures, eaten zeroed when their day is over; null when there are none. */
    private fun read(data: SharedPreferences): JSONObject? {
        if (data.getString(CALORIE_SNAPSHOT, null) == null) return null
        val json = data.getString(STORAGE_KEY, null) ?: return null
        return try {
            val figures = JSONObject(json)
            val today = LocalDateTime.now()
                .minusMinutes(figures.optLong("offsetMinutes", 0))
                .toLocalDate()
                .toString()
            if (figures.getString("day") != today) {
                for (key in listOf("energy", "protein", "carbs", "fat")) {
                    figures.getJSONArray(key).put(0, 0)
                }
            }
            figures
        } catch (e: Exception) {
            null
        }
    }

    private fun show(
        views: RemoteViews,
        text: Int,
        bar: Int,
        figures: org.json.JSONArray,
        unit: String,
        label: String,
        compact: Boolean,
    ) {
        val eaten = figures.getInt(0)
        val goal = figures.getInt(1)
        val number = NumberFormat.getIntegerInstance()
        // The stack fits two cells wide only with nothing spare: 98/150g.
        val gap = if (!compact && unit == "g") "" else " "
        views.setTextViewText(
            text,
            // The wide layout names each macro on a line of its own.
            "${if (compact) "" else label}${number.format(eaten)}/${number.format(goal)}$gap$unit",
        )
        // Read aloud in words (A5), the same in both layouts.
        views.setContentDescription(
            text,
            "$label${number.format(eaten)} of ${number.format(goal)} ${spoken(unit)}",
        )
        views.setProgressBar(bar, if (goal > 0) goal else 1, eaten.coerceAtMost(goal), false)
    }

    private fun spoken(unit: String) = when (unit) {
        "g" -> "grams"
        "kJ" -> "kilojoules"
        else -> "calories"
    }

    /** A macro row's place: its figure, its name (wide layout only) and one bar per macro. */
    private class Slot(val text: Int, val label: Int, val bars: Map<String, Int>)

    companion object {
        private val DEFAULT_ORDER = listOf("protein", "carbs", "fat")
        private val NAMES = mapOf("protein" to "Protein", "carbs" to "Carbs", "fat" to "Fat")
        private val SLOTS = listOf(
            Slot(R.id.fork_widget_slot1, R.id.fork_widget_slot1_label, mapOf(
                "protein" to R.id.fork_widget_slot1_protein_bar,
                "carbs" to R.id.fork_widget_slot1_carbs_bar,
                "fat" to R.id.fork_widget_slot1_fat_bar,
            )),
            Slot(R.id.fork_widget_slot2, R.id.fork_widget_slot2_label, mapOf(
                "protein" to R.id.fork_widget_slot2_protein_bar,
                "carbs" to R.id.fork_widget_slot2_carbs_bar,
                "fat" to R.id.fork_widget_slot2_fat_bar,
            )),
            Slot(R.id.fork_widget_slot3, R.id.fork_widget_slot3_label, mapOf(
                "protein" to R.id.fork_widget_slot3_protein_bar,
                "carbs" to R.id.fork_widget_slot3_carbs_bar,
                "fat" to R.id.fork_widget_slot3_fat_bar,
            )),
        )

        const val STORAGE_KEY = "openbite_macro_widget"
        const val CALORIE_SNAPSHOT = "ont_calorie_snapshot"

        /** dp: the stacked layout's four lines and bars need this much. */
        const val TALL_MIN_HEIGHT = 150

        /** dp: below this the side-by-side row loses Protein's and Carbs' figures. */
        const val WIDE_MIN_WIDTH = 250
    }
}
