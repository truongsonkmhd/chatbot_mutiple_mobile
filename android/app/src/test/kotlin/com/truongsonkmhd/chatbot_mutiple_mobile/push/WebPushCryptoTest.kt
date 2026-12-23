package com.truongsonkmhd.chatbot_mutiple_mobile.push

import com.google.crypto.tink.apps.fixed_webpush.WebPushHybridDecrypt
import com.google.crypto.tink.apps.fixed_webpush.WebPushHybridEncrypt
import java.security.GeneralSecurityException
import java.security.KeyPairGenerator
import java.security.interfaces.ECPrivateKey
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

/** Connector khai báo tink bản khác bản app dùng: giữ cho phần giải mã luôn chạy. */
class WebPushCryptoTest {
    private val auth = ByteArray(16) { it.toByte() }
    private val keys = KeyPairGenerator.getInstance("EC")
        .apply { initialize(ECGenParameterSpec("secp256r1")) }
        .generateKeyPair()

    private fun decrypt(sealed: ByteArray, secret: ByteArray) = WebPushHybridDecrypt.Builder()
        .withAuthSecret(secret)
        .withRecipientPublicKey(keys.public as ECPublicKey)
        .withRecipientPrivateKey(keys.private as ECPrivateKey)
        .build()
        .decrypt(sealed, null)

    @Test
    fun `giai ma aes128gcm`() {
        val sealed = WebPushHybridEncrypt.Builder()
            .withAuthSecret(auth)
            .withRecipientPublicKey(keys.public as ECPublicKey)
            .build()
            .encrypt("Chào bạn".toByteArray(), null)
        assertEquals("Chào bạn", decrypt(sealed, auth).toString(Charsets.UTF_8))
        assertThrows(GeneralSecurityException::class.java) { decrypt(sealed, ByteArray(16)) }
    }
}
