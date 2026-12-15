package com.routenote.routenote

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager

/**
 * Owns the movement monitor used to notice sustained walking/driving while
 * Android location services are switched off.
 *
 * Two paths feed the same [MotionClassifierService]:
 *
 *  * while Dart holds `MotionSensorChannel` open (the app/trackers are live),
 *    the channel forwards its accelerometer samples through
 *    [observeChannelSample] and no second native listener is registered;
 *  * while Dart is not subscribed (background service restarted at boot, or
 *    GPS off with trackers unable to open the sensor hub), the monitor owns a
 *    single `TYPE_ACCELEROMETER` registration at [SensorManager.SENSOR_DELAY_UI].
 *
 * When location is enabled again or tracking is switched off, the registration
 * is released immediately and the classifier is reset — nothing is sampled
 * while the reminder cannot fire.
 */
object GpsOffMotionMonitor {
    private val lock = Any()
    private val classifier = MotionClassifierService()
    private var sensorManager: SensorManager? = null
    private var listener: SensorEventListener? = null
    private var channelActive: Boolean = false

    /** Whether this monitor currently owns an accelerometer registration. */
    @Volatile
    var isListening: Boolean = false
        private set

    /** Reconciles the monitor with the current preference and GPS state. */
    fun sync(context: Context) {
        val app = context.applicationContext
        synchronized(lock) {
            if (!shouldMonitor(app)) {
                stopNativeLocked()
                classifier.reset()
                if (LocationUtils.isLocationEnabled(app) ||
                    !TrackingPreferences.isTrackingEnabled(app)
                ) {
                    LocationOffNotifier.cancel(app)
                }
                return
            }
            if (channelActive) {
                stopNativeLocked()
                return
            }
            startNativeLocked(app)
        }
    }

    /** Dart opened the motion channel; its samples will feed the classifier. */
    fun onChannelStarted() {
        synchronized(lock) {
            channelActive = true
            stopNativeLocked()
            classifier.reset()
        }
    }

    /** Dart closed the motion channel; take over sampling when still needed. */
    fun onChannelStopped(context: Context) {
        val app = context.applicationContext
        synchronized(lock) {
            channelActive = false
            if (!shouldMonitor(app)) {
                stopNativeLocked()
                classifier.reset()
                return
            }
            startNativeLocked(app)
        }
    }

    /**
     * Feeds an accelerometer sample already received by
     * [MotionSensorChannel]. The monitor's own registration is not active while
     * the channel is open, so every physical sample is classified once.
     */
    fun observeChannelSample(
        context: Context,
        x: Double,
        y: Double,
        z: Double,
        atMs: Long,
    ) {
        val app = context.applicationContext
        val verdict = synchronized(lock) {
            if (!shouldMonitor(app)) {
                classifier.reset()
                return
            }
            classifier.feed(x, y, z, atMs)
        }
        if (verdict != null) {
            LocationOffNotifier.notifyIfMovementDetected(app)
        }
    }

    private fun shouldMonitor(app: Context): Boolean =
        TrackingPreferences.isTrackingEnabled(app) &&
            !LocationUtils.isLocationEnabled(app)

    private fun startNativeLocked(app: Context) {
        if (isListening) return
        val manager = app.getSystemService(Context.SENSOR_SERVICE)
            as? SensorManager ?: return
        val accelerometer = manager.getDefaultSensor(
            Sensor.TYPE_ACCELEROMETER,
        ) ?: return
        val registration = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                if (event.sensor.type != Sensor.TYPE_ACCELEROMETER) return
                if (event.values.size < 3) return
                val x = event.values[0].toDouble()
                val y = event.values[1].toDouble()
                val z = event.values[2].toDouble()
                val atMs = event.timestamp / 1_000_000L
                val verdict = synchronized(lock) {
                    if (!isListening) return
                    if (!shouldMonitor(app)) {
                        stopNativeLocked()
                        classifier.reset()
                        return
                    }
                    classifier.feed(x, y, z, atMs)
                }
                if (verdict != null) {
                    LocationOffNotifier.notifyIfMovementDetected(app)
                }
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
                // Accuracy changes do not affect the sustained-motion check.
            }
        }
        val registered = try {
            manager.registerListener(
                registration,
                accelerometer,
                SensorManager.SENSOR_DELAY_UI,
            )
        } catch (error: Exception) {
            false
        }
        if (!registered) return
        sensorManager = manager
        listener = registration
        isListening = true
        classifier.reset()
    }

    private fun stopNativeLocked() {
        val registration = listener
        val manager = sensorManager
        listener = null
        sensorManager = null
        val wasListening = isListening
        isListening = false
        if (registration != null && manager != null) {
            try {
                manager.unregisterListener(registration)
            } catch (error: Exception) {
                // Registration may already have been released by the OS.
            }
        }
        if (wasListening) classifier.reset()
    }
}
