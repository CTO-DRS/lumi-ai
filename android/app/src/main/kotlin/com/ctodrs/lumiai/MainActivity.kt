package com.ctodrs.lumiai

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val channelName = "com.ctodrs.lumiai/secure_storage"
    private val keyAlias = "com.ctodrs.lumiai.credentials.v1"
    private val prefsName = "lumi_secure_values"
    private val transformation = "AES/GCM/NoPadding"
    private val storageLock = Any()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method !in setOf("read", "write", "delete")) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val key = call.argument<String>("key")
                if (key.isNullOrBlank()) {
                    result.error("invalid_key", "Credential key is required", null)
                    return@setMethodCallHandler
                }
                val value = call.argument<String>("value")
                if (call.method == "write" && value == null) {
                    result.error("invalid_value", "Credential value is required", null)
                    return@setMethodCallHandler
                }

                // Encrypt/decrypt potentially large chat-history values away
                // from Android's UI thread to avoid blocking animations/input.
                Thread {
                    try {
                        val output: Any? = synchronized(storageLock) {
                            when (call.method) {
                                "read" -> readSecret(key)
                                "write" -> {
                                    writeSecret(key, value!!)
                                    null
                                }
                                "delete" -> {
                                    check(
                                        getSharedPreferences(prefsName, MODE_PRIVATE)
                                            .edit().remove(key).commit()
                                    )
                                    null
                                }
                                else -> null
                            }
                        }
                        runOnUiThread { result.success(output) }
                    } catch (error: Exception) {
                        runOnUiThread {
                            result.error(
                                "secure_storage_error",
                                "Secure credential storage failed",
                                error.javaClass.simpleName
                            )
                        }
                    }
                }.start()
            }
    }

    private fun readSecret(name: String): String? {
        val encoded = getSharedPreferences(prefsName, MODE_PRIVATE)
            .getString(name, null) ?: return null
        val packed = Base64.decode(encoded, Base64.NO_WRAP)
        require(packed.size > 12) { "Invalid encrypted value" }
        val iv = packed.copyOfRange(0, 12)
        val ciphertext = packed.copyOfRange(12, packed.size)
        val cipher = Cipher.getInstance(transformation)
        cipher.init(Cipher.DECRYPT_MODE, getOrCreateKey(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(ciphertext), Charsets.UTF_8)
    }

    private fun writeSecret(name: String, value: String) {
        val cipher = Cipher.getInstance(transformation)
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val packed = cipher.iv + encrypted
        val stored = Base64.encodeToString(packed, Base64.NO_WRAP)
        check(
            getSharedPreferences(prefsName, MODE_PRIVATE)
                .edit().putString(name, stored).commit()
        )
    }

    private fun getOrCreateKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getKey(keyAlias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore"
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                keyAlias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }
}
