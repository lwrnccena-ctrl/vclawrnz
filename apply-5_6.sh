#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 5.5 -> 5.6: sign in with your Google account (Play Games saved game). Progress (chips, coins, rounds) saves to it
# and loads back when you sign in. Needs a Play Games app ID in strings.xml to switch on (see the README).
# Run from the project root:  sh apply-5_6.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-5_6.patch" <<'PATCH_EOF'
--- a56/README.md
+++ b56/README.md
@@ -65,3 +65,9 @@
 - How you get coins: 1 coin as a welcome gift on a brand new player's first launch; 1 coin the first time your balance climbs into each higher bet (200, 1,000, 5,000 and so on, each bet pays once, ever); and a rare chance (about 1 round in 80) that a coin turns up in the deck at the end of a round. Swapping coins into chips does not pay tier coins, those are earned by playing your way up.
 - Tune it at the top of TableState.kt: COIN_CHIPS, COIN_DECK_CHANCE, COIN_WELCOME, COIN_PER_TIER.
 - The coin is drawn in code (CoinIcon in TableScreen.kt): a premium gold coin with a reeded rim, a ring of beads, a small star and the letters MVC engraved on its face.
+
+## Google account save (Play Games saved game)
+- Settings has a GOOGLE ACCOUNT row (SIGN IN / LINKED). Signed in, your chips, coins and rounds are saved to your Google account after every round (and after a swap) and loaded when you sign in on this or another device. The copy with more rounds played wins.
+- It is switched off until you put a real app ID in `app/src/main/res/values/strings.xml` (`game_services_project_id`, numbers only). Until then the game runs as before and the row says it isn't set up.
+- One-time setup in Google Play Console: 1) Play Games Services -> Setup and management -> Configuration: create the game and copy its Application ID. 2) Turn on Saved Games there. 3) Add an Android credential with package `com.vclwrnz.tongitstv` and the SHA-1 of the key that signs your APK (your release keystore: `keytool -list -v -keystore release.jks`; an APK signed with the throwaway debug key will not sign in). 4) While the game is unpublished, add your Google account under Testers.
+- Play Games sign-in is made for phones and tablets; on Android TV it may not be available, so test it on the mobile build.
--- a56/app/build.gradle.kts
+++ b56/app/build.gradle.kts
@@ -12,8 +12,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 55
-        versionName = "5.5"
+        versionCode = 56
+        versionName = "5.6"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
@@ -102,4 +102,5 @@
     implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.3")
     implementation("androidx.core:core-ktx:1.13.1")
     implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
+    implementation("com.google.android.gms:play-services-games-v2:20.1.2")   // Google sign-in + saved game
 }
--- a56/app/src/main/AndroidManifest.xml
+++ b56/app/src/main/AndroidManifest.xml
@@ -15,6 +15,7 @@
         android:banner="@drawable/banner"
         android:label="@string/app_name"
         android:theme="@style/Theme.Tongits">
+        <meta-data android:name="com.google.android.gms.games.APP_ID" android:value="@string/game_services_project_id" />
         <activity
             android:name=".MainActivity"
             android:exported="true"
--- a56/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
+++ b56/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
@@ -12,6 +12,7 @@
 import androidx.core.view.WindowInsetsCompat
 import androidx.core.view.WindowInsetsControllerCompat
 import com.vclwrnz.tongitstv.audio.SoundFx
+import com.vclwrnz.tongitstv.game.CloudSave
 import com.vclwrnz.tongitstv.game.GameSettings
 import com.vclwrnz.tongitstv.audio.Speech
 import com.vclwrnz.tongitstv.ui.TableScreen
@@ -29,6 +30,7 @@
         GameSettings.load(this)
         Speech.enabled = getSharedPreferences("tongits", MODE_PRIVATE).getBoolean("voice", true)
         Speech.init(this)
+        CloudSave.attach(this, canApply = { vm.mode == null && vm.pendingMode == null }, onApplied = { vm.reloadFromPrefs() })
         window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
         WindowCompat.setDecorFitsSystemWindows(window, false)
         WindowInsetsControllerCompat(window, window.decorView).apply {
@@ -57,6 +59,8 @@
         return super.dispatchKeyEvent(event)
     }
 
+    override fun onResume() { super.onResume(); CloudSave.refresh() }
+
     override fun onDestroy() { handler.removeCallbacks(longPress); if (isFinishing) Speech.shutdown(); super.onDestroy() }
 
     override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean =
--- a56/app/src/main/java/com/vclwrnz/tongitstv/game/CloudSave.kt
+++ b56/app/src/main/java/com/vclwrnz/tongitstv/game/CloudSave.kt
@@ -0,0 +1,118 @@
+package com.vclwrnz.tongitstv.game
+
+import android.app.Activity
+import android.content.Context
+import android.content.SharedPreferences
+import androidx.compose.runtime.getValue
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.setValue
+import com.google.android.gms.games.PlayGames
+import com.google.android.gms.games.PlayGamesSdk
+import com.google.android.gms.games.SnapshotsClient
+import com.google.android.gms.games.snapshot.SnapshotMetadataChange
+import com.vclwrnz.tongitstv.R
+import org.json.JSONObject
+
+/**
+ * Google Play Games saved game: sign in with your Google account and your progress (chips, coins, rounds) is saved to it and
+ * loaded back on any device. It stays switched off (available = false) until a real Play Games app ID is put in
+ * res/values/strings.xml (game_services_project_id), so the game runs normally without it.
+ *
+ * Which copy wins: the one with more rounds played. With equal rounds this device's copy is uploaded.
+ */
+object CloudSave {
+    private const val SNAPSHOT = "tongits_progress"
+    private val INT_KEYS = listOf("bank", "coins", "coin_tier", "rounds_played")
+
+    /** True once a Play Games app ID is set. */
+    var available by mutableStateOf(false)
+        private set
+    var signedIn by mutableStateOf(false)
+        private set
+    /** A short note for the settings page (for example when sign-in failed). */
+    var message by mutableStateOf<String?>(null)
+        private set
+
+    private var activity: Activity? = null
+    private var prefs: SharedPreferences? = null
+    private var canApply: () -> Boolean = { true }
+    private var onApplied: () -> Unit = {}
+    private var busy = false
+
+    fun attach(a: Activity, canApply: () -> Boolean, onApplied: () -> Unit) {
+        activity = a
+        prefs = a.getSharedPreferences("tongits", Context.MODE_PRIVATE)
+        this.canApply = canApply
+        this.onApplied = onApplied
+        val id = try { a.getString(R.string.game_services_project_id).trim() } catch (_: Exception) { "" }
+        available = id.isNotEmpty() && id != "0"
+        if (!available) return
+        try { PlayGamesSdk.initialize(a) } catch (_: Exception) { available = false }
+    }
+
+    /** Checks whether this device is already signed in to Play Games (call when the app comes to the front). */
+    fun refresh() {
+        val a = activity ?: return
+        if (!available) return
+        try {
+            PlayGames.getGamesSignInClient(a).isAuthenticated().addOnCompleteListener { t ->
+                signedIn = t.isSuccessful && t.result.isAuthenticated()
+                if (signedIn) sync()
+            }
+        } catch (_: Exception) { signedIn = false }
+    }
+
+    /** The SIGN IN row in the settings page. */
+    fun signIn() {
+        val a = activity ?: return
+        if (!available) return
+        message = null
+        try {
+            PlayGames.getGamesSignInClient(a).signIn().addOnCompleteListener { t ->
+                signedIn = t.isSuccessful && t.result.isAuthenticated()
+                if (signedIn) sync() else message = "Sign-in failed. Check your connection and try again"
+            }
+        } catch (_: Exception) { message = "Sign-in failed. Try again" }
+    }
+
+    private fun localJson(): JSONObject {
+        val p = prefs ?: return JSONObject()
+        val o = JSONObject()
+        o.put("bank", p.getInt("bank", 1000))
+        for (k in INT_KEYS.drop(1)) o.put(k, p.getInt(k, 0))
+        return o
+    }
+
+    /** Compares this device with the cloud copy and keeps the one with more rounds: downloads it, or uploads this one. */
+    fun sync() {
+        val a = activity ?: return
+        val p = prefs ?: return
+        if (!available || !signedIn || busy) return
+        busy = true
+        try {
+            val client = PlayGames.getSnapshotsClient(a)
+            client.open(SNAPSHOT, true, SnapshotsClient.RESOLUTION_POLICY_MOST_RECENTLY_MODIFIED).addOnCompleteListener { t ->
+                try {
+                    val snap = if (t.isSuccessful) t.result.data else null
+                    if (snap == null) { busy = false; return@addOnCompleteListener }
+                    val raw = try { snap.snapshotContents.readFully() } catch (_: Exception) { ByteArray(0) }
+                    val cloud = try { if (raw.isEmpty()) null else JSONObject(String(raw, Charsets.UTF_8)) } catch (_: Exception) { null }
+                    val localRounds = p.getInt("rounds_played", 0)
+                    if (cloud != null && cloud.optInt("rounds_played", 0) > localRounds) {
+                        if (canApply()) {
+                            val e = p.edit()
+                            for (k in INT_KEYS) if (cloud.has(k)) e.putInt(k, cloud.getInt(k))
+                            e.putBoolean("coin_welcome", true).apply()
+                            client.discardAndClose(snap)
+                            onApplied()
+                        } else client.discardAndClose(snap)   // mid-round: try again later
+                    } else {
+                        snap.snapshotContents.writeBytes(localJson().toString().toByteArray(Charsets.UTF_8))
+                        client.commitAndClose(snap, SnapshotMetadataChange.EMPTY_CHANGE)
+                    }
+                } catch (_: Exception) {
+                } finally { busy = false }
+            }
+        } catch (_: Exception) { busy = false }
+    }
+}
--- a56/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
+++ b56/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
@@ -30,6 +30,7 @@
 import androidx.compose.ui.unit.dp
 import com.vclwrnz.tongitstv.audio.SoundFx
 import com.vclwrnz.tongitstv.audio.Speech
+import com.vclwrnz.tongitstv.game.CloudSave
 import com.vclwrnz.tongitstv.game.GameSettings
 import kotlinx.coroutines.delay
 
@@ -57,10 +58,10 @@
             .background(Color(0xB0080206))
             .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the main page behind
     ) {
-        Box(at(310f, 280f, 1300f, 670f)) {
-            Box(at(0f, 16f, 1300f, 670f).clip(shape).background(PanelEdge))
-            Box(Modifier.size(1300.dp, 670.dp).clip(shape).background(PanelBg).border(4.dp, Gold, shape)) {
-                Box(at(14f, 14f, 1272f, 642f).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(16.dp)))
+        Box(at(310f, 190f, 1300f, 780f)) {
+            Box(at(0f, 16f, 1300f, 780f).clip(shape).background(PanelEdge))
+            Box(Modifier.size(1300.dp, 780.dp).clip(shape).background(PanelBg).border(4.dp, Gold, shape)) {
+                Box(at(14f, 14f, 1272f, 752f).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(16.dp)))
                 Txt("SETTINGS", 54f, Gold, FontWeight.Black, spacing = 8f, center = true, modifier = at(0f, 24f, 1300f))
                 SettingRow(
                     "Speech", "Opponents speak their lines out loud", speechOn, at(60f, 112f, 1180f, 94f), first,
@@ -86,6 +87,15 @@
                     "Value of 4 of a kind", "Four of a kind kept in hand is paid by every opponent (the stake)", GameSettings.quadBonus,
                     at(60f, 544f, 1180f, 94f), null,
                 ) { GameSettings.updateQuadBonus(!GameSettings.quadBonus) }
+                SettingRow(
+                    "Google account",
+                    CloudSave.message ?: when {
+                        !CloudSave.available -> "Not set up yet: add your Play Games app ID (see the README)"
+                        CloudSave.signedIn -> "Your progress saves to your Google account and loads when you sign in"
+                        else -> "Sign in to save your progress and load it on any device"
+                    },
+                    CloudSave.signedIn, at(60f, 652f, 1180f, 94f), null, pillText = if (CloudSave.signedIn) "LINKED" else "SIGN IN",
+                ) { CloudSave.signIn() }
             }
         }
         Box(at(1000f, 1020f, 830f, 40f), contentAlignment = Alignment.CenterEnd) {
@@ -96,7 +106,7 @@
 
 @Composable
 private fun SettingRow(
-    title: String, note: String, on: Boolean, modifier: Modifier, requester: FocusRequester?, onToggle: () -> Unit,
+    title: String, note: String, on: Boolean, modifier: Modifier, requester: FocusRequester?, pillText: String? = null, onToggle: () -> Unit,
 ) {
     var focused by remember { mutableStateOf(false) }
     val shape = RoundedCornerShape(18.dp)
@@ -114,7 +124,7 @@
             at(980f, 17f, 170f, 60f).clip(pill).background(if (on) Gold else PanelBg).border(3.dp, Gold, pill),
             contentAlignment = Alignment.Center,
         ) {
-            Txt(if (on) "ON" else "OFF", 32f, if (on) Ink else Gold, FontWeight.Black, center = true)
+            Txt(pillText ?: (if (on) "ON" else "OFF"), 32f, if (on) Ink else Gold, FontWeight.Black, center = true)
         }
     }
 }
--- a56/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
+++ b56/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
@@ -582,6 +582,14 @@
         if (owed > 0) { addCoins(owed); toast("+$owed COIN  ·  For the bets you reached") }
     }
 
+    /** After a Google save was loaded: re-read what the screen shows from the saved values. */
+    fun reloadFromPrefs() {
+        coins = prefs.getInt("coins", 0)
+        state.roundsPlayed = prefs.getInt("rounds_played", 0)
+        bankTick++
+        toast("Progress loaded from your Google account")
+    }
+
     /** SWAP on the main page: 1 coin becomes COIN_CHIPS chips on your balance. Returns true if it swapped. */
     fun swapCoin(): Boolean {
         if (mode != null || pendingMode != null) return false
@@ -593,6 +601,7 @@
         prefs.edit().putInt("coins", coins).putInt("bank", next)
             .putInt("coin_tier", maxOf(prefs.getInt("coin_tier", 0), tierOf(next))).apply()
         bankTick++
+        CloudSave.sync()
         toast("Swapped 1 coin for ${String.format(java.util.Locale.US, "%,d", COIN_CHIPS)} chips")
         return true
     }
@@ -814,6 +823,7 @@
             ).joinToString(" · ")
             toast("+${tierCoins + deckCoin} COIN  ·  $why")
         }
+        CloudSave.sync()   // saves your progress to your Google account when you are signed in
     }
 
     /**
--- a56/app/src/main/res/values/strings.xml
+++ b56/app/src/main/res/values/strings.xml
@@ -1,3 +1,5 @@
 <resources>
     <string name="app_name">Tongits TV</string>
+    <!-- Your Play Games Services application ID (numbers only, from Play Console). 0 keeps Google sign-in switched off. -->
+    <string name="game_services_project_id" translatable="false">0</string>
 </resources>
PATCH_EOF
patch -p1 < "$T/ui-5_6.patch" || { echo "Patch failed. Is this the 5.5 project?"; exit 1; }
rm -f "$T/ui-5_6.patch"
echo "Done: 5.6 applied. Commit and push to build."
