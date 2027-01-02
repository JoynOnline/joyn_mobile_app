package com.joynonline.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Raw bytes to and from a label printer over Bluetooth Classic (SPP).
 *
 * Connecting and writing block, so they run on [worker], one at a time. Replies
 * and events always go back on the main thread. Permission is checked before
 * every call that needs it, hence the lint suppression.
 */
@SuppressLint("MissingPermission")
class PrinterChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val methods = MethodChannel(messenger, "label_printer/methods")
    private val events = EventChannel(messenger, "label_printer/events")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val adapter: BluetoothAdapter? =
        (activity.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager?)?.adapter

    private var sink: EventChannel.EventSink? = null
    private var readyResult: MethodChannel.Result? = null
    private var receiver: BroadcastReceiver? = null
    private var powerReceiver: BroadcastReceiver? = null
    private var disposed = false

    /** The live connection. Closing any other socket is never "lost". */
    @Volatile
    private var socket: BluetoothSocket? = null

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    fun dispose() {
        disposed = true
        stopSearch()
        stopWatchingPower()
        closeSocket()
        worker.shutdownNow()
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        this.sink = sink
        watchPower()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        stopWatchingPower()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "bluetoothState" -> result.success(bluetoothState())
            "ensureReady" -> ensureReady(result)
            "openSettings" -> openSettings(result)
            "pairedDevices" -> whenReady(result) { bluetooth ->
                result.success(
                    bluetooth.bondedDevices
                        .filter { it.type != BluetoothDevice.DEVICE_TYPE_LE }
                        .map(::describe)
                )
            }
            "startSearch" -> whenReady(result) { bluetooth ->
                when {
                    !canFindNewDevices() -> result.error(
                        "location",
                        "Turn on location to find a new printer. This version of Android " +
                            "needs it to search for Bluetooth devices.",
                        null,
                    )
                    startSearch(bluetooth) -> result.success(null)
                    else ->
                        result.error("search", "Could not search for printers. Try again.", null)
                }
            }
            "stopSearch" -> {
                stopSearch()
                result.success(null)
            }
            "connect" -> whenReady(result) { connect(it, call.arguments as String, result) }
            "disconnect" -> {
                closeSocket()
                result.success(null)
            }
            "write" -> write(call.arguments as ByteArray, result)
            else -> result.notImplemented()
        }
    }

    // Permission and power

    private val permissions: Array<String> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }

    private val deniedMessage =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            "Allow Nearby devices for JOYN in your phone's settings."
        } else {
            "Allow Location for JOYN in your phone's settings. This version of Android " +
                "needs it to find Bluetooth printers."
        }

    private fun hasPermission() = permissions.all {
        ContextCompat.checkSelfPermission(activity, it) == PackageManager.PERMISSION_GRANTED
    }

    private fun bluetoothState() = when {
        adapter == null -> "unsupported"
        !hasPermission() -> "notAllowed"
        !adapter.isEnabled -> "off"
        else -> "on"
    }

    private fun openSettings(result: MethodChannel.Result) {
        try {
            activity.startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", activity.packageName, null),
                )
            )
            result.success(null)
        } catch (_: ActivityNotFoundException) {
            result.error("settings", "Open your phone's settings, then Apps, then JOYN.", null)
        }
    }

    private fun watchPower() {
        stopWatchingPower()
        val watcher = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                sink?.success(mapOf("type" to "bluetooth"))
            }
        }
        ContextCompat.registerReceiver(
            activity,
            watcher,
            IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED),
            ContextCompat.RECEIVER_EXPORTED,
        )
        powerReceiver = watcher
    }

    private fun stopWatchingPower() {
        powerReceiver?.let(activity::unregisterReceiver)
        powerReceiver = null
    }

    private fun whenReady(result: MethodChannel.Result, action: (BluetoothAdapter) -> Unit) {
        val bluetooth = adapter
        when {
            bluetooth == null ->
                result.error("unsupported", "This phone has no Bluetooth.", null)
            !hasPermission() ->
                result.error("denied", deniedMessage, null)
            !bluetooth.isEnabled ->
                result.error("off", "Turn on Bluetooth to use the printer.", null)
            else -> action(bluetooth)
        }
    }

    private fun ensureReady(result: MethodChannel.Result) {
        if (readyResult != null) {
            result.error("busy", "Answer the Bluetooth question on screen first.", null)
            return
        }
        when {
            adapter != null && !hasPermission() -> {
                readyResult = result
                activity.requestPermissions(permissions, PERMISSION_REQUEST)
            }
            adapter?.isEnabled == false -> askToEnable(result)
            else -> whenReady(result) { result.success(null) }
        }
    }

    private fun askToEnable(result: MethodChannel.Result) {
        readyResult = result
        @Suppress("DEPRECATION")
        activity.startActivityForResult(
            Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), ENABLE_REQUEST
        )
    }

    fun onPermissionAnswer() {
        val result = readyResult ?: return
        readyResult = null
        if (hasPermission() && adapter?.isEnabled == false) askToEnable(result)
        else whenReady(result) { result.success(null) }
    }

    fun onEnableAnswer() {
        val result = readyResult ?: return
        readyResult = null
        whenReady(result) { result.success(null) }
    }

    // Searching

    /** Before Android 12 a search silently finds nothing while location is off. */
    private fun canFindNewDevices(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) return true
        val location = activity.getSystemService(Context.LOCATION_SERVICE) as LocationManager?
        return location != null && LocationManagerCompat.isLocationEnabled(location)
    }

    private fun startSearch(bluetooth: BluetoothAdapter): Boolean {
        stopSearch()
        val found = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                when (intent.action) {
                    BluetoothDevice.ACTION_FOUND -> {
                        val device = deviceFrom(intent) ?: return
                        // The printer's low-energy twin cannot be used here.
                        if (device.type == BluetoothDevice.DEVICE_TYPE_LE) return
                        if (device.name.isNullOrBlank()) return
                        sink?.success(describe(device) + ("type" to "found"))
                    }
                    BluetoothAdapter.ACTION_DISCOVERY_FINISHED ->
                        sink?.success(mapOf("type" to "searchFinished"))
                }
            }
        }
        val filter = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_FOUND)
            addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
        }
        ContextCompat.registerReceiver(activity, found, filter, ContextCompat.RECEIVER_EXPORTED)
        receiver = found
        if (bluetooth.startDiscovery()) return true
        stopSearch()
        return false
    }

    private fun stopSearch() {
        receiver?.let(activity::unregisterReceiver)
        receiver = null
        if (hasPermission()) adapter?.cancelDiscovery()
    }

    @Suppress("DEPRECATION")
    private fun deviceFrom(intent: Intent): BluetoothDevice? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        }

    private fun describe(device: BluetoothDevice) =
        mapOf("name" to (device.name ?: device.address), "address" to device.address)

    // Connection

    private fun connect(
        bluetooth: BluetoothAdapter,
        address: String,
        result: MethodChannel.Result,
    ) {
        stopSearch() // Searching slows connecting down.
        closeSocket()
        val device = bluetooth.getRemoteDevice(address)
        worker.execute {
            val opened = open(device)
            main.post {
                if (disposed) {
                    opened?.closeQuietly()
                } else if (opened == null) {
                    result.error(
                        "connect",
                        "Could not connect. Check the printer is on and nearby, " +
                            "and close FlashLabel Pro.",
                        null,
                    )
                } else {
                    socket = opened
                    Thread({ readLoop(opened) }, "printer-reader").start()
                    result.success(null)
                }
            }
        }
    }

    /** Tries a paired connection first, then one that needs no pairing. */
    private fun open(device: BluetoothDevice): BluetoothSocket? {
        val attempts = listOf(
            { device.createRfcommSocketToServiceRecord(SERIAL_PORT) },
            { device.createInsecureRfcommSocketToServiceRecord(SERIAL_PORT) },
        )
        for (create in attempts) {
            var candidate: BluetoothSocket? = null
            try {
                candidate = create()
                candidate.connect()
                return candidate
            } catch (_: IOException) {
                candidate?.closeQuietly()
            } catch (_: SecurityException) {
                candidate?.closeQuietly()
            }
        }
        return null
    }

    private fun readLoop(from: BluetoothSocket) {
        val buffer = ByteArray(1024)
        try {
            while (true) {
                val count = from.inputStream.read(buffer)
                if (count < 0) break
                val bytes = buffer.copyOf(count)
                main.post { sink?.success(mapOf("type" to "data", "bytes" to bytes)) }
            }
        } catch (_: IOException) {
            // Closed by either side; handled below.
        }
        main.post {
            if (socket === from) {
                closeSocket()
                sink?.success(mapOf("type" to "lost"))
            }
        }
    }

    private fun write(bytes: ByteArray, result: MethodChannel.Result) {
        val target = socket
        if (target == null) {
            result.error("lost", "The printer is not connected.", null)
            return
        }
        worker.execute {
            try {
                for (start in bytes.indices step CHUNK) {
                    target.outputStream.write(bytes, start, minOf(CHUNK, bytes.size - start))
                    Thread.sleep(CHUNK_PAUSE_MS)
                }
                target.outputStream.flush()
                main.post { result.success(null) }
            } catch (_: IOException) {
                main.post {
                    result.error(
                        "lost",
                        "The connection to the printer was lost. " +
                            "Check the label before printing again.",
                        null,
                    )
                }
            } catch (_: InterruptedException) {
                // The app is closing, so there is nobody left to tell.
            }
        }
    }

    private fun closeSocket() {
        val old = socket
        socket = null
        old?.closeQuietly()
    }

    private fun BluetoothSocket.closeQuietly() {
        try {
            close()
        } catch (_: IOException) {
            // Nothing left to do with it.
        }
    }

    companion object {
        const val PERMISSION_REQUEST = 4101
        const val ENABLE_REQUEST = 4102
        // Small pieces with a pause, so the printer's memory never overflows.
        private const val CHUNK = 512
        private const val CHUNK_PAUSE_MS = 15L
        private val SERIAL_PORT: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    }
}
