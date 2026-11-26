package com.vclwrnz.tongitstv.game

import android.app.Activity
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.GoogleAuthProvider
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/**
 * Sign in with your Google account (Firebase) and your progress (chips, coins, rounds) is saved to it and loaded back on any
 * device. It stays switched off (available = false) until google-services.json from your free Firebase project is in the app
 * folder, so the game runs normally without it (see the README for the setup).
 *
 * Which copy wins: the one with more rounds played. With equal rounds this device's copy is uploaded.
 */
object CloudSave {
    /** false: the sign-in prompt appears only the first time the game opens. true: it appears on every launch until the player signs in. */
    private const val ASK_EVERY_LAUNCH = false
    private val INT_KEYS = listOf("bank", "coins", "coin_tier", "rounds_played")

    /** True once google-services.json is in the project (Firebase is set up). */
    var available by mutableStateOf(false)
        private set
    var signedIn by mutableStateOf(false)
        private set
    /** The signed-in Google account's email, for the settings page. */
    var account by mutableStateOf<String?>(null)
        private set
    /** A short note for the settings page (for example when sign-in failed). */
    var message by mutableStateOf<String?>(null)
        private set

    private var activity: Activity? = null
    private var prefs: SharedPreferences? = null
    private var webClientId = ""
    private var canApply: () -> Boolean = { true }
    private var onApplied: () -> Unit = {}
    private var busy = false
    private var askedThisRun = false

    fun attach(a: Activity, canApply: () -> Boolean, onApplied: () -> Unit) {
        activity = a
        prefs = a.getSharedPreferences("tongits", Context.MODE_PRIVATE)
        this.canApply = canApply
        this.onApplied = onApplied
        // google-services.json makes the build generate default_web_client_id; without it there is nothing to switch on.
        val rid = a.resources.getIdentifier("default_web_client_id", "string", a.packageName)
        webClientId = if (rid != 0) a.getString(rid) else ""
        available = webClientId.isNotBlank()
        if (available) {
            try { updateUser() } catch (_: Exception) { available = false }
        }
    }

    private fun updateUser() {
        val u = FirebaseAuth.getInstance().currentUser
        signedIn = u != null
        account = u?.email
    }

    /** True once per launch (and, unless ASK_EVERY_LAUNCH, only on the very first launch) for a player who isn't signed in. */
    private fun shouldAsk(): Boolean {
        val p = prefs ?: return false
        if (askedThisRun) return false
        askedThisRun = true
        if (!ASK_EVERY_LAUNCH && p.getBoolean("cloud_asked", false)) return false
        p.edit().putBoolean("cloud_asked", true).apply()
        return true
    }

    /** Call when the app comes to the front: syncs if signed in, otherwise asks new players to sign in. */
    fun refresh() {
        if (!available) return
        try {
            updateUser()
            if (signedIn) sync() else if (shouldAsk()) signIn()
        } catch (_: Exception) { signedIn = false }
    }

    /** The SIGN IN row in the settings page (when already signed in it just syncs now). */
    fun signIn() {
        val a = activity ?: return
        if (!available) return
        if (signedIn) { sync(); return }
        message = null
        CoroutineScope(Dispatchers.Main).launch {
            try {
                val option = GetSignInWithGoogleOption.Builder(webClientId).build()
                val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
                val cred = CredentialManager.create(a).getCredential(a, request).credential
                if (cred is CustomCredential && cred.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
                    val idToken = GoogleIdTokenCredential.createFrom(cred.data).idToken
                    FirebaseAuth.getInstance().signInWithCredential(GoogleAuthProvider.getCredential(idToken, null))
                        .addOnCompleteListener { t ->
                            updateUser()
                            if (t.isSuccessful && signedIn) sync() else message = "Sign-in failed. Check your connection and try again"
                        }
                } else message = "Sign-in failed. Try again"
            } catch (_: GetCredentialCancellationException) {
                message = null   // the player closed the sign-in window
            } catch (_: Exception) {
                message = "Sign-in isn't available on this device. Try again or use a phone"
            }
        }
    }

    /** Compares this device with the cloud copy and keeps the one with more rounds: downloads it, or uploads this one. */
    fun sync() {
        val p = prefs ?: return
        if (!available || !signedIn || busy) return
        val uid = try { FirebaseAuth.getInstance().currentUser?.uid } catch (_: Exception) { null } ?: return
        busy = true
        try {
            val doc = FirebaseFirestore.getInstance().collection("players").document(uid)
            doc.get().addOnCompleteListener { t ->
                try {
                    if (!t.isSuccessful) { busy = false; return@addOnCompleteListener }
                    val snap = t.result
                    val cloudRounds = if (snap != null && snap.exists()) (snap.getLong("rounds_played") ?: 0L) else -1L
                    if (cloudRounds > p.getInt("rounds_played", 0)) {
                        if (canApply() && snap != null) {
                            val e = p.edit()
                            for (k in INT_KEYS) snap.getLong(k)?.let { e.putInt(k, it.toInt()) }
                            e.putBoolean("coin_welcome", true).apply()
                            onApplied()
                        }   // mid-round: try again later
                        busy = false
                    } else {
                        val data = hashMapOf<String, Any>(
                            "bank" to p.getInt("bank", START_BANK),
                            "coins" to p.getInt("coins", 0),
                            "coin_tier" to p.getInt("coin_tier", 0),
                            "rounds_played" to p.getInt("rounds_played", 0),
                            "updated" to System.currentTimeMillis(),
                        )
                        doc.set(data).addOnCompleteListener { busy = false }
                    }
                } catch (_: Exception) { busy = false }
            }
        } catch (_: Exception) { busy = false }
    }

    private const val START_BANK = 1000
}
