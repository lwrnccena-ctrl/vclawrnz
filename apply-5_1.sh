#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 5.0 -> 5.1: main page cards are tile-sized, spread over the red band only, and fade in and out.
# Run from the project root:  sh apply-5_1.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-5_1.patch" <<'PATCH_EOF'
--- a51/app/build.gradle.kts
+++ b51/app/build.gradle.kts
@@ -12,8 +12,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 50
-        versionName = "5.0"
+        versionCode = 51
+        versionName = "5.1"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
--- a51/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
+++ b51/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
@@ -102,11 +102,19 @@
     }
 }
 
-/** A still card lying on the band: cast shadow, visible edge, tilted. Used for the cards scattered under the tiles. */
+/**
+ * A card lying on the band at the same size as the cards on the tiles (110 x 154). It has a cast shadow and a visible edge, is
+ * tilted, and fades in and out on its own rhythm ([cycles] times per 16 s, offset by [phase]). Only its layer changes, so it's cheap.
+ */
 @Composable
-private fun ScatterCard(x: Float, y: Float, rot: Float, card: Card) {
+private fun ScatterCard(clock: State<Float>, x: Float, y: Float, rot: Float, cycles: Int, phase: Float, card: Card) {
     val corner = RoundedCornerShape(12.dp)
-    Box(at(x, y).graphicsLayer { rotationZ = rot }) {
+    Box(
+        at(x, y).size(110.dp, 154.dp).graphicsLayer {
+            alpha = 0.08f + 0.92f * (0.5f + 0.5f * wave(clock.value, cycles, phase))
+            rotationZ = rot
+        }
+    ) {
         Box(Modifier.offset(6.dp, 10.dp).size(110.dp, 154.dp).clip(corner).background(Color.Black.copy(alpha = 0.35f)))
         Box(Modifier.offset(0.dp, 5.dp).size(110.dp, 154.dp).clip(corner).background(Color(0xFFCFC6AE)))
         CardFace(card, 110f, false, false)
@@ -143,17 +151,15 @@
             .graphicsLayer { translationX = -slide() * SLIDE_DIST * density }
             .focusProperties { canFocus = active },
     ) {
-        // A few cards scattered on the band; the tiles lie on top of them, so some only peek out from behind.
-        ScatterCard(60f, 300f, -16f, Card(Rank.KING, Suit.DIAMONDS))
-        ScatterCard(110f, 640f, 12f, Card(Rank.SEVEN, Suit.CLUBS))
-        ScatterCard(150f, 800f, -8f, Card(Rank.ACE, Suit.HEARTS))
-        ScatterCard(480f, 790f, 9f, Card(Rank.TEN, Suit.SPADES))
-        ScatterCard(915f, 340f, 14f, Card(Rank.JACK, Suit.CLUBS))
-        ScatterCard(930f, 800f, -12f, Card(Rank.QUEEN, Suit.HEARTS))
-        ScatterCard(1390f, 810f, 7f, Card(Rank.FIVE, Suit.DIAMONDS))
-        ScatterCard(1740f, 330f, 15f, Card(Rank.NINE, Suit.HEARTS))
-        ScatterCard(1700f, 660f, -11f, Card(Rank.ACE, Suit.CLUBS))
-        ScatterCard(1650f, 790f, 10f, Card(Rank.QUEEN, Suit.SPADES))
+        // A few cards spread over the red band (never over the bars); each fades in and out on its own. The tiles lie on top.
+        ScatterCard(clock, 55f, 285f, -14f, 2, 0.00f, Card(Rank.KING, Suit.DIAMONDS))
+        ScatterCard(clock, 105f, 520f, 10f, 3, 0.35f, Card(Rank.SEVEN, Suit.CLUBS))
+        ScatterCard(clock, 45f, 755f, -8f, 2, 0.70f, Card(Rank.ACE, Suit.HEARTS))
+        ScatterCard(clock, 902f, 560f, 12f, 3, 0.15f, Card(Rank.QUEEN, Suit.HEARTS))
+        ScatterCard(clock, 1745f, 290f, 13f, 2, 0.50f, Card(Rank.NINE, Suit.HEARTS))
+        ScatterCard(clock, 1790f, 525f, -10f, 3, 0.85f, Card(Rank.ACE, Suit.CLUBS))
+        ScatterCard(clock, 1735f, 760f, 9f, 2, 0.25f, Card(Rank.TEN, Suit.SPADES))
+        ScatterCard(clock, 1330f, 800f, 8f, 3, 0.60f, Card(Rank.FIVE, Suit.DIAMONDS))
         ModeCard(
             x = 230f, y = 345f, mode = GameMode.CLASSIC,
             tagline = "THE TRADITIONAL GAME",
PATCH_EOF
patch -p1 < "$T/ui-5_1.patch" || { echo "Patch failed. Is this the 5.0 project?"; exit 1; }
rm -f "$T/ui-5_1.patch"
echo "Done: 5.1 applied. Commit and push to build."
