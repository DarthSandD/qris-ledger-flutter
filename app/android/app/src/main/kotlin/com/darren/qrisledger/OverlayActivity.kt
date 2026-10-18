package com.darren.qrisledger

import android.content.Intent
import android.os.Bundle
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import java.text.NumberFormat
import java.util.Locale

/**
 * Full-screen Strict Mode overlay shown over a blocked wallet/bank app.
 * The ONLY ways out are: open QRIS Ledger (to unlock) or go Home.
 * There is no way to proceed into the blocked app from this overlay.
 */
class OverlayActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val bucket = intent.getStringExtra("bucket") ?: ""
        val overAmount = intent.getLongExtra("overAmount", 0L)
        val formatted = NumberFormat.getCurrencyInstance(Locale("id", "ID")).apply {
            maximumFractionDigits = 0
        }.format(overAmount).replace("\u00A0", " ")

        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(48, 48, 48, 48)
            setBackgroundColor(0xFF0B1220.toInt())
        }
        val title = TextView(this).apply {
            text = "QRIS Ledger — Strict Mode"
            textSize = 22f
            setTextColor(0xFFFFFFFF.toInt())
            gravity = Gravity.CENTER
        }
        val body = TextView(this).apply {
            text = "$bucket sudah lewat $formatted"
            textSize = 18f
            setTextColor(0xFFFFFFFF.toInt())
            gravity = Gravity.CENTER
            setPadding(0, 32, 0, 8)
        }
        val sub = TextView(this).apply {
            text = "Kamu yang memutuskan — aplikasi hanya menunjukkan hitungannya. " +
                "Jeda sejenak, lalu unlock dari QRIS Ledger jika kamu tetap memilih lanjut."
            textSize = 14f
            setTextColor(0xFFCBD5E1.toInt())
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 48)
        }
        val openBtn = Button(this).apply {
            text = "Buka QRIS Ledger untuk unlock"
            setOnClickListener {
                val i = Intent(this@OverlayActivity, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                }
                startActivity(i)
                finish()
            }
        }
        val homeBtn = Button(this).apply {
            text = "Kembali ke Beranda"
            setOnClickListener {
                val i = Intent(Intent.ACTION_MAIN).apply {
                    addCategory(Intent.CATEGORY_HOME)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(i)
                finish()
            }
        }
        layout.addView(title)
        layout.addView(body)
        layout.addView(sub)
        layout.addView(openBtn)
        layout.addView(homeBtn)
        setContentView(layout)
    }

    @Deprecated("Back is intentionally disabled on the overlay")
    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        // Intentionally blocked: back must not dismiss the overlay into the
        // blocked app. Use one of the two buttons instead.
    }
}
