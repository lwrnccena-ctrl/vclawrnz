package com.vclwrnz.tongitstv.ui

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.vclwrnz.tongitstv.BuildConfig
import com.vclwrnz.tongitstv.game.Profile
import kotlinx.coroutines.channels.Channel
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.util.concurrent.TimeUnit

class SeatInfo(val name: String, val bot: Boolean, val here: Boolean)

/** The one online connection you have open (phone and TV alike). Everything the lobby screen shows is state here. */
object Online {
    var link by mutableStateOf<OnlineLink?>(null)
    fun begin(ctx: Context, kind: String, code: String?) {
        link?.close()
        link = OnlineLink(ctx.applicationContext).also { it.open(kind, code) }
    }
    fun cancel() { link?.close(); link = null }
}

/**
 * A WebSocket to the game server. You play as a GUEST: the first time, the app makes a long random secret and keeps it on the
 * device; the server only ever sees that secret (it works out who you are from it), so nobody else can take your seat.
 * Game messages (the deal, the moves, fight questions) are queued in [inbox] for the [OnlineSession] to play back.
 */
class OnlineLink(ctx: Context) {
    private val prefs = ctx.getSharedPreferences("tongits", Context.MODE_PRIVATE)
    var status by mutableStateOf("Connecting...")
    var error by mutableStateOf<String?>(null)
    var code by mutableStateOf<String?>(null)
    var seats by mutableStateOf<List<SeatInfo>>(emptyList())
    var you by mutableStateOf(-1)
    var started by mutableStateOf(false)
    /** Player names in the SERVER's seat order, known once the first deal arrives. */
    @Volatile var names: List<String> = emptyList()
    val inbox = Channel<JSONObject>(Channel.UNLIMITED)
    @Volatile var closed = false

    private var ws: WebSocket? = null
    private var first: JSONObject? = null
    private val http = OkHttpClient.Builder().pingInterval(15, TimeUnit.SECONDS).build()

    private fun token(): String {
        var s = prefs.getString("online_secret", null)
        if (s == null) {
            s = java.util.UUID.randomUUID().toString().replace("-", "") + java.util.UUID.randomUUID().toString().replace("-", "")
            prefs.edit().putString("online_secret", s).apply()
        }
        return "guest:$s"
    }

    /** kind: "quick", "create" or "join" (with the room code). */
    fun open(kind: String, roomCode: String?) {
        val url = BuildConfig.SERVER_URL
        if (url.contains("YOUR-SERVER")) { error = "The online server isn't set up yet (see server/README.md)"; return }
        first = JSONObject().put("t", kind).also { if (roomCode != null) it.put("code", roomCode.trim().uppercase()) }
        val req = try { Request.Builder().url(url).build() } catch (e: Exception) { error = "The server address is wrong"; return }
        status = "Connecting..."
        ws = http.newWebSocket(req, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                webSocket.send(JSONObject().put("t", "hello").put("token", token()).put("name", Profile.username).toString())
            }
            override fun onMessage(webSocket: WebSocket, text: String) { handle(text) }
            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) { lost("Can't reach the server") }
            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) { lost("Connection closed") }
        })
    }

    private fun lost(msg: String) {
        if (closed) return
        closed = true
        if (!started) error = msg else inbox.trySend(JSONObject().put("t", "lost").put("msg", msg))
    }

    private fun handle(text: String) {
        val o = try { JSONObject(text) } catch (e: Exception) { return }
        when (o.optString("t")) {
            "hello" -> {
                if (o.has("you")) { you = o.optInt("you"); code = o.optString("code", "").ifEmpty { null } }
                else first?.let { send(it) }     // connected and signed in: now ask for the room
            }
            "lobby" -> {
                you = o.optInt("you", you)
                code = o.optString("code", "").ifEmpty { code }
                val a = o.optJSONArray("seats")
                if (a != null) seats = (0 until a.length()).map { i -> a.getJSONObject(i).let { SeatInfo(it.optString("name"), it.optBoolean("bot"), it.optBoolean("here")) } }
                status = if (seats.count { it.name != "(empty)" } < 3) "Waiting for players..." else "Starting..."
            }
            "start" -> {
                val names = o.optJSONObject("view")?.optJSONArray("names")
                if (names != null) this.names = (0 until names.length()).map { names.getString(it) }
                started = true
                inbox.trySend(o)
            }
            "events", "ask", "over" -> inbox.trySend(o)
            "error" -> if (!started) error = o.optString("msg") else inbox.trySend(o)
        }
    }

    fun send(o: JSONObject) { ws?.send(o.toString()) }

    /** The two other players' names, turned so they sit to your right and left (seat 1, then seat 2 on screen). */
    fun opponentNames(): List<String> = (1..2).map { u -> names.getOrNull((u + you) % 3) ?: "Player" }

    fun close() {
        if (closed && ws == null) return
        closed = true
        try { ws?.send(JSONObject().put("t", "leave").toString()) } catch (_: Exception) {}
        try { ws?.close(1000, null) } catch (_: Exception) {}
        ws = null
    }
}
