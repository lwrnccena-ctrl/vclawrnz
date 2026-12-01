package com.vclwrnz.tongitstv.ui

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import com.vclwrnz.tongitstv.BuildConfig
import com.vclwrnz.tongitstv.game.OnlineAccount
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
    fun begin(ctx: Context, kind: String, code: String?, mode: String = "classic") {
        link?.close()
        link = OnlineLink(ctx.applicationContext).also { it.open(kind, code, mode) }
    }
    fun cancel() { link?.close(); link = null }
}

/**
 * A WebSocket to the game server. You play as a GUEST: the first time, the app makes a long random secret and keeps it on the
 * device; the server only ever sees that secret (it works out who you are from it), so nobody else can take your seat.
 * Game messages (the deal, the moves, fight questions) are queued in [inbox] for the [OnlineSession] to play back.
 *
 * If the connection drops DURING a game, the link keeps trying to get back (about a minute and a half). The server keeps your
 * seat and plays for you meanwhile; when you are back it sends the whole round again and the table rebuilds itself from it.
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
    /** "classic", "joker" or "time": what you asked for when creating; for a joined room the server tells us. */
    @Volatile var mode: String = "classic"
    /** Profile pictures in the SERVER's seat order (null = none), known with the first deal. */
    @Volatile var pics: List<ImageBitmap?> = emptyList()
    /** Every seat's chips before the antes, in the SERVER's seat order, known with the first deal. */
    @Volatile var startBals: List<Int> = emptyList()
    val inbox = Channel<JSONObject>(Channel.UNLIMITED)
    @Volatile var closed = false
    /** True while the connection is down in a game and the link is trying to get back. */
    @Volatile var reconnecting = false

    private var ws: WebSocket? = null
    private var first: JSONObject? = null
    private var request: Request? = null
    private var gen = 0          // which socket we are listening to; callbacks of an older one are ignored
    private var attempts = 0
    private val main = Handler(Looper.getMainLooper())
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
    fun open(kind: String, roomCode: String?, wantMode: String = "classic") {
        mode = wantMode
        val url = BuildConfig.SERVER_URL
        if (url.contains("YOUR-SERVER")) { error = "The online server isn't set up yet (see server/README.md)"; return }
        first = JSONObject().put("t", kind).put("mode", wantMode).also { if (roomCode != null) it.put("code", roomCode.trim().uppercase()) }
        request = try { Request.Builder().url(url).build() } catch (e: Exception) { error = "The server address is wrong"; return }
        status = "Connecting..."
        connect()
    }

    private fun connect() {
        val r = request ?: return
        val my = ++gen
        ws = http.newWebSocket(r, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                if (my != gen) return
                val hi = JSONObject().put("t", "hello").put("token", token()).put("name", Profile.username)
                Profile.pictureForOnline()?.let { hi.put("pic", it) }
                webSocket.send(hi.toString())
            }
            override fun onMessage(webSocket: WebSocket, text: String) { if (my == gen) handle(text) }
            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) { try { webSocket.close(code, null) } catch (_: Exception) {} }
            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) { if (my == gen) dropped("Can't reach the server") }
            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) { if (my == gen) dropped("Connection closed") }
        })
    }

    /** The socket died. In the lobby that ends it; in a game we keep trying to get back. */
    private fun dropped(msg: String) {
        if (closed) return
        gen++                                           // whatever still arrives from the dead socket is ignored
        try { ws?.cancel() } catch (_: Exception) {}
        if (!started) { lost(msg); return }
        if (attempts >= MAX_TRIES) { lost("Couldn't get back into the game"); return }
        reconnecting = true
        inbox.trySend(JSONObject().put("t", "reconnecting"))
        val wait = minOf(8000L, 1000L shl minOf(attempts, 3))   // 1, 2, 4, 8, 8, 8 ... seconds
        attempts++
        main.postDelayed({ if (!closed) connect() }, wait)
    }

    private fun lost(msg: String) {
        if (closed) return
        closed = true
        reconnecting = false
        main.removeCallbacksAndMessages(null)
        if (!started) error = msg else inbox.trySend(JSONObject().put("t", "lost").put("msg", msg))
    }

    private fun handle(text: String) {
        val o = try { JSONObject(text) } catch (e: Exception) { return }
        o.optString("mode", "").takeIf { it.isNotEmpty() }?.let { mode = it }
        // Your online chips and stats (sent when you connect and after every round).
        o.optJSONObject("acct")?.let { a -> OnlineAccount.update(a.optInt("chips", OnlineAccount.chips), a.optInt("games"), a.optInt("wins"), a.optInt("streak"), a.optInt("best")) }
        when (o.optString("t")) {
            "hello" -> {
                if (o.has("you")) {
                    you = o.optInt("you"); code = o.optString("code", "").ifEmpty { null }
                    if (reconnecting) {                       // the server gave our seat back
                        reconnecting = false; attempts = 0
                        inbox.trySend(JSONObject().put("t", "reconnected"))
                    }
                }
                else if (started) lost("The game is no longer running")   // the server restarted: the room is gone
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
                val pa = o.optJSONArray("pics")
                if (pa != null) this.pics = (0 until pa.length()).map { i ->
                    if (pa.isNull(i)) null else try {
                        val b = android.util.Base64.decode(pa.getString(i), android.util.Base64.DEFAULT)
                        android.graphics.BitmapFactory.decodeByteArray(b, 0, b.size)?.asImageBitmap()
                    } catch (_: Exception) { null }
                }
                o.optJSONArray("bals")?.let { b -> startBals = (0 until b.length()).map { b.optInt(it) } }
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

    /** The two other players' pictures, in the same order as [opponentNames] (null = use the usual face). */
    fun opponentPics(): List<ImageBitmap?> = (1..2).map { u -> pics.getOrNull((u + you) % 3) }

    fun close() {
        if (closed && ws == null) return
        closed = true
        reconnecting = false
        main.removeCallbacksAndMessages(null)
        gen++
        try { ws?.send(JSONObject().put("t", "leave").toString()) } catch (_: Exception) {}
        try { ws?.close(1000, null) } catch (_: Exception) {}
        ws = null
    }

    private companion object { const val MAX_TRIES = 12 }
}
