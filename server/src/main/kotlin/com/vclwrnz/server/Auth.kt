package com.vclwrnz.server

import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth

data class Identity(val uid: String, val name: String)

/**
 * Who is this? Real use: the phone sends its Firebase ID token and we check it with Google (firebase-admin finds its credentials
 * on Cloud Run by itself). For testing without Firebase, start the server with DEV_AUTH=1 and send the token "dev:SomeName".
 */
object Auth {
    private val dev = System.getenv("DEV_AUTH") == "1"

    init {
        if (!dev && FirebaseApp.getApps().isEmpty()) FirebaseApp.initializeApp()
    }

    fun verify(token: String?, fallbackName: String?): Identity? {
        if (token.isNullOrBlank()) return null
        if (dev) {
            if (!token.startsWith("dev:")) return null
            val n = token.removePrefix("dev:").take(20).ifBlank { "Player" }
            return Identity("dev-$n", n)
        }
        return try {
            val t = FirebaseAuth.getInstance().verifyIdToken(token)
            Identity(t.uid, (fallbackName ?: t.name ?: "Player").take(20))
        } catch (_: Exception) { null }
    }
}
