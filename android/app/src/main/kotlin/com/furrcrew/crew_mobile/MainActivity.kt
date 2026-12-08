package com.furrcrew.crew_mobile

import android.Manifest
import android.annotation.SuppressLint
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Exposes the phone numbers stored on the device's SIM cards to Flutter
 * (channel `crew/sim`, method `getSimNumbers`). Asks for the phone-number
 * permission the first time. Returns a list of {number, carrier, slot};
 * an empty list when permission is denied or the SIM does not store its
 * number (common on Indian SIMs).
 *
 * Channel `crew/links`, method `open(url)`: hands a web link (an invoice or
 * receipt PDF) to the phone's browser or PDF viewer, where it can be
 * printed or shared. Returns false when nothing can open it.
 */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    private val permissions: Array<String>
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            arrayOf(Manifest.permission.READ_PHONE_NUMBERS, Manifest.permission.READ_PHONE_STATE)
        } else {
            arrayOf(Manifest.permission.READ_PHONE_STATE)
        }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "crew/links")
            .setMethodCallHandler { call, result ->
                val url = call.argument<String>("url")
                if (call.method != "open" || url.isNullOrBlank()) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val uri = Uri.parse(url)
                if (uri.scheme != "https" && uri.scheme != "http") {
                    result.success(false)
                    return@setMethodCallHandler
                }
                try {
                    startActivity(
                        Intent(Intent.ACTION_VIEW, uri)
                            .addCategory(Intent.CATEGORY_BROWSABLE)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "crew/sim")
            .setMethodCallHandler { call, result ->
                if (call.method == "hasPermission") {
                    result.success(hasPermission())
                    return@setMethodCallHandler
                }
                if (call.method != "getSimNumbers") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (hasPermission()) {
                    result.success(readNumbers())
                } else if (pending == null) {
                    pending = result
                    requestPermissions(permissions, REQUEST_CODE)
                } else {
                    result.success(emptyList<Map<String, Any?>>())
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_CODE) return
        val result = pending ?: return
        pending = null
        result.success(if (hasPermission()) readNumbers() else emptyList<Map<String, Any?>>())
    }

    private fun hasPermission() = permissions.all {
        checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    @SuppressLint("MissingPermission", "HardwareIds")
    @Suppress("DEPRECATION")
    private fun readNumbers(): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        try {
            val sm = getSystemService(SubscriptionManager::class.java)
            val subs = sm?.activeSubscriptionInfoList.orEmpty()
            for (info in subs) {
                val number = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    sm.getPhoneNumber(info.subscriptionId)
                } else {
                    info.number
                }
                if (!number.isNullOrBlank()) {
                    out.add(
                        mapOf(
                            "number" to number,
                            "carrier" to info.carrierName?.toString(),
                            "slot" to info.simSlotIndex + 1,
                        ),
                    )
                }
            }
            if (out.isEmpty()) {
                val tm = getSystemService(TelephonyManager::class.java)
                val line1 = tm?.line1Number
                if (!line1.isNullOrBlank()) {
                    out.add(mapOf("number" to line1, "carrier" to tm.networkOperatorName, "slot" to 1))
                }
            }
        } catch (_: Exception) {
            // Some OEM builds throw even with permission; treat as "no numbers".
        }
        return out.distinctBy { (it["number"] as String).takeLast(10) }
    }

    companion object {
        private const val REQUEST_CODE = 4711
    }
}
