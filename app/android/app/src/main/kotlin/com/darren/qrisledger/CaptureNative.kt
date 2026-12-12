package com.darren.qrisledger

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Cara mencatat native side (capture modes, v2.4.0).
 *
 * Mode Otomatis (opt-in): [SakuNotificationListener] reads ONLY
 * payment-success notifications from packages the user selected,
 * parses them on-device, and queues ONLY parsed fields (amount,
 * merchant, source app, time) for Dart to drain. Raw notification
 * title/body are read in memory for parsing and never stored,
 * logged, or sent anywhere. The parser mirrors the canonical,
 * unit-tested Dart logic in lib/capture.dart.
 *
 * Mode Scan Dulu: [CaptureAlarmReceiver] posts the 10-minute
 * "Sudah bayar?" fallback reminder and the 21:00 evening recap
 * (snapshot text pushed by Dart whenever data changes).
 *
 * Never: screen recording, reading payment screens, SMS reading.
 * Saku never moves money.
 */
object CaptureStore {
    const val PREFS = "saku_capture"
    const val CHANNEL_REMINDERS = "saku_reminders"
    const val CHANNEL_AUTO = "saku_auto"

    fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun mode(context: Context): String =
        prefs(context).getString("mode", "scan") ?: "scan"

    fun packages(context: Context): Set<String> =
        prefs(context).getStringSet("packages", emptySet()) ?: emptySet()

    fun setConfig(context: Context, mode: String, packages: List<String>) {
        prefs(context).edit()
            .putString("mode", mode)
            .putStringSet("packages", packages.toSet())
            .apply()
    }

    /** Queue one parsed payment. Fields only, never raw text. */
    fun enqueue(context: Context, payment: JSONObject) {
        val p = prefs(context)
        val queue = try {
            JSONArray(p.getString("queue", "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        queue.put(payment)
        // Bound the queue: a runaway listener can never grow storage.
        while (queue.length() > 100) queue.remove(0)
        p.edit().putString("queue", queue.toString()).apply()
    }

    /** Drain and clear the parsed-payment queue for Dart. */
    fun drain(context: Context): List<Map<String, Any>> {
        val p = prefs(context)
        val queue = try {
            JSONArray(p.getString("queue", "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        p.edit().putString("queue", "[]").apply()
        val out = mutableListOf<Map<String, Any>>()
        for (i in 0 until queue.length()) {
            val o = queue.optJSONObject(i) ?: continue
            out.add(
                mapOf(
                    "amount" to o.optLong("amount", 0L),
                    "merchant" to o.optString("merchant", ""),
                    "sourceApp" to o.optString("sourceApp", ""),
                    "packageName" to o.optString("packageName", ""),
                    "ts" to o.optLong("ts", 0L)
                )
            )
        }
        return out
    }

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(NotificationManager::class.java)
            ?: return
        nm.createNotificationChannel(
            NotificationChannel(
                CHANNEL_REMINDERS,
                "Pengingat Saku",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Pengingat konfirmasi pembayaran dan batas kantong."
            }
        )
        nm.createNotificationChannel(
            NotificationChannel(
                CHANNEL_AUTO,
                "Catatan Otomatis Saku",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Pembayaran yang tercatat otomatis dan rekap malam."
            }
        )
    }

    fun openAppIntent(context: Context, action: String, txId: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("saku_action", action)
            putExtra("saku_tx_id", txId)
        }
        return PendingIntent.getActivity(
            context,
            (action + txId).hashCode(),
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
    }

    fun postNotification(
        context: Context,
        id: Int,
        channel: String,
        title: String,
        body: String,
        action: String,
        txId: String
    ) {
        ensureChannels(context)
        val notification = NotificationCompat.Builder(context, channel)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(openAppIntent(context, action, txId))
            .setAutoCancel(true)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(id, notification)
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted: stay silent, never crash.
        }
    }

    fun formatIdr(value: Long): String {
        val negative = value < 0
        val digits = kotlin.math.abs(value).toString()
        val grouped = StringBuilder()
        var count = 0
        for (i in digits.length - 1 downTo 0) {
            grouped.insert(0, digits[i])
            count++
            if (count % 3 == 0 && i > 0) grouped.insert(0, '.')
        }
        return (if (negative) "-Rp " else "Rp ") + grouped.toString()
    }
}

/** Wallet package -> display name, mirroring the Dart wallets list. */
val CAPTURE_WALLET_NAMES = mapOf(
    "com.gojek.app" to "GoPay",
    "ovo.id" to "OVO",
    "id.dana" to "DANA",
    "com.shopee.id" to "ShopeePay",
    "com.bca" to "BCA",
    "com.bri.brimo" to "BRImo",
    "com.bankmandiri.mandiri" to "Livin'",
    "com.bankjago" to "Jago",
    "com.seabank" to "SeaBank",
    "com.telkom.linkaja" to "LinkAja"
)

/**
 * On-device payment-notification parser. Mirror of
 * parsePaymentNotification in lib/capture.dart: reject words first
 * (OTP, promo, top-up, incoming, refund, failure, balance), then a
 * success phrase is required, then amount + merchant extraction.
 * Returns parsed fields only; raw text never leaves this function.
 */
object CaptureParser {
    private val rejectWords = listOf(
        "otp", "kode verifikasi", "jangan bagikan", "promo", "diskon",
        "cashback", "top up", "topup", "isi saldo", "transfer masuk",
        "dana masuk", "uang masuk", "kamu menerima", "anda menerima",
        "refund", "pengembalian dana", "gagal", "dibatalkan",
        "saldo kamu", "saldo anda", "sisa saldo", "tagihan",
        "jatuh tempo", "pengingat"
    )
    private val successWords = listOf(
        "pembayaran berhasil", "pembayaran sukses", "transaksi berhasil",
        "transaksi sukses", "berhasil dibayar", "telah dibayar",
        "pembayaran qris", "qris berhasil", "payment successful",
        "payment success", "berhasil membayar", "pembayaran sebesar",
        "kamu membayar", "anda membayar"
    )
    private val amountPattern = Regex(
        """(?:rp|idr)\s*\.?\s*([0-9]{1,3}(?:[.,][0-9]{3})+|[0-9]+)(?:[.,][0-9]{2})?""",
        RegexOption.IGNORE_CASE
    )
    private val merchantPatterns = listOf(
        Regex(
            """(?:pembayaran|transaksi|bayar)(?:\s+qris)?(?:\s+berhasil)?\s+(?:di|ke|kepada)\s+(.+)""",
            RegexOption.IGNORE_CASE
        ),
        Regex(
            """(?:di|ke|kepada)\s+([A-Za-z0-9&.\- ]{2,60}?)(?:\s+sebesar|\s+senilai|\s+pada|\.|,|$)""",
            RegexOption.IGNORE_CASE
        ),
        Regex(
            """(?:merchant|toko|penjual)\s*[:\-]?\s+(.+)""",
            RegexOption.IGNORE_CASE
        )
    )

    data class Parsed(val amount: Long, val merchant: String)

    fun parse(title: String, text: String, bigText: String, sourceApp: String): Parsed? {
        val combined = "$title $text $bigText".trim()
        if (combined.isEmpty()) return null
        val lower = combined.lowercase()
        if (rejectWords.any { lower.contains(it) }) return null
        if (successWords.none { lower.contains(it) }) return null
        val match = amountPattern.find(combined) ?: return null
        val digits = match.groupValues[1].replace(Regex("[.,]"), "")
        val amount = digits.toLongOrNull() ?: return null
        if (amount <= 0) return null
        val merchant = extractMerchant(combined) ?: "Pembayaran $sourceApp"
        return Parsed(amount, merchant.take(120))
    }

    private fun extractMerchant(text: String): String? {
        for (pattern in merchantPatterns) {
            val m = pattern.find(text) ?: continue
            val name = cleanMerchant(m.groupValues[1])
            if (name.length >= 2 &&
                !Regex("^(rp|idr|[0-9])", RegexOption.IGNORE_CASE)
                    .containsMatchIn(name)
            ) {
                return name
            }
        }
        return null
    }

    private fun cleanMerchant(raw: String): String {
        var s = raw.trim()
        for (cut in listOf(
            " sebesar", " senilai", " pada ", " tanggal", " ref", " id ",
            " berhasil", " sukses", ".", ","
        )) {
            val i = s.lowercase().indexOf(cut)
            if (i > 0) s = s.substring(0, i)
        }
        s = s.replace(Regex("\\s+"), " ").trim()
        if (s.length > 60) s = s.substring(0, 60).trim()
        return s
    }

    /** Pocket guess mirroring Dart guessCategory + bucket mapping. */
    fun pocketLabel(merchant: String): String {
        val m = merchant.lowercase()
        val needsWords = listOf(
            "gojek", "grab", "pertamina", "spbu", "parkir", "tol", "krl",
            "mrt", "transjakarta", "bensin", "indomaret", "alfamart",
            "superindo", "hypermart", "tokopedia", "shopee", "lazada",
            "blibli", "pasar", "supermarket", "minimarket", "pln", "pdam",
            "telkom", "indihome", "telkomsel", "pulsa", "listrik",
            "internet", "apotek", "klinik", "rumah sakit", "halodoc",
            "kimia farma"
        )
        return if (needsWords.any { m.contains(it) }) "Kebutuhan" else "Keinginan"
    }
}

/**
 * Otomatis listener. Inert unless the user picked Otomatis AND
 * selected the posting package AND granted notification access in
 * system Settings. Everything else is ignored without reading it.
 */
class SakuNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val notification = sbn?.notification ?: return
        val pkg = sbn.packageName ?: return
        if (pkg == packageName) return
        if (CaptureStore.mode(this) != "otomatis") return
        if (pkg !in CaptureStore.packages(this)) return
        val sourceApp = CAPTURE_WALLET_NAMES[pkg] ?: return

        val extras = notification.extras
        val title = extras.getCharSequence("android.title")?.toString() ?: ""
        val text = extras.getCharSequence("android.text")?.toString() ?: ""
        val bigText =
            extras.getCharSequence("android.bigText")?.toString() ?: ""

        // Parse in memory. Raw title/body are never stored or logged.
        val parsed = CaptureParser.parse(title, text, bigText, sourceApp)
            ?: return
        val ts = if (sbn.postTime > 0) sbn.postTime
            else System.currentTimeMillis()

        CaptureStore.enqueue(
            this,
            JSONObject().apply {
                put("amount", parsed.amount)
                put("merchant", parsed.merchant)
                put("sourceApp", sourceApp)
                put("packageName", pkg)
                put("ts", ts)
            }
        )

        // Quiet "Tercatat" notification with pocket remaining from the
        // Dart-pushed snapshot, decremented here so back-to-back auto
        // payments while the app is dead stay roughly right. Dart
        // re-pushes exact figures on next launch/resume.
        val pocket = CaptureParser.pocketLabel(parsed.merchant)
        val key = if (pocket == "Kebutuhan") "pocketNeeds" else "pocketWants"
        val prefs = CaptureStore.prefs(this)
        val remainingBefore = prefs.getLong(key, Long.MIN_VALUE)
        val body = if (remainingBefore == Long.MIN_VALUE) {
            "Tercatat: ${parsed.merchant} " +
                "${CaptureStore.formatIdr(parsed.amount)} dari $sourceApp."
        } else {
            val remainingAfter = remainingBefore - parsed.amount
            prefs.edit().putLong(key, remainingAfter).apply()
            "Tercatat: ${parsed.merchant} " +
                "${CaptureStore.formatIdr(parsed.amount)} dari $sourceApp. " +
                "Kantong $pocket sisa ${CaptureStore.formatIdr(remainingAfter)}."
        }
        CaptureStore.postNotification(
            this,
            id = ("auto$ts${parsed.amount}").hashCode(),
            channel = CaptureStore.CHANNEL_AUTO,
            title = "Saku",
            body = body,
            action = "edit",
            txId = "tx_auto_${ts}_${parsed.amount}"
        )
    }
}

/** Alarm scheduling for pending reminders and the evening recap. */
object CaptureAlarms {
    const val ACTION_PENDING = "com.darren.qrisledger.CAPTURE_PENDING"
    const val ACTION_RECAP = "com.darren.qrisledger.CAPTURE_RECAP"

    private fun pendingIntent(
        context: Context,
        action: String,
        txId: String,
        merchant: String,
        amount: Long
    ): PendingIntent {
        val intent = Intent(context, CaptureAlarmReceiver::class.java).apply {
            this.action = action
            putExtra("txId", txId)
            putExtra("merchant", merchant)
            putExtra("amount", amount)
        }
        return PendingIntent.getBroadcast(
            context,
            (action + txId).hashCode(),
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
    }

    fun schedulePendingReminder(
        context: Context,
        txId: String,
        merchant: String,
        amount: Long,
        delayMs: Long
    ) {
        val am = context.getSystemService(Context.ALARM_SERVICE)
            as? AlarmManager ?: return
        val triggerAt = System.currentTimeMillis() + delayMs
        val pi = pendingIntent(context, ACTION_PENDING, txId, merchant, amount)
        try {
            // Inexact on purpose: no exact-alarm permission needed for
            // a 10-minute fallback reminder.
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
        } catch (_: Exception) {
        }
    }

    fun cancelPendingReminder(context: Context, txId: String) {
        val am = context.getSystemService(Context.ALARM_SERVICE)
            as? AlarmManager ?: return
        am.cancel(pendingIntent(context, ACTION_PENDING, txId, "", 0L))
        try {
            NotificationManagerCompat.from(context)
                .cancel(("pending$txId").hashCode())
        } catch (_: Exception) {
        }
    }

    fun scheduleEveningRecap(context: Context, hour: Int, minute: Int) {
        val prefs = CaptureStore.prefs(context)
        prefs.edit().putInt("recapHour", hour).putInt("recapMinute", minute)
            .apply()
        val am = context.getSystemService(Context.ALARM_SERVICE)
            as? AlarmManager ?: return
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) {
                add(Calendar.DAY_OF_YEAR, 1)
            }
        }
        try {
            am.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                next.timeInMillis,
                pendingIntent(context, ACTION_RECAP, "", "", 0L)
            )
        } catch (_: Exception) {
        }
    }
}

open class CaptureAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        // The exported boot receiver must only honour BOOT_COMPLETED;
        // alarm actions are for the non-exported receiver only.
        if (this is CaptureBootReceiver &&
            intent?.action != Intent.ACTION_BOOT_COMPLETED
        ) {
            return
        }
        when (intent?.action) {
            CaptureAlarms.ACTION_PENDING -> {
                val txId = intent.getStringExtra("txId") ?: return
                val merchant = intent.getStringExtra("merchant") ?: ""
                val amount = intent.getLongExtra("amount", 0L)
                CaptureStore.postNotification(
                    context,
                    id = ("pending$txId").hashCode(),
                    channel = CaptureStore.CHANNEL_REMINDERS,
                    title = "Sudah bayar?",
                    body = "$merchant ${CaptureStore.formatIdr(amount)} " +
                        "sudah dibayar? Ketuk untuk jawab.",
                    action = "pending",
                    txId = txId
                )
            }
            CaptureAlarms.ACTION_RECAP -> {
                val prefs = CaptureStore.prefs(context)
                val body = prefs.getString("recapBody", "") ?: ""
                if (body.isNotEmpty()) {
                    CaptureStore.postNotification(
                        context,
                        id = 7100,
                        channel = CaptureStore.CHANNEL_AUTO,
                        title = "Rekap hari ini",
                        body = body,
                        action = "open",
                        txId = ""
                    )
                }
                // Reschedule for tomorrow, same time.
                CaptureAlarms.scheduleEveningRecap(
                    context,
                    prefs.getInt("recapHour", 21),
                    prefs.getInt("recapMinute", 0)
                )
            }
            Intent.ACTION_BOOT_COMPLETED -> {
                val prefs = CaptureStore.prefs(context)
                CaptureAlarms.scheduleEveningRecap(
                    context,
                    prefs.getInt("recapHour", 21),
                    prefs.getInt("recapMinute", 0)
                )
            }
        }
    }
}

/**
 * Boot entry point, declared exported in the manifest for
 * BOOT_COMPLETED. Separate class because the manifest cannot declare
 * [CaptureAlarmReceiver] twice, and the alarm actions must stay
 * non-exported so other apps cannot spoof reminder notifications.
 */
class CaptureBootReceiver : CaptureAlarmReceiver()
