package com.bumiti.bumiti_expenses

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.os.Build
import android.location.Geocoder
import android.telephony.TelephonyManager
import java.util.Locale
import android.os.PersistableBundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val folders by lazy { AioPhoneFolders(this) }
    private val mediaPicker by lazy { AioMediaPicker(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TiLyUpdateInstaller(this).register(flutterEngine.dartExecutor.binaryMessenger)
        folders.register(flutterEngine.dartExecutor.binaryMessenger)
        mediaPicker.register(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aio/usage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "device" -> {
                        val country = runCatching {
                            getSystemService(TelephonyManager::class.java)?.networkCountryIso
                        }.getOrNull().orEmpty().uppercase(Locale.ROOT)
                        result.success(mapOf(
                            "device" to "${Build.MANUFACTURER} ${Build.MODEL} · Android ${Build.VERSION.RELEASE}",
                            "country" to country
                        ))
                    }
                    "region" -> {
                        val lat = call.argument<Double>("latitude")
                        val lon = call.argument<Double>("longitude")
                        if (lat == null || lon == null || !Geocoder.isPresent()) {
                            result.success(null)
                        } else {
                            // Only when the user explicitly asks to prefill their province.
                            Thread {
                                val province = runCatching {
                                    @Suppress("DEPRECATION")
                                    Geocoder(applicationContext, Locale.forLanguageTag("vi"))
                                        .getFromLocation(lat, lon, 1)?.firstOrNull()?.adminArea
                                }.getOrNull()
                                runOnUiThread { if (!isDestroyed) result.success(province) }
                            }.start()
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tily/private_clipboard")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "protectScreen" -> {
                        if (call.arguments == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    "copy" -> {
                        val text = call.arguments as String
                        val clip = ClipData.newPlainText("All in one", text)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            clip.description.extras = PersistableBundle().apply {
                                putBoolean("android.content.extra.IS_SENSITIVE", true)
                            }
                        }
                        getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!mediaPicker.onActivityResult(requestCode, resultCode, data) &&
            !folders.onActivityResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        mediaPicker.close()
        folders.close()
        super.onDestroy()
    }
}
