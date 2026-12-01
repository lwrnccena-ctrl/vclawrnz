#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.43: PLAY ONLINE now connects the first time. (1) the app wakes the sleeping Render server in the background as soon
# as it opens; (2) if the first try fails in the lobby it quietly retries (up to 8 times, "Waking up the server...") instead of
# showing "Can't reach the server"; (3) the connect timeout is 20 s instead of 10 s.
# Run from the project root:  sh apply-7_43.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
OL=app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineLink.kt
[ -f "$OL" ] || { echo "OnlineLink.kt not found."; exit 1; }
grep -q 'lobbyTries' "$OL" && { echo "Already applied. Nothing changed."; exit 0; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/online.patch" <<'PATCH_EOF'
diff -ruN a/app/build.gradle.kts b/app/build.gradle.kts
--- a/app/build.gradle.kts	2026-12-01 11:29:29.000000000 +0000
+++ b/app/build.gradle.kts	2026-12-01 14:25:11.917023138 +0000
@@ -15,8 +15,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 112
-        versionName = "7.42"
+        versionCode = 113
+        versionName = "7.43"
         // Where the online server lives (set serverUrl in gradle.properties, e.g. wss://tongits-xxxx.a.run.app/ws)
         buildConfigField("String", "SERVER_URL", "\"${project.findProperty("serverUrl") ?: "wss://YOUR-SERVER/ws"}\"")
     }
diff -ruN a/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt b/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
--- a/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt	2026-12-01 11:29:29.000000000 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt	2026-12-01 14:25:11.913569284 +0000
@@ -38,6 +38,7 @@
     override fun onCreate(savedInstanceState: Bundle?) {
         super.onCreate(savedInstanceState)
         com.vclwrnz.tongitstv.ui.Net.start(this)
+        com.vclwrnz.tongitstv.ui.Online.wake()   // wake the sleeping online server now, so PLAY ONLINE connects first time
         SoundFx.init(this)
         GameSettings.load(this)
         com.vclwrnz.tongitstv.game.Profile.load(this)
diff -ruN a/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineLink.kt b/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineLink.kt
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineLink.kt	2026-12-01 11:29:29.000000000 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/OnlineLink.kt	2026-12-01 14:25:11.912417610 +0000
@@ -38,6 +38,23 @@
         link = OnlineLink(ctx.applicationContext).also { it.open(kind, code, mode) }
     }
     fun cancel() { link?.close(); link = null }
+
+    /**
+     * Wakes the server up in the background (call when the app opens). Free hosts like Render put the server to sleep after a
+     * while with no visitors, and the first request then takes up to a minute. Sending one plain request early means the server
+     * is already awake by the time PLAY ONLINE is pressed. Failures are ignored.
+     */
+    fun wake() {
+        val url = BuildConfig.SERVER_URL
+        if (url.contains("YOUR-SERVER")) return
+        val http = url.replaceFirst("wss://", "https://").replaceFirst("ws://", "http://").substringBeforeLast("/ws") + "/"
+        Thread {
+            try {
+                val c = OkHttpClient.Builder().callTimeout(90, TimeUnit.SECONDS).build()
+                c.newCall(Request.Builder().url(http).build()).execute().close()
+            } catch (_: Exception) { }
+        }.start()
+    }
 }
 
 /**
@@ -83,13 +100,14 @@
     private var first: JSONObject? = null
     private var request: Request? = null
     private var gen = 0          // which socket we are listening to; callbacks of an older one are ignored
+    private var lobbyTries = 0      // quiet retries used so far while connecting from the lobby
     private var since = 0L           // when the connection was lost (elapsedRealtime)
     private val main = Handler(Looper.getMainLooper())
     private val netListener: (Boolean) -> Unit = { on -> onNet(on) }
     private val offlineCheck = Runnable { if (!closed && !reconnecting && !Net.online) dropped("No internet connection") }
     private val retry = Runnable { if (!closed) tryAgain() }
     init { Net.listen(netListener) }
-    private val http = OkHttpClient.Builder().pingInterval(15, TimeUnit.SECONDS).build()
+    private val http = OkHttpClient.Builder().pingInterval(15, TimeUnit.SECONDS).connectTimeout(20, TimeUnit.SECONDS).build()
 
     private fun token(): String {
         var s = prefs.getString("online_secret", null)
@@ -153,7 +171,16 @@
         if (closed) return
         gen++                                           // whatever still arrives from the dead socket is ignored
         try { ws?.cancel() } catch (_: Exception) {}
-        if (!started) { lost(if (!Net.online) "No internet connection" else msg); return }
+        if (!started) {
+            // Still in the lobby: a sleeping server needs a few tries to wake up, so retry quietly before showing an error.
+            if (Net.online && lobbyTries < LOBBY_TRIES) {
+                lobbyTries++
+                status = if (lobbyTries == 1) "Connecting..." else "Waking up the server..."
+                later(if (lobbyTries == 1) 500L else 3000L)
+                return
+            }
+            lost(if (!Net.online) "No internet connection" else msg); return
+        }
         if (!reconnecting) {
             reconnecting = true
             since = SystemClock.elapsedRealtime()
@@ -217,7 +244,7 @@
                     }
                 }
                 else if (started) lost("The game is no longer running")   // the server restarted: the room is gone
-                else { ready = true; first?.let { send(it) } }     // connected and signed in: now ask for the room (if we already know it)
+                else { ready = true; lobbyTries = 0; first?.let { send(it) } }     // connected and signed in: now ask for the room (if we already know it)
             }
             "lobby" -> {
                 you = o.optInt("you", you)
@@ -265,5 +292,5 @@
         ws = null
     }
 
-    private companion object { const val MAX_TRIES = 12; const val GIVE_UP_MS = 120_000L }
+    private companion object { const val LOBBY_TRIES = 8; const val MAX_TRIES = 12; const val GIVE_UP_MS = 120_000L }
 }
PATCH_EOF
patch -p1 --dry-run < "$T/online.patch" >/dev/null || { echo "Patch doesn't fit your files. Nothing changed."; rm -f "$T/online.patch"; exit 1; }
patch -p1 < "$T/online.patch" && echo "Done: 7.43 applied." || echo "Patch failed."
rm -f "$T/online.patch"
