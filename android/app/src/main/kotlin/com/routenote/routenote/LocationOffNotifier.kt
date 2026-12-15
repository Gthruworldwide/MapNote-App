package com.routenote.routenote

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Rate-limited prompt shown when sustained movement is detected while Android
 * location services are switched off.
 *
 * Tapping the notification opens the system location settings
 * (`Settings.ACTION_LOCATION_SOURCE_SETTINGS`), where the user can turn GPS
 * back on. Notifications are limited to one per [MIN_NOTIFICATION_INTERVAL_MS]
 * per device so a long walk/drive never spams the notification shade.
 */
object LocationOffNotifier {
    private const val CHANNEL_ID = "mapnote_location_off"
    private const val NOTIFICATION_ID = 43012
    private const val STATE_PREFS_NAME = "mapnote_tracking_state"
    private const val KEY_LAST_NOTIFIED_AT = "location_off_last_notified_at"

    /** Minimum delay between two GPS-off movement notifications. */
    const val MIN_NOTIFICATION_INTERVAL_MS = 10 * 60 * 1000L

    /**
     * Posts the reminder when movement was detected, tracking is enabled and
     * location is still off. Returns whether a notification was posted.
     */
    @Synchronized
    fun notifyIfMovementDetected(context: Context): Boolean {
        val app = context.applicationContext
        if (!TrackingPreferences.isTrackingEnabled(app)) return false
        if (LocationUtils.isLocationEnabled(app)) return false
        if (!canPostNotifications(app)) return false

        val state = app.getSharedPreferences(
            STATE_PREFS_NAME,
            Context.MODE_PRIVATE,
        )
        val now = System.currentTimeMillis()
        val last = state.getLong(KEY_LAST_NOTIFIED_AT, 0L)
        if (last > 0L && now >= last &&
            now - last < MIN_NOTIFICATION_INTERVAL_MS
        ) {
            return false
        }

        return try {
            ensureNotificationChannel(app)
            val manager: NotificationManager =
                app.getSystemService(NotificationManager::class.java)
                    ?: return false
            val settingsIntent = Intent(
                Settings.ACTION_LOCATION_SOURCE_SETTINGS,
            ).apply {
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP,
                )
            }
            val contentIntent = PendingIntent.getActivity(
                app,
                0,
                settingsIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or
                    PendingIntent.FLAG_IMMUTABLE,
            )
            val notification = NotificationCompat.Builder(app, CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(
                    app.getString(R.string.location_off_notification_title),
                )
                .setContentText(
                    app.getString(R.string.location_off_notification_text),
                )
                .setContentIntent(contentIntent)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .setLocalOnly(true)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .build()
            manager.notify(NOTIFICATION_ID, notification)
            state.edit().putLong(KEY_LAST_NOTIFIED_AT, now).apply()
            true
        } catch (error: Exception) {
            // A disabled channel / revoked notification permission must never
            // crash the sensor callback or foreground service.
            false
        }
    }

    /** Removes the reminder once location is enabled again or tracking stops. */
    fun cancel(context: Context) {
        try {
            context.applicationContext
                .getSystemService(NotificationManager::class.java)
                ?.cancel(NOTIFICATION_ID)
        } catch (error: Exception) {
            // Best-effort cleanup.
        }
    }

    private fun canPostNotifications(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        val manager = context.getSystemService(NotificationManager::class.java)
            ?: return false
        return manager.areNotificationsEnabled()
    }

    private fun ensureNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java)
            ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            context.getString(R.string.location_off_notification_channel_name),
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = context.getString(
                R.string.location_off_notification_channel_description,
            )
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }
}
