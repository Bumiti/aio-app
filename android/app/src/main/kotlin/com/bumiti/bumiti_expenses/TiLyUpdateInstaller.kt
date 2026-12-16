package com.bumiti.bumiti_expenses

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

class TiLyUpdateProvider : FileProvider()

internal class TiLyUpdateInstaller(private val activity: Activity) {
    private val manager = activity.packageManager
    private val packageName = activity.packageName
    private val updateFile = File(activity.cacheDir, "tily-updates/all-in-one-update.apk")

    @Suppress("DEPRECATION")
    private val signatureFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
        PackageManager.GET_SIGNING_CERTIFICATES
    } else {
        PackageManager.GET_SIGNATURES
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "tily/update").setMethodCallHandler { call, result ->
            when (call.method) {
                "version" -> {
                    val current = installedPackage()
                    result.success(mapOf("name" to current.versionName, "code" to versionCode(current)))
                }
                "permission" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.fromParts("package", packageName, null),
                        )
                        activity.startActivity(intent)
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("installer_unavailable", null, null)
                    }
                }
                "install" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !manager.canRequestPackageInstalls()
                    ) {
                        result.success(false)
                    } else {
                        verifyAndInstall(call.arguments as? String, result)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun verifyAndInstall(expectedVersion: String?, result: MethodChannel.Result) {
        Thread {
            val verified = try {
                isVerifiedUpdate(expectedVersion)
            } catch (error: Exception) {
                false
            }
            activity.runOnUiThread {
                if (!verified) {
                    result.error("invalid_apk", null, null)
                    return@runOnUiThread
                }
                try {
                    val uri = FileProvider.getUriForFile(activity, "$packageName.tily_updates", updateFile)
                    val intent = Intent(Intent.ACTION_VIEW)
                        .setDataAndType(uri, "application/vnd.android.package-archive")
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    activity.startActivity(intent)
                    result.success(true)
                } catch (error: Exception) {
                    result.error("installer_unavailable", null, null)
                }
            }
        }.start()
    }

    @Suppress("DEPRECATION")
    private fun isVerifiedUpdate(expectedVersion: String?): Boolean {
        if (!updateFile.isFile || expectedVersion == null) return false
        val candidate = manager.getPackageArchiveInfo(updateFile.absolutePath, signatureFlags) ?: return false
        val current = installedPackage(signatureFlags)
        val currentSigners = signers(current)
        return candidate.packageName == packageName &&
            candidate.versionName == expectedVersion &&
            versionCode(candidate) > versionCode(current) &&
            currentSigners.isNotEmpty() &&
            signers(candidate) == currentSigners
    }

    @Suppress("DEPRECATION")
    private fun installedPackage(flags: Int = 0): PackageInfo =
        manager.getPackageInfo(packageName, flags)

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners
        } else {
            info.signatures
        }
        return signatures.orEmpty().map { it.toCharsString() }.toSet()
    }
}
