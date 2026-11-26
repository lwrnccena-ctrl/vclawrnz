#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 5.1 -> 5.2: on the main page the speech button and the hint line fade instead of sliding (the bet selection's hint fades in too).
# Run from the project root:  sh apply-5_2.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-5_2.patch" <<'PATCH_EOF'
--- a52/app/build.gradle.kts
+++ b52/app/build.gradle.kts
@@ -12,8 +12,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 51
-        versionName = "5.1"
+        versionCode = 52
+        versionName = "5.2"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
--- a52/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
+++ b52/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
@@ -146,11 +146,9 @@
             repeat(10) { try { target.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
         }
     }
-    Box(
-        Modifier.fillMaxSize()
-            .graphicsLayer { translationX = -slide() * SLIDE_DIST * density }
-            .focusProperties { canFocus = active },
-    ) {
+    Box(Modifier.fillMaxSize().focusProperties { canFocus = active }) {
+      // The cards and the tiles slide out to the left.
+      Box(Modifier.fillMaxSize().graphicsLayer { translationX = -slide() * SLIDE_DIST * density }) {
         // A few cards spread over the red band (never over the bars); each fades in and out on its own. The tiles lie on top.
         ScatterCard(clock, 55f, 285f, -14f, 2, 0.00f, Card(Rank.KING, Suit.DIAMONDS))
         ScatterCard(clock, 105f, 520f, 10f, 3, 0.35f, Card(Rank.SEVEN, Suit.CLUBS))
@@ -189,6 +187,9 @@
                 )
             }
         }
+      }
+      // The speech button and the hint stay where they are and just fade out.
+      Box(Modifier.fillMaxSize().graphicsLayer { alpha = 1f - slide() }) {
         SpeechToggle(voiceOn) {
             voiceOn = !voiceOn
             Speech.enabled = voiceOn
@@ -199,6 +200,7 @@
         Box(at(1000f, 1020f, 830f, 40f), contentAlignment = Alignment.CenterEnd) {
             Txt("D-pad or swipe: choose  ·  OK: play  ·  Back: exit", 24f, Cream, FontWeight.Medium)
         }
+      }
     }
 }
 
--- a52/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b52/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -336,7 +336,11 @@
         ) { Txt(if (locked) "LOCKED" else "PLAY", 34f, Ink, FontWeight.Black, center = true) }
         // The hint sits in your bar, where the number-key buttons come in later.
         val msg = notice
-        Box(at(1000f, 1020f, 830f, 40f), contentAlignment = Alignment.CenterEnd) {
+        // It doesn't slide in with the banner: it cancels the slide and fades in instead.
+        Box(
+            at(1000f, 1020f, 830f, 40f).graphicsLayer { translationX = -(1f - slide()) * SLIDE_DIST * density; alpha = slide() },
+            contentAlignment = Alignment.CenterEnd,
+        ) {
             Txt(msg ?: "Left / Right or swipe: choose  ·  OK: play  ·  Back: main page", 24f, if (msg != null) Color(0xFFE57373) else Cream, FontWeight.Medium)
         }
     }
PATCH_EOF
patch -p1 < "$T/ui-5_2.patch" || { echo "Patch failed. Is this the 5.1 project?"; exit 1; }
rm -f "$T/ui-5_2.patch"
echo "Done: 5.2 applied. Commit and push to build."
