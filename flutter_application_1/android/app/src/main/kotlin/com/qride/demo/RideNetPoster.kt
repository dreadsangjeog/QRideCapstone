package com.qride.demo

import android.content.Context
import android.location.Location
import android.net.Network
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Log
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Sends the latest ride point to the admin map without the Flutter isolate.
 *
 * After the network drops, that isolate can stay stuck on the dead socket
 * until QRide is opened. This poster uses the live [Network] directly, so
 * the pin moves again while the app stays closed.
 */
class RideNetPoster(context: Context) {
    private val appContext = context.applicationContext
    private val thread = HandlerThread("qride-ride-net").apply { start() }
    private val handler = Handler(thread.looper)
    private val lock = Any()

    @Volatile
    var network: Network? = null

    @Volatile
    private var running = false
    private var hasFix = false
    private var lastLat = 0.0
    private var lastLng = 0.0
    private var lastAcc = 0.0
    private var lastHeading: Double? = null
    private var lastFixElapsed = 0L
    private var lastPostedElapsed = 0L
    @Volatile
    private var forceOnce = false
    private var fastLeft = 0

    private val tick = object : Runnable {
        override fun run() {
            if (!running) return
            try {
                postIfDue()
            } catch (error: Exception) {
                Log.w(TAG, "ride upload failed", error)
            }
            if (running) handler.postDelayed(this, INTERVAL_MS)
        }
    }

    fun start() {
        if (running) return
        running = true
        handler.removeCallbacks(tick)
        handler.postDelayed(tick, INTERVAL_MS)
    }

    fun stop() {
        running = false
        handler.removeCallbacks(tick)
        handler.removeCallbacks(catchUpRetry)
    }

    fun quit() {
        stop()
        thread.quitSafely()
    }

    fun noteFix(location: Location) {
        synchronized(lock) {
            hasFix = true
            lastLat = location.latitude
            lastLng = location.longitude
            lastAcc = if (location.hasAccuracy()) location.accuracy.toDouble() else 0.0
            lastHeading = if (location.hasBearing()) location.bearing.toDouble() else null
            lastFixElapsed = SystemClock.elapsedRealtime()
        }
    }

    /** One send of the last point, even if the chip has been quiet. */
    fun catchUp() {
        forceOnce = true
        try {
            handler.post {
                handler.removeCallbacks(catchUpRetry)
                fastLeft = FAST_TRIES
                attemptCatchUp()
            }
        } catch (error: Exception) {
            Log.w(TAG, "ride catch-up skipped", error)
        }
    }

    private val catchUpRetry = Runnable { attemptCatchUp() }

    private fun attemptCatchUp() {
        val failed = !postIfDue() && forceOnce
        if (failed && fastLeft > 0) {
            fastLeft--
            handler.postDelayed(catchUpRetry, FAST_RETRY_MS)
        }
    }

    private fun postIfDue(): Boolean {
        return try {
            sendIfDue()
        } catch (error: Exception) {
            Log.w(TAG, "ride upload failed", error)
            false
        }
    }

    private fun sendIfDue(): Boolean {
        val net = network ?: return false
        val now = SystemClock.elapsedRealtime()
        val force = forceOnce
        if (!force && now - lastPostedElapsed < INTERVAL_MS) return true

        val lat: Double
        val lng: Double
        val acc: Double
        val heading: Double?
        val fixElapsed: Long
        synchronized(lock) {
            if (!hasFix) return false
            lat = lastLat
            lng = lastLng
            acc = lastAcc
            heading = lastHeading
            fixElapsed = lastFixElapsed
        }
        if (lat == 0.0 && lng == 0.0) return !force
        if (!force && now - fixElapsed > FRESH_MS) return true
        if (!force && dartPostedRecently()) return true

        val prefs = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        fun read(key: String): String? = prefs.getString(prefix(key), null)?.trim()

        val mode = read(KEY_MODE)
        if (mode != null && mode != MODE_SHARE) return true
        val rentalId = read(KEY_RENTAL) ?: return false
        val userId = read(KEY_USER) ?: return false
        val token = read(KEY_TOKEN) ?: return false
        val base = read(KEY_URL)?.trimEnd('/') ?: return false
        val apiKey = read(KEY_API) ?: return false
        if (rentalId.isEmpty() || userId.isEmpty() || token.isEmpty() || apiKey.isEmpty()) {
            return false
        }

        val recordedAt = utcNow()
        val body = buildString {
            append("{\"rental_id\":\"")
            append(jsonEscape(rentalId))
            append("\",\"user_id\":\"")
            append(jsonEscape(userId))
            append("\",\"lat\":")
            append(lat)
            append(",\"lng\":")
            append(lng)
            append(",\"accuracy_m\":")
            append(acc)
            append(",\"recorded_at\":\"")
            append(recordedAt)
            append('"')
            if (heading != null && !heading.isNaN() && heading >= 0.0 && heading <= 360.0) {
                append(",\"heading\":")
                append(heading)
            }
            append('}')
        }

        val url = "$base/rest/v1/rental_last_location?on_conflict=rental_id"
        val connection = (net.openConnection(java.net.URL(url)) as HttpURLConnection)
        val timeout = if (force) CATCH_UP_TIMEOUT_MS else 8_000
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = timeout
            connection.readTimeout = timeout
            connection.doOutput = true
            connection.setRequestProperty("apikey", apiKey)
            connection.setRequestProperty("Authorization", "Bearer $token")
            connection.setRequestProperty("Content-Type", "application/json")
            connection.setRequestProperty(
                "Prefer",
                "resolution=merge-duplicates,return=minimal",
            )
            OutputStreamWriter(connection.outputStream, Charsets.UTF_8).use { writer ->
                writer.write(body)
            }
            val code = connection.responseCode
            if (code in 200..299) {
                forceOnce = false
                lastPostedElapsed = SystemClock.elapsedRealtime()
                prefs.edit()
                    .putString(prefix(KEY_UPLOADED), System.currentTimeMillis().toString())
                    .apply()
                Log.d(TAG, "posted ride location")
                return true
            }
            Log.w(TAG, "ride upload HTTP $code")
            return false
        } finally {
            connection.disconnect()
        }
    }

    private fun dartPostedRecently(): Boolean {
        val raw = appContext
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(prefix(KEY_UPLOADED), null)
        val posted = raw?.toLongOrNull() ?: return false
        val age = System.currentTimeMillis() - posted
        return age in 0..5_000L
    }

    private fun utcNow(): String {
        val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
        format.timeZone = TimeZone.getTimeZone("UTC")
        return format.format(Date())
    }

    private fun jsonEscape(value: String): String {
        return value.replace("\\", "\\\\").replace("\"", "\\\"")
    }

    private fun prefix(key: String): String = FLUTTER_PREFIX + PREFS_PREFIX + key

    companion object {
        private const val TAG = "QRideGps"
        private const val PREFS = "FlutterSharedPreferences"
        private const val FLUTTER_PREFIX = "flutter."
        private const val PREFS_PREFIX = "com.pravera.flutter_foreground_task.prefs."
        private const val KEY_RENTAL = "qride_rental_id"
        private const val KEY_USER = "qride_user_id"
        private const val KEY_TOKEN = "qride_access_token"
        private const val KEY_MODE = "qride_mode"
        private const val KEY_URL = "qride_api_url"
        private const val KEY_API = "qride_api_key"
        private const val KEY_UPLOADED = "qride_uploaded_at"
        private const val MODE_SHARE = "share"
        private const val INTERVAL_MS = 3_000L
        private const val FRESH_MS = 45_000L
        private const val FAST_TRIES = 8
        private const val FAST_RETRY_MS = 300L
        private const val CATCH_UP_TIMEOUT_MS = 1_500
    }
}
