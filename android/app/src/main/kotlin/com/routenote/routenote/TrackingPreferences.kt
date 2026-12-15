package com.routenote.routenote

import android.content.Context

/**
 * Native mirror of the user's tracking toggles.
 *
 * The Dart settings live in Hive (`gps_tracking_enabled` and
 * `enable_auto_motion` in `SettingsRepository`), which native receivers cannot
 * read once the Flutter engine is not running. [MainActivity] mirrors both
 * values through the tracking channel whenever a toggle changes (and on app
 * launch), so boot/package-replaced and location-provider broadcasts can check
 * whether the user has tracking enabled without starting Dart.
 *
 * Defaults match [SettingsRepository]: daily GPS tracking defaults to off and
 * AutoMotion defaults to on. The app syncs both explicitly on launch, so an
 * opt-out always reaches native storage.
 */
object TrackingPreferences {
    private const val PREFS_NAME = "mapnote_tracking_prefs"
    private const val KEY_GPS_TRACKING_ENABLED = "gps_tracking_enabled"
    private const val KEY_AUTO_MOTION_ENABLED = "enable_auto_motion"

    /** Persists both tracking toggles from Dart. */
    fun sync(
        context: Context,
        gpsTrackingEnabled: Boolean,
        autoMotionEnabled: Boolean,
    ) {
        preferences(context)
            .edit()
            .putBoolean(KEY_GPS_TRACKING_ENABLED, gpsTrackingEnabled)
            .putBoolean(KEY_AUTO_MOTION_ENABLED, autoMotionEnabled)
            .apply()
    }

    /** Whether the daily GPS tracker switch is on. Defaults to off. */
    fun isGpsTrackingEnabled(context: Context): Boolean =
        preferences(context).getBoolean(KEY_GPS_TRACKING_ENABLED, false)

    /** Whether AutoMotion is on. Defaults to on, matching Dart. */
    fun isAutoMotionEnabled(context: Context): Boolean =
        preferences(context).getBoolean(KEY_AUTO_MOTION_ENABLED, true)

    /**
     * Whether the merged "Smart AutoMotion" tracking preference is on.
     *
     * Settings exposes one merged toggle backed by the two Hive flags
     * (`autoMotionEnabled || gpsEnabled`), so native checks the same union.
     */
    fun isTrackingEnabled(context: Context): Boolean =
        isGpsTrackingEnabled(context) || isAutoMotionEnabled(context)

    private fun preferences(context: Context) =
        context.applicationContext.getSharedPreferences(
            PREFS_NAME,
            Context.MODE_PRIVATE,
        )
}
