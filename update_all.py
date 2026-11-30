#!/usr/bin/env python3
"""
One update, run from the repo root (~/vclawrnz):
  1. online profile pictures
  2. reconnecting when the connection drops
  3. a new home page (Play Offline / Play Online) before the mode selection
Every step skips itself if it is already in your files, and the script stops without
writing that file if any piece does not match. Safe to run again.
"""
import re, sys, os

A = "app/src/main/java/com/vclwrnz/tongitstv"
S = "server/src/main/kotlin/com/vclwrnz/server"
changed = []

def read(path):
    if not os.path.exists(path):
        sys.exit(f"MISSING FILE: {path}  (run this from the repo root)")
    return open(path, encoding="utf-8").read()

def edit(path, pairs, marker):
    t = read(path)
    if marker in t:
        print("already done:", path, f"[{marker}]"); return
    for old, new in pairs:
        if t.count(old) != 1:
            sys.exit(f"NO MATCH (or more than one) in {path}:\n  {old[:100]}")
        t = t.replace(old, new)
    open(path, "w", encoding="utf-8").write(t)
    changed.append(path); print("patched", path)

# =============================================================== 1. profile pictures
edit(f"{S}/Protocol.kt", [
    ("    val name: String? = null,\n    val code: String? = null,",
     "    val name: String? = null,\n    val pic: String? = null,          // hello: small profile picture, base64 JPEG\n    val code: String? = null,"),
    ("    val msg: String? = null,\n)",
     "    val msg: String? = null,\n    val pics: List<String?>? = null,   // start: every seat's picture (null = none), in seat order\n)"),
], "val pic: String?")
edit(f"{S}/Auth.kt", [
    ("data class Identity(val uid: String, val name: String)",
     "data class Identity(val uid: String, val name: String, val pic: String? = null)"),
    ("fun verify(token: String?, name: String?): Identity? {",
     "fun verify(token: String?, name: String?, pic: String? = null): Identity? {"),
    ("return Identity(uid, (name ?: \"Player\").trim().take(16).ifBlank { \"Player\" })",
     "val okPic = pic?.takeIf { it.length in 1..24000 && it.all { c -> c.isLetterOrDigit() || c == '+' || c == '/' || c == '=' } }\n        return Identity(uid, (name ?: \"Player\").trim().take(16).ifBlank { \"Player\" }, okPic)"),
], "okPic")
edit(f"{S}/Main.kt", [
    ("Auth.verify(msg.token, msg.name)", "Auth.verify(msg.token, msg.name, msg.pic)"),
], "msg.pic")
edit(f"{S}/Match.kt", [
    ("class Seat(val name: String, val uid: String?, var conn: Conn?, val bot: Boolean) {",
     "class Seat(val name: String, val uid: String?, var conn: Conn?, val bot: Boolean, val pic: String? = null) {"),
    ("seats[free] = Seat(conn.identity.name, uid, conn, bot = false)",
     "seats[free] = Seat(conn.identity.name, uid, conn, bot = false, pic = conn.identity.pic)"),
    ("c.send(S2C(type, events = evs.map { dto(it, viewer = i) }, view = view(i)))",
     "c.send(S2C(type, events = evs.map { dto(it, viewer = i) }, view = view(i), pics = if (type == \"start\") seats.map { it?.pic } else null))"),
], "pic = conn.identity.pic")
edit(f"{A}/game/Profile.kt", [
    ("    fun onResume() { startedAt = SystemClock.elapsedRealtime() }",
     "    /** A small (96x96) copy of your picture as base64 JPEG, sent to the other players online; null if you have no picture. */\n"
     "    fun pictureForOnline(): String? {\n"
     "        val src = picture ?: return null\n"
     "        return try {\n"
     "            val small = Bitmap.createScaledBitmap(src.asAndroidBitmap(), 96, 96, true)\n"
     "            val bos = java.io.ByteArrayOutputStream()\n"
     "            small.compress(Bitmap.CompressFormat.JPEG, 70, bos)\n"
     "            android.util.Base64.encodeToString(bos.toByteArray(), android.util.Base64.NO_WRAP)\n"
     "        } catch (_: Exception) { null }\n"
     "    }\n\n"
     "    fun onResume() { startedAt = SystemClock.elapsedRealtime() }"),
    ("import androidx.compose.ui.graphics.asImageBitmap\n",
     "import androidx.compose.ui.graphics.asAndroidBitmap\nimport androidx.compose.ui.graphics.asImageBitmap\n"),
], "pictureForOnline")
edit(f"{A}/ui/Characters.kt", [
    ("    val family: Boolean = true,      // family members chat warmly; everyone else trash-talks like a casino regular\n)",
     "    val family: Boolean = true,      // family members chat warmly; everyone else trash-talks like a casino regular\n    val photo: ImageBitmap? = null,  // an online player's own picture\n)"),
    ("fun Portrait(c: Persona, modifier: Modifier = Modifier) {\n",
     "fun Portrait(c: Persona, modifier: Modifier = Modifier) {\n"
     "    val photo = c.photo\n"
     "    if (photo != null) {\n"
     "        Image(photo, c.name, modifier.clipToBounds(), contentScale = ContentScale.Crop, filterQuality = FilterQuality.Low)\n"
     "        return\n"
     "    }\n"),
], "val photo: ImageBitmap?")
edit(f"{A}/ui/TableState.kt", [
    ("val opp = link.opponentNames().mapIndexed { i, n -> val l = looks[i % looks.size]; Persona(n, l.bg, l.skin, l.hair, l.shirt, l.style, l.beard, l.glasses, l.family) }",
     "val oppPics = link.opponentPics()\n"
     "        val opp = link.opponentNames().mapIndexed { i, n -> val l = looks[i % looks.size]; Persona(n, l.bg, l.skin, l.hair, l.shirt, l.style, l.beard, l.glasses, l.family, oppPics.getOrNull(i)) }"),
], "oppPics")

# =============================================================== 2. reconnecting
edit(f"{S}/Match.kt", [
    ("    private val captured = ArrayList<GameEvent>()\n",
     "    private val captured = ArrayList<GameEvent>()\n    private val roundLog = ArrayList<GameEvent>()   // every event of the current round, replayed to a player who comes back\n"),
    ("e.listener = { captured.add(it); memory.observe(it) }",
     "e.listener = { captured.add(it); roundLog.add(it); memory.observe(it) }"),
    ("        captured.clear()\n        memory.reset()\n        e.deal(winner)",
     "        captured.clear()\n        roundLog.clear()\n        memory.reset()\n        e.deal(winner)"),
    ("if (started) conn.send(S2C(\"events\", events = emptyList(), view = view(back))) else sendLobby()",
     "if (started) conn.send(S2C(\"start\", events = roundLog.map { dto(it, viewer = back) }, view = view(back), pics = seats.map { it?.pic }, resume = true)) else sendLobby()"),
], "roundLog")

ONLINELINK = r'''package com.vclwrnz.tongitstv.ui

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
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
    /** Profile pictures in the SERVER's seat order (null = none), known with the first deal. */
    @Volatile var pics: List<ImageBitmap?> = emptyList()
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
    fun open(kind: String, roomCode: String?) {
        val url = BuildConfig.SERVER_URL
        if (url.contains("YOUR-SERVER")) { error = "The online server isn't set up yet (see server/README.md)"; return }
        first = JSONObject().put("t", kind).also { if (roomCode != null) it.put("code", roomCode.trim().uppercase()) }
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
'''
p = f"{A}/ui/OnlineLink.kt"
if "private fun dropped" in read(p):
    print("already done:", p)
else:
    read(p)
    open(p, "w", encoding="utf-8").write(ONLINELINK); changed.append(p); print("rewrote", p)

edit(f"{A}/ui/OnlineSession.kt", [
    ("import com.vclwrnz.tongitstv.game.Action\n",
     "import com.vclwrnz.tongitstv.audio.SoundFx\nimport com.vclwrnz.tongitstv.game.Action\n"),
    ("""            "start", "events" -> {
                val arr = m.optJSONArray("events") ?: return
                for (i in 0 until arr.length()) play(arr.getJSONObject(i))
            }
""",
     """            "start", "events" -> {
                val arr = m.optJSONArray("events") ?: return
                val resume = m.optBoolean("resume", false)
                if (resume && !beginReplay(arr)) return          // we were never behind: nothing to rebuild
                val sound = SoundFx.enabled
                if (resume) SoundFx.enabled = false              // a silent, fast replay
                try {
                    for (i in 0 until arr.length()) play(arr.getJSONObject(i))
                } finally {
                    if (resume) { state.fastForward = false; SoundFx.enabled = sound }
                }
            }
            "reconnecting" -> onProblem("Connection lost. Reconnecting...", false)
            "reconnected" -> onProblem("Back online", false)
"""),
    ("    /** An opponent's hidden card turned out to be [card]: swap one of their stand-ins for it. */",
     """    /**
     * Back after a dropped connection: the server sent the whole round again. The table is emptied and the round is played
     * through again with every wait skipped. Returns false if the round's result is already on the screen (nothing was missed).
     */
    private fun beginReplay(arr: JSONArray): Boolean {
        var over = false
        for (i in 0 until arr.length()) if (arr.getJSONObject(i).optString("k") == "gameover") over = true
        if (over && state.result != null) return false
        state.challenge?.complete(false)
        for (p in players) { p.hand.clear(); p.melds.clear(); p.burned = false }
        lastTaken = null; cur = 0
        state.reset()
        (ui as? TongitsTableUi)?.resetForReplay()
        state.fastForward = true
        return true
    }

    /** An opponent's hidden card turned out to be [card]: swap one of their stand-ins for it. */"""),
], "beginReplay")

# the table's waits are skipped while a dropped game is replayed
p = f"{A}/ui/TableState.kt"
t = read(p)
if "fastForward" in t:
    print("already done:", p, "[fastForward]")
else:
    old = "    fun reset() {\n        for (i in 0..2) { aceCount[i] = 0;"
    if t.count(old) != 1: sys.exit("NO MATCH in TableState.kt: fun reset()")
    t = t.replace(old, "    /** True while a dropped game is replayed after reconnecting: every wait is skipped. */\n    @Volatile var fastForward = false\n\n" + old)
    a = t.index("class TongitsTableUi(")
    b = t.index("\n}\n", a)
    region = t[a:b]
    region, n = re.subn(r"(?<![\w.])delay\(", "pause(", region)
    if n < 10: sys.exit(f"TableState.kt: expected about 17 waits in TongitsTableUi, found {n}")
    anchor = "    private var dealing = false\n"
    if region.count(anchor) != 1: sys.exit("NO MATCH in TableState.kt: private var dealing")
    region = region.replace(anchor, anchor +
        "\n    /** Waiting is skipped while a dropped game is being replayed after reconnecting. */\n"
        "    private suspend fun pause(ms: Long) { if (!s.fastForward) delay(ms) }\n\n"
        "    /** The replay starts from an empty table: forget a deal that was half way. */\n"
        "    fun resetForReplay() { dealing = false; dealCount = 0 }\n")
    t = t[:a] + region + t[b:]
    open(p, "w", encoding="utf-8").write(t); changed.append(p); print("patched", p, f"({n} waits)")

# =============================================================== 3. new home page
HOME = r'''

// ---------------------------------------------------------------- the new home page and the online page

/** A raised slab drawn by code (no pictures needed): used by the home page and the online page. */
@Composable
private fun PageTile(
    x: Float, y: Float, title: String, tagline: String, lines: List<String>, scale: Float,
    clock: State<Float>, focusRequester: FocusRequester?, onPick: () -> Unit, art: @Composable () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val lift = animateFloatAsState(if (focused) 1f else 0f, tween(180, easing = FastOutSlowInEasing), label = "pageLift")
    val shape = RoundedCornerShape(22.dp)
    Box(
        at(x, y, 680f, 520f).graphicsLayer {
            val l = lift.value
            val hover = 10f * (0.5f + 0.5f * wave(clock.value, 4, 0f)) * l
            translationY = -(14f * l + hover).dp.toPx()
            scaleX = scale * (1f + 0.05f * l); scaleY = scale * (1f + 0.05f * l)
        }
    ) {
        Box(
            at(-14f, -14f, 708f, 548f).graphicsLayer { alpha = lift.value * (0.14f + 0.20f * (0.5f + 0.5f * wave(clock.value, 4, 0f))) }
                .clip(RoundedCornerShape(34.dp)).background(Gold)
        )
        Box(at(14f, 34f, 680f, 520f).graphicsLayer { alpha = 0.45f - 0.15f * lift.value }.clip(shape).background(Color.Black))
        Box(at(0f, 16f, 680f, 520f).clip(shape).background(if (focused) MenuGoldDk else MenuGoldDk2))
        Box(
            Modifier.size(680.dp, 520.dp)
                .clip(shape).background(MenuCardBg)
                .border(if (focused) 8.dp else 4.dp, if (focused) Color.White else Gold, shape)
                .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
                .onFocusChanged { focused = it.isFocused }
                .clickable { SoundFx.click(); onPick() },
        ) {
            Box(Modifier.size(680.dp, 170.dp).background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.09f), Color.Transparent))))
            Box(Modifier.size(680.dp, 520.dp).padding(14.dp).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(14.dp)))
            Box(at(0f, 20f, 680f, 200f)) { art() }
            Txt(title, 64f, MenuGoldDk2, FontWeight.Black, spacing = 4f, center = true, modifier = at(3f, 253f, 680f))
            Txt(title, 64f, Gold, FontWeight.Black, spacing = 4f, center = true, modifier = at(0f, 250f, 680f))
            Txt(tagline, 26f, Cream, FontWeight.Bold, spacing = 3f, center = true, modifier = at(0f, 336f, 680f))
            lines.forEachIndexed { i, l ->
                Txt(l, 27f, Cream, FontWeight.Medium, center = true, modifier = at(30f, 398f + i * 44f, 620f))
            }
        }
    }
}

/**
 * The first page: PLAY OFFLINE and PLAY ONLINE. [slide] runs 0 (this page) -> 1 (gone): the tiles slide out to the left, like the
 * mode selection does when a bet is chosen, while the page that was picked slides in from the right.
 */
@Composable
internal fun HomePicker(
    active: Boolean, slide: () -> Float, focus: Int, settingsOpen: Boolean, onSettings: () -> Unit,
    onOffline: () -> Unit, onOnline: () -> Unit, coins: Int = 0, onSwap: () -> Unit = {},
) {
    val density = LocalDensity.current.density
    val offlineFocus = remember { FocusRequester() }
    val onlineFocus = remember { FocusRequester() }
    val settingsFocus = remember { FocusRequester() }
    val hintAlpha by animateFloatAsState(if (settingsOpen) 0f else 1f, tween(200), label = "homeHint")
    val clock: State<Float> = rememberInfiniteTransition(label = "home").animateFloat(
        0f, 1f, infiniteRepeatable(tween(16000, easing = LinearEasing)), label = "homeClock",
    )
    LaunchedEffect(active) {
        if (active) {
            val target = when (focus) { 1 -> onlineFocus; 3 -> settingsFocus; else -> offlineFocus }
            repeat(10) { try { target.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
        }
    }
    Box(Modifier.fillMaxSize().focusProperties { canFocus = active }) {
      Box(Modifier.fillMaxSize().graphicsLayer { translationX = -slide() * SLIDE_DIST * density }) {
        ScatterCard(clock, 55f, 285f, -14f, 2, 0.00f, Card(Rank.KING, Suit.DIAMONDS))
        ScatterCard(clock, 45f, 755f, -8f, 2, 0.70f, Card(Rank.ACE, Suit.HEARTS))
        ScatterCard(clock, 1745f, 290f, 13f, 2, 0.50f, Card(Rank.NINE, Suit.HEARTS))
        ScatterCard(clock, 1735f, 760f, 9f, 2, 0.25f, Card(Rank.TEN, Suit.SPADES))
        PageTile(
            x = 260f, y = 345f, title = "PLAY OFFLINE", tagline = "AGAINST THE COMPUTER", scale = 0.95f,
            lines = listOf("Classic, Joker Saga or Time Trial", "Pick your bet and your opponents"),
            clock = clock, focusRequester = offlineFocus, onPick = onOffline,
        ) {
            val fan = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS), Card(Rank.QUEEN, Suit.CLUBS))
            fan.forEachIndexed { i, c ->
                FloatCard(
                    clock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
                    modifier = Modifier.offset((225 + i * 70).dp, (22 + (if (i == 1) -8 else 4)).dp), card = c,
                )
            }
        }
        PageTile(
            x = 980f, y = 345f, title = "PLAY ONLINE", tagline = "WITH REAL PLAYERS", scale = 0.95f,
            lines = listOf("Quick match, or play with friends", "Share a 4-letter room code"),
            clock = clock, focusRequester = onlineFocus, onPick = onOnline,
        ) {
            val duo = listOf(Card(Rank.ACE, Suit.HEARTS), Card(Rank.KING, Suit.SPADES))
            duo.forEachIndexed { i, c ->
                FloatCard(
                    clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
                    modifier = Modifier.offset((240 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp), card = c,
                )
            }
        }
      }
      Box(Modifier.fillMaxSize().graphicsLayer { alpha = 1f - slide() }) {
        SettingsButton(settingsFocus, onSettings)
        SwapButton(coins > 0, onSwap)
        Box(at(1000f, 1020f, 830f, 40f).graphicsLayer { alpha = hintAlpha }, contentAlignment = Alignment.CenterEnd) {
            Txt("D-pad or swipe: choose  ·  OK: select  ·  Back: exit", 24f, Cream, FontWeight.Medium)
        }
      }
    }
}

/** The page after PLAY ONLINE: quick match, create a room, or join one with its code. Slides in from the right as [enter] goes 0 -> 1. */
@Composable
internal fun OnlinePicker(active: Boolean, enter: () -> Float, settingsOpen: Boolean, onPick: (String) -> Unit) {
    val density = LocalDensity.current.density
    val quickFocus = remember { FocusRequester() }
    val hintAlpha by animateFloatAsState(if (settingsOpen) 0f else 1f, tween(200), label = "onlineHint")
    val clock: State<Float> = rememberInfiniteTransition(label = "onlinePage").animateFloat(
        0f, 1f, infiniteRepeatable(tween(16000, easing = LinearEasing)), label = "onlineClock",
    )
    LaunchedEffect(active) {
        if (active) repeat(10) { try { quickFocus.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }
    Box(Modifier.fillMaxSize().focusProperties { canFocus = active }) {
      Box(Modifier.fillMaxSize().graphicsLayer { translationX = (1f - enter()) * SLIDE_DIST * density }) {
        ScatterCard(clock, 55f, 285f, -14f, 2, 0.00f, Card(Rank.KING, Suit.DIAMONDS))
        ScatterCard(clock, 45f, 755f, -8f, 2, 0.70f, Card(Rank.ACE, Suit.HEARTS))
        ScatterCard(clock, 1745f, 290f, 13f, 2, 0.50f, Card(Rank.NINE, Suit.HEARTS))
        ScatterCard(clock, 1735f, 760f, 9f, 2, 0.25f, Card(Rank.TEN, Suit.SPADES))
        PageTile(
            x = 16f, y = 345f, title = "QUICK MATCH", tagline = "JUMP STRAIGHT IN", scale = 0.8f,
            lines = listOf("Bots fill empty seats after 10 sec"),
            clock = clock, focusRequester = quickFocus, onPick = { onPick("quick") },
        ) {
            val duo = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS))
            duo.forEachIndexed { i, c ->
                FloatCard(
                    clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -7f else 9f, sway = if (i == 0) 3f else -3f, bob = 10f,
                    modifier = Modifier.offset((260 + i * 105).dp, (22 + (if (i == 0) 6 else -6)).dp), card = c,
                )
            }
        }
        PageTile(
            x = 620f, y = 345f, title = "CREATE ROOM", tagline = "PLAY WITH FRIENDS", scale = 0.8f,
            lines = listOf("Share the 4-letter room code"),
            clock = clock, focusRequester = null, onPick = { onPick("create") },
        ) {
            val duo = listOf(Card(Rank.QUEEN, Suit.CLUBS), Card(Rank.JACK, Suit.DIAMONDS))
            duo.forEachIndexed { i, c ->
                FloatCard(
                    clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
                    modifier = Modifier.offset((260 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp), card = c,
                )
            }
        }
        PageTile(
            x = 1224f, y = 345f, title = "JOIN ROOM", tagline = "ENTER A FRIEND'S CODE", scale = 0.8f,
            lines = listOf("Type the 4 letters they share"),
            clock = clock, focusRequester = null, onPick = { onPick("join") },
        ) {
            val duo = listOf(Card(Rank.TEN, Suit.HEARTS), Card(Rank.NINE, Suit.SPADES))
            duo.forEachIndexed { i, c ->
                FloatCard(
                    clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -7f else 9f, sway = if (i == 0) 3f else -3f, bob = 10f,
                    modifier = Modifier.offset((260 + i * 105).dp, (22 + (if (i == 0) 6 else -6)).dp), card = c,
                )
            }
        }
      }
      Box(Modifier.fillMaxSize().graphicsLayer { alpha = enter() }) {
        Box(at(1000f, 1020f, 830f, 40f).graphicsLayer { alpha = hintAlpha }, contentAlignment = Alignment.CenterEnd) {
            Txt("D-pad or swipe: choose  ·  OK: select  ·  Back: home", 24f, Cream, FontWeight.Medium)
        }
      }
    }
}
'''
p = f"{A}/ui/MenuScreen.kt"
t = read(p)
if "fun HomePicker" in t:
    print("already done:", p)
else:
    for old, new in [
        ("coins: Int = 0, onSwap: () -> Unit = {}, trialBest: Int = 0, trialFastest: Int = 0,\n) {",
         "coins: Int = 0, onSwap: () -> Unit = {}, trialBest: Int = 0, trialFastest: Int = 0, enter: () -> Float = { 1f },\n) {"),
        ("translationX = -slide() * SLIDE_DIST * density", "translationX = (-slide() + 1f - enter()) * SLIDE_DIST * density"),
        ("Box(Modifier.fillMaxSize().graphicsLayer { alpha = 1f - slide() }) {\n        SettingsButton(settingsFocus, onSettings)",
         "Box(Modifier.fillMaxSize().graphicsLayer { alpha = (1f - slide()) * enter() }) {\n        SettingsButton(settingsFocus, onSettings)"),
        ("OK: play  ·  Back: exit", "OK: play  ·  Back: home"),
    ]:
        if t.count(old) != 1: sys.exit(f"NO MATCH (or more than one) in MenuScreen.kt:\n  {old[:100]}")
        t = t.replace(old, new)
    t = t.rstrip("\n") + "\n" + HOME
    open(p, "w", encoding="utf-8").write(t); changed.append(p); print("patched", p)

edit(f"{A}/ui/TableScreen.kt", [
    ("    val slideV: () -> Float = remember { { slide.value } }\n",
     """    val slideV: () -> Float = remember { { slide.value } }
    // The home page (PLAY OFFLINE / PLAY ONLINE) comes before the mode selection. menuPage: 0 = home, 1 = offline (mode selection),
    // 2 = online. homeSlide runs 0 -> 1 as the home page slides out to the left and the picked page slides in from the right.
    var menuPage by remember { mutableStateOf(if (atMenu) 0 else 1) }
    var menuSub by remember { mutableStateOf(1) }       // which page sits behind the home page: 1 modes, 2 online
    var homeFocus by remember { mutableStateOf(0) }     // 0 offline tile, 1 online tile, 3 settings
    val homeSlide = remember { Animatable(if (atMenu) 0f else 1f) }
    val homeV: () -> Float = remember { { homeSlide.value } }
    LaunchedEffect(menuPage) { homeSlide.animateTo(if (menuPage == 0) 0f else 1f, tween(480, easing = FastOutSlowInEasing)) }
    val showHome by remember { derivedStateOf { homeSlide.value < 1f } }
    val showSub by remember { derivedStateOf { homeSlide.value > 0f } }
"""),
    ("    BackHandler(enabled = s.meldChoice != null) { s.meldChoice = null }\n",
     "    BackHandler(enabled = s.meldChoice != null) { s.meldChoice = null }\n"
     "    BackHandler(enabled = atMenu && menuPage != 0 && !settingsOpen && !profileOpen && !onlineOpen) { menuPage = 0 }\n"),
    ("""            if (showMenu) ModePicker(
                active = atMenu && !settingsOpen && !profileOpen && !onlineOpen, slide = slideV, focus = menuFocus, settingsOpen = settingsOpen,
                onSettings = { menuFocus = 3; settingsOpen = true },
                onPick = { menuFocus = when (it) { GameMode.JOKER_SAGA -> 1; GameMode.TIME_TRIAL -> 2; else -> 0 }; vm.choosePending(it) },
                coins = vm.coins, onSwap = { vm.swapCoin() }, trialBest = vm.state.bestStreak, trialFastest = vm.state.fastestWin,
            )
""",
     """            if (showHome) HomePicker(
                active = atMenu && menuPage == 0 && !settingsOpen && !profileOpen && !onlineOpen, slide = homeV, focus = homeFocus, settingsOpen = settingsOpen,
                onSettings = { homeFocus = 3; settingsOpen = true },
                onOffline = { homeFocus = 0; menuFocus = 0; menuSub = 1; menuPage = 1 },
                onOnline = { homeFocus = 1; menuSub = 2; menuPage = 2 },
                coins = vm.coins, onSwap = { vm.swapCoin() },
            )
            if (showMenu && showSub && menuSub == 1) ModePicker(
                active = atMenu && menuPage == 1 && !settingsOpen && !profileOpen && !onlineOpen, slide = slideV, focus = menuFocus, settingsOpen = settingsOpen,
                onSettings = { menuFocus = 3; settingsOpen = true },
                onPick = { menuFocus = when (it) { GameMode.JOKER_SAGA -> 1; GameMode.TIME_TRIAL -> 2; else -> 0 }; vm.choosePending(it) },
                coins = vm.coins, onSwap = { vm.swapCoin() }, trialBest = vm.state.bestStreak, trialFastest = vm.state.fastestWin,
                enter = homeV,
            )
            if (atMenu && showSub && menuSub == 2) OnlinePicker(
                active = menuPage == 2 && !settingsOpen && !profileOpen && !onlineOpen, enter = homeV, settingsOpen = settingsOpen,
                onPick = { kind ->
                    if (kind == "join") askRoomCode(ctx) { code -> Online.begin(ctx, "join", code); onlineOpen = true }
                    else { Online.begin(ctx, kind, null); onlineOpen = true }
                },
            )
"""),
], "fun HomePicker" if False else "homeSlide")

# =============================================================== version bump
if changed:
    p = "app/build.gradle.kts"
    t = read(p)
    mc = re.search(r"versionCode = (\d+)", t); mn = re.search(r'versionName = "(\d+)\.(\d+)"', t)
    t = t.replace(mc.group(0), f"versionCode = {int(mc.group(1)) + 1}")
    t = t.replace(mn.group(0), f'versionName = "{mn.group(1)}.{int(mn.group(2)) + 1}"')
    open(p, "w", encoding="utf-8").write(t)
    print("version ->", re.search(r'versionName = "[^"]+"', t).group(0))
    print("DONE:", len(changed), "files changed")
else:
    print("Nothing to do: everything is already in your files.")
