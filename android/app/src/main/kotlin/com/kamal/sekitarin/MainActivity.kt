package com.kamal.sekitarin

import android.app.NotificationChannel
import android.app.NotificationManager
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.os.Handler
import android.os.Looper
import java.util.UUID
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
    private var pipLandscape = false
    private var proximityWakeLock: PowerManager.WakeLock? = null
    private var pipChannel: MethodChannel? = null
    private var thermalChannel: MethodChannel? = null

    @RequiresApi(Build.VERSION_CODES.O)
    private fun buildPipParams(landscape: Boolean = pipLandscape): PictureInPictureParams {
        val ratio = if (landscape) Rational(16, 9) else Rational(3, 4)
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
                        pipLandscape = call.argument<Boolean>("landscape")
                            ?: (resources.configuration.orientation ==
                                Configuration.ORIENTATION_LANDSCAPE)
                        if (supportsPip() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            try {
                                setPictureInPictureParams(buildPipParams(pipLandscape))
                            } catch (_: Exception) {
                            }
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        thermalChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "sekitarin/thermal_printer"
        )
        thermalChannel!!.setMethodCallHandler { call, result ->
            when (call.method) {
                "listPrinters" -> {
                    try {
                        val manager =
                            getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
                        val adapter = manager.adapter
                        if (adapter == null) {
                            result.error("unsupported", "Bluetooth tidak didukung.", null)
                            return@setMethodCallHandler
                        }
                        if (!adapter.isEnabled) {
                            result.error("bluetooth_off", "Bluetooth mati.", null)
                            return@setMethodCallHandler
                        }
                        val devices = adapter.bondedDevices.map { device ->
                            mapOf(
                                "name" to (device.name ?: device.address),
                                "address" to device.address
                            )
                        }
                        result.success(devices)
                    } catch (error: SecurityException) {
                        result.error("permission", error.message, null)
                    } catch (error: Exception) {
                        result.error("list_failed", error.message, null)
                    }
                }
                "openBluetoothSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                        result.success(true)
                    } catch (error: Exception) {
                        result.success(false)
                    }
                }
                "print" -> {
                    val address = call.argument<String>("address")
                    val bytes = call.argument<ByteArray>("data")
                    if (address.isNullOrBlank() || bytes == null) {
                        result.error("validation", "Printer atau data tidak valid.", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        val main = Handler(Looper.getMainLooper())
                        var socket: BluetoothSocket? = null
                        try {
                            val manager =
                                getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
                            val adapter = manager.adapter
                            if (adapter == null) {
                                throw IllegalStateException("Bluetooth tidak didukung.")
                            }
                            if (!adapter.isEnabled) {
                                throw IllegalStateException("Bluetooth mati.")
                            }
                            try {
                                adapter.cancelDiscovery()
                            } catch (_: Exception) {
                            }
                            val device: BluetoothDevice = adapter.getRemoteDevice(address)
                            val uuid = UUID.fromString(
                                "00001101-0000-1000-8000-00805F9B34FB"
                            )
                            socket = try {
                                device.createRfcommSocketToServiceRecord(uuid)
                            } catch (_: Exception) {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.GINGERBREAD_MR1) {
                                    device.createInsecureRfcommSocketToServiceRecord(uuid)
                                } else {
                                    throw IllegalStateException("Gagal membuat koneksi printer.")
                                }
                            }
                            socket.connect()
                            val output = socket.outputStream
                            output.write(bytes)
                            output.flush()
                            Thread.sleep(300)
                            main.post { result.success(true) }
                        } catch (error: SecurityException) {
                            main.post { result.error("permission", error.message, null) }
                        } catch (error: Exception) {
                            main.post {
                                result.error("print_failed", error.message ?: "Gagal mencetak.", null)
                            }
                        } finally {
                            try {
                                socket?.close()
                            } catch (_: Exception) {
                            }
                        }
                    }.start()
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
            enterPip(pipLandscape)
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

            // High-priority order channel with the bundled ByDerr chime
            // (Shopee-like heads-up notification with a custom sound).
            val orderChannel = NotificationChannel(
                "sekitar_order",
                "Order & Pesanan",
                NotificationManager.IMPORTANCE_HIGH
            )
            orderChannel.description = "Order baru, tawaran, dan pembaruan pesanan"
            orderChannel.enableVibration(true)
            orderChannel.vibrationPattern = longArrayOf(0, 350, 150, 350)
            orderChannel.enableLights(true)
            orderChannel.setShowBadge(true)
            val orderSound = android.net.Uri.parse(
                "android.resource://" + packageName + "/raw/order_chime"
            )
            orderChannel.setSound(orderSound, attributes)
            manager.createNotificationChannel(orderChannel)

            // v2: looping chime for order/offer alerts (channel sounds are
            // immutable after creation, hence the new id).
            val orderLoopChannel = NotificationChannel(
                "sekitar_order_v2",
                "Order & Pesanan (Berulang)",
                NotificationManager.IMPORTANCE_HIGH
            )
            orderLoopChannel.description = "Order baru dan tawaran dengan nada berulang"
            orderLoopChannel.enableVibration(true)
            orderLoopChannel.vibrationPattern = longArrayOf(0, 350, 150, 350, 150, 350)
            orderLoopChannel.enableLights(true)
            orderLoopChannel.setShowBadge(true)
            val orderLoopSound = android.net.Uri.parse(
                "android.resource://" + packageName + "/raw/order_chime_loop"
            )
            orderLoopChannel.setSound(orderLoopSound, attributes)
            manager.createNotificationChannel(orderLoopChannel)
        }
    }
}
