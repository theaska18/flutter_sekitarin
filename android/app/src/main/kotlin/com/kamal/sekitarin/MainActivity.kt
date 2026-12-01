package com.kamal.sekitarin

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.util.Rational
import androidx.annotation.RequiresApi
import android.provider.Settings
import android.view.WindowManager
import com.hiennv.flutter_callkit_incoming.CallkitIncomingActivity
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var autoPip = false
    private var proximityWakeLock: PowerManager.WakeLock? = null
    private var pipChannel: MethodChannel? = null

    @RequiresApi(Build.VERSION_CODES.O)
    private fun buildPipParams(landscape: Boolean = false): PictureInPictureParams {
        val ratio = if (landscape) Rational(16, 9) else Rational(9, 16)
        val builder = PictureInPictureParams.Builder().setAspectRatio(ratio)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(autoPip)
            builder.setSeamlessResizeEnabled(true)
        }
        return builder.build()
    }

    @RequiresApi(Build.VERSION_CODES.O)
    private fun supportsPip(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    @RequiresApi(Build.VERSION_CODES.O)
    private fun enterPip(landscape: Boolean): Boolean {
        if (!supportsPip()) return false
        return try {
            enterPictureInPictureMode(buildPipParams(landscape))
        } catch (error: Exception) {
            false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sekitarin/installer")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstall" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }
                    "openSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                )
                            )
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        pipChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "sekitarin/picture_in_picture"
        )
        pipChannel!!
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSupported" -> result.success(supportsPip())
                    "enter" -> {
                        val landscape = call.argument<Boolean>("landscape") ?: false
                        result.success(enterPip(landscape))
                    }
                    "dismissCallkitPage" -> {
                        try {
                            CallkitIncomingActivity.finishIfOpen()
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "closeIfInPip" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                isInPictureInPictureMode
                            ) {
                                finishAndRemoveTask()
                            }
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "bringToFront" -> {
                        try {
                            // singleTask reuses the existing instance/task, so
                            // accepting a call never opens a second app window.
                            val intent = Intent(this, MainActivity::class.java).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (error: Exception) {
                            result.success(false)
                        }
                    }
                    "keepScreenOn" -> {
                        val keep = call.argument<Boolean>("enable") ?: false
                        try {
                            if (keep) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                            result.success(true)
                        } catch (error: Exception) {
                            result.success(false)
                        }
                    }
                    "proximity" -> {
                        val enable = call.argument<Boolean>("enable") ?: false
                        try {
                            if (enable) {
                                if (proximityWakeLock == null) {
                                    val manager =
                                        getSystemService(Context.POWER_SERVICE) as PowerManager
                                    proximityWakeLock = manager.newWakeLock(
                                        PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK,
                                        "sekitarin:proximity"
                                    )
                                    proximityWakeLock?.setReferenceCounted(false)
                                }
                                proximityWakeLock?.acquire()
                            } else {
                                proximityWakeLock?.release()
                                proximityWakeLock = null
                            }
                            result.success(true)
                        } catch (error: Exception) {
                            result.success(false)
                        }
                    }
                    "setAutoEnter" -> {
                        autoPip = call.argument<Boolean>("enabled") ?: false
                        if (supportsPip() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            try {
                                val landscape = resources.configuration.orientation ==
                                    Configuration.ORIENTATION_LANDSCAPE
                                setPictureInPictureParams(buildPipParams(landscape))
                            } catch (_: Exception) {
                            }
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        pipChannel?.invokeMethod("pipModeChanged", isInPictureInPictureMode)
    }

    override fun onUserLeaveHint() {
        if (autoPip && supportsPip() && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            val landscape = resources.configuration.orientation ==
                Configuration.ORIENTATION_LANDSCAPE
            enterPip(landscape)
        }
        super.onUserLeaveHint()
    }

    override fun onDestroy() {
        try {
            proximityWakeLock?.release()
        } catch (_: Exception) {
        }
        proximityWakeLock = null
        super.onDestroy()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            val channel = NotificationChannel(
                "sekitar_chat",
                "Chat Sekitarin",
                NotificationManager.IMPORTANCE_HIGH
            )
            channel.description = "Pesan dan notifikasi chat Sekitarin"
            channel.enableVibration(true)
            channel.enableLights(true)
            channel.setShowBadge(true)
            val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .build()
            channel.setSound(soundUri, attributes)
            manager.createNotificationChannel(channel)
        }
    }
}
