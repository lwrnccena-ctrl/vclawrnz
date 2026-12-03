#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.52: an animated anime mascot on the main page. A chibi dealer girl in a tiny top hat holds a fan of four aces and peeks
# over the PLAY OFFLINE tile. She is drawn in code (no picture files) in layers that tilt in 3D against each other: her head sways,
# she breathes, her twin-tails swing, she blinks every 3 s, winks once per loop, and the aces open and close. In low graphics she
# stands still. Adds ui/Mascot.kt and one line in HomePicker (MenuScreen.kt).
# Run from the project root:  sh apply-7_52.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
MS=app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
[ -f "$MS" ] || { echo "MenuScreen.kt not found."; exit 1; }
[ -f app/src/main/java/com/vclwrnz/tongitstv/ui/Mascot.kt ] && { echo "Already applied. Nothing changed."; exit 0; }
grep -q 'versionName = "7.51"' app/build.gradle.kts || { echo "This patch is for 7.51. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/mascot.patch" <<'PATCH_EOF'
diff -ruN a/app/build.gradle.kts b/app/build.gradle.kts
--- a/app/build.gradle.kts	2026-12-03 10:19:58.278783298 +0000
+++ b/app/build.gradle.kts	2026-12-03 10:19:58.289957165 +0000
@@ -15,8 +15,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 121
-        versionName = "7.51"
+        versionCode = 122
+        versionName = "7.52"
         // Where the online server lives (set serverUrl in gradle.properties, e.g. wss://tongits-xxxx.a.run.app/ws)
         buildConfigField("String", "SERVER_URL", "\"${project.findProperty("serverUrl") ?: "wss://YOUR-SERVER/ws"}\"")
     }
diff -ruN a/app/src/main/java/com/vclwrnz/tongitstv/ui/Mascot.kt b/app/src/main/java/com/vclwrnz/tongitstv/ui/Mascot.kt
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/Mascot.kt	1970-01-01 00:00:00.000000000 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/Mascot.kt	2026-12-03 10:19:58.295104768 +0000
@@ -0,0 +1,518 @@
+package com.vclwrnz.tongitstv.ui
+
+import androidx.compose.animation.core.LinearEasing
+import androidx.compose.animation.core.animateFloat
+import androidx.compose.animation.core.infiniteRepeatable
+import androidx.compose.animation.core.rememberInfiniteTransition
+import androidx.compose.animation.core.tween
+import androidx.compose.foundation.Canvas
+import androidx.compose.foundation.layout.Box
+import androidx.compose.foundation.layout.fillMaxSize
+import androidx.compose.runtime.Composable
+import androidx.compose.runtime.State
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.remember
+import androidx.compose.ui.Modifier
+import androidx.compose.ui.geometry.CornerRadius
+import androidx.compose.ui.geometry.Offset
+import androidx.compose.ui.geometry.Size
+import androidx.compose.ui.graphics.Brush
+import androidx.compose.ui.graphics.Color
+import androidx.compose.ui.graphics.Path
+import androidx.compose.ui.graphics.StrokeCap
+import androidx.compose.ui.graphics.StrokeJoin
+import androidx.compose.ui.graphics.TransformOrigin
+import androidx.compose.ui.graphics.drawscope.DrawScope
+import androidx.compose.ui.graphics.drawscope.Stroke
+import androidx.compose.ui.graphics.drawscope.clipPath
+import androidx.compose.ui.graphics.drawscope.scale
+import androidx.compose.ui.graphics.drawscope.translate
+import androidx.compose.ui.graphics.drawscope.withTransform
+import androidx.compose.ui.graphics.graphicsLayer
+import com.vclwrnz.tongitstv.game.Card
+import com.vclwrnz.tongitstv.game.GameSettings
+import com.vclwrnz.tongitstv.game.Rank
+import com.vclwrnz.tongitstv.game.Suit
+import kotlin.math.PI
+import kotlin.math.max
+import kotlin.math.sin
+
+/*
+ * The main-page mascot: a chibi anime dealer girl holding four aces. No picture files: she is drawn in code, in layers
+ * (back hair and twin-tails, body, head, the card fan, hands, sparkles). Each layer is tilted in 3D (graphicsLayer rotationY with
+ * a camera distance) by a different amount, so the layers slide against each other like a turning figure. Her face parts
+ * (eyes, brows, mouth) are a separate layer that shifts a bit more than the hair, which makes the head look round.
+ *
+ * She moves: head sways left and right, breathing bob, the twin-tails swing, she blinks every 3 s, winks once per loop and the
+ * four aces open and close like a fan. One loop is 12 s. The big shapes are built once; only the layers that change redraw.
+ * In low graphics the clock never starts, so she stands still.
+ *
+ * Design space is 440 x 360. Place it with AnimeMascot(x, y) in the 1920 x 1080 page space.
+ */
+
+/** -1..1 wave. [c] runs 0..1 over the 12 s loop; [cycles] is how many times it repeats in that time. */
+private fun mWave(c: Float, cycles: Int, phase: Float = 0f): Float =
+    sin(2.0 * PI * (c * cycles + phase)).toFloat()
+
+/** Head turn in degrees (left and right), one full sway every 6 s. */
+private fun yawDeg(c: Float): Float = 12f * mWave(c, 2)
+
+/** 0..1..0 blink, once every 3 s. */
+private fun blinkAmt(c: Float): Float {
+    val f = (c * 4f) % 1f
+    val w = 0.07f
+    return if (f < w) { val x = f / w; 1f - kotlin.math.abs(2f * x - 1f) } else 0f
+}
+
+/** 0..1 for one wink per loop (right eye, happy mouth, a sparkle). */
+private fun winkAmt(c: Float): Float {
+    if (c < 0.60f || c > 0.74f) return 0f
+    val x = (c - 0.60f) / 0.14f
+    return if (x < 0.2f) x / 0.2f else if (x > 0.8f) (1f - x) / 0.2f else 1f
+}
+
+// ---- Colors --------------------------------------------------------------------------------------------------------------
+private val HairTop = Color(0xFFD04A9E)
+private val HairMid = Color(0xFF8A2A8C)
+private val HairDark = Color(0xFF3F1A66)
+private val HairLine = Color(0xFF4B1D5E)
+private val Lash = Color(0xFF2A1020)
+private val RedBow = Color(0xFFD62839)
+private val GoldHi = Color(0xFFFFE27A)
+private val GoldLo = Color(0xFFB7791F)
+
+// ---- Shapes, built once --------------------------------------------------------------------------------------------------
+private val BackHair = Path().apply {
+    moveTo(220f, 34f)
+    cubicTo(130f, 30f, 112f, 110f, 122f, 175f)
+    cubicTo(126f, 205f, 140f, 222f, 160f, 224f)
+    lineTo(280f, 224f)
+    cubicTo(300f, 222f, 314f, 205f, 318f, 175f)
+    cubicTo(328f, 110f, 310f, 30f, 220f, 34f)
+    close()
+}
+
+/** A twin-tail hanging down from its root at (0, 0). The right one is this shape mirrored. */
+private val TailShape = Path().apply {
+    moveTo(0f, -14f)
+    cubicTo(-34f, -6f, -58f, 52f, -50f, 118f)
+    cubicTo(-47f, 150f, -34f, 176f, -24f, 184f)
+    cubicTo(-14f, 168f, 10f, 150f, 22f, 96f)
+    cubicTo(30f, 56f, 24f, 16f, 14f, -14f)
+    close()
+}
+
+/** One wing of a bow, pointing left from (0, 0). */
+private val BowWing = Path().apply {
+    moveTo(0f, 0f)
+    lineTo(-26f, -16f)
+    quadraticBezierTo(-33f, 0f, -26f, 16f)
+    close()
+}
+
+private val FacePath = Path().apply {
+    moveTo(146f, 124f)
+    cubicTo(146f, 70f, 294f, 70f, 294f, 124f)
+    cubicTo(294f, 168f, 258f, 204f, 220f, 206f)
+    cubicTo(182f, 204f, 146f, 168f, 146f, 124f)
+    close()
+}
+
+private val Fringe = Path().apply {
+    moveTo(138f, 128f)
+    cubicTo(122f, 36f, 318f, 36f, 302f, 128f)
+    lineTo(300f, 152f)
+    lineTo(292f, 108f)
+    lineTo(280f, 124f)
+    lineTo(266f, 102f)
+    lineTo(254f, 122f)
+    lineTo(240f, 100f)
+    lineTo(226f, 126f)
+    lineTo(212f, 102f)
+    lineTo(198f, 122f)
+    lineTo(184f, 102f)
+    lineTo(170f, 124f)
+    lineTo(158f, 106f)
+    lineTo(148f, 124f)
+    lineTo(140f, 152f)
+    close()
+}
+
+private val LockLeft = Path().apply {
+    moveTo(138f, 128f)
+    cubicTo(128f, 170f, 134f, 208f, 152f, 226f)
+    cubicTo(160f, 196f, 158f, 162f, 160f, 128f)
+    close()
+}
+
+private val LockRight = Path().apply {
+    moveTo(302f, 128f)
+    cubicTo(312f, 170f, 306f, 208f, 288f, 226f)
+    cubicTo(280f, 196f, 282f, 162f, 280f, 128f)
+    close()
+}
+
+private val Torso = Path().apply {
+    moveTo(98f, 372f)
+    cubicTo(98f, 300f, 108f, 262f, 156f, 240f)
+    lineTo(190f, 226f)
+    lineTo(250f, 226f)
+    lineTo(284f, 240f)
+    cubicTo(332f, 262f, 342f, 300f, 342f, 372f)
+    close()
+}
+
+private val Blouse = Path().apply {
+    moveTo(192f, 226f)
+    lineTo(248f, 226f)
+    lineTo(220f, 304f)
+    close()
+}
+
+private val ArmLeft = Path().apply {
+    moveTo(146f, 250f)
+    quadraticBezierTo(98f, 306f, 200f, 326f)
+}
+
+private val ArmRight = Path().apply {
+    moveTo(294f, 250f)
+    quadraticBezierTo(342f, 306f, 240f, 326f)
+}
+
+private val BowTieLeft = Path().apply {
+    moveTo(220f, 240f)
+    lineTo(194f, 226f)
+    lineTo(194f, 254f)
+    close()
+}
+
+private val BowTieRight = Path().apply {
+    moveTo(220f, 240f)
+    lineTo(246f, 226f)
+    lineTo(246f, 254f)
+    close()
+}
+
+// ---- The composable ------------------------------------------------------------------------------------------------------
+
+/** The mascot, 440 x 360 design units with its top-left at ([x], [y]). Put it before the tiles so they cover her bottom edge. */
+@Composable
+internal fun AnimeMascot(x: Float, y: Float) {
+    val live: State<Float> = rememberInfiniteTransition(label = "mascot").animateFloat(
+        0f, 1f, infiniteRepeatable(tween(12000, easing = LinearEasing)), label = "mascotClock",
+    )
+    val clock: State<Float> = if (GameSettings.lowGraphics) remember { mutableStateOf(0f) } else live
+    val aces = remember {
+        listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.ACE, Suit.HEARTS), Card(Rank.ACE, Suit.CLUBS), Card(Rank.ACE, Suit.DIAMONDS))
+    }
+    Box(at(x, y, 440f, 360f)) {
+        // 1. Glow, back hair and the swinging twin-tails. Turns the opposite way, so it sits "behind".
+        Box(
+            Modifier.fillMaxSize().graphicsLayer {
+                cameraDistance = 16f * density
+                rotationY = -0.4f * yawDeg(clock.value)
+                translationY = 2f * mWave(clock.value, 4, 0.1f) * density
+                transformOrigin = TransformOrigin(0.5f, 0.62f)
+            }
+        ) { Canvas(Modifier.fillMaxSize()) { drawBack(clock.value) } }
+
+        // 2. Body: neck, jacket, blouse, bow tie and the arms.
+        Box(
+            Modifier.fillMaxSize().graphicsLayer {
+                cameraDistance = 16f * density
+                rotationY = 0.3f * yawDeg(clock.value)
+                translationY = 4f * mWave(clock.value, 4, 0f) * density
+                transformOrigin = TransformOrigin(0.5f, 0.62f)
+            }
+        ) { Canvas(Modifier.fillMaxSize().graphicsLayer { }) { drawBody() } }
+
+        // 3. Head: face, then the face parts on their own layer (they shift more than the hair), then the front hair and hat.
+        Box(
+            Modifier.fillMaxSize().graphicsLayer {
+                cameraDistance = 16f * density
+                rotationY = yawDeg(clock.value)
+                rotationZ = 1.8f * mWave(clock.value, 2, 0.25f)
+                translationY = 3f * mWave(clock.value, 4, 0.05f) * density
+                transformOrigin = TransformOrigin(0.5f, 0.62f)
+            }
+        ) {
+            Canvas(Modifier.fillMaxSize().graphicsLayer { }) { drawFaceBase() }
+            Canvas(Modifier.fillMaxSize().graphicsLayer { translationX = yawDeg(clock.value) / 12f * 5f * density }) { drawFeatures(clock.value) }
+            Canvas(Modifier.fillMaxSize().graphicsLayer { translationX = yawDeg(clock.value) / 12f * 2f * density }) { drawHairFront() }
+        }
+
+        // 4. The four aces, fanned from her hands. The fan opens and closes and each card floats a little.
+        Box(
+            Modifier.fillMaxSize().graphicsLayer {
+                cameraDistance = 16f * density
+                rotationY = 0.5f * yawDeg(clock.value)
+                translationY = 5f * mWave(clock.value, 4, 0.05f) * density
+                transformOrigin = TransformOrigin(0.5f, 0.9f)
+            }
+        ) {
+            aces.forEachIndexed { i, ace ->
+                val baseAng = (i - 1.5f) * 17f
+                Box(
+                    at(183f, 226f, 74f, 104f).graphicsLayer {
+                        transformOrigin = TransformOrigin(0.5f, 1f)
+                        rotationZ = baseAng * (0.88f + 0.12f * mWave(clock.value, 3, 0f)) + 1.2f * mWave(clock.value, 4, i * 0.25f)
+                        translationY = -3f * (0.5f + 0.5f * mWave(clock.value, 3, i * 0.2f)) * density
+                    }
+                ) { CardFace(ace, 74f, false, false) }
+            }
+            // 5. Her hands on top of the fan's base.
+            Canvas(Modifier.fillMaxSize().graphicsLayer { }) { drawHands() }
+        }
+
+        // 6. Twinkling sparkles around her.
+        Canvas(Modifier.fillMaxSize()) { drawSparkles(clock.value) }
+    }
+}
+
+// ---- Layer drawing -------------------------------------------------------------------------------------------------------
+
+private fun DrawScope.drawBack(c: Float) {
+    val k = size.width / 440f
+    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
+        // Soft gold glow behind her.
+        drawCircle(
+            Brush.radialGradient(colors = listOf(Color(0x40F2C14E), Color(0x00F2C14E)), center = Offset(220f, 170f), radius = 200f),
+            200f, Offset(220f, 170f),
+        )
+        // Twin-tails, swinging from their roots.
+        val swingL = 4f + 7f * mWave(c, 3, 0f)
+        val swingR = -4f - 7f * mWave(c, 3, 0.18f)
+        val tailBrush = Brush.horizontalGradient(colors = listOf(HairDark, HairTop, HairMid), startX = -50f, endX = 24f)
+        withTransform({ translate(126f, 112f); rotate(swingL, Offset.Zero); scale(1f, 0.86f, Offset.Zero) }) {
+            drawPath(TailShape, tailBrush)
+            drawPath(TailShape, HairLine, style = Stroke(2.5f, join = StrokeJoin.Round))
+        }
+        withTransform({ translate(314f, 112f); rotate(swingR, Offset.Zero); scale(-1f, 0.86f, Offset.Zero) }) {
+            drawPath(TailShape, tailBrush)
+            drawPath(TailShape, HairLine, style = Stroke(2.5f, join = StrokeJoin.Round))
+        }
+        // Back hair.
+        drawPath(BackHair, Brush.verticalGradient(colors = listOf(HairTop, HairMid, HairDark), startY = 34f, endY = 224f))
+        drawPath(BackHair, HairLine, style = Stroke(2.5f, join = StrokeJoin.Round))
+        // Red bows at the roots of the tails.
+        drawBow(118f, 106f, -14f)
+        drawBow(322f, 106f, 14f)
+    }
+}
+
+private fun DrawScope.drawBow(cx: Float, cy: Float, tilt: Float) {
+    val wing = Brush.linearGradient(colors = listOf(Color(0xFFFF5A6A), RedBow, Color(0xFF8E1424)), start = Offset(-30f, -16f), end = Offset(0f, 16f))
+    withTransform({ translate(cx, cy); rotate(tilt, Offset.Zero) }) {
+        drawPath(BowWing, wing)
+        drawPath(BowWing, Color(0xFF5E0C18), style = Stroke(2f, join = StrokeJoin.Round))
+        withTransform({ scale(-1f, 1f, Offset.Zero) }) {
+            drawPath(BowWing, wing)
+            drawPath(BowWing, Color(0xFF5E0C18), style = Stroke(2f, join = StrokeJoin.Round))
+        }
+        drawCircle(Brush.verticalGradient(colors = listOf(GoldHi, GoldLo), startY = -6f, endY = 6f), 6f, Offset.Zero)
+    }
+}
+
+private fun DrawScope.drawBody() {
+    val k = size.width / 440f
+    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
+        val skin = Brush.verticalGradient(colors = listOf(Color(0xFFFFE3D2), Color(0xFFF1B7A0)), startY = 190f, endY = 234f)
+        // Neck, with the shadow of the chin on it.
+        drawRoundRect(skin, Offset(205f, 190f), Size(30f, 46f), CornerRadius(12f, 12f))
+        drawOval(Color(0x55B8605A), Offset(196f, 204f), Size(48f, 18f))
+        // Jacket.
+        drawPath(Torso, Brush.verticalGradient(colors = listOf(Color(0xFF3A3042), Color(0xFF17121C)), startY = 226f, endY = 372f))
+        drawPath(Torso, Gold, style = Stroke(3f, join = StrokeJoin.Round))
+        drawLine(Color(0x44FFFFFF), Offset(160f, 242f), Offset(192f, 229f), 3f, StrokeCap.Round)   // lit shoulder edge
+        drawLine(Color(0x44FFFFFF), Offset(280f, 242f), Offset(248f, 229f), 3f, StrokeCap.Round)
+        // Blouse and the gold edge of the jacket along it.
+        drawPath(Blouse, Brush.verticalGradient(colors = listOf(Color(0xFFFFFFFF), Color(0xFFE9DDC8)), startY = 226f, endY = 304f))
+        drawLine(Gold, Offset(192f, 226f), Offset(220f, 304f), 3f, StrokeCap.Round)
+        drawLine(Gold, Offset(248f, 226f), Offset(220f, 304f), 3f, StrokeCap.Round)
+        // Bow tie.
+        val tie = Brush.linearGradient(colors = listOf(Color(0xFFFF5A6A), RedBow, Color(0xFF8E1424)), start = Offset(194f, 226f), end = Offset(246f, 254f))
+        drawPath(BowTieLeft, tie)
+        drawPath(BowTieRight, tie)
+        drawCircle(Brush.verticalGradient(colors = listOf(Color(0xFFFF7A88), Color(0xFFA81A2C)), startY = 232f, endY = 248f), 8f, Offset(220f, 240f))
+        // Arms: sleeve, a light edge on top, and a white cuff with a gold ring at the wrist.
+        val sleeve = Brush.linearGradient(colors = listOf(Color(0xFF433850), Color(0xFF17121C)), start = Offset(100f, 250f), end = Offset(240f, 326f))
+        val armStyle = Stroke(36f, cap = StrokeCap.Round, join = StrokeJoin.Round)
+        drawPath(ArmLeft, sleeve, style = armStyle)
+        drawPath(ArmRight, sleeve, style = armStyle)
+        translate(-5f, -5f) {
+            drawPath(ArmLeft, Color(0x30FFFFFF), style = Stroke(7f, cap = StrokeCap.Round))
+            drawPath(ArmRight, Color(0x30FFFFFF), style = Stroke(7f, cap = StrokeCap.Round))
+        }
+        drawCircle(Color(0xFFF7F0E0), 19f, Offset(200f, 326f))
+        drawCircle(Color(0xFFF7F0E0), 19f, Offset(240f, 326f))
+        drawCircle(Gold, 19f, Offset(200f, 326f), style = Stroke(3f))
+        drawCircle(Gold, 19f, Offset(240f, 326f), style = Stroke(3f))
+    }
+}
+
+/** Skin of the face, with its shading: darker toward the right and the chin, a light spot on the forehead, and blush. */
+private fun DrawScope.drawFaceBase() {
+    val k = size.width / 440f
+    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
+        drawPath(FacePath, Brush.verticalGradient(colors = listOf(Color(0xFFFFEFE4), Color(0xFFFFDCC8), Color(0xFFF3B9A2)), startY = 80f, endY = 206f))
+        clipPath(FacePath) {
+            drawRect(
+                Brush.horizontalGradient(colors = listOf(Color(0x00000000), Color(0x00000000), Color(0x36B8605A)), startX = 146f, endX = 294f),
+                Offset(140f, 70f), Size(160f, 145f),
+            )
+            drawCircle(
+                Brush.radialGradient(colors = listOf(Color(0x55FFFFFF), Color(0x00FFFFFF)), center = Offset(196f, 112f), radius = 44f),
+                44f, Offset(196f, 112f),
+            )
+        }
+        drawPath(FacePath, Color(0xFF8A4A44), style = Stroke(2.4f, join = StrokeJoin.Round))
+        // Blush.
+        drawOval(Color(0x66FF7A93), Offset(158f, 168f), Size(34f, 18f))
+        drawOval(Color(0x66FF7A93), Offset(248f, 168f), Size(34f, 18f))
+    }
+}
+
+/** Eyes, brows, nose and mouth: this is what blinks and winks, so it is the only part of the head that redraws. */
+private fun DrawScope.drawFeatures(c: Float) {
+    val k = size.width / 440f
+    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
+        val blink = blinkAmt(c)
+        val wink = winkAmt(c)
+        val look = 3f * mWave(c, 2, 0.1f)   // the eyes follow the turn of the head
+        drawEye(186f, 150f, -1f, 1f - blink, false, look)
+        drawEye(254f, 150f, 1f, 1f - max(blink, wink), wink > 0.5f, look)
+        // Brows (the right one lifts on the wink).
+        drawLine(HairLine, Offset(166f, 126f), Offset(200f, 120f), 4f, StrokeCap.Round)
+        drawLine(HairLine, Offset(240f, 120f - wink * 5f), Offset(274f, 126f - wink * 5f), 4f, StrokeCap.Round)
+        // Nose.
+        drawLine(Color(0xFFD08A78), Offset(220f, 174f), Offset(222.5f, 177f), 2.6f, StrokeCap.Round)
+        // Mouth: a small smile, a happy open mouth on the wink.
+        if (wink > 0.3f) {
+            val o = (wink - 0.3f) / 0.7f
+            val h = 6f + 20f * o
+            drawArc(Color(0xFF9A2338), 0f, 180f, true, Offset(206f, 184f - h / 2f), Size(28f, h))
+        } else {
+            drawArc(Color(0xFF8A2A3A), 20f, 140f, false, Offset(208f, 176f), Size(24f, 14f), style = Stroke(3.2f, cap = StrokeCap.Round))
+        }
+        // A star by the winking eye.
+        if (wink > 0.05f) drawTwinkle(296f, 128f, 11f * wink, GoldHi)
+    }
+}
+
+/** One big anime eye centered on ([cx], [cy]). [open] 1 = wide open, 0 = shut. [side] is -1 for the left eye, +1 for the right. */
+private fun DrawScope.drawEye(cx: Float, cy: Float, side: Float, open: Float, happy: Boolean, look: Float) {
+    if (open < 0.18f) {
+        if (happy) drawArc(Lash, 200f, 140f, false, Offset(cx - 20f, cy - 12f), Size(40f, 28f), style = Stroke(5f, cap = StrokeCap.Round))
+        else drawArc(Lash, 20f, 140f, false, Offset(cx - 20f, cy - 16f), Size(40f, 28f), style = Stroke(5f, cap = StrokeCap.Round))
+        drawLine(Lash, Offset(cx + side * 19f, cy - 2f), Offset(cx + side * 28f, cy - 8f), 4f, StrokeCap.Round)
+        return
+    }
+    // The lid comes down from the top, so the squash is anchored at the top of the eye.
+    withTransform({ translate(cx, cy); scale(1f, open, Offset(0f, -24f)) }) {
+        drawOval(
+            Brush.verticalGradient(colors = listOf(Color(0xFFE2D4EE), Color(0xFFFFFFFF)), startY = -23f, endY = 0f),
+            Offset(-20f, -23f), Size(40f, 46f),
+        )
+        drawOval(
+            Brush.verticalGradient(colors = listOf(Color(0xFF7A3F00), Color(0xFFE59A1A), GoldHi), startY = -21f, endY = 21f),
+            Offset(-15f + look, -21f), Size(30f, 42f),
+        )
+        drawOval(Color(0xFF2B1200), Offset(-7f + look, -10f), Size(14f, 22f))
+        drawCircle(Color.White, 6.5f, Offset(-6f + look * 0.6f, -10f))
+        drawCircle(Color.White, 3f, Offset(7f + look * 0.6f, 9f))
+        drawArc(Lash, 188f, 164f, false, Offset(-22f, -25f), Size(44f, 42f), style = Stroke(5.5f, cap = StrokeCap.Round))
+        drawLine(Lash, Offset(side * 20f, -12f), Offset(side * 29f, -20f), 4f, StrokeCap.Round)
+    }
+}
+
+/** Bangs, the locks along her face, the hair shine and the little top hat. */
+private fun DrawScope.drawHairFront() {
+    val k = size.width / 440f
+    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
+        val hair = Brush.verticalGradient(colors = listOf(HairTop, HairMid, HairDark), startY = 40f, endY = 160f)
+        // The bangs shade the forehead.
+        clipPath(FacePath) { translate(0f, 10f) { drawPath(Fringe, Color(0x44A0505F)) } }
+        // Locks beside the face.
+        val lockBrush = Brush.verticalGradient(colors = listOf(HairMid, HairDark), startY = 128f, endY = 226f)
+        drawPath(LockLeft, lockBrush)
+        drawPath(LockLeft, HairLine, style = Stroke(2.5f, join = StrokeJoin.Round))
+        drawPath(LockRight, lockBrush)
+        drawPath(LockRight, HairLine, style = Stroke(2.5f, join = StrokeJoin.Round))
+        // Bangs.
+        drawPath(Fringe, hair)
+        drawPath(Fringe, HairLine, style = Stroke(2.5f, join = StrokeJoin.Round))
+        // Shine ring across the top of the hair.
+        drawArc(Color(0x66FFFFFF), 198f, 80f, false, Offset(160f, 62f), Size(120f, 56f), style = Stroke(7f, cap = StrokeCap.Round))
+        // Tiny top hat, tilted on her head.
+        withTransform({ rotate(12f, Offset(232f, 60f)) }) {
+            val felt = Brush.verticalGradient(colors = listOf(Color(0xFF4A3F58), Color(0xFF15101A)), startY = 12f, endY = 60f)
+            drawRoundRect(felt, Offset(208f, 14f), Size(48f, 44f), CornerRadius(8f, 8f))
+            drawOval(Color(0xFF4A3F58), Offset(208f, 9f), Size(48f, 10f))
+            drawRect(RedBow, Offset(208f, 42f), Size(48f, 11f))
+            drawOval(Brush.verticalGradient(colors = listOf(Color(0xFF3A3042), Color(0xFF0E0A12)), startY = 52f, endY = 70f), Offset(194f, 52f), Size(76f, 18f))
+            drawOval(Gold, Offset(194f, 52f), Size(76f, 18f), style = Stroke(2f))
+            drawSpade(232f, 48f, 0.9f)
+        }
+    }
+}
+
+private fun DrawScope.drawSpade(cx: Float, cy: Float, s: Float) {
+    val gold = Brush.verticalGradient(colors = listOf(GoldHi, GoldLo), startY = cy - 7f * s, endY = cy + 7f * s)
+    drawCircle(gold, 3.4f * s, Offset(cx - 3.2f * s, cy + 0.8f * s))
+    drawCircle(gold, 3.4f * s, Offset(cx + 3.2f * s, cy + 0.8f * s))
+    val top = Path().apply {
+        moveTo(cx, cy - 7f * s); lineTo(cx - 6.6f * s, cy + 1.6f * s); lineTo(cx + 6.6f * s, cy + 1.6f * s); close()
+        moveTo(cx, cy + 1f * s); lineTo(cx - 2.6f * s, cy + 7f * s); lineTo(cx + 2.6f * s, cy + 7f * s); close()
+    }
+    drawPath(top, gold)
+}
+
+/** Her two hands holding the base of the card fan, drawn over the cards. */
+private fun DrawScope.drawHands() {
+    val k = size.width / 440f
+    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
+        val skin = Brush.verticalGradient(colors = listOf(Color(0xFFFFE3D2), Color(0xFFEFAE96)), startY = 310f, endY = 338f)
+        val line = Color(0xFF8A4A44)
+        // Left hand, then right hand: a palm and three finger lines over the card.
+        drawOval(skin, Offset(190f, 312f), Size(34f, 26f))
+        drawOval(line, Offset(190f, 312f), Size(34f, 26f), style = Stroke(2f))
+        drawLine(line, Offset(200f, 314f), Offset(200f, 324f), 1.8f, StrokeCap.Round)
+        drawLine(line, Offset(208f, 313f), Offset(208f, 325f), 1.8f, StrokeCap.Round)
+        drawLine(line, Offset(216f, 314f), Offset(216f, 324f), 1.8f, StrokeCap.Round)
+        drawOval(skin, Offset(216f, 312f), Size(34f, 26f))
+        drawOval(line, Offset(216f, 312f), Size(34f, 26f), style = Stroke(2f))
+        drawLine(line, Offset(226f, 314f), Offset(226f, 324f), 1.8f, StrokeCap.Round)
+        drawLine(line, Offset(234f, 313f), Offset(234f, 325f), 1.8f, StrokeCap.Round)
+        drawLine(line, Offset(242f, 314f), Offset(242f, 324f), 1.8f, StrokeCap.Round)
+    }
+}
+
+private fun DrawScope.drawSparkles(c: Float) {
+    val k = size.width / 440f
+    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
+        drawSparkle(c, 96f, 120f, 10f, 0.00f)
+        drawSparkle(c, 350f, 96f, 12f, 0.30f)
+        drawSparkle(c, 66f, 236f, 8f, 0.55f)
+        drawSparkle(c, 372f, 232f, 9f, 0.80f)
+        drawSparkle(c, 170f, 22f, 7f, 0.15f)
+        drawSparkle(c, 404f, 160f, 7f, 0.42f)
+    }
+}
+
+private fun DrawScope.drawSparkle(c: Float, cx: Float, cy: Float, r: Float, phase: Float) {
+    val s = max(0f, mWave(c, 3, phase))
+    if (s > 0.02f) drawTwinkle(cx, cy, r * s, Color(0xFFFFF0B0))
+}
+
+/** A four-point twinkle star. */
+private fun DrawScope.drawTwinkle(cx: Float, cy: Float, r: Float, color: Color) {
+    val p = Path().apply {
+        moveTo(cx, cy - r)
+        quadraticBezierTo(cx, cy, cx + r, cy)
+        quadraticBezierTo(cx, cy, cx, cy + r)
+        quadraticBezierTo(cx, cy, cx - r, cy)
+        quadraticBezierTo(cx, cy, cx, cy - r)
+        close()
+    }
+    drawPath(p, color)
+}
diff -ruN a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-12-03 10:19:58.282762188 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-12-03 10:19:58.294876579 +0000
@@ -530,6 +530,8 @@
     }
     Box(Modifier.fillMaxSize().focusProperties { canFocus = active }) {
       Box(Modifier.fillMaxSize().graphicsLayer { translationX = -slide() * SLIDE_DIST * density }) {
+        // The mascot peeks over the top of PLAY OFFLINE; the tiles are drawn after her, so they cover her bottom edge.
+        AnimeMascot(300f, 6f)
         ScatterCard(clock, 55f, 285f, -14f, 2, 0.00f, Card(Rank.KING, Suit.DIAMONDS))
         ScatterCard(clock, 45f, 755f, -8f, 2, 0.70f, Card(Rank.ACE, Suit.HEARTS))
         ScatterCard(clock, 1745f, 290f, 13f, 2, 0.50f, Card(Rank.NINE, Suit.HEARTS))
PATCH_EOF
patch -p1 --dry-run < "$T/mascot.patch" >/dev/null || { echo "Patch doesn't fit your files. Nothing changed."; rm -f "$T/mascot.patch"; exit 1; }
patch -p1 < "$T/mascot.patch" && echo "Done: 7.52 applied." || echo "Patch failed."
rm -f "$T/mascot.patch"
