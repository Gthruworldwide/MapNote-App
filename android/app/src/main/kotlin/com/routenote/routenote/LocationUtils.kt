package com.routenote.routenote

import android.content.Context
import android.location.LocationManager
import android.os.Build

/** Small helper around the OS location-services enabled state. */
object LocationUtils {
    /**
     * Whether location services are currently enabled (the master GPS/location
     * toggle, including the Android quick-settings tile).
     */
    fun isLocationEnabled(context: Context): Boolean {
        val manager = context.applicationContext
            .getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            ?: return false
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                manager.isLocationEnabled
            } else {
                manager.isProviderEnabled(LocationManager.GPS_PROVIDER) ||
                    manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
            }
        } catch (error: Exception) {
            false
        }
    }
}
