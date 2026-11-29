#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.25: the profile page gets the casino look: marquee bars, art deco fans, shield title, a framed portrait with two
# cards behind it and a rank badge, a win rate ring, a wins and losses bar, and streak and time tiles with icons. Works from 7.24.
# Run from the project root:  sh apply-7_25.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
grep -q 'versionName = "7.25"' app/build.gradle.kts && { echo "7.25 is already applied. Nothing changed."; exit 0; }
grep -q 'versionName = "7.24"' app/build.gradle.kts || { echo "Apply 7.24 first. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/profstyle.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
@@ -369,7 +369,7 @@
 
 /** A picture of the main page (assets/tiles/NAME.png), decoded once and kept; null if the file is missing. */
 @Composable
-private fun rememberTileArt(name: String): androidx.compose.ui.graphics.ImageBitmap? {
+internal fun rememberTileArt(name: String): androidx.compose.ui.graphics.ImageBitmap? {
     val ctx = LocalContext.current
     return remember(name) {
         var bmp = tileArt[name]
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/ProfileScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/ProfileScreen.kt
@@ -11,6 +11,8 @@
 import androidx.activity.result.contract.ActivityResultContracts
 import androidx.compose.animation.core.animateFloatAsState
 import androidx.compose.animation.core.tween
+import androidx.compose.foundation.Canvas
+import androidx.compose.foundation.Image
 import androidx.compose.foundation.background
 import androidx.compose.foundation.border
 import androidx.compose.foundation.clickable
@@ -32,21 +34,36 @@
 import androidx.compose.ui.focus.FocusRequester
 import androidx.compose.ui.focus.focusRequester
 import androidx.compose.ui.focus.onFocusChanged
+import androidx.compose.ui.geometry.CornerRadius
+import androidx.compose.ui.geometry.Offset
+import androidx.compose.ui.geometry.Size
 import androidx.compose.ui.graphics.Color
+import androidx.compose.ui.graphics.FilterQuality
+import androidx.compose.ui.graphics.Path
+import androidx.compose.ui.graphics.StrokeCap
+import androidx.compose.ui.graphics.drawscope.DrawScope
+import androidx.compose.ui.graphics.drawscope.Stroke
+import androidx.compose.ui.graphics.drawscope.withTransform
 import androidx.compose.ui.graphics.graphicsLayer
 import androidx.compose.ui.input.pointer.pointerInput
+import androidx.compose.ui.layout.ContentScale
 import androidx.compose.ui.platform.LocalContext
 import androidx.compose.ui.text.font.FontWeight
 import androidx.compose.ui.unit.dp
 import com.vclwrnz.tongitstv.audio.SoundFx
 import com.vclwrnz.tongitstv.game.Profile
 import kotlinx.coroutines.delay
+import kotlin.math.PI
+import kotlin.math.cos
+import kotlin.math.sin
 
 private val Felt = Color(0xFF4A0E18)
 private val Band = Color(0xFF120609)
 private val Edge = Color(0xFF5A400C)
 private val TileBg = Color(0xFF260C18)
 private val Soft = Color(0xFFE8D9B0)
+private val Track = Color(0xFF2A0F1A)
+private val LossRed = Color(0xFFA32D2D)
 
 /** The portrait in your bottom bar on the main page and the bet selection: press it (OK or touch) to open the profile. */
 @Composable
@@ -77,9 +94,75 @@
     dialog.show()
 }
 
+/** A small flame, centred on [c], about 70 units tall. */
+private fun DrawScope.flame(c: Offset, s: Float, color: Color) {
+    val p = Path()
+    p.moveTo(c.x, c.y - 34f * s)
+    p.cubicTo(c.x + 8f * s, c.y - 14f * s, c.x + 26f * s, c.y - 6f * s, c.x + 24f * s, c.y + 14f * s)
+    p.cubicTo(c.x + 22f * s, c.y + 30f * s, c.x + 8f * s, c.y + 36f * s, c.x, c.y + 36f * s)
+    p.cubicTo(c.x - 8f * s, c.y + 36f * s, c.x - 24f * s, c.y + 30f * s, c.x - 24f * s, c.y + 10f * s)
+    p.cubicTo(c.x - 24f * s, c.y - 4f * s, c.x - 12f * s, c.y - 8f * s, c.x - 10f * s, c.y - 22f * s)
+    p.cubicTo(c.x - 4f * s, c.y - 16f * s, c.x - 2f * s, c.y - 24f * s, c.x, c.y - 34f * s)
+    p.close()
+    drawPath(p, color)
+}
+
+/** Everything drawn rather than laid out: the bands, marquee bars, art deco fans, shield, win rate ring and the two icons. Design units (1920 x 1080). */
+@Composable
+private fun ProfileDecor(rate: Float) {
+    Canvas(Modifier.fillMaxSize()) {
+        val k = size.width / 1920f
+        withTransform({ scale(k, k, Offset.Zero) }) {
+            drawRect(Band, Offset(0f, 0f), Size(1920f, 170f))
+            drawRect(Edge, Offset(0f, 170f), Size(1920f, 8f))
+            drawRect(Edge, Offset(0f, 992f), Size(1920f, 8f))
+            drawRect(Band, Offset(0f, 1000f), Size(1920f, 80f))
+            // the two marquee bars of dots
+            for (x in listOf(40f, 1240f)) {
+                drawRoundRect(Color(0xFF14102A), Offset(x, 22f), Size(640f, 50f), CornerRadius(25f, 25f))
+                drawRoundRect(Gold, Offset(x, 22f), Size(640f, 50f), CornerRadius(25f, 25f), style = Stroke(4f))
+                for (i in 0 until 8) drawCircle(Gold, if (i % 2 == 0) 11f else 8f, Offset(x + 45f + i * 80f, 47f))
+            }
+            // art deco fans
+            for (cx in listOf(570f, 1350f)) {
+                for (r in listOf(96f, 62f)) drawArc(Gold, 180f, 180f, false, Offset(cx - r, 170f - r), Size(2f * r, 2f * r), style = Stroke(4f))
+                for (a in listOf(90f, 60f, 120f, 30f, 150f)) {
+                    val rad = a * (PI / 180.0)
+                    drawLine(Gold, Offset(cx, 170f), Offset(cx + (96f * cos(rad)).toFloat(), 170f - (96f * sin(rad)).toFloat()), 4f)
+                }
+            }
+            // the shield behind the title
+            val shield = Path()
+            shield.moveTo(740f, 18f)
+            shield.lineTo(1180f, 18f)
+            shield.lineTo(1180f, 108f)
+            shield.quadraticBezierTo(1180f, 148f, 960f, 186f)
+            shield.quadraticBezierTo(740f, 148f, 740f, 108f)
+            shield.close()
+            drawPath(shield, Color(0xFF1A0710))
+            drawPath(shield, Color(0xFFC48A3A), style = Stroke(8f))
+            // win rate ring
+            val ring = Offset(988f, 424f)
+            drawCircle(TileBg, 152f, ring)
+            drawCircle(Edge, 152f, ring, style = Stroke(6f))
+            drawCircle(Track, 130f, ring, style = Stroke(40f))
+            if (rate > 0f) {
+                drawArc(Gold, -90f, 360f * rate, false, Offset(ring.x - 130f, ring.y - 130f), Size(260f, 260f), style = Stroke(40f, cap = StrokeCap.Round))
+            }
+            // icons of the two lower tiles
+            flame(Offset(824f, 746f), 1f, Color(0xFFE8833A))
+            flame(Offset(824f, 758f), 0.5f, Gold)
+            val clock = Offset(1366f, 746f)
+            drawCircle(Gold, 32f, clock, style = Stroke(6f))
+            drawLine(Gold, clock, Offset(clock.x, clock.y - 20f), 6f, StrokeCap.Round)
+            drawLine(Gold, clock, Offset(clock.x + 16f, clock.y + 10f), 6f, StrokeCap.Round)
+        }
+    }
+}
+
 /**
- * The full-screen profile page. The big picture and the name are the two things you can press: the picture opens the photo
- * picker, the name opens a box to type a new one. Beside them: rank, games, win rate, wins, losses, best streak, time played.
+ * The full-screen profile page. The big framed picture and the name are the two things you can press: the picture opens the
+ * photo picker, the name opens a box to type a new one. Around them: rank, win rate, games, wins and losses, streak, time.
  */
 @Composable
 internal fun ProfileScreen(open: Boolean, onClose: () -> Unit) {
@@ -103,82 +186,107 @@
     var avFocus by remember { mutableStateOf(false) }
     var nameFocus by remember { mutableStateOf(false) }
     var backFocus by remember { mutableStateOf(false) }
-    val avShape = RoundedCornerShape(18.dp)
-    val nameShape = RoundedCornerShape(16.dp)
+    val avShape = RoundedCornerShape(22.dp)
+    val nameShape = RoundedCornerShape(18.dp)
+    val tileShape = RoundedCornerShape(34.dp)
+    val ace = rememberTileArt("card_ace_spades")
+    val king = rememberTileArt("card_king_hearts")
+    val rate = if (Profile.games == 0) 0f else Profile.wins.toFloat() / Profile.games
     Box(
         Modifier.fillMaxSize().graphicsLayer { alpha = fade }.background(Felt)
             .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the page behind
     ) {
-        Box(at(0f, 0f, 1920f, 120f).background(Band))
-        Box(at(0f, 120f, 1920f, 4f).background(Edge))
-        Txt("PROFILE", 54f, Gold, FontWeight.Black, spacing = 10f, center = true, modifier = at(0f, 28f, 1920f))
-        val backShape = RoundedCornerShape(14.dp)
-        Box(
-            at(50f, 30f, 190f, 60f).clip(backShape)
-                .border(if (backFocus) 5.dp else 2.dp, if (backFocus) Color.White else Gold.copy(alpha = 0.6f), backShape)
-                .onFocusChanged { backFocus = it.isFocused }
-                .clickable { SoundFx.click(); onClose() },
-            contentAlignment = Alignment.Center,
-        ) { Txt("< BACK", 28f, Cream, FontWeight.Black, center = true) }
+        ProfileDecor(rate)
+        Txt("LWRNZ CASINO", 34f, Gold, FontWeight.Bold, serif = true, spacing = 5f, center = true, modifier = at(740f, 30f, 440f))
+        Txt("PROFILE", 46f, Cream, FontWeight.Black, spacing = 8f, center = true, modifier = at(740f, 86f, 440f))
+
+        // Two cards peek out from behind the picture frame
+        if (ace != null) Image(ace, null, at(119f, 264f, 220f, 308f).graphicsLayer { rotationZ = -14f }, contentScale = ContentScale.FillBounds, filterQuality = FilterQuality.Low)
+        if (king != null) Image(king, null, at(429f, 264f, 220f, 308f).graphicsLayer { rotationZ = 13f }, contentScale = ContentScale.FillBounds, filterQuality = FilterQuality.Low)
 
-        // The big picture (press to change it)
+        // The framed picture (press to change it)
         Box(
-            at(200f, 210f, 380f, 380f).clip(avShape).background(Color(0xFF3A2F6B))
-                .border(if (avFocus) 8.dp else 4.dp, if (avFocus) Color.White else Gold, avShape)
+            at(205f, 220f, 360f, 360f).clip(avShape).background(Color(0xFF3A2F6B))
+                .border(if (avFocus) 14.dp else 10.dp, if (avFocus) Color.White else Gold, avShape)
                 .focusRequester(first)
                 .onFocusChanged { avFocus = it.isFocused }
                 .clickable { SoundFx.click(); pickPhoto() },
         ) { Portrait(YOU, Modifier.fillMaxSize()) }
-        Box(at(536f, 546f, 76f, 76f).clip(RoundedCornerShape(38.dp)).background(Gold), contentAlignment = Alignment.Center) {
-            Txt("+", 58f, Ink, FontWeight.Black, center = true)
-        }
+        Box(at(227f, 242f, 316f, 316f).border(3.dp, Gold.copy(alpha = 0.6f), RoundedCornerShape(12.dp)))
+        Box(
+            at(190f, 202f, 80f, 80f).clip(RoundedCornerShape(40.dp)).background(Gold).border(6.dp, Band, RoundedCornerShape(40.dp)),
+            contentAlignment = Alignment.Center,
+        ) { Txt("+", 58f, Ink, FontWeight.Black, center = true) }
+        Box(
+            at(511f, 531f, 108f, 108f).clip(RoundedCornerShape(54.dp)).background(Gold).border(8.dp, Band, RoundedCornerShape(54.dp)),
+            contentAlignment = Alignment.Center,
+        ) { Txt("★", 56f, Ink, FontWeight.Black, center = true) }
 
         // The name (press to type a new one)
         Box(
-            at(130f, 650f, 520f, 100f).clip(nameShape).background(TileBg)
-                .border(if (nameFocus) 6.dp else 3.dp, if (nameFocus) Color.White else Gold.copy(alpha = 0.6f), nameShape)
+            at(131f, 620f, 508f, 100f).clip(nameShape).background(TileBg)
+                .border(if (nameFocus) 6.dp else 3.dp, if (nameFocus) Color.White else Gold.copy(alpha = 0.7f), nameShape)
                 .onFocusChanged { nameFocus = it.isFocused }
                 .clickable { SoundFx.click(); askName(ctx) },
         ) {
-            FitTxt(Profile.username, 46f, Cream, FontWeight.Black, modifier = at(30f, 22f, 360f))
-            Txt("EDIT", 22f, Gold, FontWeight.Black, spacing = 2f, modifier = at(420f, 36f, 90f))
+            FitTxt(Profile.username, 52f, Cream, FontWeight.Black, modifier = at(30f, 20f, 350f))
+            Txt("EDIT", 24f, Gold, FontWeight.Black, spacing = 2f, modifier = at(400f, 38f, 90f))
         }
 
         // Rank and the way to the next one
-        val pill = RoundedCornerShape(30.dp)
-        Box(at(240f, 780f, 300f, 60f).clip(pill).background(Gold), contentAlignment = Alignment.Center) {
-            Txt(Profile.rank.title, 28f, Ink, FontWeight.Black, spacing = 2f, center = true)
+        val pill = RoundedCornerShape(35.dp)
+        Box(at(187f, 745f, 396f, 70f).clip(pill).background(Gold), contentAlignment = Alignment.Center) {
+            Txt(Profile.rank.title, 34f, Ink, FontWeight.Black, spacing = 3f, center = true)
         }
-        Box(at(130f, 870f, 520f, 18f).clip(RoundedCornerShape(9.dp)).background(Color(0xFF2A0F1A))) {
-            Box(Modifier.fillMaxHeight().width((520f * Profile.rankProgress).dp).background(Gold))
+        Box(at(131f, 840f, 508f, 24f).clip(RoundedCornerShape(12.dp)).background(Track)) {
+            Box(Modifier.fillMaxHeight().width((508f * Profile.rankProgress).dp).background(Gold))
         }
         val next = Profile.nextRank
         Txt(
             if (next != null) "${next.minWins - Profile.wins} wins to ${next.title}" else "TOP RANK",
-            26f, Soft, FontWeight.Medium, center = true, modifier = at(130f, 900f, 520f),
+            30f, Soft, FontWeight.Medium, center = true, modifier = at(131f, 880f, 508f),
         )
 
-        // The stats
-        StatTile(760f, 200f, "Games played", Profile.games.toString())
-        StatTile(1310f, 200f, "Win rate", if (Profile.games == 0) "-" else "${Profile.winRate}%")
-        StatTile(760f, 450f, "Wins", Profile.wins.toString())
-        StatTile(1310f, 450f, "Losses", Profile.losses.toString())
-        StatTile(760f, 700f, "Best win streak", Profile.bestStreak.toString())
-        StatTile(1310f, 700f, "Time played", Profile.formatTime(Profile.totalMs(now)))
-
-        Box(at(0f, 1006f, 1920f, 4f).background(Edge))
-        Box(at(0f, 1010f, 1920f, 70f).background(Band))
-        Box(at(900f, 1025f, 930f, 40f), contentAlignment = Alignment.CenterEnd) {
-            Txt("D-pad: move  ·  OK: change picture or name  ·  Back: close", 24f, Cream, FontWeight.Medium)
+        // Win rate (the ring is drawn behind these)
+        Txt(if (Profile.games == 0) "-" else "${Profile.winRate}%", 76f, Gold, FontWeight.Black, center = true, modifier = at(838f, 384f, 300f))
+        Txt("WIN RATE", 32f, Soft, FontWeight.Medium, spacing = 5f, center = true, modifier = at(838f, 600f, 300f))
+
+        // Games played, with the wins and losses bar
+        Box(at(1214f, 268f, 622f, 312f).clip(tileShape).background(TileBg).border(4.dp, Gold.copy(alpha = 0.5f), tileShape)) {
+            Txt("GAMES PLAYED", 32f, Soft, FontWeight.Medium, spacing = 3f, modifier = at(44f, 32f, 534f))
+            FitTxt(Profile.games.toString(), 100f, Gold, FontWeight.Black, modifier = at(44f, 78f, 534f))
+            Box(at(44f, 222f, 534f, 34f).clip(RoundedCornerShape(17.dp)).background(if (Profile.games == 0) Track else LossRed)) {
+                Box(Modifier.fillMaxHeight().width((534f * rate).dp).background(Gold))
+            }
+            Txt("${Profile.wins} wins", 30f, Gold, FontWeight.Bold, modifier = at(44f, 266f, 260f))
+            Box(at(318f, 266f, 260f, 40f), contentAlignment = Alignment.CenterEnd) {
+                Txt("${Profile.losses} losses", 30f, Color(0xFFF09595), FontWeight.Bold)
+            }
         }
-    }
-}
 
-@Composable
-private fun StatTile(x: Float, y: Float, label: String, value: String) {
-    val shape = RoundedCornerShape(20.dp)
-    Box(at(x, y, 520f, 220f).clip(shape).background(TileBg).border(3.dp, Gold.copy(alpha = 0.5f), shape)) {
-        Txt(label, 28f, Soft, FontWeight.Medium, modifier = at(32f, 34f, 456f))
-        FitTxt(value, 84f, Gold, FontWeight.Black, modifier = at(32f, 86f, 456f))
+        // Best streak
+        Box(at(762f, 680f, 497f, 260f).clip(tileShape).background(TileBg).border(4.dp, Gold.copy(alpha = 0.5f), tileShape)) {
+            Txt("BEST STREAK", 30f, Soft, FontWeight.Medium, spacing = 3f, modifier = at(112f, 40f, 360f))
+            Txt(Profile.bestStreak.toString(), 110f, Gold, FontWeight.Black, modifier = at(44f, 110f, 200f))
+            Txt("wins in a row", 30f, Soft, FontWeight.Medium, modifier = at(44f + 64f * Profile.bestStreak.toString().length + 24f, 180f, 300f))
+        }
+
+        // Time played
+        Box(at(1304f, 680f, 532f, 260f).clip(tileShape).background(TileBg).border(4.dp, Gold.copy(alpha = 0.5f), tileShape)) {
+            Txt("TIME PLAYED", 30f, Soft, FontWeight.Medium, spacing = 3f, modifier = at(112f, 40f, 360f))
+            FitTxt(Profile.formatTime(Profile.totalMs(now)), 76f, Gold, FontWeight.Black, modifier = at(44f, 122f, 444f))
+        }
+
+        val backShape = RoundedCornerShape(14.dp)
+        Box(
+            at(40f, 1012f, 200f, 58f).clip(backShape)
+                .border(if (backFocus) 5.dp else 2.dp, if (backFocus) Color.White else Gold.copy(alpha = 0.6f), backShape)
+                .onFocusChanged { backFocus = it.isFocused }
+                .clickable { SoundFx.click(); onClose() },
+            contentAlignment = Alignment.Center,
+        ) { Txt("< BACK", 28f, Gold, FontWeight.Black, center = true) }
+        Box(at(900f, 1021f, 930f, 40f), contentAlignment = Alignment.CenterEnd) {
+            Txt("D-pad: move  ·  OK: change picture or name  ·  Back: close", 24f, Cream, FontWeight.Medium)
+        }
     }
 }
PATCH_EOF
patch -p1 --dry-run < "$T/profstyle.patch" >/dev/null 2>&1 || { echo "Files do not match 7.24. Nothing changed."; exit 1; }
patch -p1 < "$T/profstyle.patch" || exit 1
sed -i 's/versionCode = 94/versionCode = 95/; s/versionName = "7.24"/versionName = "7.25"/' app/build.gradle.kts
find . -name '*.orig' -o -name '*.rej' | grep -v '/\.git/' | xargs rm -f 2>/dev/null
echo "Done: 7.25 (versionCode 95). Commit and push (git add -A && git commit -m 'profile page restyle 7.25' && git push)."
