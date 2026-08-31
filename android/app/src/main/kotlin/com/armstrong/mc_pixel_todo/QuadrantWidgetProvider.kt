package com.armstrong.mc_pixel_todo

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import org.json.JSONObject

/**
 * 四象限桌面小组件：统计各象限未完成任务数。
 *
 * 数据来源：Flutter 侧 shared_preferences 插件写入的
 * FlutterSharedPreferences 文件，key 为 flutter.mc_pixel_todo_db_v1，
 * 内容为应用导出 JSON（tasks[].status: 0=进行中 1=已完成，
 * colorIndex: 0红I/1黄II/2蓝III/3绿IV）。
 */
class QuadrantWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        if (appWidgetIds.isEmpty()) return
        val views = buildViews(context)
        appWidgetManager.updateAppWidget(appWidgetIds, views)
    }

    companion object {

        /** 应用前后台切换时由 MainActivity 调用，及时刷新数据 */
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, QuadrantWidgetProvider::class.java)
            )
            if (ids.isEmpty()) return
            val views = buildViews(context)
            manager.updateAppWidget(ids, views)
        }

        /** 统计 4 个象限的未完成任务数（每日任务今日已打卡的不计） */
        private fun readQuadrantCounts(context: Context): IntArray {
            val counts = IntArray(4)
            try {
                val prefs = context.getSharedPreferences(
                    "FlutterSharedPreferences", Context.MODE_PRIVATE
                )
                val raw = prefs.getString("flutter.mc_pixel_todo_db_v1", null)
                    ?: return counts
                val tasks = JSONObject(raw)
                    .getJSONObject("data")
                    .getJSONArray("tasks")
                // 今日日期键（yyyy-MM-dd，本地时区），与 Flutter 侧 TaskItem.dayKey 一致
                val cal = java.util.Calendar.getInstance()
                val today = "%04d-%02d-%02d".format(
                    cal.get(java.util.Calendar.YEAR),
                    cal.get(java.util.Calendar.MONTH) + 1,
                    cal.get(java.util.Calendar.DAY_OF_MONTH)
                )
                for (i in 0 until tasks.length()) {
                    val task = tasks.getJSONObject(i)
                    if (task.optInt("status", 0) != 0) continue // 跳过已完成
                    // 每日打卡任务：今日已打卡则跳过（无记录 = 未打卡，正常计数）
                    if (task.optInt("isDaily", 0) == 1) {
                        val dates = task.optJSONArray("checkinDates")
                        if (dates != null) {
                            var checkedToday = false
                            for (d in 0 until dates.length()) {
                                if (dates.optString(d) == today) {
                                    checkedToday = true
                                    break
                                }
                            }
                            if (checkedToday) continue
                        }
                    }
                    val quadrant = task.optInt("colorIndex", 0).coerceIn(0, 3)
                    counts[quadrant]++
                }
            } catch (_: Exception) {
                // 数据缺失/损坏时保持全 0
            }
            return counts
        }

        private fun buildViews(context: Context): RemoteViews {
            val counts = readQuadrantCounts(context)
            val views = RemoteViews(context.packageName, R.layout.quadrant_widget)
            views.setTextViewText(R.id.widget_count_q1, counts[0].toString())
            views.setTextViewText(R.id.widget_count_q2, counts[1].toString())
            views.setTextViewText(R.id.widget_count_q3, counts[2].toString())
            views.setTextViewText(R.id.widget_count_q4, counts[3].toString())
            views.setTextViewText(
                R.id.widget_total,
                "共 ${counts.sum()} 项待办"
            )
            // 点击任意处打开应用
            val intent = Intent(context, MainActivity::class.java)
            val pending = PendingIntent.getActivity(
                context, 0, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            return views
        }
    }
}
