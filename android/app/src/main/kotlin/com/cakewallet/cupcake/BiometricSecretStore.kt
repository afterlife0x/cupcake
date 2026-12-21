package com.cakewallet.cupcake

import android.app.Activity
import android.content.Context
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.MethodChannel
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.spec.MGF1ParameterSpec
import java.security.spec.X509EncodedKeySpec
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.spec.OAEPParameterSpec
import javax.crypto.spec.PSource

/**
 * `cupcake.biometric_secret` on Android: the PIN copy for biometric unlock, readable only
 * after a strong biometric, as the iOS keychain item (`.biometryCurrentSet`) is.
 *
 * An RSA key in the Android Keystore that needs a class 3 biometric for every use and is
 * invalidated when a biometric is enrolled. Values are encrypted with its public key (no
 * prompt) and stored in app-private preferences; only the Keystore can decrypt them, after
 * BiometricPrompt. Android 11 or newer; older versions report nothing stored.
 */
class BiometricSecretStore(private val activity: Activity) {
    companion object {
        const val CHANNEL = "cupcake.biometric_secret"
        private const val KEY_ALIAS = "cupcake.biometric_secret.v1"
        private const val PREFERENCES = "cupcake.biometric_secret"
        private const val TRANSFORMATION = "RSA/ECB/OAEPWithSHA-256AndMGF1Padding"
        // The Keystore implements MGF1 with SHA-1 for OAEP decryption.
        private val OAEP = OAEPParameterSpec(
            "SHA-256", "MGF1", MGF1ParameterSpec.SHA1, PSource.PSpecified.DEFAULT)
    }

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val preferences = activity.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    fun handle(method: String, arguments: Map<*, *>?, result: MethodChannel.Result) {
        when (method) {
            "store" -> {
                val id = arguments?.get("id") as? String
                val value = arguments?.get("value") as? String
                if (id.isNullOrEmpty() || value == null) return result.success(false)
                io.execute {
                    val stored = try { store(id, value) } catch (e: Exception) { false }
                    main.post { result.success(stored) }
                }
            }
            "read" -> {
                val id = arguments?.get("id") as? String
                val reason = (arguments?.get("reason") as? String).orEmpty()
                if (id.isNullOrEmpty()) return result.success(null)
                read(id, reason) { value -> main.post { result.success(value) } }
            }
            "deleteAll" -> io.execute {
                deleteAll()
                main.post { result.success(null) }
            }
            else -> result.notImplemented()
        }
    }

    private fun supported(): Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
        activity.getSystemService(BiometricManager::class.java)
            ?.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) ==
            BiometricManager.BIOMETRIC_SUCCESS

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    /** False when there is no strong biometric enrolled or the Keystore refuses the key. */
    private fun store(id: String, value: String): Boolean {
        if (!supported()) return false
        val store = keyStore()
        if (!store.containsAlias(KEY_ALIAS)) {
            val spec = KeyGenParameterSpec.Builder(KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(2048)
                .setDigests(KeyProperties.DIGEST_SHA256)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_RSA_OAEP)
                .setUserAuthenticationRequired(true)
                .setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                .setInvalidatedByBiometricEnrollment(true)
                .build()
            KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_RSA, "AndroidKeyStore")
                .apply { initialize(spec) }
                .generateKeyPair()
        }
        // Encrypt with a plain copy of the public key: public key use needs no prompt.
        val certificate = store.getCertificate(KEY_ALIAS) ?: return false
        val publicKey = KeyFactory.getInstance(certificate.publicKey.algorithm)
            .generatePublic(X509EncodedKeySpec(certificate.publicKey.encoded))
        val cipher = Cipher.getInstance(TRANSFORMATION).apply {
            init(Cipher.ENCRYPT_MODE, publicKey, OAEP)
        }
        val sealed = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return preferences.edit().putString(id, Base64.encodeToString(sealed, Base64.NO_WRAP)).commit()
    }

    /** Null when cancelled, failed, nothing is stored, or the enrollment changed. */
    private fun read(id: String, reason: String, done: (String?) -> Unit) {
        val sealed = preferences.getString(id, null)?.let { Base64.decode(it, Base64.NO_WRAP) }
        if (sealed == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return done(null)
        val cipher: Cipher
        try {
            val key = keyStore().getKey(KEY_ALIAS, null) as? PrivateKey ?: return done(null)
            cipher = Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.DECRYPT_MODE, key, OAEP) }
        } catch (e: KeyPermanentlyInvalidatedException) {
            // A biometric was enrolled since: the copy is gone, as on iOS.
            deleteAll()
            return done(null)
        } catch (e: Exception) {
            return done(null)
        }
        val prompt = BiometricPrompt.Builder(activity)
            .setTitle(reason.ifEmpty { "Authenticate" })
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .setNegativeButton(activity.getString(android.R.string.cancel), activity.mainExecutor) { _, _ ->
                done(null)
            }
            .build()
        prompt.authenticate(BiometricPrompt.CryptoObject(cipher), CancellationSignal(), activity.mainExecutor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    val plain = try {
                        result.cryptoObject?.cipher?.doFinal(sealed)
                    } catch (e: Exception) {
                        null
                    }
                    done(plain?.let { bytes -> String(bytes, Charsets.UTF_8).also { bytes.fill(0) } })
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) = done(null)
            })
    }

    private fun deleteAll() {
        try {
            keyStore().deleteEntry(KEY_ALIAS)
        } catch (e: Exception) {
            // Nothing stored yet.
        }
        preferences.edit().clear().commit()
    }
}
