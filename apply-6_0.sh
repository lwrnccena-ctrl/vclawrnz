#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 6.0: LEAN TV BUILD. The TV version no longer carries Google sign-in / cloud save (Firebase, credentials and Google
# libraries are left out, the Google account row is hidden, the settings panel is shorter). The phone version keeps them all.
# Coins, turn order and everything else stay in both. Needs 5.8 or newer. Run from the project root:  sh apply-6_0.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
G=app/src/main/java/com/vclwrnz/tongitstv/game
[ -f "$G/CloudSave.kt" ] || [ -f app/src/mobile/java/com/vclwrnz/tongitstv/game/CloudSave.kt ] || { echo "CloudSave.kt not found. This needs 5.8 or newer."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-6_0.patch" <<'PATCH_EOF'
--- a60/app/build.gradle.kts
+++ b60/app/build.gradle.kts
@@ -105,10 +105,11 @@
     implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.3")
     implementation("androidx.core:core-ktx:1.13.1")
     implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
-    implementation(platform("com.google.firebase:firebase-bom:33.1.2"))
-    implementation("com.google.firebase:firebase-auth")        // sign in with Google
-    implementation("com.google.firebase:firebase-firestore")   // the saved game
-    implementation("androidx.credentials:credentials:1.3.0")
-    implementation("androidx.credentials:credentials-play-services-auth:1.3.0")
-    implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")
+    // Google sign-in and cloud save are in the phone build only; the TV build stays lean without them.
+    "mobileImplementation"(platform("com.google.firebase:firebase-bom:33.1.2"))
+    "mobileImplementation"("com.google.firebase:firebase-auth")        // sign in with Google
+    "mobileImplementation"("com.google.firebase:firebase-firestore")   // the saved game
+    "mobileImplementation"("androidx.credentials:credentials:1.3.0")
+    "mobileImplementation"("androidx.credentials:credentials-play-services-auth:1.3.0")
+    "mobileImplementation"("com.google.android.libraries.identity.googleid:googleid:1.1.1")
 }
--- a60/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
+++ b60/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
@@ -28,6 +28,7 @@
 import androidx.compose.ui.platform.LocalContext
 import androidx.compose.ui.text.font.FontWeight
 import androidx.compose.ui.unit.dp
+import com.vclwrnz.tongitstv.BuildConfig
 import com.vclwrnz.tongitstv.audio.SoundFx
 import com.vclwrnz.tongitstv.audio.Speech
 import com.vclwrnz.tongitstv.game.CloudSave
@@ -53,15 +54,18 @@
         if (open) repeat(10) { try { first.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
     }
     val shape = RoundedCornerShape(26.dp)
+    // The TV build has no Google account row (no cloud save there), so its panel is the shorter one.
+    val tv = BuildConfig.IS_TV
+    val panelH = if (tv) 670f else 780f
     Box(
         Modifier.fillMaxSize().graphicsLayer { alpha = fade }
             .background(Color(0xB0080206))
             .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the main page behind
     ) {
-        Box(at(310f, 190f, 1300f, 780f)) {
-            Box(at(0f, 16f, 1300f, 780f).clip(shape).background(PanelEdge))
-            Box(Modifier.size(1300.dp, 780.dp).clip(shape).background(PanelBg).border(4.dp, Gold, shape)) {
-                Box(at(14f, 14f, 1272f, 752f).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(16.dp)))
+        Box(at(310f, if (tv) 280f else 190f, 1300f, panelH)) {
+            Box(at(0f, 16f, 1300f, panelH).clip(shape).background(PanelEdge))
+            Box(Modifier.size(1300.dp, panelH.dp).clip(shape).background(PanelBg).border(4.dp, Gold, shape)) {
+                Box(at(14f, 14f, 1272f, panelH - 28f).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(16.dp)))
                 Txt("SETTINGS", 54f, Gold, FontWeight.Black, spacing = 8f, center = true, modifier = at(0f, 24f, 1300f))
                 SettingRow(
                     "Speech", "Opponents speak their lines out loud", speechOn, at(60f, 112f, 1180f, 94f), first,
@@ -87,7 +91,7 @@
                     "Value of 4 of a kind", "Four of a kind kept in hand is paid by every opponent (the stake)", GameSettings.quadBonus,
                     at(60f, 544f, 1180f, 94f), null,
                 ) { GameSettings.updateQuadBonus(!GameSettings.quadBonus) }
-                SettingRow(
+                if (!tv) SettingRow(
                     "Google account",
                     CloudSave.message ?: when {
                         !CloudSave.available -> "Not set up yet: add google-services.json from Firebase (see the README)"
PATCH_EOF
patch -p1 < "$T/ui-6_0.patch" || { echo "Patch failed. Is this 5.8 or newer?"; exit 1; }
rm -f "$T/ui-6_0.patch"

# The real CloudSave (Firebase) moves to the phone build; the TV build gets an empty stand-in with the same names.
mkdir -p app/src/mobile/java/com/vclwrnz/tongitstv/game app/src/tv/java/com/vclwrnz/tongitstv/game
[ -f "$G/CloudSave.kt" ] && mv "$G/CloudSave.kt" app/src/mobile/java/com/vclwrnz/tongitstv/game/CloudSave.kt
cat > app/src/tv/java/com/vclwrnz/tongitstv/game/CloudSave.kt <<'KT'
package com.vclwrnz.tongitstv.game

import android.app.Activity

/** TV build: no Google sign-in or cloud save (keeps the app light). Progress saves on the box only. Same names as the phone build. */
object CloudSave {
    val available = false
    val signedIn = false
    val account: String? = null
    val message: String? = null
    fun attach(a: Activity, canApply: () -> Boolean, onApplied: () -> Unit) {}
    fun refresh() {}
    fun signIn() {}
    fun sync() {}
}
KT

sed -i 's/versionCode = [0-9]*/versionCode = 60/; s/versionName = "[0-9.]*"/versionName = "6.0"/' app/build.gradle.kts
grep -q "Lean TV build" README.md 2>/dev/null || cat >> README.md <<'RM'

## Lean TV build
- The TV build leaves out Google sign-in and cloud save (Firebase and the Google libraries are only in the phone build), so it is smaller and starts faster on a TV box. Its progress saves on the box. The phone build keeps the Google account row.
- The real code is in `app/src/mobile/.../game/CloudSave.kt`; the TV build uses the empty stand-in in `app/src/tv/.../game/CloudSave.kt`.
RM
echo "Done: 6.0 applied. Commit and push to build:  git add -A && git commit -m 'lean tv build' && git push"
