package com.example.stepquest

import android.Manifest
import android.content.pm.PackageManager
import android.hardware.*
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity(), SensorEventListener {
    private val original by lazy { getSharedPreferences("step_ingestion", MODE_PRIVATE) }
    private var profile = "unbound"
    private val prefs get() = getSharedPreferences(profile, MODE_PRIVATE)
    private val sensors by lazy { getSystemService(SENSOR_SERVICE) as SensorManager }
    private lateinit var channel: MethodChannel
    private var tracking = false
    private var foreground = false
    private var status = "Ready"
    private var boot = -1

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "stepquest/steps")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "player" -> {
                    val uid = call.arguments as? String
                    sensors.unregisterListener(this)
                    tracking = false
                    status = "Ready"
                    val last = original.getString("active", null)
                    if (last != null && last != uid) {
                        val old = if (original.getString("owner", null) == last) original else
                            getSharedPreferences("steps_" + last, MODE_PRIVATE)
                        // Do not attribute a different player's later walking to this one.
                        old.edit().remove("boot").remove("enabled").apply()
                    }
                    original.edit().putString("active", uid).apply()
                    if (uid == null) {
                        profile = "unbound"
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    // Preserve the original installation's checkpoints for its first player.
                    if (!original.contains("owner")) original.edit().putString("owner", uid).apply()
                    profile = if (original.getString("owner", null) == uid) "step_ingestion" else "steps_" + uid
                    if (foreground && prefs.getBoolean("enabled", false)) listen()
                    result.success(null)
                }
                "snapshot" -> result.success(snapshot())
                "questSteps" -> {
                    val today = Math.floorDiv(System.currentTimeMillis(), 86_400_000L)
                    val tracker = prefs.getString("tracker", null) ?: java.util.UUID.randomUUID()
                        .toString().also { prefs.edit().putString("tracker", it).apply() }
                    val days = (today - 7..today).filter { prefs.contains("day_" + it) }
                        .associate { it.toString() to prefs.getLong("day_" + it, 0) }
                    val incomplete = days.keys.filter { prefs.getBoolean("incomplete_" + it, false) }
                    result.success(mapOf("tracker" to tracker, "days" to days, "incomplete" to incomplete,
                        "consent" to (prefs.getBoolean("enabled", false) && permitted())))
                }
                "enable" -> {
                    if (permitted()) enable() else requestPermissions(
                        arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), 41)
                    result.success(snapshot())
                }
                "replay" -> result.success(Checkpoint.sensorReplay())
                else -> result.notImplemented()
            }
        }
    }

    private fun permitted() = Build.VERSION.SDK_INT < 29 ||
        checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

    private fun enable() {
        prefs.edit().putBoolean("enabled", true).apply()
        listen()
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code != 41) return
        if (permitted()) enable() else denied()
        publish()
    }

    private fun denied() {
        val day = Math.floorDiv(System.currentTimeMillis(), 86_400_000L)
        prefs.edit().remove("boot").remove("enabled").putBoolean("incomplete_" + day, true).apply()
        status = "Activity access denied. Enable tracking to retry, or allow Physical activity in Android Settings."
    }

    private fun listen() {
        if (!foreground || tracking) return
        if (!permitted()) { denied(); return }
        boot = Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT, -1)
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        tracking = boot >= 0 && sensor != null &&
            sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_NORMAL)
        status = when {
            boot < 0 -> "Device boot information unavailable"
            tracking -> "Tracking"
            else -> "Step counter unavailable on this device"
        }
    }

    override fun onResume() {
        super.onResume()
        foreground = true
        if (prefs.getBoolean("enabled", false)) listen()
        publish()
    }

    override fun onPause() {
        foreground = false
        sensors.unregisterListener(this)
        if (tracking) status = "Paused"
        tracking = false
        super.onPause()
    }

    // A long gap cannot be split accurately across midnight. Attribute its delta
    // to the UTC day of the later sensor event, including batched delivery.
    private fun dayKey(millis: Long) = "day_" + Math.floorDiv(millis, 86_400_000L)
    private fun snapshot(): Map<String, Any> {
        val key = dayKey(System.currentTimeMillis())
        return mapOf(
            "status" to status,
            "tracking" to tracking,
            "hasReading" to prefs.contains(key),
            "steps" to prefs.getLong(key, 0L)
        )
    }

    private fun publish() {
        if (::channel.isInitialized) channel.invokeMethod("updated", snapshot())
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (!tracking || !permitted()) return
        val value = event.values.firstOrNull() ?: return
        if (!value.isFinite() || value < 0 || value % 1f != 0f) return
        val sample = Checkpoint(boot, event.timestamp, value.toLong())
        val previous = if (prefs.contains("boot")) Checkpoint(prefs.getInt("boot", -1),
            prefs.getLong("time", -1), prefs.getLong("counter", -1)) else null
        val delta = sample.deltaSince(previous)
        if (delta < 0) return
        val age = SystemClock.elapsedRealtimeNanos() - event.timestamp
        val key = dayKey(System.currentTimeMillis() - age / 1_000_000)
        val update = prefs.edit()
        if (previous == null || previous.boot != boot || sample.count < previous.count) {
            update.putBoolean("incomplete_" + key.removePrefix("day_"), true)
        }
        update.putInt("boot", boot).putLong("time", sample.time)
            .putLong("counter", sample.count).putLong(key, prefs.getLong(key, 0) + delta).apply()
        publish()
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
}
