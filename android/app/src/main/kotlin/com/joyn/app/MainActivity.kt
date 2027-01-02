package com.joynonline.app

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
import android.os.Parcelable
import androidx.core.content.ContextCompat
import com.google.android.gms.auth.api.phone.SmsRetriever
import com.google.android.gms.common.api.CommonStatusCodes
import com.google.android.gms.common.api.Status
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener

class MainActivity : FlutterActivity() {
    private val channelName = "com.joynonline.app/launcher"
    private val smsChannelName = "com.joynonline.app/sms_consent"
    private val installReferrerChannelName = "com.joynonline.app/install_referrer"
    private val smsConsentRequestCode = 9001

    private var smsMethodChannel: MethodChannel? = null
    private var smsReceiver: BroadcastReceiver? = null
    private var isConsentPending = false
    private var printer: PrinterChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        printer = PrinterChannel(this, flutterEngine.dartExecutor.binaryMessenger)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "openUrl") {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.error("INVALID_URL", "URL cannot be empty", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("LAUNCH_FAILED", e.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        smsMethodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, smsChannelName)
        smsMethodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "startSmsUserConsent" -> {
                    startSmsUserConsent()
                    result.success(true)
                }
                "stopSmsUserConsent" -> {
                    unregisterSmsReceiver()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, installReferrerChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "getInstallReferrer") {
                    fetchInstallReferrer(result)
                } else {
                    result.notImplemented()
                }
            }
    }

    /**
     * Reads the raw Google Play install referrer string (e.g. "utm_source=x&gclid=y").
     * Replies with null when Play has no referrer, and with an error if the service
     * cannot be reached, so Dart can retry on a later launch.
     */
    private fun fetchInstallReferrer(result: MethodChannel.Result) {
        var replied = false
        fun reply(action: () -> Unit) {
            if (replied) return
            replied = true
            action()
        }

        val client = try {
            InstallReferrerClient.newBuilder(this).build()
        } catch (e: Exception) {
            result.error("REFERRER_UNAVAILABLE", e.message, null)
            return
        }

        try {
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(responseCode: Int) {
                    if (responseCode == InstallReferrerClient.InstallReferrerResponse.OK) {
                        try {
                            val referrer = client.installReferrer.installReferrer
                            reply { result.success(referrer) }
                        } catch (e: Exception) {
                            reply { result.error("REFERRER_READ_FAILED", e.message, null) }
                        }
                    } else {
                        reply { result.error("REFERRER_RESPONSE_$responseCode", null, null) }
                    }
                    try {
                        client.endConnection()
                    } catch (_: Exception) {
                    }
                }

                override fun onInstallReferrerServiceDisconnected() {
                    reply { result.error("REFERRER_DISCONNECTED", null, null) }
                }
            })
        } catch (e: Exception) {
            reply { result.error("REFERRER_START_FAILED", e.message, null) }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        printer?.dispose()
        printer = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PrinterChannel.PERMISSION_REQUEST) printer?.onPermissionAnswer()
    }

    private fun startSmsUserConsent() {
        unregisterSmsReceiver()
        isConsentPending = false

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != SmsRetriever.SMS_RETRIEVED_ACTION) return
                val extras = intent.extras ?: return
                // Avoid the typed Bundle getter, which can crash on Android 13.
                @Suppress("DEPRECATION")
                val status = extras.getParcelable<Parcelable>(SmsRetriever.EXTRA_STATUS) as? Status
                    ?: return

                if (status.statusCode == CommonStatusCodes.SUCCESS && !isConsentPending) {
                    @Suppress("DEPRECATION")
                    val consentIntent = extras.getParcelable<Parcelable>(
                        SmsRetriever.EXTRA_CONSENT_INTENT
                    ) as? Intent
                    if (consentIntent != null) {
                        isConsentPending = true
                        try {
                            @Suppress("DEPRECATION")
                            startActivityForResult(consentIntent, smsConsentRequestCode)
                        } catch (_: Exception) {
                            isConsentPending = false
                        }
                    }
                }
            }
        }

        smsReceiver = receiver
        val filter = IntentFilter(SmsRetriever.SMS_RETRIEVED_ACTION)
        ContextCompat.registerReceiver(
            this,
            receiver,
            filter,
            SmsRetriever.SEND_PERMISSION,
            null,
            ContextCompat.RECEIVER_EXPORTED
        )

        SmsRetriever.getClient(this).startSmsUserConsent(null)
    }

    private fun unregisterSmsReceiver() {
        smsReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {
            }
        }
        smsReceiver = null
        isConsentPending = false
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == PrinterChannel.ENABLE_REQUEST) printer?.onEnableAnswer()
        if (requestCode == smsConsentRequestCode) {
            isConsentPending = false
            if (resultCode == Activity.RESULT_OK && data != null) {
                val message = data.getStringExtra(SmsRetriever.EXTRA_SMS_MESSAGE)
                if (!message.isNullOrBlank()) {
                    smsMethodChannel?.invokeMethod("onSmsReceived", message)
                }
            }
        }
    }

    override fun onDestroy() {
        unregisterSmsReceiver()
        super.onDestroy()
    }
}
