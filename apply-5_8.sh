#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 5.7 -> 5.8: Google sign-in and cloud save through Firebase (free, no Play Console account). Replaces the Play Games code.
# Switches on when app/google-services.json exists (see the README). Run from the project root:  sh apply-5_8.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-5_8.patch" <<'PATCH_EOF'
--- a58/README.md
+++ b58/README.md
@@ -66,9 +66,8 @@
 - Tune it at the top of TableState.kt: COIN_CHIPS, COIN_DECK_CHANCE, COIN_WELCOME, COIN_PER_TIER.
 - The coin is drawn in code (CoinIcon in TableScreen.kt): a premium gold coin with a reeded rim, a ring of beads, a small star and the letters MVC engraved on its face.
 
-## Google account save (Play Games saved game)
-- Settings has a GOOGLE ACCOUNT row (SIGN IN / LINKED). Signed in, your chips, coins and rounds are saved to your Google account after every round (and after a swap) and loaded when you sign in on this or another device. The copy with more rounds played wins.
-- It is switched off until you put a real app ID in `app/src/main/res/values/strings.xml` (`game_services_project_id`, numbers only). Until then the game runs as before and the row says it isn't set up.
-- One-time setup in Google Play Console: 1) Play Games Services -> Setup and management -> Configuration: create the game and copy its Application ID. 2) Turn on Saved Games there. 3) Add an Android credential with package `com.vclwrnz.tongitstv` and the SHA-1 of the key that signs your APK (your release keystore: `keytool -list -v -keystore release.jks`; an APK signed with the throwaway debug key will not sign in). 4) While the game is unpublished, add your Google account under Testers.
-- Play Games sign-in is made for phones and tablets; on Android TV it may not be available, so test it on the mobile build.
-- Every player signs in with their own Google account and their save belongs to that account. The first time the game opens it asks the player to sign in (they can decline and use Settings later). Set ASK_EVERY_LAUNCH = true in CloudSave.kt to ask on every launch until they sign in.
+## Google account save (Firebase)
+- Settings has a GOOGLE ACCOUNT row (SIGN IN / LINKED). Signed in, your chips, coins and rounds are saved to your Google account after every round (and after a swap) and loaded when you sign in on this or another device. The copy with more rounds played wins. The first time the game opens it asks the player to sign in (they can decline and use Settings later; ASK_EVERY_LAUNCH in CloudSave.kt asks on every launch).
+- It switches on when `app/google-services.json` exists. Without that file the game builds and runs as before and the row says it isn't set up. No Play Console account is needed.
+- Free setup at console.firebase.google.com: 1) Add project. 2) Build -> Authentication -> Sign-in method -> Google: enable it. 3) Build -> Firestore Database -> Create database, then Rules, paste: `rules_version = '2'; service cloud.firestore { match /databases/{db}/documents { match /players/{uid} { allow read, write: if request.auth != null && request.auth.uid == uid; } } }` and Publish. 4) Project settings -> Add app -> Android: package `com.vclwrnz.tongitstv` and the SHA-1 of the key that signs your APK (`keytool -list -v -keystore release.jks`; the throwaway debug key changes and won't work). 5) Download `google-services.json` AFTER steps 2 and 4 and put it in the `app/` folder.
+- Google sign-in is made for phones and tablets; on Android TV it may not be available, so test it on the mobile build.
--- a58/app/build.gradle.kts
+++ b58/app/build.gradle.kts
@@ -4,6 +4,9 @@
     id("org.jetbrains.kotlin.plugin.compose")
 }
 
+// Firebase switches on only when google-services.json is in this folder, so the project builds without it too.
+if (file("google-services.json").exists()) apply(plugin = "com.google.gms.google-services")
+
 android {
     namespace = "com.vclwrnz.tongitstv"
     compileSdk = 34
@@ -12,8 +15,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 57
-        versionName = "5.7"
+        versionCode = 58
+        versionName = "5.8"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
@@ -102,5 +105,10 @@
     implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.3")
     implementation("androidx.core:core-ktx:1.13.1")
     implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
-    implementation("com.google.android.gms:play-services-games-v2:20.1.2")   // Google sign-in + saved game
+    implementation(platform("com.google.firebase:firebase-bom:33.1.2"))
+    implementation("com.google.firebase:firebase-auth")        // sign in with Google
+    implementation("com.google.firebase:firebase-firestore")   // the saved game
+    implementation("androidx.credentials:credentials:1.3.0")
+    implementation("androidx.credentials:credentials-play-services-auth:1.3.0")
+    implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")
 }
--- a58/app/src/main/AndroidManifest.xml
+++ b58/app/src/main/AndroidManifest.xml
@@ -15,7 +15,6 @@
         android:banner="@drawable/banner"
         android:label="@string/app_name"
         android:theme="@style/Theme.Tongits">
-        <meta-data android:name="com.google.android.gms.games.APP_ID" android:value="@string/game_services_project_id" />
         <activity
             android:name=".MainActivity"
             android:exported="true"
--- a58/app/src/main/java/com/vclwrnz/tongitstv/game/CloudSave.kt
+++ b58/app/src/main/java/com/vclwrnz/tongitstv/game/CloudSave.kt
@@ -6,42 +6,71 @@
 import androidx.compose.runtime.getValue
 import androidx.compose.runtime.mutableStateOf
 import androidx.compose.runtime.setValue
-import com.google.android.gms.games.PlayGames
-import com.google.android.gms.games.PlayGamesSdk
-import com.google.android.gms.games.SnapshotsClient
-import com.google.android.gms.games.snapshot.SnapshotMetadataChange
-import com.vclwrnz.tongitstv.R
-import org.json.JSONObject
+import androidx.credentials.CredentialManager
+import androidx.credentials.CustomCredential
+import androidx.credentials.GetCredentialRequest
+import androidx.credentials.exceptions.GetCredentialCancellationException
+import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
+import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
+import com.google.firebase.auth.FirebaseAuth
+import com.google.firebase.auth.GoogleAuthProvider
+import com.google.firebase.firestore.FirebaseFirestore
+import kotlinx.coroutines.CoroutineScope
+import kotlinx.coroutines.Dispatchers
+import kotlinx.coroutines.launch
 
 /**
- * Google Play Games saved game: sign in with your Google account and your progress (chips, coins, rounds) is saved to it and
- * loaded back on any device. It stays switched off (available = false) until a real Play Games app ID is put in
- * res/values/strings.xml (game_services_project_id), so the game runs normally without it.
+ * Sign in with your Google account (Firebase) and your progress (chips, coins, rounds) is saved to it and loaded back on any
+ * device. It stays switched off (available = false) until google-services.json from your free Firebase project is in the app
+ * folder, so the game runs normally without it (see the README for the setup).
  *
  * Which copy wins: the one with more rounds played. With equal rounds this device's copy is uploaded.
  */
 object CloudSave {
-    private const val SNAPSHOT = "tongits_progress"
     /** false: the sign-in prompt appears only the first time the game opens. true: it appears on every launch until the player signs in. */
     private const val ASK_EVERY_LAUNCH = false
     private val INT_KEYS = listOf("bank", "coins", "coin_tier", "rounds_played")
 
-    /** True once a Play Games app ID is set. */
+    /** True once google-services.json is in the project (Firebase is set up). */
     var available by mutableStateOf(false)
         private set
     var signedIn by mutableStateOf(false)
         private set
+    /** The signed-in Google account's email, for the settings page. */
+    var account by mutableStateOf<String?>(null)
+        private set
     /** A short note for the settings page (for example when sign-in failed). */
     var message by mutableStateOf<String?>(null)
         private set
 
     private var activity: Activity? = null
     private var prefs: SharedPreferences? = null
+    private var webClientId = ""
     private var canApply: () -> Boolean = { true }
     private var onApplied: () -> Unit = {}
     private var busy = false
     private var askedThisRun = false
 
+    fun attach(a: Activity, canApply: () -> Boolean, onApplied: () -> Unit) {
+        activity = a
+        prefs = a.getSharedPreferences("tongits", Context.MODE_PRIVATE)
+        this.canApply = canApply
+        this.onApplied = onApplied
+        // google-services.json makes the build generate default_web_client_id; without it there is nothing to switch on.
+        val rid = a.resources.getIdentifier("default_web_client_id", "string", a.packageName)
+        webClientId = if (rid != 0) a.getString(rid) else ""
+        available = webClientId.isNotBlank()
+        if (available) {
+            try { updateUser() } catch (_: Exception) { available = false }
+        }
+    }
+
+    private fun updateUser() {
+        val u = FirebaseAuth.getInstance().currentUser
+        signedIn = u != null
+        account = u?.email
+    }
+
     /** True once per launch (and, unless ASK_EVERY_LAUNCH, only on the very first launch) for a player who isn't signed in. */
     private fun shouldAsk(): Boolean {
         val p = prefs ?: return false
@@ -52,80 +81,77 @@
         return true
     }
 
-    fun attach(a: Activity, canApply: () -> Boolean, onApplied: () -> Unit) {
-        activity = a
-        prefs = a.getSharedPreferences("tongits", Context.MODE_PRIVATE)
-        this.canApply = canApply
-        this.onApplied = onApplied
-        val id = try { a.getString(R.string.game_services_project_id).trim() } catch (_: Exception) { "" }
-        available = id.isNotEmpty() && id != "0"
-        if (!available) return
-        try { PlayGamesSdk.initialize(a) } catch (_: Exception) { available = false }
-    }
-
-    /** Checks whether this device is already signed in to Play Games (call when the app comes to the front). */
+    /** Call when the app comes to the front: syncs if signed in, otherwise asks new players to sign in. */
     fun refresh() {
-        val a = activity ?: return
         if (!available) return
         try {
-            PlayGames.getGamesSignInClient(a).isAuthenticated().addOnCompleteListener { t ->
-                signedIn = t.isSuccessful && t.result.isAuthenticated()
-                if (signedIn) sync() else if (shouldAsk()) signIn()   // new players are asked to sign in once
-            }
+            updateUser()
+            if (signedIn) sync() else if (shouldAsk()) signIn()
         } catch (_: Exception) { signedIn = false }
     }
 
-    /** The SIGN IN row in the settings page. */
+    /** The SIGN IN row in the settings page (when already signed in it just syncs now). */
     fun signIn() {
         val a = activity ?: return
         if (!available) return
+        if (signedIn) { sync(); return }
         message = null
-        try {
-            PlayGames.getGamesSignInClient(a).signIn().addOnCompleteListener { t ->
-                signedIn = t.isSuccessful && t.result.isAuthenticated()
-                if (signedIn) sync() else message = "Sign-in failed. Check your connection and try again"
+        CoroutineScope(Dispatchers.Main).launch {
+            try {
+                val option = GetSignInWithGoogleOption.Builder(webClientId).build()
+                val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
+                val cred = CredentialManager.create(a).getCredential(a, request).credential
+                if (cred is CustomCredential && cred.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
+                    val idToken = GoogleIdTokenCredential.createFrom(cred.data).idToken
+                    FirebaseAuth.getInstance().signInWithCredential(GoogleAuthProvider.getCredential(idToken, null))
+                        .addOnCompleteListener { t ->
+                            updateUser()
+                            if (t.isSuccessful && signedIn) sync() else message = "Sign-in failed. Check your connection and try again"
+                        }
+                } else message = "Sign-in failed. Try again"
+            } catch (_: GetCredentialCancellationException) {
+                message = null   // the player closed the sign-in window
+            } catch (_: Exception) {
+                message = "Sign-in isn't available on this device. Try again or use a phone"
             }
-        } catch (_: Exception) { message = "Sign-in failed. Try again" }
-    }
-
-    private fun localJson(): JSONObject {
-        val p = prefs ?: return JSONObject()
-        val o = JSONObject()
-        o.put("bank", p.getInt("bank", 1000))
-        for (k in INT_KEYS.drop(1)) o.put(k, p.getInt(k, 0))
-        return o
+        }
     }
 
     /** Compares this device with the cloud copy and keeps the one with more rounds: downloads it, or uploads this one. */
     fun sync() {
-        val a = activity ?: return
         val p = prefs ?: return
         if (!available || !signedIn || busy) return
+        val uid = try { FirebaseAuth.getInstance().currentUser?.uid } catch (_: Exception) { null } ?: return
         busy = true
         try {
-            val client = PlayGames.getSnapshotsClient(a)
-            client.open(SNAPSHOT, true, SnapshotsClient.RESOLUTION_POLICY_MOST_RECENTLY_MODIFIED).addOnCompleteListener { t ->
+            val doc = FirebaseFirestore.getInstance().collection("players").document(uid)
+            doc.get().addOnCompleteListener { t ->
                 try {
-                    val snap = if (t.isSuccessful) t.result.data else null
-                    if (snap == null) { busy = false; return@addOnCompleteListener }
-                    val raw = try { snap.snapshotContents.readFully() } catch (_: Exception) { ByteArray(0) }
-                    val cloud = try { if (raw.isEmpty()) null else JSONObject(String(raw, Charsets.UTF_8)) } catch (_: Exception) { null }
-                    val localRounds = p.getInt("rounds_played", 0)
-                    if (cloud != null && cloud.optInt("rounds_played", 0) > localRounds) {
-                        if (canApply()) {
+                    if (!t.isSuccessful) { busy = false; return@addOnCompleteListener }
+                    val snap = t.result
+                    val cloudRounds = if (snap != null && snap.exists()) (snap.getLong("rounds_played") ?: 0L) else -1L
+                    if (cloudRounds > p.getInt("rounds_played", 0)) {
+                        if (canApply() && snap != null) {
                             val e = p.edit()
-                            for (k in INT_KEYS) if (cloud.has(k)) e.putInt(k, cloud.getInt(k))
+                            for (k in INT_KEYS) snap.getLong(k)?.let { e.putInt(k, it.toInt()) }
                             e.putBoolean("coin_welcome", true).apply()
-                            client.discardAndClose(snap)
                             onApplied()
-                        } else client.discardAndClose(snap)   // mid-round: try again later
+                        }   // mid-round: try again later
+                        busy = false
                     } else {
-                        snap.snapshotContents.writeBytes(localJson().toString().toByteArray(Charsets.UTF_8))
-                        client.commitAndClose(snap, SnapshotMetadataChange.EMPTY_CHANGE)
+                        val data = hashMapOf<String, Any>(
+                            "bank" to p.getInt("bank", START_BANK),
+                            "coins" to p.getInt("coins", 0),
+                            "coin_tier" to p.getInt("coin_tier", 0),
+                            "rounds_played" to p.getInt("rounds_played", 0),
+                            "updated" to System.currentTimeMillis(),
+                        )
+                        doc.set(data).addOnCompleteListener { busy = false }
                     }
-                } catch (_: Exception) {
-                } finally { busy = false }
+                } catch (_: Exception) { busy = false }
             }
         } catch (_: Exception) { busy = false }
     }
+
+    private const val START_BANK = 1000
 }
--- a58/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
+++ b58/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
@@ -90,8 +90,8 @@
                 SettingRow(
                     "Google account",
                     CloudSave.message ?: when {
-                        !CloudSave.available -> "Not set up yet: add your Play Games app ID (see the README)"
-                        CloudSave.signedIn -> "Your progress saves to your Google account and loads when you sign in"
+                        !CloudSave.available -> "Not set up yet: add google-services.json from Firebase (see the README)"
+                        CloudSave.signedIn -> "Saving to ${CloudSave.account ?: "your Google account"}: loads when you sign in"
                         else -> "Sign in to save your progress and load it on any device"
                     },
                     CloudSave.signedIn, at(60f, 652f, 1180f, 94f), null, pillText = if (CloudSave.signedIn) "LINKED" else "SIGN IN",
--- a58/app/src/main/res/values/strings.xml
+++ b58/app/src/main/res/values/strings.xml
@@ -1,5 +1,3 @@
 <resources>
     <string name="app_name">Tongits TV</string>
-    <!-- Your Play Games Services application ID (numbers only, from Play Console). 0 keeps Google sign-in switched off. -->
-    <string name="game_services_project_id" translatable="false">0</string>
 </resources>
--- a58/build.gradle.kts
+++ b58/build.gradle.kts
@@ -2,4 +2,5 @@
     id("com.android.application") version "8.5.2" apply false
     id("org.jetbrains.kotlin.android") version "2.0.0" apply false
     id("org.jetbrains.kotlin.plugin.compose") version "2.0.0" apply false
+    id("com.google.gms.google-services") version "4.4.2" apply false
 }
PATCH_EOF
patch -p1 < "$T/ui-5_8.patch" || { echo "Patch failed. Is this the 5.7 project?"; exit 1; }
rm -f "$T/ui-5_8.patch"
echo "Done: 5.8 applied. Commit and push to build."
