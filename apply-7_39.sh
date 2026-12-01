#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.39: pressing PLAY ONLINE connects to the game server right away ("CONNECTING TO SERVER..."); the online page opens only
# once the server has answered, otherwise a notice shows (no internet / can't reach the server). A RECONNECTING bar stays on screen
# whenever the connection drops during an online game, until you are back in your seat. Works from 7.37.
# Run from the project root:  sh apply-7_39.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
grep -q 'versionName = "7.39"' app/build.gradle.kts && { echo "7.39 is already applied. Nothing changed."; exit 0; }
grep -q 'versionName = "7.37"' app/build.gradle.kts || { echo "Apply 7.37 first. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/netcheck.patch" <<'PATCH_EOF'
--- a/app/src/main/AndroidManifest.xml
+++ b/app/src/main/AndroidManifest.xml
@@ -2,6 +2,7 @@
 <manifest xmlns:android="http://schemas.android.com/apk/res/android">
 
     <uses-permission android:name="android.permission.INTERNET" />
+    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
 
     <uses-feature android:name="android.hardware.touchscreen" android:required="false" />
     <uses-feature android:name="android.software.leanback" android:required="false" />
--- a/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
@@ -37,6 +37,7 @@
 
     override fun onCreate(savedInstanceState: Bundle?) {
         super.onCreate(savedInstanceState)
+        com.vclwrnz.tongitstv.ui.Net.start(this)
         SoundFx.init(this)
         GameSettings.load(this)
         com.vclwrnz.tongitstv.game.Profile.load(this)
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineLink.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineLink.kt
@@ -3,6 +3,7 @@
 import android.content.Context
 import android.os.Handler
 import android.os.Looper
+import android.os.SystemClock
 import androidx.compose.runtime.getValue
 import androidx.compose.runtime.mutableStateOf
 import androidx.compose.runtime.setValue
@@ -25,8 +26,15 @@
 /** The one online connection you have open (phone and TV alike). Everything the lobby screen shows is state here. */
 object Online {
     var link by mutableStateOf<OnlineLink?>(null)
-    fun begin(ctx: Context, kind: String, code: String?, mode: String = "classic") {
+    /** PLAY ONLINE was pressed: connect to the server right away (the room is asked for later with [begin]). */
+    fun prepare(ctx: Context) {
         link?.close()
+        link = OnlineLink(ctx.applicationContext).also { it.prepare() }
+    }
+    fun begin(ctx: Context, kind: String, code: String?, mode: String = "classic") {
+        val l = link
+        if (l != null && l.ready && !l.closed && l.error == null && !l.started) { l.ask(kind, code, mode); return }   // already connected
+        l?.close()
         link = OnlineLink(ctx.applicationContext).also { it.open(kind, code, mode) }
     }
     fun cancel() { link?.close(); link = null }
@@ -37,10 +45,12 @@
  * device; the server only ever sees that secret (it works out who you are from it), so nobody else can take your seat.
  * Game messages (the deal, the moves, fight questions) are queued in [inbox] for the [OnlineSession] to play back.
  *
- * If the connection drops DURING a game, the link keeps trying to get back (about a minute and a half). The server keeps your
+ * If the connection drops DURING a game, the link keeps trying to get back (up to about two minutes; while the phone or TV has
+ * no internet at all it just waits for it and tries again the moment it is back, without using up tries). The server keeps your
  * seat and plays for you meanwhile; when you are back it sends the whole round again and the table rebuilds itself from it.
  */
 class OnlineLink(ctx: Context) {
+    private val app = ctx.applicationContext
     private val prefs = ctx.getSharedPreferences("tongits", Context.MODE_PRIVATE)
     var status by mutableStateOf("Connecting...")
     var error by mutableStateOf<String?>(null)
@@ -58,15 +68,27 @@
     @Volatile var startBals: List<Int> = emptyList()
     val inbox = Channel<JSONObject>(Channel.UNLIMITED)
     @Volatile var closed = false
+    /** Connected to the server and signed in (the server has answered our hello). */
+    var ready by mutableStateOf(false)
+        private set
     /** True while the connection is down in a game and the link is trying to get back. */
-    @Volatile var reconnecting = false
+    var reconnecting by mutableStateOf(false)
+        private set
+    /** Failed tries so far in this reconnect (shown on the reconnecting bar). */
+    var attempts by mutableStateOf(0)
+        private set
+    val maxTries: Int get() = MAX_TRIES
 
     private var ws: WebSocket? = null
     private var first: JSONObject? = null
     private var request: Request? = null
     private var gen = 0          // which socket we are listening to; callbacks of an older one are ignored
-    private var attempts = 0
+    private var since = 0L           // when the connection was lost (elapsedRealtime)
     private val main = Handler(Looper.getMainLooper())
+    private val netListener: (Boolean) -> Unit = { on -> onNet(on) }
+    private val offlineCheck = Runnable { if (!closed && !reconnecting && !Net.online) dropped("No internet connection") }
+    private val retry = Runnable { if (!closed) tryAgain() }
+    init { Net.listen(netListener) }
     private val http = OkHttpClient.Builder().pingInterval(15, TimeUnit.SECONDS).build()
 
     private fun token(): String {
@@ -78,12 +100,32 @@
         return "guest:$s"
     }
 
-    /** kind: "quick", "create" or "join" (with the room code). */
+    private fun roomRequest(kind: String, roomCode: String?, wantMode: String) =
+        JSONObject().put("t", kind).put("mode", wantMode).also { if (roomCode != null) it.put("code", roomCode.trim().uppercase()) }
+
+    /** Connects and signs in right now ([ready] turns true when the server has answered); the room is asked for later with [ask]. */
+    fun prepare() { dial() }
+
+    /** kind: "quick", "create" or "join" (with the room code). Connects first, then asks for the room. */
     fun open(kind: String, roomCode: String?, wantMode: String = "classic") {
         mode = wantMode
+        first = roomRequest(kind, roomCode, wantMode)
+        dial()
+    }
+
+    /** Already connected and signed in (after [prepare]): ask for the room now. */
+    fun ask(kind: String, roomCode: String?, wantMode: String = "classic") {
+        mode = wantMode
+        val r = roomRequest(kind, roomCode, wantMode)
+        first = r
+        status = "Joining..."
+        send(r)
+    }
+
+    private fun dial() {
+        if (!Net.isOnline(app)) { error = "No internet connection"; return }
         val url = BuildConfig.SERVER_URL
         if (url.contains("YOUR-SERVER")) { error = "The online server isn't set up yet (see server/README.md)"; return }
-        first = JSONObject().put("t", kind).put("mode", wantMode).also { if (roomCode != null) it.put("code", roomCode.trim().uppercase()) }
         request = try { Request.Builder().url(url).build() } catch (e: Exception) { error = "The server address is wrong"; return }
         status = "Connecting..."
         connect()
@@ -111,19 +153,51 @@
         if (closed) return
         gen++                                           // whatever still arrives from the dead socket is ignored
         try { ws?.cancel() } catch (_: Exception) {}
-        if (!started) { lost(msg); return }
+        if (!started) { lost(if (!Net.online) "No internet connection" else msg); return }
+        if (!reconnecting) {
+            reconnecting = true
+            since = SystemClock.elapsedRealtime()
+            inbox.trySend(JSONObject().put("t", "reconnecting"))
+        }
+        if (SystemClock.elapsedRealtime() - since > GIVE_UP_MS) { lost("Couldn't get back into the game"); return }
+        if (!Net.online) { later(2000); return }       // no network at all: wait for it (onNet also wakes us), no try used
         if (attempts >= MAX_TRIES) { lost("Couldn't get back into the game"); return }
-        reconnecting = true
-        inbox.trySend(JSONObject().put("t", "reconnecting"))
         val wait = minOf(8000L, 1000L shl minOf(attempts, 3))   // 1, 2, 4, 8, 8, 8 ... seconds
         attempts++
-        main.postDelayed({ if (!closed) connect() }, wait)
+        later(wait)
+    }
+
+    private fun later(ms: Long) { main.removeCallbacks(retry); main.postDelayed(retry, ms) }
+
+    /** A scheduled try: go ahead if there is a network, otherwise keep waiting (until we give up). */
+    private fun tryAgain() {
+        if (Net.online) connect()
+        else if (SystemClock.elapsedRealtime() - since > GIVE_UP_MS) lost("Couldn't get back into the game")
+        else later(2000)
+    }
+
+    /** The device's network went away or came back (on the main thread). */
+    private fun onNet(on: Boolean) {
+        if (closed) return
+        if (!on) {
+            main.removeCallbacks(offlineCheck)
+            main.postDelayed(offlineCheck, 1500)        // a short blip is ignored; a real loss shows the reconnecting bar at once
+        } else {
+            main.removeCallbacks(offlineCheck)
+            if (started && reconnecting) {              // back online: don't wait for the next scheduled try
+                main.removeCallbacks(retry)
+                try { ws?.cancel() } catch (_: Exception) {}
+                connect()
+            }
+        }
     }
 
     private fun lost(msg: String) {
         if (closed) return
         closed = true
         reconnecting = false
+        ready = false
+        Net.unlisten(netListener)
         main.removeCallbacksAndMessages(null)
         if (!started) error = msg else inbox.trySend(JSONObject().put("t", "lost").put("msg", msg))
     }
@@ -143,7 +217,7 @@
                     }
                 }
                 else if (started) lost("The game is no longer running")   // the server restarted: the room is gone
-                else first?.let { send(it) }     // connected and signed in: now ask for the room
+                else { ready = true; first?.let { send(it) } }     // connected and signed in: now ask for the room (if we already know it)
             }
             "lobby" -> {
                 you = o.optInt("you", you)
@@ -180,6 +254,7 @@
     fun opponentPics(): List<ImageBitmap?> = (1..2).map { u -> pics.getOrNull((u + you) % 3) }
 
     fun close() {
+        Net.unlisten(netListener)
         if (closed && ws == null) return
         closed = true
         reconnecting = false
@@ -190,5 +265,5 @@
         ws = null
     }
 
-    private companion object { const val MAX_TRIES = 12 }
+    private companion object { const val MAX_TRIES = 12; const val GIVE_UP_MS = 120_000L }
 }
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineSession.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineSession.kt
@@ -132,7 +132,7 @@
                     for (u in 1..2) state.oppChips[u] = b.optInt(srvSeat(u))
                 }
             }
-            "reconnecting" -> onProblem("Connection lost. Reconnecting...", false)
+            "reconnecting" -> { }          // the reconnecting bar on screen shows this until we are back
             "reconnected" -> onProblem("Back online", false)
             "ask" -> {
                 val caller = uiSeat(m.optInt("caller"))
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -123,6 +123,12 @@
     var onlineOpen by remember { mutableStateOf(false) }    // the online waiting room
     val ctx = androidx.compose.ui.platform.LocalContext.current
     val onlineLink = Online.link
+    var connecting by remember { mutableStateOf(false) }   // PLAY ONLINE pressed: the game is connecting to its server
+    var noticeText by remember { mutableStateOf("") }
+    var noticeTick by remember { mutableStateOf(0) }
+    fun notice(t: String) { noticeText = t; noticeTick++ }
+    // Online play only opens when a connection is detected; otherwise the notice shows and nothing opens.
+    fun needNet(go: () -> Unit) { if (Net.isOnline(ctx)) go() else notice("NO INTERNET CONNECTION  ·  connect to Wi-Fi or ethernet to play online") }
     // The server has dealt: open the table.
     LaunchedEffect(onlineLink?.started) {
         if (onlineLink != null && onlineLink.started && vm.mode == null) { vm.startOnline(onlineLink); onlineOpen = false }
@@ -139,6 +145,29 @@
     val homeSlide = remember { Animatable(if (atMenu) 0f else 1f) }
     val homeV: () -> Float = remember { { homeSlide.value } }
     LaunchedEffect(menuPage) { homeSlide.animateTo(if (menuPage == 0) 0f else 1f, tween(480, easing = FastOutSlowInEasing)) }
+    // The connection went away while the online page is showing: back to the home page.
+    LaunchedEffect(Net.online) {
+        if (!Net.online) {
+            delay(1500)
+            if (!Net.online && menuPage == 2 && atMenu && !onlineOpen) { Online.cancel(); menuPage = 0; notice("NO INTERNET CONNECTION  ·  connect to Wi-Fi or ethernet to play online") }
+        }
+    }
+    // PLAY ONLINE: connect to the game server first; the online page opens only once the server has answered.
+    LaunchedEffect(connecting) {
+        if (!connecting) return@LaunchedEffect
+        var waited = 0
+        while (connecting) {
+            val l = Online.link
+            if (l != null && l.ready) { connecting = false; homeFocus = 1; menuSub = 2; menuPage = 2; return@LaunchedEffect }
+            if (l == null || l.error != null || waited >= 15000) {
+                val why = l?.error ?: "Can't reach the server"
+                Online.cancel(); connecting = false
+                notice(why.uppercase() + "  ·  try again in a moment")
+                return@LaunchedEffect
+            }
+            delay(100); waited += 100
+        }
+    }
     val showHome by remember { derivedStateOf { homeSlide.value < 1f } }
     val showSub by remember { derivedStateOf { homeSlide.value > 0f } }
     LaunchedEffect(atMenu) {
@@ -167,7 +196,8 @@
     BackHandler(enabled = s.showDeck) { s.showDeck = false }
     BackHandler(enabled = s.sapawChoice != null) { s.sapawChoice = null }
     BackHandler(enabled = s.meldChoice != null) { s.meldChoice = null }
-    BackHandler(enabled = atMenu && menuPage != 0 && !settingsOpen && !profileOpen && !onlineOpen) { menuPage = 0 }
+    BackHandler(enabled = atMenu && menuPage != 0 && !settingsOpen && !profileOpen && !onlineOpen) { if (menuPage == 2) Online.cancel(); menuPage = 0 }
+    BackHandler(enabled = connecting) { Online.cancel(); connecting = false }
     BoxWithConstraints(Modifier.fillMaxSize().background(Color(0xFF080506))) {
         val scale = minOf(maxWidth.value / 1920f, maxHeight.value / 1080f)
         Box(
@@ -251,7 +281,7 @@
                 active = atMenu && menuPage == 0 && !settingsOpen && !profileOpen && !onlineOpen, slide = homeV, focus = homeFocus, settingsOpen = settingsOpen,
                 onSettings = { homeFocus = 3; settingsOpen = true },
                 onOffline = { homeFocus = 0; menuFocus = 0; menuSub = 1; menuPage = 1 },
-                onOnline = { homeFocus = 1; menuSub = 2; menuPage = 2 },
+                onOnline = { if (!connecting) needNet { connecting = true; Online.prepare(ctx) } },
                 coins = vm.coins, onSwap = { vm.swapCoin() },
             )
             if (showMenu && showSub && menuSub == 1) ModePicker(
@@ -264,8 +294,10 @@
             if (atMenu && showSub && menuSub == 2) OnlinePicker(
                 active = menuPage == 2 && !settingsOpen && !profileOpen && !onlineOpen, enter = homeV, settingsOpen = settingsOpen,
                 onPick = { kind, mode ->
-                    if (kind == "join") askRoomCode(ctx) { code -> Online.begin(ctx, "join", code); onlineOpen = true }
-                    else { Online.begin(ctx, kind, null, mode); onlineOpen = true }
+                    needNet {
+                        if (kind == "join") askRoomCode(ctx) { code -> Online.begin(ctx, "join", code); onlineOpen = true }
+                        else { Online.begin(ctx, kind, null, mode); onlineOpen = true }
+                    }
                 },
             )
             if (showSelection) BetSelection(
@@ -277,7 +309,7 @@
             ProfileScreen(open = profileOpen && (atMenu || betting), onClose = { profileOpen = false })
             SettingsScreen(
                 open = settingsOpen && atMenu, onProfile = { settingsOpen = false; profileOpen = true }, onClose = { settingsOpen = false },
-                onOnline = { kind, code -> settingsOpen = false; Online.begin(ctx, kind, code); onlineOpen = true },
+                onOnline = { kind, code -> needNet { settingsOpen = false; Online.begin(ctx, kind, code); onlineOpen = true } },
             )
             OnlineScreen(
                 open = onlineOpen && atMenu, link = Online.link,
@@ -286,6 +318,9 @@
             )
             for (f in s.fx.toList()) key(f.id) { FxView(f, s) }
             Banner(s)
+            ConnectionBar(onlineLink)
+            Notice(noticeText, noticeTick)
+            ConnectingOverlay(connecting)
             TrialClock(vm)
             CoinToast(vm)
             for (b in s.chipFlights.toList()) key(b.id) { ChipFlight(s, b) }
--- /dev/null
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/Net.kt
@@ -0,0 +1,62 @@
+package com.vclwrnz.tongitstv.ui
+
+import android.content.Context
+import android.net.ConnectivityManager
+import android.net.Network
+import android.net.NetworkCapabilities
+import android.os.Handler
+import android.os.Looper
+import androidx.compose.runtime.getValue
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.setValue
+import java.util.concurrent.CopyOnWriteArrayList
+
+/**
+ * Is the device online? [isOnline] is a live check (used before opening anything online); [online] follows the network as it
+ * changes, and [listen] tells the online link the moment the connection drops or comes back.
+ * "Online" means Android says the network really reaches the internet (not just Wi-Fi with no internet behind it).
+ */
+object Net {
+    var online by mutableStateOf(true)
+        private set
+    private var started = false
+    private val main = Handler(Looper.getMainLooper())
+    private val listeners = CopyOnWriteArrayList<(Boolean) -> Unit>()
+
+    fun isOnline(ctx: Context): Boolean {
+        val cm = ctx.applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return true
+        return try {
+            val caps = cm.getNetworkCapabilities(cm.activeNetwork ?: return false) ?: return false
+            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
+        } catch (_: Exception) { true }
+    }
+
+    /** Start following the network (once, from the activity). */
+    fun start(ctx: Context) {
+        if (started) return
+        started = true
+        val app = ctx.applicationContext
+        val cm = app.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return
+        online = isOnline(app)
+        try {
+            cm.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
+                override fun onLost(network: Network) { update(false) }
+                override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
+                    update(caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED))
+                }
+            })
+        } catch (_: Exception) { }
+    }
+
+    private fun update(v: Boolean) {
+        main.post {
+            if (online != v) {
+                online = v
+                for (l in listeners) l(v)
+            }
+        }
+    }
+
+    fun listen(l: (Boolean) -> Unit) { listeners.add(l) }
+    fun unlisten(l: (Boolean) -> Unit) { listeners.remove(l) }
+}
--- /dev/null
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/ConnectionBar.kt
@@ -0,0 +1,88 @@
+package com.vclwrnz.tongitstv.ui
+
+import androidx.compose.foundation.background
+import androidx.compose.foundation.border
+import androidx.compose.foundation.gestures.detectTapGestures
+import androidx.compose.foundation.layout.fillMaxSize
+import androidx.compose.ui.input.pointer.pointerInput
+import androidx.compose.foundation.layout.Box
+import androidx.compose.foundation.layout.padding
+import androidx.compose.foundation.layout.width
+import androidx.compose.foundation.layout.offset
+import androidx.compose.foundation.shape.RoundedCornerShape
+import androidx.compose.runtime.Composable
+import androidx.compose.runtime.LaunchedEffect
+import androidx.compose.runtime.getValue
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.remember
+import androidx.compose.runtime.setValue
+import androidx.compose.ui.Alignment
+import androidx.compose.ui.Modifier
+import androidx.compose.ui.draw.clip
+import androidx.compose.ui.graphics.Color
+import androidx.compose.ui.text.font.FontWeight
+import androidx.compose.ui.unit.dp
+import androidx.compose.ui.zIndex
+import kotlinx.coroutines.delay
+
+/** Stays on screen at the top while an online game has lost its connection and is trying to get back in. */
+@Composable
+internal fun ConnectionBar(link: OnlineLink?) {
+    val l = link ?: return
+    if (!l.started || !l.reconnecting) return
+    var dots by remember { mutableStateOf(0) }
+    LaunchedEffect(Unit) { while (true) { delay(450); dots = (dots + 1) % 4 } }
+    val waiting = !Net.online
+    val head = "RECONNECTING" + ".".repeat(dots)
+    val sub = if (waiting) "Waiting for the internet to come back" else "Try ${l.attempts.coerceAtLeast(1)} of ${l.maxTries}  ·  your seat is kept"
+    val shape = RoundedCornerShape(30.dp)
+    Box(Modifier.zIndex(700f).offset(560.dp, 24.dp).width(800.dp), contentAlignment = Alignment.Center) {
+        Box(
+            Modifier.clip(shape).frosted(shape, Color(0xF0200608)).border(4.dp, Color(0xFFF09595), shape).padding(horizontal = 36.dp, vertical = 14.dp),
+            contentAlignment = Alignment.Center,
+        ) {
+            androidx.compose.foundation.layout.Column(horizontalAlignment = Alignment.CenterHorizontally) {
+                Txt(head, 42f, Color(0xFFF09595), FontWeight.Black, spacing = 6f, center = true)
+                Txt(sub, 26f, Cream, FontWeight.Medium, center = true)
+            }
+        }
+    }
+}
+
+/** A short notice at the bottom (about 3 s) each time [tick] goes up, e.g. no internet or the server can't be reached. */
+@Composable
+internal fun Notice(text: String, tick: Int) {
+    var shown by remember { mutableStateOf(false) }
+    LaunchedEffect(tick) { if (tick > 0) { shown = true; delay(3200); shown = false } }
+    if (!shown) return
+    val shape = RoundedCornerShape(36.dp)
+    Box(Modifier.zIndex(800f).offset(310.dp, 905.dp).width(1300.dp), contentAlignment = Alignment.Center) {
+        Box(
+            Modifier.clip(shape).frosted(shape, Color(0xF0200608)).border(3.dp, Color(0xFFF09595), shape).padding(horizontal = 32.dp, vertical = 12.dp),
+            contentAlignment = Alignment.Center,
+        ) { Txt(text, 30f, Color(0xFFF09595), FontWeight.Black, center = true) }
+    }
+}
+
+/** PLAY ONLINE was pressed: shown while the game connects to its server (the online page opens as soon as it has answered). */
+@Composable
+internal fun ConnectingOverlay(show: Boolean) {
+    if (!show) return
+    var dots by remember { mutableStateOf(0) }
+    LaunchedEffect(Unit) { while (true) { delay(450); dots = (dots + 1) % 4 } }
+    val shape = RoundedCornerShape(36.dp)
+    Box(
+        Modifier.zIndex(750f).fillMaxSize().background(Color(0xAA000000)).pointerInput(Unit) { detectTapGestures { } },
+        contentAlignment = Alignment.Center,
+    ) {
+        Box(
+            Modifier.clip(shape).frosted(shape, Color(0xF00B0409)).border(4.dp, Gold, shape).padding(horizontal = 56.dp, vertical = 28.dp),
+            contentAlignment = Alignment.Center,
+        ) {
+            androidx.compose.foundation.layout.Column(horizontalAlignment = Alignment.CenterHorizontally) {
+                Txt("CONNECTING TO SERVER" + ".".repeat(dots), 48f, Gold, FontWeight.Black, spacing = 4f, center = true)
+                Txt("Back: cancel", 26f, Cream, FontWeight.Medium, center = true)
+            }
+        }
+    }
+}
PATCH_EOF
patch -p1 --dry-run < "$T/netcheck.patch" >/dev/null 2>&1 || { echo "Files do not match 7.37. Nothing changed."; exit 1; }
patch -p1 < "$T/netcheck.patch" || exit 1
sed -i 's/versionCode = 107/versionCode = 109/; s/versionName = "7.37"/versionName = "7.39"/' app/build.gradle.kts
find . -name '*.orig' -o -name '*.rej' | grep -v '/\.git/' | xargs rm -f 2>/dev/null
echo "Done: 7.39 (versionCode 109). Commit and push (git add -A && git commit -m 'connect to server on play online, reconnecting bar 7.39' && git push)."
