package com.darren.qrisledger

import android.app.ActivityManager
import android.app.AppOpsManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Process
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * MethodChannel 'qris_ledger_native':
 *  openApp, openUsageSettings, openOverlaySettings, isUsageGranted,
 *  isOverlayGranted, updateStrictState, startStrictService, stopStrictService.
 *
 * Strict state is stored in SharedPreferences "qris_strict"
 * (enabled, overBuckets, unlockedUntil) and consumed by StrictWatchService.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "qris_ledger_native"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openApp" -> {
                        val pkg = call.argument<String>("package") ?: ""
                        result.success(openApp(pkg))
                    }
                    "openUsageSettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    "openOverlaySettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName")
                            )
                            startActivity(intent)
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    "isUsageGranted" -> result.success(isUsageGranted())
                    "isOverlayGranted" -> result.success(
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            Settings.canDrawOverlays(this)
                        } else {
                            true
                        }
                    )
                    "updateStrictState" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        @Suppress("UNCHECKED_CAST")
                        val over = (call.argument<List<Map<String, Any>>>("overBuckets")
                            ?: emptyList())
                        val unlockedUntil =
                            (call.argument<Number>("unlockedUntil")?.toLong() ?: 0L)
                        storeStrictState(enabled, over, unlockedUntil)
                        result.success(null)
                    }
                    "startStrictService" -> {
                        startStrictService()
                        result.success(null)
                    }
                    "stopStrictService" -> {
                        stopService(Intent(this, StrictWatchService::class.java))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun openApp(pkg: String): Boolean {
        if (pkg.isEmpty()) return false
        return try {
            val intent = packageManager.getLaunchIntentForPackage(pkg)
            if (intent != null) {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
                true
            } else {
                // Fallback: open the Play Store listing.
                val market = Intent(
                    Intent.ACTION_VIEW,
                    Uri.parse("market://details?id=$pkg")
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(market)
                true
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun isUsageGranted(): Boolean {
        return try {
            val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName
                )
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName
                )
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (_: Exception) {
            false
        }
    }

    private fun storeStrictState(
        enabled: Boolean,
        overBuckets: List<Map<String, Any>>,
        unlockedUntil: Long
    ) {
        val prefs = getSharedPreferences("qris_strict", Context.MODE_PRIVATE)
        val arr = JSONArray()
        for (b in overBuckets) {
            val obj = JSONObject()
            obj.put("bucket", (b["bucket"] as? String) ?: "")
            obj.put("overAmount", (b["overAmount"] as? Number)?.toLong() ?: 0L)
            arr.put(obj)
        }
        prefs.edit()
            .putBoolean("enabled", enabled)
            .putString("overBuckets", arr.toString())
            .putLong("unlockedUntil", unlockedUntil)
            .apply()
    }

    private fun startStrictService() {
        val intent = Intent(this, StrictWatchService::class.java)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
        } catch (e: Exception) {
            Log.w("QRISLedger", "startStrictService failed: ${e.message}")
        }
    }
}

/**
 * Foreground service polling UsageStatsManager for the foreground package.
 *
 * PRIVACY: reads ONLY the package name from UsageEvents — never app content,
 * keystrokes, screenshots, or notification content. No AccessibilityService
 * is used anywhere in this app.
 */
class StrictWatchService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var lastOverlayFor: String? = null
    private var lastOverlayAt = 0L

    private val poll = object : Runnable {
        override fun run() {
            checkForeground()
            handler.postDelayed(this, 800L)
        }
    }

    override fun onCreate() {
        super.onCreate()
        createChannel()
        startForeground(1, buildNotification())
        handler.post(poll)
    }

    override fun onDestroy() {
        handler.removeCallbacks(poll)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        return START_STICKY
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                "qris_strict",
                "QRIS Ledger Strict",
                NotificationManager.IMPORTANCE_LOW
            )
            val nm = getSystemService(NotificationManager::class.java)
            nm?.createNotificationChannel(ch)
        }
    }

    private fun buildNotification(): Notification {
        val openIntent = Intent(this, MainActivity::class.java)
        val pending = PendingIntent.getActivity(
            this, 0, openIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        return NotificationCompat.Builder(this, "qris_strict")
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setContentTitle("QRIS Ledger — Strict Mode aktif")
            .setContentText("Memantau batas anggaranmu.")
            .setContentIntent(pending)
            .setOngoing(true)
            .build()
    }

    private fun checkForeground() {
        val prefs = getSharedPreferences("qris_strict", Context.MODE_PRIVATE)
        val enabled = prefs.getBoolean("enabled", false)
        if (!enabled) return
        val unlockedUntil = prefs.getLong("unlockedUntil", 0L)
        if (System.currentTimeMillis() < unlockedUntil) return
        val overJson = prefs.getString("overBuckets", "[]") ?: "[]"
        val over = try {
            JSONArray(overJson)
        } catch (_: Exception) {
            JSONArray()
        }
        if (over.length() == 0) return

        // Only the foreground PACKAGE NAME is read — nothing else.
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager
            ?: return
        val now = System.currentTimeMillis()
        val events = usm.queryEvents(now - 10_000, now)
        val event = UsageEvents.Event()
        var lastPkg: String? = null
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            if (event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND) {
                lastPkg = event.packageName
            }
        }
        val pkg = lastPkg ?: return
        if (pkg == packageName) return
        if (pkg !in BLOCKED_PACKAGES) return

        // Throttle: don't re-launch the overlay more than once per 2s.
        if (lastOverlayFor == pkg && now - lastOverlayAt < 2_000) return
        lastOverlayFor = pkg
        lastOverlayAt = now

        val first = over.getJSONObject(0)
        val bucket = first.optString("bucket", "")
        val overAmount = first.optLong("overAmount", 0L)
        val intent = Intent(this, OverlayActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            putExtra("bucket", bucket)
            putExtra("overAmount", overAmount)
        }
        try {
            startActivity(intent)
        } catch (_: Exception) {
        }
    }

    companion object {
        /** Functional package identifiers to match — never displayed as branding. */
        val BLOCKED_PACKAGES = setOf(
            "com.gojek.app",
            "ovo.id",
            "id.dana",
            "com.shopee.id",
            "com.bca",
            "com.bri.brimo",
            "com.bankmandiri.mandiri",
            "com.bankjago",
            "com.seabank",
            "com.telkom.linkaja"
        )
    }
}
