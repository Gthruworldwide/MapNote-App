package com.routenote.routenote

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.location.LocationManager

/**
 * Reacts to the system location-provider broadcast.
 *
 * When the user turns location back on from the Android quick-settings tile
 * (or Settings) while Smart AutoMotion is enabled, the tracking foreground
 * service is started immediately so tracking can resume. When location is
 * turned off while tracking is enabled, the native movement monitor is armed
 * so sustained walking/driving can prompt the user to re-enable GPS.
 */
class LocationProviderChangedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != LocationManager.PROVIDERS_CHANGED_ACTION) return
        val app = context.applicationContext
        if (!TrackingPreferences.isTrackingEnabled(app)) {
            GpsOffMotionMonitor.sync(app)
            LocationOffNotifier.cancel(app)
            return
        }
        if (LocationUtils.isLocationEnabled(app)) {
            GpsOffMotionMonitor.sync(app)
            LocationOffNotifier.cancel(app)
            TrackingServiceStarter.startIfPermitted(app)
        } else {
            GpsOffMotionMonitor.sync(app)
        }
    }
}
