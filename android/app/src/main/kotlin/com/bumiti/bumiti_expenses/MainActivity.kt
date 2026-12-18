package com.bumiti.bumiti_expenses

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.provider.AlarmClock
import android.os.Build
import android.os.PersistableBundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val folders by lazy { AioPhoneFolders(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TiLyUpdateInstaller(this).register(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aio/alarm")
            .setMethodCallHandler { call, result ->
                val intent = when (call.method) {
                    "show" -> Intent(AlarmClock.ACTION_SHOW_ALARMS)
                    "set" -> Intent(AlarmClock.ACTION_SET_ALARM).apply {
                        putExtra(AlarmClock.EXTRA_HOUR, call.argument<Int>("hour") ?: 0)
                        putExtra(AlarmClock.EXTRA_MINUTES, call.argument<Int>("minute") ?: 0)
                        putExtra(AlarmClock.EXTRA_MESSAGE, "All in one")
                        putExtra(AlarmClock.EXTRA_SKIP_UI, false)
                    }
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                try {
                    startActivity(intent)
                    result.success(null)
                } catch (_: android.content.ActivityNotFoundException) {
                    result.error("missing", "Clock unavailable", null)
                } catch (_: SecurityException) {
                    result.error("denied", "Clock unavailable", null)
                }
            }
        folders.register(flutterEngine.dartExecutor.binaryMessenger)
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
        if (!folders.onActivityResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        folders.close()
        super.onDestroy()
    }
}
