#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 5.6 -> 5.7: new players are asked to sign in with their Google account the first time the game opens.
# Run from the project root:  sh apply-5_7.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-5_7.patch" <<'PATCH_EOF'
--- a57/README.md
+++ b57/README.md
@@ -71,3 +71,4 @@
 - It is switched off until you put a real app ID in `app/src/main/res/values/strings.xml` (`game_services_project_id`, numbers only). Until then the game runs as before and the row says it isn't set up.
 - One-time setup in Google Play Console: 1) Play Games Services -> Setup and management -> Configuration: create the game and copy its Application ID. 2) Turn on Saved Games there. 3) Add an Android credential with package `com.vclwrnz.tongitstv` and the SHA-1 of the key that signs your APK (your release keystore: `keytool -list -v -keystore release.jks`; an APK signed with the throwaway debug key will not sign in). 4) While the game is unpublished, add your Google account under Testers.
 - Play Games sign-in is made for phones and tablets; on Android TV it may not be available, so test it on the mobile build.
+- Every player signs in with their own Google account and their save belongs to that account. The first time the game opens it asks the player to sign in (they can decline and use Settings later). Set ASK_EVERY_LAUNCH = true in CloudSave.kt to ask on every launch until they sign in.
--- a57/app/build.gradle.kts
+++ b57/app/build.gradle.kts
@@ -12,8 +12,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 56
-        versionName = "5.6"
+        versionCode = 57
+        versionName = "5.7"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
--- a57/app/src/main/java/com/vclwrnz/tongitstv/game/CloudSave.kt
+++ b57/app/src/main/java/com/vclwrnz/tongitstv/game/CloudSave.kt
@@ -22,6 +22,8 @@
  */
 object CloudSave {
     private const val SNAPSHOT = "tongits_progress"
+    /** false: the sign-in prompt appears only the first time the game opens. true: it appears on every launch until the player signs in. */
+    private const val ASK_EVERY_LAUNCH = false
     private val INT_KEYS = listOf("bank", "coins", "coin_tier", "rounds_played")
 
     /** True once a Play Games app ID is set. */
@@ -38,6 +40,17 @@
     private var canApply: () -> Boolean = { true }
     private var onApplied: () -> Unit = {}
     private var busy = false
+    private var askedThisRun = false
+
+    /** True once per launch (and, unless ASK_EVERY_LAUNCH, only on the very first launch) for a player who isn't signed in. */
+    private fun shouldAsk(): Boolean {
+        val p = prefs ?: return false
+        if (askedThisRun) return false
+        askedThisRun = true
+        if (!ASK_EVERY_LAUNCH && p.getBoolean("cloud_asked", false)) return false
+        p.edit().putBoolean("cloud_asked", true).apply()
+        return true
+    }
 
     fun attach(a: Activity, canApply: () -> Boolean, onApplied: () -> Unit) {
         activity = a
@@ -57,7 +70,7 @@
         try {
             PlayGames.getGamesSignInClient(a).isAuthenticated().addOnCompleteListener { t ->
                 signedIn = t.isSuccessful && t.result.isAuthenticated()
-                if (signedIn) sync()
+                if (signedIn) sync() else if (shouldAsk()) signIn()   // new players are asked to sign in once
             }
         } catch (_: Exception) { signedIn = false }
     }
PATCH_EOF
patch -p1 < "$T/ui-5_7.patch" || { echo "Patch failed. Is this the 5.6 project?"; exit 1; }
rm -f "$T/ui-5_7.patch"
echo "Done: 5.7 applied. Commit and push to build."
