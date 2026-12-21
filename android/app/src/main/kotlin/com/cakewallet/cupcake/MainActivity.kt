package com.cakewallet.cupcake

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.util.Base64
import android.util.Log
import io.flutter.embedding.android.FlutterFragmentActivity;
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterFragmentActivity() {

    private val CHANNEL = "com.cakewallet.cupcake/key"

    // Lives with the activity: the Flutter fragment attaches the engine after
    // onCreate returns, so the launch link is queued before the channel exists.
    private val guardianLinks = GuardianLinkInbox()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A restored activity or a launch from Recents carries an old intent again.
        if (savedInstanceState == null &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) {
            guardianLinks.receive(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        guardianLinks.receive(intent)
    }

    override fun cleanUpFlutterEngine(flutterEngine: io.flutter.embedding.engine.FlutterEngine) {
        guardianLinks.detach()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: io.flutter.embedding.engine.FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        guardianLinks.attach(
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, GuardianLinkInbox.CHANNEL))

        // The PIN copy for biometric unlock, as the iOS keychain item (BiometricSecret).
        val biometricSecret = BiometricSecretStore(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BiometricSecretStore.CHANNEL)
            .setMethodCallHandler { call, result ->
                biometricSecret.handle(call.method, call.arguments as? Map<*, *>, result)
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "getSigningKey") {
                val signingKey = getSigningKey()
                if (signingKey != null) {
                    result.success(signingKey)
                } else {
                    result.error("UNAVAILABLE", "Signing key not available", null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private fun getSigningKey(): String? {
        return try {
            val packageInfo: PackageInfo
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                packageInfo = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                val signatures = packageInfo.signingInfo?.apkContentsSigners
                if (signatures?.isNotEmpty() == true) {
                    val md = MessageDigest.getInstance("SHA-1")
                    val publicKey = md.digest(signatures[0].toByteArray())
                    return Base64.encodeToString(publicKey, Base64.DEFAULT)
                }
            } else {
                @Suppress("DEPRECATION")
                packageInfo = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                val signatures = packageInfo.signatures
                if (signatures?.isNotEmpty() == true) {
                    val md = MessageDigest.getInstance("SHA-1")
                    val publicKey = md.digest(signatures[0].toByteArray())
                    return Base64.encodeToString(publicKey, Base64.DEFAULT)
                }
            }
            null
        } catch (e: Exception) {
            Log.e("MainActivity", "Error getting signing key: ${e.message}")
            null
        }
    }
}

/**
 * Android side of `cupcake.guardian.links`, the same inbox as
 * `GuardianLinkInbox` in ios/Runner/AppDelegate.swift: it queues
 * `cupcake-guardian:` links (at most 8, each at most 2200 bytes, no duplicates)
 * and Dart takes them one at a time ("take", then "finish").
 */
private class GuardianLinkInbox : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "cupcake.guardian.links"
        private const val SCHEME = "cupcake-guardian"
    }

    private var channel: MethodChannel? = null
    private val urls = mutableListOf<String>()
    private var active: String? = null

    fun attach(channel: MethodChannel) {
        this.channel = channel
        channel.setMethodCallHandler(this)
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
        active = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPending" -> result.success(urls.isNotEmpty())
            "take" -> {
                if (active != null || urls.isEmpty()) {
                    result.success(null)
                } else {
                    active = urls.removeAt(0)
                    result.success(active)
                }
            }
            "finish" -> {
                active = null
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun receive(intent: Intent?) {
        if (intent?.action != Intent.ACTION_VIEW) return
        val uri = intent.data ?: return
        if (uri.scheme != SCHEME) return
        val value = uri.toString()
        if (value.toByteArray(Charsets.UTF_8).size <= 2200 && urls.size < 8 &&
            value != active && !urls.contains(value)) {
            urls.add(value)
        }
        channel?.invokeMethod("ready", null)
    }
}
