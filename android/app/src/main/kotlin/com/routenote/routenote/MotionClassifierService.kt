package com.routenote.routenote

import kotlin.math.sqrt

/**
 * Native movement classifier for the "GPS is off but the device is moving"
 * reminder.
 *
 * `MotionSensorChannel` already streams raw accelerometer samples to Dart for
 * the in-app motion pipeline; this pure Kotlin classifier is the parallel
 * native check used when Android location services are disabled. It tracks
 * gravity with the same slow low-pass filter as the Dart classifiers and
 * removes it from every sample. A sample window (RMS residual over the last
 * few seconds) must stay above [vibrationThreshold] for a sustained
 * [sustainedDurationMs] before a verdict is produced. Using an RMS window
 * instead of requiring every single sample to be above the threshold is what
 * makes walking work: a gait dips below the threshold between steps, yet the
 * window stays elevated.
 *
 * A single bump, hand wave or phone pick-up never triggers the reminder.
 * Walking produces a lighter sustained residual than a vehicle's engine/road
 * vibration, so the window RMS selects [MotionKind.WALKING] vs
 * [MotionKind.DRIVING]. Both lead to the same "enable location" notification.
 */
class MotionClassifierService(
    private val vibrationThreshold: Double = DEFAULT_VIBRATION_THRESHOLD,
    private val drivingThreshold: Double = DEFAULT_DRIVING_THRESHOLD,
    private val sustainedDurationMs: Long = DEFAULT_SUSTAINED_DURATION_MS,
    private val sampleGapMs: Long = DEFAULT_SAMPLE_GAP_MS,
    private val reportIntervalMs: Long = DEFAULT_REPORT_INTERVAL_MS,
    private val gravityAdaptation: Double = DEFAULT_GRAVITY_ADAPTATION,
    private val windowDurationMs: Long = DEFAULT_WINDOW_DURATION_MS,
    private val minWindowFillMs: Long = DEFAULT_MIN_WINDOW_FILL_MS,
    private val minWindowSamples: Int = DEFAULT_MIN_WINDOW_SAMPLES,
) {
    enum class MotionKind {
        WALKING,
        DRIVING,
    }

    private data class ResidualSample(val atMs: Long, val residual: Double)

    private val window = ArrayDeque<ResidualSample>()
    private var gravityX = 0.0
    private var gravityY = 0.0
    private var gravityZ = 0.0
    private var gravitySeeded = false
    private var lastSampleMs: Long? = null
    private var movingSinceMs: Long? = null
    private var lastReportMs: Long? = null

    /**
     * Feeds one raw accelerometer sample (m/s², gravity included) stamped with
     * a monotonic millisecond clock. Returns a [MotionKind] only when sustained
     * movement has been confirmed (and not reported more often than
     * [reportIntervalMs]); otherwise `null`.
     */
    fun feed(x: Double, y: Double, z: Double, atMs: Long): MotionKind? {
        if (!x.isFinite() || !y.isFinite() || !z.isFinite()) return null

        val previousSample = lastSampleMs
        if (previousSample != null &&
            (atMs < previousSample || atMs - previousSample > sampleGapMs)
        ) {
            // A gap means the old window no longer describes current motion.
            clearWindow()
            movingSinceMs = null
        }
        lastSampleMs = atMs

        if (!gravitySeeded) {
            gravityX = x
            gravityY = y
            gravityZ = z
            gravitySeeded = true
        } else {
            gravityX += (x - gravityX) * gravityAdaptation
            gravityY += (y - gravityY) * gravityAdaptation
            gravityZ += (z - gravityZ) * gravityAdaptation
        }

        val residualX = x - gravityX
        val residualY = y - gravityY
        val residualZ = z - gravityZ
        val residual = sqrt(
            residualX * residualX +
                residualY * residualY +
                residualZ * residualZ,
        )
        if (!residual.isFinite()) return null

        window.addLast(ResidualSample(atMs, residual))
        while (window.isNotEmpty() &&
            atMs - window.first().atMs > windowDurationMs
        ) {
            window.removeFirst()
        }

        val count = window.size
        if (count < minWindowSamples) {
            movingSinceMs = null
            return null
        }
        val span = window.last().atMs - window.first().atMs
        if (span < minWindowFillMs) {
            movingSinceMs = null
            return null
        }

        var sumSquares = 0.0
        for (sample in window) {
            sumSquares += sample.residual * sample.residual
        }
        val rms = sqrt(sumSquares / count)
        if (!rms.isFinite() || rms < vibrationThreshold) {
            movingSinceMs = null
            return null
        }

        val since = movingSinceMs ?: window.first().atMs.also {
            movingSinceMs = it
        }
        if (atMs - since < sustainedDurationMs) return null

        val previousReport = lastReportMs
        if (previousReport != null &&
            atMs >= previousReport &&
            atMs - previousReport < reportIntervalMs
        ) {
            return null
        }
        lastReportMs = atMs
        return if (rms >= drivingThreshold) {
            MotionKind.DRIVING
        } else {
            MotionKind.WALKING
        }
    }

    /** Forgets all evidence; used when the sensor feed stops or location is on. */
    fun reset() {
        clearWindow()
        gravityX = 0.0
        gravityY = 0.0
        gravityZ = 0.0
        gravitySeeded = false
        lastSampleMs = null
    }

    private fun clearWindow() {
        window.clear()
        movingSinceMs = null
        lastReportMs = null
    }

    companion object {
        /** Shared "moving" threshold used by the Dart motion classifiers. */
        const val DEFAULT_VIBRATION_THRESHOLD = 0.28

        /** Window RMS at/above which sustained movement reads as a vehicle. */
        const val DEFAULT_DRIVING_THRESHOLD = 1.2

        /** How long movement must hold before the reminder fires. */
        const val DEFAULT_SUSTAINED_DURATION_MS = 10_000L

        /** Largest gap between samples that still counts as continuous. */
        const val DEFAULT_SAMPLE_GAP_MS = 2_500L

        /** Native re-evaluation cadence; the notification has its own limit. */
        const val DEFAULT_REPORT_INTERVAL_MS = 30_000L

        /** Weight of each sample in the gravity estimate (same as Dart). */
        const val DEFAULT_GRAVITY_ADAPTATION = 0.1

        /** Sliding RMS window used to tolerate gait dips between samples. */
        const val DEFAULT_WINDOW_DURATION_MS = 3_000L

        /** Minimum amount of data in the window before it can judge motion. */
        const val DEFAULT_MIN_WINDOW_FILL_MS = 1_500L

        const val DEFAULT_MIN_WINDOW_SAMPLES = 8
    }
}
