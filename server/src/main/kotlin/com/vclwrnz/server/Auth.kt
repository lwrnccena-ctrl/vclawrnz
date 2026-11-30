package com.vclwrnz.server

import java.security.MessageDigest

data class Identity(val uid: String, val name: String, val pic: String? = null)

/**
 * Everyone plays as a GUEST. The phone makes a long random secret once and keeps it; it sends "guest:<secret>" and we turn the
 * secret into an id (a hash, so the secret itself is never stored). Whoever knows the secret is that player, which is also how a
 * dropped player gets their seat back. Run behind https (Cloud Run does), so the secret is never sent in the clear.
 */
object Auth {
    fun verify(token: String?, name: String?, pic: String? = null): Identity? {
        if (token == null || !token.startsWith("guest:")) return null
        val secret = token.removePrefix("guest:")
        if (secret.length < 32 || secret.length > 200) return null
        val uid = MessageDigest.getInstance("SHA-256").digest(secret.toByteArray()).joinToString("") { "%02x".format(it) }.take(32)
        val okPic = pic?.takeIf { it.length in 1..24000 && it.all { c -> c.isLetterOrDigit() || c == '+' || c == '/' || c == '=' } }
        return Identity(uid, (name ?: "Player").trim().take(16).ifBlank { "Player" }, okPic)
    }
}
