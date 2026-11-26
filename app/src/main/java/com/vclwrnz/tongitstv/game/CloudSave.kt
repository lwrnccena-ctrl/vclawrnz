package com.vclwrnz.tongitstv.game

import android.app.Activity
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.SnapshotsClient
import com.google.android.gms.games.snapshot.SnapshotMetadataChange
import com.vclwrnz.tongitstv.R
import org.json.JSONObject

/**
 * Google Play Games saved game: sign in with your Google account and your progress (chips, coins, rounds) is saved to it and
 * loaded back on any device. It stays switched off (available = false) until a real Play Games app ID is put in
 * res/values/strings.xml (game_services_project_id), so the game runs normally without it.
 *
 * Which copy wins: the one with more rounds played. With equal rounds this device's copy is uploaded.
 */
object CloudSave {
    private const val SNAPSHOT = "tongits_progress"
    /** false: the sign-in prompt appears only the first time the game opens. true: it appears on every launch until the player signs in. */
    private const val ASK_EVERY_LAUNCH = false
    private val INT_KEYS = listOf("bank", "coins", "coin_tier", "rounds_played")

    /** True once a Play Games app ID is set. */
    var available by mutableStateOf(false)
        private set
    var signedIn by mutableStateOf(false)
        private set
    /** A short note for the settings page (for example when sign-in failed). */
    var message by mutableStateOf<String?>(null)
        private set

    private var activity: Activity? = null
    private var prefs: SharedPreferences? = null
    private var canApply: () -> Boolean = { true }
    private var onApplied: () -> Unit = {}
    private var busy = false
    private var askedThisRun = false

    /** True once per launch (and, unless ASK_EVERY_LAUNCH, only on the very first launch) for a player who isn't signed in. */
    private fun shouldAsk(): Boolean {
        val p = prefs ?: return false
        if (askedThisRun) return false
        askedThisRun = true
        if (!ASK_EVERY_LAUNCH && p.getBoolean("cloud_asked", false)) return false
        p.edit().putBoolean("cloud_asked", true).apply()
        return true
    }

    fun attach(a: Activity, canApply: () -> Boolean, onApplied: () -> Unit) {
        activity = a
        prefs = a.getSharedPreferences("tongits", Context.MODE_PRIVATE)
        this.canApply = canApply
        this.onApplied = onApplied
        val id = try { a.getString(R.string.game_services_project_id).trim() } catch (_: Exception) { "" }
        available = id.isNotEmpty() && id != "0"
        if (!available) return
        try { PlayGamesSdk.initialize(a) } catch (_: Exception) { available = false }
    }

    /** Checks whether this device is already signed in to Play Games (call when the app comes to the front). */
    fun refresh() {
        val a = activity ?: return
        if (!available) return
        try {
            PlayGames.getGamesSignInClient(a).isAuthenticated().addOnCompleteListener { t ->
                signedIn = t.isSuccessful && t.result.isAuthenticated()
                if (signedIn) sync() else if (shouldAsk()) signIn()   // new players are asked to sign in once
            }
        } catch (_: Exception) { signedIn = false }
    }

    /** The SIGN IN row in the settings page. */
    fun signIn() {
        val a = activity ?: return
        if (!available) return
        message = null
        try {
            PlayGames.getGamesSignInClient(a).signIn().addOnCompleteListener { t ->
                signedIn = t.isSuccessful && t.result.isAuthenticated()
                if (signedIn) sync() else message = "Sign-in failed. Check your connection and try again"
            }
        } catch (_: Exception) { message = "Sign-in failed. Try again" }
    }

    private fun localJson(): JSONObject {
        val p = prefs ?: return JSONObject()
        val o = JSONObject()
        o.put("bank", p.getInt("bank", 1000))
        for (k in INT_KEYS.drop(1)) o.put(k, p.getInt(k, 0))
        return o
    }

    /** Compares this device with the cloud copy and keeps the one with more rounds: downloads it, or uploads this one. */
    fun sync() {
        val a = activity ?: return
        val p = prefs ?: return
        if (!available || !signedIn || busy) return
        busy = true
        try {
            val client = PlayGames.getSnapshotsClient(a)
            client.open(SNAPSHOT, true, SnapshotsClient.RESOLUTION_POLICY_MOST_RECENTLY_MODIFIED).addOnCompleteListener { t ->
                try {
                    val snap = if (t.isSuccessful) t.result.data else null
                    if (snap == null) { busy = false; return@addOnCompleteListener }
                    val raw = try { snap.snapshotContents.readFully() } catch (_: Exception) { ByteArray(0) }
                    val cloud = try { if (raw.isEmpty()) null else JSONObject(String(raw, Charsets.UTF_8)) } catch (_: Exception) { null }
                    val localRounds = p.getInt("rounds_played", 0)
                    if (cloud != null && cloud.optInt("rounds_played", 0) > localRounds) {
                        if (canApply()) {
                            val e = p.edit()
                            for (k in INT_KEYS) if (cloud.has(k)) e.putInt(k, cloud.getInt(k))
                            e.putBoolean("coin_welcome", true).apply()
                            client.discardAndClose(snap)
                            onApplied()
                        } else client.discardAndClose(snap)   // mid-round: try again later
                    } else {
                        snap.snapshotContents.writeBytes(localJson().toString().toByteArray(Charsets.UTF_8))
                        client.commitAndClose(snap, SnapshotMetadataChange.EMPTY_CHANGE)
                    }
                } catch (_: Exception) {
                } finally { busy = false }
            }
        } catch (_: Exception) { busy = false }
    }
}
