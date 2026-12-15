package com.routenote.routenote

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Restores the background tracking foreground service after a reboot or an
 * app update — but only when the user's mirrored tracking preference is on and
 * foreground location is still granted. Android 12+ may still refuse a
 * background foreground-service start; [TrackingServiceStarter] handles that
 * defensively without crashing the receiver.
 */
class TrackingBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            ACTION_QUICKBOOT_POWERON,
            -> Unit
            else -> return
        }
        val app = context.applicationContext
        if (!TrackingPreferences.isTrackingEnabled(app)) {
            GpsOffMotionMonitor.sync(app)
            LocationOffNotifier.cancel(app)
            return
        }
        TrackingServiceStarter.startIfPermitted(app)
        // If the OS refused the service start (or GPS is off at boot), the
        // movement monitor still reconciles independently.
        GpsOffMotionMonitor.sync(app)
    }

    private companion object {
        /** Some OEMs send this instead of BOOT_COMPLETED on a quick boot. */
        const val ACTION_QUICKBOOT_POWERON =
            "android.intent.action.QUICKBOOT_POWERON"
    }
}
