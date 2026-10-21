package com.darren.qrisledger

import android.accessibilityservice.AccessibilityService
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Bantu Isi Nominal: an opt-in, one-shot accessibility helper for the
 * QRIS handoff (see lib/a11y_autofill.dart for the full design rules).
 *
 * A session is armed from Dart ONLY after the user explicitly confirms
 * [Buka Wallet] in the handoff sheet (Strict Mode gate included). While
 * a session is armed and unexpired, this service watches ONLY the
 * target wallet package, finds the amount field, fills the confirmed
 * amount with ACTION_SET_TEXT, reads the field back, and verifies the
 * digits match. Then the session ends.
 *
 * Hard limits, by construction:
 *  - NEVER clicks: no ACTION_CLICK, no gestures, anywhere in this file.
 *  - NEVER touches password/PIN fields (skipped in [isCandidate]).
 *  - NEVER logs, stores, or transmits screen content. Node text is
 *    read only from the one candidate amount field, only to verify the
 *    digits that were just written, and is never kept.
 *  - Inert without a session: [onAccessibilityEvent] returns on the
 *    first line when no session is armed or the session expired.
 *  - One-shot: a session ends after one verified/mismatched fill, one
 *    target-package exit, or its 3-minute expiry.
 *
 * Some banking apps block accessibility services outright. That is
 * their right: this helper then finds nothing it may touch and the
 * session expires quietly, leaving the manual flow untouched.
 */
class SakuAccessibilityService : AccessibilityService() {
    private val handler = Handler(Looper.getMainLooper())
    private var watchdog: Runnable? = null
    private var scanRunnable: Runnable? = null
    private var activeSessionId = -1L
    private var fillAttempts = 0
    private var sawTargetWindow = false
    private var searchingReported = false

    override fun onInterrupt() {
        // Nothing to undo: sessions end via fill, exit, or expiry.
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Inert unless armed: without a live session, do nothing at all.
        val s = AutofillSessionStore.session ?: return
        if (event == null) return
        val eventPkg = event.packageName?.toString() ?: return
        // Never act on Saku's own windows.
        if (eventPkg == packageName) return

        if (s.id != activeSessionId) {
            activeSessionId = s.id
            fillAttempts = 0
            sawTargetWindow = false
            searchingReported = false
            scheduleWatchdog(s)
        }
        if (System.currentTimeMillis() > s.expiresAtMs) {
            finish(s, if (sawTargetWindow) "notFound" else "expired")
            return
        }

        if (eventPkg != s.pkg) {
            // The user left the target app before any fill: the session
            // is over. (Transitions seen before the target ever appeared
            // are ignored; launchers flash briefly during handoff.)
            if (sawTargetWindow &&
                event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
            ) {
                finish(s, "expired")
            }
            return
        }

        // Only events from the target package reach this line. Debounce:
        // amount screens animate in, so scan shortly after the change
        // instead of on every single content event.
        scanRunnable?.let { handler.removeCallbacks(it) }
        val r = Runnable { attemptFill(s) }
        scanRunnable = r
        handler.postDelayed(r, 400L)
    }

    private fun scheduleWatchdog(s: AutofillSessionStore.Session) {
        watchdog?.let { handler.removeCallbacks(it) }
        val remaining = s.expiresAtMs - System.currentTimeMillis()
        if (remaining <= 0) return
        val r = Runnable {
            if (AutofillSessionStore.session?.id == s.id) {
                finish(s, if (sawTargetWindow) "notFound" else "expired")
            }
        }
        watchdog = r
        handler.postDelayed(r, remaining)
    }

    private fun attemptFill(s: AutofillSessionStore.Session) {
        if (AutofillSessionStore.session?.id != s.id) return
        if (System.currentTimeMillis() > s.expiresAtMs) {
            finish(s, if (sawTargetWindow) "notFound" else "expired")
            return
        }
        val root = rootInActiveWindow ?: return
        if (root.packageName?.toString() != s.pkg) return
        sawTargetWindow = true
        if (!searchingReported) {
            searchingReported = true
            AutofillSessionStore.report("searching")
        }

        val candidate = findAmountField(root) ?: return
        // The field may already hold exactly the confirmed amount (the
        // user typed it): that is a verified state, nothing to write.
        if (digitsMatch(candidate.text?.toString(), s.amount)) {
            finish(s, "filledVerified")
            return
        }

        fillAttempts++
        val args = Bundle().apply {
            putCharSequence(
                AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,
                s.amount.toString()
            )
        }
        val written = candidate.performAction(
            AccessibilityNodeInfo.ACTION_SET_TEXT, args
        )
        if (!written) {
            // The field refused the write (some apps do). A couple of
            // later content changes may offer a better moment; after
            // that, give up quietly and let the session expire into
            // notFound via the watchdog.
            if (fillAttempts >= 3) finish(s, "notFound")
            return
        }

        // Verify from a fresh tree: the node we wrote to can be stale.
        val freshRoot = rootInActiveWindow
        val readBack = if (freshRoot != null &&
            freshRoot.packageName?.toString() == s.pkg
        ) {
            findAmountField(freshRoot)?.text?.toString()
        } else {
            null
        }
        finish(s, if (digitsMatch(readBack, s.amount)) "filledVerified" else "filledMismatch")
    }

    /** End the session (if it is still the live one) and report once. */
    private fun finish(s: AutofillSessionStore.Session, status: String) {
        if (!AutofillSessionStore.clear(s.id)) return
        watchdog?.let { handler.removeCallbacks(it) }
        watchdog = null
        scanRunnable?.let { handler.removeCallbacks(it) }
        scanRunnable = null
        AutofillSessionStore.report(status)
    }

    /**
     * Breadth-first search for the amount field. A labelled candidate
     * wins immediately; otherwise the first plausible editable field is
     * remembered as a fallback. The walk is capped: payment screens are
     * small, and an unbounded walk would waste the session window.
     */
    private fun findAmountField(root: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        var fallback: AccessibilityNodeInfo? = null
        while (queue.isNotEmpty() && visited < 256) {
            val node = queue.removeFirst()
            visited++
            if (isCandidate(node)) {
                if (hasAmountLabel(node)) return node
                if (fallback == null) fallback = node
            }
            for (i in 0 until node.childCount) {
                node.getChild(i)?.let { queue.add(it) }
            }
        }
        return fallback
    }

    /**
     * A node may be filled only when it is an editable text field that
     * is provably NOT a credential field and plausibly numeric. Custom
     * keypad amount screens (a non-editable display plus on-screen
     * keys) intentionally never match: filling those would need taps,
     * and this service does not tap.
     */
    private fun isCandidate(node: AccessibilityNodeInfo): Boolean {
        if (!node.isEditable) return false
        if (node.isPassword) return false
        val className = node.className?.toString() ?: ""
        if (!className.endsWith("EditText")) return false
        val inputType = node.inputType
        if (inputType != 0) {
            val klass = inputType and InputType.TYPE_MASK_CLASS
            val variation = inputType and InputType.TYPE_MASK_VARIATION
            if (variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
                variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD ||
                variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
                variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD
            ) {
                return false
            }
            if (klass != InputType.TYPE_CLASS_NUMBER &&
                klass != InputType.TYPE_CLASS_PHONE &&
                klass != InputType.TYPE_CLASS_DATETIME &&
                klass != InputType.TYPE_CLASS_TEXT
            ) {
                return false
            }
        }
        return true
    }

    /** Label evidence from the field itself: its hint, its view id, or
     * its content description. Other nodes' text is never inspected. */
    private fun hasAmountLabel(node: AccessibilityNodeInfo): Boolean {
        val hints = listOfNotNull(
            node.hintText?.toString(),
            node.viewIdResourceName,
            node.contentDescription?.toString()
        ).joinToString(" ").lowercase()
        if (hints.isEmpty()) return false
        return LABEL_KEYWORDS.any { hints.contains(it) }
    }

    /** Digit comparison mirroring lib/a11y_autofill.dart: strip every
     * non-digit (the target app formats its own way), drop leading
     * zeros, compare the remaining digit strings. */
    private fun digitsMatch(readBack: String?, amount: Long): Boolean {
        return normalizedDigits(readBack) == normalizedDigits(amount.toString())
    }

    private fun normalizedDigits(text: String?): String {
        if (text == null) return "0"
        val d = text.filter { it.isDigit() }.trimStart('0')
        return if (d.isEmpty()) "0" else d
    }

    companion object {
        private val LABEL_KEYWORDS = listOf(
            "nominal", "amount", "jumlah", "total", "harga", "et_rp", "rp"
        )
    }
}

/**
 * The single live autofill session, held in memory only. Written by
 * MainActivity (arm/disarm from Dart), read by SakuAccessibilityService.
 * Nothing here is persisted: process death simply ends the session,
 * which is the safe outcome.
 */
object AutofillSessionStore {
    data class Session(
        val id: Long,
        val pkg: String,
        val amount: Long,
        val expiresAtMs: Long
    )

    @Volatile
    var session: Session? = null
        private set

    /** Status callback toward Dart, installed by MainActivity when the
     * Flutter engine is alive. May be null (engine gone): fills and
     * disarms still happen; only the report is dropped. */
    @Volatile
    var statusSink: ((String) -> Unit)? = null

    private var nextId = 1L

    /** Arm a session. Rejects empty targets and non-positive amounts.
     * The TTL is clamped: the brief promises 3 minutes, and no caller
     * may stretch a session beyond 10 minutes. */
    fun arm(pkg: String, amount: Long, ttlMs: Long): Boolean {
        if (pkg.isEmpty() || amount <= 0L) return false
        val ttl = ttlMs.coerceIn(30_000L, 600_000L)
        session = Session(nextId++, pkg, amount, System.currentTimeMillis() + ttl)
        report("armed")
        return true
    }

    /** Clear the session with [id]; returns true when it was live. */
    fun clear(id: Long): Boolean {
        if (session?.id != id) return false
        session = null
        return true
    }

    /** Cancel whatever session is live (user backed out in Saku). */
    fun disarm() {
        session = null
    }

    fun report(status: String) {
        try {
            statusSink?.invoke(status)
        } catch (_: Exception) {
            // A dead engine must never break the service.
        }
    }
}
