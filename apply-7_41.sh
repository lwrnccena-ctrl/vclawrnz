#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.41: finishes the online change. PLAY ONLINE connects to the game server right away (CONNECTING TO SERVER overlay, at
# least ~1 s) and the online page opens only once the server answered (else a notice). Built from your current OnlineLink.kt,
# ConnectionBar.kt and TableScreen.kt. Run from the project root:  sh apply-7_41.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
TS=app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
grep -q 'Online.prepare' "$TS" && { echo "Already applied. Nothing changed."; exit 0; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/finish.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineLink.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineLink.kt
@@ -26,8 +26,15 @@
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
@@ -61,6 +68,9 @@
     @Volatile var startBals: List<Int> = emptyList()
     val inbox = Channel<JSONObject>(Channel.UNLIMITED)
     @Volatile var closed = false
+    /** Connected to the server and signed in (the server has answered our hello). */
+    var ready by mutableStateOf(false)
+        private set
     /** True while the connection is down in a game and the link is trying to get back. */
     var reconnecting by mutableStateOf(false)
         private set
@@ -90,13 +100,32 @@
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
         if (!Net.isOnline(app)) { error = "No internet connection"; return }
         val url = BuildConfig.SERVER_URL
         if (url.contains("YOUR-SERVER")) { error = "The online server isn't set up yet (see server/README.md)"; return }
-        first = JSONObject().put("t", kind).put("mode", wantMode).also { if (roomCode != null) it.put("code", roomCode.trim().uppercase()) }
         request = try { Request.Builder().url(url).build() } catch (e: Exception) { error = "The server address is wrong"; return }
         status = "Connecting..."
         connect()
@@ -167,6 +196,7 @@
         if (closed) return
         closed = true
         reconnecting = false
+        ready = false
         Net.unlisten(netListener)
         main.removeCallbacksAndMessages(null)
         if (!started) error = msg else inbox.trySend(JSONObject().put("t", "lost").put("msg", msg))
@@ -187,7 +217,7 @@
                     }
                 }
                 else if (started) lost("The game is no longer running")   // the server restarted: the room is gone
-                else first?.let { send(it) }     // connected and signed in: now ask for the room
+                else { ready = true; first?.let { send(it) } }     // connected and signed in: now ask for the room (if we already know it)
             }
             "lobby" -> {
                 you = o.optInt("you", you)
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/ConnectionBar.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/ConnectionBar.kt
@@ -1,6 +1,10 @@
 package com.vclwrnz.tongitstv.ui
 
+import androidx.compose.foundation.background
 import androidx.compose.foundation.border
+import androidx.compose.foundation.gestures.detectTapGestures
+import androidx.compose.foundation.layout.fillMaxSize
+import androidx.compose.ui.input.pointer.pointerInput
 import androidx.compose.foundation.layout.Box
 import androidx.compose.foundation.layout.padding
 import androidx.compose.foundation.layout.width
@@ -45,9 +49,9 @@
     }
 }
 
-/** A short notice at the bottom (about 3 s) each time [tick] goes up: online play was asked for with no internet. */
+/** A short notice at the bottom (about 3 s) each time [tick] goes up, e.g. no internet or the server can't be reached. */
 @Composable
-internal fun NoNetworkNotice(tick: Int) {
+internal fun Notice(text: String, tick: Int) {
     var shown by remember { mutableStateOf(false) }
     LaunchedEffect(tick) { if (tick > 0) { shown = true; delay(3200); shown = false } }
     if (!shown) return
@@ -56,6 +60,29 @@
         Box(
             Modifier.clip(shape).frosted(shape, Color(0xF0200608)).border(3.dp, Color(0xFFF09595), shape).padding(horizontal = 32.dp, vertical = 12.dp),
             contentAlignment = Alignment.Center,
-        ) { Txt("NO INTERNET CONNECTION  ·  connect to Wi-Fi or ethernet to play online", 30f, Color(0xFFF09595), FontWeight.Black, center = true) }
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
     }
 }
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -123,9 +123,12 @@
     var onlineOpen by remember { mutableStateOf(false) }    // the online waiting room
     val ctx = androidx.compose.ui.platform.LocalContext.current
     val onlineLink = Online.link
-    var noNetTick by remember { mutableStateOf(0) }        // bumped to show the "no internet" notice
+    var connecting by remember { mutableStateOf(false) }   // PLAY ONLINE pressed: the game is connecting to its server
+    var noticeText by remember { mutableStateOf("") }
+    var noticeTick by remember { mutableStateOf(0) }
+    fun notice(t: String) { noticeText = t; noticeTick++ }
     // Online play only opens when a connection is detected; otherwise the notice shows and nothing opens.
-    fun needNet(go: () -> Unit) { if (Net.isOnline(ctx)) go() else noNetTick++ }
+    fun needNet(go: () -> Unit) { if (Net.isOnline(ctx)) go() else notice("NO INTERNET CONNECTION  ·  connect to Wi-Fi or ethernet to play online") }
     // The server has dealt: open the table.
     LaunchedEffect(onlineLink?.started) {
         if (onlineLink != null && onlineLink.started && vm.mode == null) { vm.startOnline(onlineLink); onlineOpen = false }
@@ -144,7 +147,26 @@
     LaunchedEffect(menuPage) { homeSlide.animateTo(if (menuPage == 0) 0f else 1f, tween(480, easing = FastOutSlowInEasing)) }
     // The connection went away while the online page is showing: back to the home page.
     LaunchedEffect(Net.online) {
-        if (!Net.online) { delay(1500); if (!Net.online && menuPage == 2 && atMenu && !onlineOpen) { menuPage = 0; noNetTick++ } }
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
+            if (l != null && l.ready && waited >= 1200) { connecting = false; homeFocus = 1; menuSub = 2; menuPage = 2; return@LaunchedEffect }
+            if (l == null || l.error != null || waited >= 15000) {
+                val why = l?.error ?: "Can't reach the server"
+                Online.cancel(); connecting = false
+                notice(why.uppercase() + "  ·  try again in a moment")
+                return@LaunchedEffect
+            }
+            delay(100); waited += 100
+        }
     }
     val showHome by remember { derivedStateOf { homeSlide.value < 1f } }
     val showSub by remember { derivedStateOf { homeSlide.value > 0f } }
@@ -174,7 +196,8 @@
     BackHandler(enabled = s.showDeck) { s.showDeck = false }
     BackHandler(enabled = s.sapawChoice != null) { s.sapawChoice = null }
     BackHandler(enabled = s.meldChoice != null) { s.meldChoice = null }
-    BackHandler(enabled = atMenu && menuPage != 0 && !settingsOpen && !profileOpen && !onlineOpen) { menuPage = 0 }
+    BackHandler(enabled = atMenu && menuPage != 0 && !settingsOpen && !profileOpen && !onlineOpen) { if (menuPage == 2) Online.cancel(); menuPage = 0 }
+    BackHandler(enabled = connecting) { Online.cancel(); connecting = false }
     BoxWithConstraints(Modifier.fillMaxSize().background(Color(0xFF080506))) {
         val scale = minOf(maxWidth.value / 1920f, maxHeight.value / 1080f)
         Box(
@@ -258,7 +281,7 @@
                 active = atMenu && menuPage == 0 && !settingsOpen && !profileOpen && !onlineOpen, slide = homeV, focus = homeFocus, settingsOpen = settingsOpen,
                 onSettings = { homeFocus = 3; settingsOpen = true },
                 onOffline = { homeFocus = 0; menuFocus = 0; menuSub = 1; menuPage = 1 },
-                onOnline = { needNet { homeFocus = 1; menuSub = 2; menuPage = 2 } },
+                onOnline = { if (!connecting) needNet { connecting = true; Online.prepare(ctx) } },
                 coins = vm.coins, onSwap = { vm.swapCoin() },
             )
             if (showMenu && showSub && menuSub == 1) ModePicker(
@@ -296,7 +319,8 @@
             for (f in s.fx.toList()) key(f.id) { FxView(f, s) }
             Banner(s)
             ConnectionBar(onlineLink)
-            NoNetworkNotice(noNetTick)
+            Notice(noticeText, noticeTick)
+            ConnectingOverlay(connecting)
             TrialClock(vm)
             CoinToast(vm)
             for (b in s.chipFlights.toList()) key(b.id) { ChipFlight(s, b) }
PATCH_EOF
if ! patch -p1 --dry-run -f < "$T/finish.patch" > "$T/finish.log" 2>&1; then
  echo "Files do not match. Nothing changed. Send me this:"; cat "$T/finish.log"; exit 1
fi
patch -p1 -f < "$T/finish.patch" || exit 1
sed -i 's/versionCode = [0-9]*/versionCode = 111/; s/versionName = "[^"]*"/versionName = "7.41"/' app/build.gradle.kts
find . -name '*.orig' -o -name '*.rej' | grep -v '/\.git/' | xargs rm -f 2>/dev/null
echo "Check (expect 1, then 111 and 7.41):"; grep -c 'Online.prepare' "$TS"; grep -n 'versionCode\|versionName' app/build.gradle.kts | head -2
echo "Done. Now: git add -A && git commit -m 'connect on play online 7.41' && git push"
