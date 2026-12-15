package com.routenote.routenote

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.content.ContextCompat

/**
 * Shared, defensive entry point for starting [LocationTrackingService].
 *
 * Android 12+ rejects foreground-service starts from background contexts (boot
 * receiver, provider-change broadcast) with
 * `ForegroundServiceStartNotAllowedException`; a revoked location permission
 * refuses the `location` FGS type as well. Every caller treats the start as
 * best-effort and never crashes: returning `false` simply means the system
 * did not allow the promotion this time.
 */
object TrackingServiceStarter {
    /** Starts [LocationTrackingService] when foreground location is granted. */
    fun startIfPermitted(context: Context): Boolean {
        val app = context.applicationContext
        if (!hasForegroundLocationPermission(app)) return false
        return try {
            ContextCompat.startForegroundService(
                app,
                Intent(app, LocationTrackingService::class.java),
            )
            true
        } catch (error: Exception) {
            // ForegroundServiceStartNotAllowedException / SecurityException /
            // missing service metadata: leave the start to a later attempt.
            false
        }
    }

    /** True when fine or coarse location is granted to the app. */
    fun hasForegroundLocationPermission(context: Context): Boolean {
        val fine = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        if (fine) return true
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
    }
}
