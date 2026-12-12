package com.darren.qrisledger

import android.accessibilityservice.AccessibilityServiceInfo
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
import android.view.accessibility.AccessibilityManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * MethodChannel 'qris_ledger_native':
 *  openApp, isAppInstalled, openStoreListing, openUsageSettings,
 *  openOverlaySettings, isUsageGranted, isOverlayGranted, updateStrictState,
 *  startStrictService, stopStrictService, isAccessibilityEnabled,
 *  openAccessibilitySettings, armAutofill, disarmAutofill,
 *  isNotificationAccessEnabled, openNotificationAccessSettings,
 *  setCaptureConfig, drainAutoPayments, schedulePendingReminder,
 *  cancelPendingReminder, showLocalNotification, scheduleEveningRecap,
 *  pushPocketSnapshot, takeLaunchAction.
 *  Incoming: onAutofillStatus (native -> Dart, {status}),
 *  onLaunchAction (native -> Dart, {action, txId}).
 *
 * Strict state is stored in SharedPreferences "qris_strict"
 * (enabled, overBuckets, unlockedUntil) and consumed by StrictWatchService.
 * Autofill sessions are memory-only, held by AutofillSessionStore and
 * consumed by SakuAccessibilityService.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "qris_ledger_native"
    private var methodChannel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchAction(intent)?.let { action ->
            mainHandler.post {
                try {
                    methodChannel?.invokeMethod("onLaunchAction", action)
                } catch (_: Exception) {
                }
            }
        }
    }

    /** Notification-tap extras -> launch action map, or null. */
    private fun captureLaunchAction(intent: Intent?): Map<String, String>? {
        val action = intent?.getStringExtra("saku_action") ?: return null
        if (action.isEmpty()) return null
        return mapOf(
            "action" to action,
            "txId" to (intent.getStringExtra("saku_tx_id") ?: "")
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Cold start from a notification tap: stash for takeLaunchAction.
        captureLaunchAction(intent)?.let { action ->
            CaptureStore.prefs(this).edit()
                .putString("launchAction", action["action"])
                .putString("launchTxId", action["txId"])
                .apply()
        }
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel = channel
        // Route autofill session reports to Dart. If the engine is gone
        // when a status fires, the invoke is dropped silently; the fill
        // itself and the disarm have already happened in the service.
        AutofillSessionStore.statusSink = { status ->
            mainHandler.post {
                try {
                    methodChannel?.invokeMethod(
                        "onAutofillStatus", mapOf("status" to status)
                    )
                } catch (_: Exception) {
                }
            }
        }
        channel
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openApp" -> {
                        val pkg = call.argument<String>("package") ?: ""
                        result.success(openApp(pkg))
                    }
                    "isAppInstalled" -> {
                        val pkg = call.argument<String>("package") ?: ""
                        result.success(isAppInstalled(pkg))
                    }
                    "openStoreListing" -> {
                        val pkg = call.argument<String>("package") ?: ""
                        result.success(openStoreListing(pkg))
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
                    "isAccessibilityEnabled" -> {
                        result.success(isAccessibilityEnabled())
                    }
                    "openAccessibilitySettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    "armAutofill" -> {
                        // Dart arms a session ONLY after the explicit
                        // [Buka Wallet] confirmation. Native re-checks
                        // the payload (package + positive amount) in
                        // the store before accepting it.
                        val pkg = call.argument<String>("package") ?: ""
                        val amount =
                            (call.argument<Number>("amountRupiah")?.toLong() ?: 0L)
                        val ttl =
                            (call.argument<Number>("ttlMs")?.toLong() ?: 180_000L)
                        result.success(AutofillSessionStore.arm(pkg, amount, ttl))
                    }
                    "disarmAutofill" -> {
                        AutofillSessionStore.disarm()
                        result.success(null)
                    }
                    // Cara mencatat (capture modes, v2.4.0).
                    "isNotificationAccessEnabled" -> {
                        result.success(
                            NotificationManagerCompat
                                .getEnabledListenerPackages(this)
                                .contains(packageName)
                        )
                    }
                    "openNotificationAccessSettings" -> {
                        try {
                            startActivity(
                                Intent(
                                    Settings
                                        .ACTION_NOTIFICATION_LISTENER_SETTINGS
                                )
                            )
                        } catch (_: Exception) {
                            try {
                                startActivity(
                                    Intent(Settings.ACTION_SETTINGS)
                                )
                            } catch (_: Exception) {
                            }
                        }
                        result.success(null)
                    }
                    "setCaptureConfig" -> {
                        val mode = call.argument<String>("mode") ?: "scan"
                        @Suppress("UNCHECKED_CAST")
                        val packages =
                            (call.argument<List<String>>("packages")
                                ?: emptyList())
                        CaptureStore.setConfig(this, mode, packages)
                        result.success(null)
                    }
                    "drainAutoPayments" -> {
                        result.success(CaptureStore.drain(this))
                    }
                    "schedulePendingReminder" -> {
                        CaptureAlarms.schedulePendingReminder(
                            this,
                            call.argument<String>("txId") ?: "",
                            call.argument<String>("merchant") ?: "",
                            call.argument<Number>("amount")?.toLong() ?: 0L,
                            call.argument<Number>("delayMs")?.toLong()
                                ?: 600_000L
                        )
                        result.success(null)
                    }
                    "cancelPendingReminder" -> {
                        CaptureAlarms.cancelPendingReminder(
                            this,
                            call.argument<String>("txId") ?: ""
                        )
                        result.success(null)
                    }
                    "showLocalNotification" -> {
                        CaptureStore.postNotification(
                            this,
                            id = call.argument<Number>("id")?.toInt()
                                ?: 7000,
                            channel = CaptureStore.CHANNEL_REMINDERS,
                            title = call.argument<String>("title") ?: "Saku",
                            body = call.argument<String>("body") ?: "",
                            action = call.argument<String>("action") ?: "",
                            txId = call.argument<String>("txId") ?: ""
                        )
                        result.success(null)
                    }
                    "scheduleEveningRecap" -> {
                        val body = call.argument<String>("body") ?: ""
                        CaptureStore.prefs(this).edit()
                            .putString("recapBody", body).apply()
                        CaptureAlarms.scheduleEveningRecap(
                            this,
                            call.argument<Number>("hour")?.toInt() ?: 21,
                            call.argument<Number>("minute")?.toInt() ?: 0
                        )
                        result.success(null)
                    }
                    "pushPocketSnapshot" -> {
                        CaptureStore.prefs(this).edit()
                            .putLong(
                                "pocketNeeds",
                                call.argument<Number>("needsRemaining")
                                    ?.toLong() ?: 0L
                            )
                            .putLong(
                                "pocketWants",
                                call.argument<Number>("wantsRemaining")
                                    ?.toLong() ?: 0L
                            )
                            .apply()
                        result.success(null)
                    }
                    "takeLaunchAction" -> {
                        val prefs = CaptureStore.prefs(this)
                        val action = prefs.getString("launchAction", null)
                        if (action.isNullOrEmpty()) {
                            result.success(null)
                        } else {
                            val txId =
                                prefs.getString("launchTxId", "") ?: ""
                            prefs.edit().remove("launchAction")
                                .remove("launchTxId").apply()
                            result.success(
                                mapOf("action" to action, "txId" to txId)
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Open the app itself. Returns true ONLY when the app's own launch
     * intent was started. The Play Store is NOT opened from here: on
     * Android 11+ getLaunchIntentForPackage() returns null for installed
     * apps the manifest cannot see (no <queries> declaration), and the
     * old market:// fallback turned that detection failure into
     * "always open the Store". Absence is decided by isAppInstalled()
     * and the Store is opened only through openStoreListing().
     */
    private fun openApp(pkg: String): Boolean {
        if (pkg.isEmpty()) return false
        return try {
            val intent = packageManager.getLaunchIntentForPackage(pkg)
            if (intent != null) {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
                true
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    /** True when [pkg] is installed. Reliable on Android 11+ because the
     * manifest declares every handoff target in <queries>. */
    private fun isAppInstalled(pkg: String): Boolean {
        if (pkg.isEmpty()) return false
        return try {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(pkg, 0)
            true
        } catch (_: Exception) {
            false
        }
    }

    /** Open the Play Store listing for [pkg] (market app first, web as
     * backup). Called ONLY when the app is known to be absent. */
    private fun openStoreListing(pkg: String): Boolean {
        if (pkg.isEmpty()) return false
        return try {
            val market = Intent(
                Intent.ACTION_VIEW,
                Uri.parse("market://details?id=$pkg")
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(market)
            true
        } catch (_: Exception) {
            try {
                val web = Intent(
                    Intent.ACTION_VIEW,
                    Uri.parse("https://play.google.com/store/apps/details?id=$pkg")
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(web)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    /** True only when the user has switched Saku's accessibility
     * service ON in system Settings. The app can never grant this
     * itself; it can only check and open the settings screen. */
    private fun isAccessibilityEnabled(): Boolean {
        return try {
            val am = getSystemService(Context.ACCESSIBILITY_SERVICE)
                as AccessibilityManager
            am.getEnabledAccessibilityServiceList(
                AccessibilityServiceInfo.FEEDBACK_ALL_MASK
            ).any {
                it.resolveInfo.serviceInfo.packageName == packageName &&
                    it.resolveInfo.serviceInfo.name ==
                    SakuAccessibilityService::class.java.name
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
 * keystrokes, screenshots, or notification content. This service uses no
 * AccessibilityService. (The separate, opt-in Bantu Isi helper,
 * SakuAccessibilityService, is a different component with its own rails:
 * armed per handoff by the user, fill-only, never clicks.)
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
