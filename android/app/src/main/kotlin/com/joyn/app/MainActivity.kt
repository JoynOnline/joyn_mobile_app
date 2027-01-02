package com.joynonline.app

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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
                } else if (call.method == "openAppOrStore") {
                    val packageName = call.argument<String>("packageName") ?: ""
                    val playStoreUrl = call.argument<String>("playStoreUrl") ?: ""
                    if (packageName.isBlank()) {
                        result.error("INVALID_PACKAGE", "Package name cannot be empty", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
                        if (launchIntent != null) {
                            launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(launchIntent)
                            result.success(true)
                        } else {
                            try {
                                val marketIntent = Intent(
                                    Intent.ACTION_VIEW,
                                    Uri.parse("market://details?id=$packageName")
                                )
                                marketIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(marketIntent)
                                result.success(true)
                            } catch (_: Exception) {
                                val webIntent = Intent(Intent.ACTION_VIEW, Uri.parse(playStoreUrl))
                                webIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(webIntent)
                                result.success(true)
                            }
                        }
                    } catch (e: Exception) {
                        result.error("OPEN_APP_FAILED", e.message, null)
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

    private fun startSmsUserConsent() {
        unregisterSmsReceiver()
        isConsentPending = false

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != SmsRetriever.SMS_RETRIEVED_ACTION) return
                val extras = intent.extras ?: return
                val status = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    extras.getParcelable(SmsRetriever.EXTRA_STATUS, Status::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    extras.get(SmsRetriever.EXTRA_STATUS) as? Status
                } ?: return

                if (status.statusCode == CommonStatusCodes.SUCCESS && !isConsentPending) {
                    val consentIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        extras.getParcelable(SmsRetriever.EXTRA_CONSENT_INTENT, Intent::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        extras.getParcelable(SmsRetriever.EXTRA_CONSENT_INTENT)
                    }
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
