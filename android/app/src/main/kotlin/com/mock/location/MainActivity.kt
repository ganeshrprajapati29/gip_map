package com.mock.location

import android.location.Location
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationServices
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "mock_location_channel"
    private lateinit var fusedClient: FusedLocationProviderClient
    private var mockHandler: Handler? = null
    private var isMocking = false
    private var isResumed = false

    override fun onPause() {
        super.onPause()
        isResumed = false
        // Automatically stop mocking when app goes to background
        // This prevents interference with other apps like Zomato
        if (isMocking) {
            stopMocking()
            // Notify Flutter side that mocking was stopped
            flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                MethodChannel(messenger, CHANNEL).invokeMethod("onMockStoppedBySystem", null)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        isResumed = true
        // App is back in foreground, but don't auto-start mocking
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        fusedClient = LocationServices.getFusedLocationProviderClient(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "startMock" -> {
                            val lat = call.argument<Double>("lat") ?: 0.0
                            val lng = call.argument<Double>("lng") ?: 0.0
                            val accuracy = call.argument<Double>("accuracy")?.toFloat() ?: 5f
                            val speed = call.argument<Double>("speed")?.toFloat() ?: 0f
                            val intervalMs = call.argument<Int>("intervalMs") ?: 1000
                            startMocking(lat, lng, accuracy, speed, intervalMs)
                            result.success(true)
                        }

                        "stopMock" -> {
                            stopMocking()
                            result.success(true)
                        }

                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    Log.e("MockLocation", "Error: ${e.message}", e)
                    result.error("MOCK_ERROR", e.message, null)
                }
            }
    }

    private fun startMocking(lat: Double, lng: Double, accuracy: Float, speed: Float, intervalMs: Int) {
        try {
            if (isMocking) return
            isMocking = true
            fusedClient.setMockMode(true)
            Log.i("MockLocation", "Mock mode ON at $lat, $lng")

            mockHandler = Handler(Looper.getMainLooper())
            mockHandler?.post(object : Runnable {
                override fun run() {
                    val loc = Location("mock")
                    loc.latitude = lat
                    loc.longitude = lng
                    loc.accuracy = accuracy
                    loc.speed = speed
                    loc.time = System.currentTimeMillis()
                    loc.elapsedRealtimeNanos = System.nanoTime()

                    fusedClient.setMockLocation(loc)
                        .addOnSuccessListener {
                            Log.i("MockLocation", "Mock set: $lat, $lng")
                        }
                        .addOnFailureListener { err ->
                            Log.e("MockLocation", "Failed to set mock: ${err.message}")
                        }

                    if (isMocking) mockHandler?.postDelayed(this, intervalMs.toLong())
                }
            })
        } catch (e: Exception) {
            Log.e("MockLocation", "startMocking failed: ${e.message}")
        }
    }

    private fun stopMocking() {
        try {
            if (!isMocking) return
            isMocking = false
            mockHandler?.removeCallbacksAndMessages(null)
            fusedClient.setMockMode(false)
            Log.i("MockLocation", "Mock mode OFF")
        } catch (e: Exception) {
            Log.e("MockLocation", "stopMocking failed: ${e.message}")
        }
    }
}
