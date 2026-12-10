package com.fetchnet

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale

/**
 * Occasion greetings: on each occasion day FetchNet celebrates (Christmas,
 * Durga Puja…), one notification wishing the user, each day's words its own.
 *
 * The app works out the year's wishes (the calendar lives in Dart: see
 * occasion_wishes.dart) and hands them over on every launch. They're kept
 * here, so each one still shows on its day with FetchNet closed: an alarm
 * wakes [OccasionWishReceiver] at the next wish's time, which posts what's
 * due and sets the alarm for the one after. After a reboot, a change of
 * time or time zone, or an app update, the receiver sets it again.
 */
object OccasionNotifier {
    private const val TAG = "FetchNet"
    private const val CHANNEL = "fetchnet_occasions"
    private const val PREFS = "fetchnet_occasion_wishes"
    private const val KEY_WISHES = "wishes"
    private const val KEY_SHOWN = "shown"
    private const val NOTIFICATION_BASE = 3_100_000
    const val ACTION_WISH = "com.fetchnet.OCCASION_WISH"

    private class Wish(val date: String, val title: String, val body: String, val hour: Int, val minute: Int)

    /** Replaces the planned wishes (none: occasion greetings are off). */
    fun plan(context: Context, wishes: List<Map<String, Any?>>) {
        val array = JSONArray()
        for (w in wishes) {
            array.put(
                JSONObject()
                    .put("date", w["date"]?.toString() ?: continue)
                    .put("title", w["title"]?.toString() ?: "")
                    .put("body", w["body"]?.toString() ?: "")
                    .put("hour", (w["hour"] as? Number)?.toInt() ?: 9)
                    .put("minute", (w["minute"] as? Number)?.toInt() ?: 0),
            )
        }
        prefs(context).edit().putString(KEY_WISHES, array.toString()).apply()
        update(context)
    }

    /** Debug builds: shows [wish] now (a previewed occasion day). */
    fun showNow(context: Context, wish: Map<String, Any?>) {
        post(
            context,
            Wish(
                date = wish["date"]?.toString() ?: "preview",
                title = wish["title"]?.toString() ?: "",
                body = wish["body"]?.toString() ?: "",
                hour = 0,
                minute = 0,
            ),
        )
    }

    /**
     * Posts today's wish once its time has come (once only), then sets the
     * alarm for the next one. A wish whose day went by unseen (the phone was
     * off) isn't shown late.
     */
    fun update(context: Context) {
        try {
            val p = prefs(context)
            val now = System.currentTimeMillis()
            val today = dayKey(Calendar.getInstance())
            // Only today's and later days need remembering.
            val shown = p.getStringSet(KEY_SHOWN, emptySet()).orEmpty().filter { it >= today }.toMutableSet()
            var next: Long? = null
            for (w in load(p)) {
                if (w.date < today || w.date in shown) continue
                val at = timeOf(w) ?: continue
                if (w.date == today && at <= now) {
                    post(context, w)
                    shown += w.date
                } else if (at > now && (next == null || at < next)) {
                    next = at
                }
            }
            p.edit().putStringSet(KEY_SHOWN, shown).apply()
            val alarms = context.getSystemService(AlarmManager::class.java) ?: return
            val intent = alarmIntent(context)
            if (next == null) {
                alarms.cancel(intent)
            } else {
                // Inexact (no special permission): Android may hold it back a
                // few minutes to save battery, which a greeting can afford.
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, intent)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Couldn't plan occasion greetings", e)
        }
    }

    private fun load(p: SharedPreferences): List<Wish> {
        val array = runCatching { JSONArray(p.getString(KEY_WISHES, "[]")) }.getOrNull() ?: return emptyList()
        return (0 until array.length()).mapNotNull { i ->
            val o = array.optJSONObject(i) ?: return@mapNotNull null
            Wish(
                date = o.optString("date"),
                title = o.optString("title"),
                body = o.optString("body"),
                hour = o.optInt("hour", 9),
                minute = o.optInt("minute", 0),
            )
        }
    }

    /** When [w] is due, in the phone's own time zone. */
    private fun timeOf(w: Wish): Long? {
        val parts = w.date.split("-").mapNotNull { it.toIntOrNull() }
        if (parts.size != 3) return null
        return Calendar.getInstance().apply {
            clear()
            set(parts[0], parts[1] - 1, parts[2], w.hour, w.minute, 0)
        }.timeInMillis
    }

    private fun dayKey(c: Calendar) = String.format(
        Locale.ROOT, "%04d-%02d-%02d", c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH),
    )

    private fun post(context: Context, w: Wish) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val nm = context.getSystemService(NotificationManager::class.java)
        nm?.createNotificationChannel(
            NotificationChannel(CHANNEL, "Occasion greetings", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "A wish on the festivals and special days FetchNet celebrates"
            },
        )
        val open = (context.packageManager.getLaunchIntentForPackage(context.packageName) ?: Intent())
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_fetchnet)
            .setColor(0xFF6D28D9.toInt())
            .setContentTitle(w.title)
            .setContentText(w.body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(w.body))
            .setCategory(NotificationCompat.CATEGORY_SOCIAL)
            .setAutoCancel(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    context, w.date.hashCode(), open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            .build()
        try {
            NotificationManagerCompat.from(context).notify(NOTIFICATION_BASE + (w.date.hashCode() and 0xFFFF), notification)
        } catch (_: SecurityException) {
            // Notifications turned off: nothing to show.
        }
    }

    private fun alarmIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, OccasionWishReceiver::class.java).setAction(ACTION_WISH),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}

/** The wish alarm, and the system's reboot / time change / app update. */
class OccasionWishReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        OccasionNotifier.update(context)
    }
}
