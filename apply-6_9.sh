#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 6.8 -> 6.9: OPENING LOADING SCREEN. Pure AMOLED black, the LWRNZ wordmark, a thin gold line that follows the REAL loading
# (bet photos, avatars, emoji font, recorded sounds) and four small aces under it that light up as the line passes them. Then it fades
# into the game. Shows once per launch, at least 1.4 s so it never just flashes. Run from the project root:  sh apply-6_9.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-6_9.patch" <<'PATCH_EOF'
--- a62/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
+++ b62/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
@@ -8,6 +8,12 @@
 import androidx.activity.ComponentActivity
 import androidx.activity.compose.setContent
 import androidx.activity.viewModels
+import androidx.compose.animation.Crossfade
+import androidx.compose.animation.core.tween
+import androidx.compose.runtime.getValue
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.remember
+import androidx.compose.runtime.setValue
 import androidx.core.view.WindowCompat
 import androidx.core.view.WindowInsetsCompat
 import androidx.core.view.WindowInsetsControllerCompat
@@ -15,6 +21,8 @@
 import com.vclwrnz.tongitstv.game.CloudSave
 import com.vclwrnz.tongitstv.game.GameSettings
 import com.vclwrnz.tongitstv.audio.Speech
+import com.vclwrnz.tongitstv.ui.LoadingScreen
+import com.vclwrnz.tongitstv.ui.Startup
 import com.vclwrnz.tongitstv.ui.TableScreen
 import com.vclwrnz.tongitstv.ui.TableViewModel
 
@@ -40,7 +48,12 @@
         setContent {
             // One screen draws everything: the main page (pick a mode) slides into the bet selection, and PLAY brings the table in.
             // Back on the table or the bet selection returns to the main page; Back on the main page leaves the app.
-            TableScreen(vm, onQuit = { if (vm.mode != null || vm.pendingMode != null) vm.exitToMenu() else finish() })
+            // The opening loading screen preloads the photos, fonts and sounds first, then fades into the game (only once per launch).
+            var ready by remember { mutableStateOf(Startup.loaded) }
+            Crossfade(ready, animationSpec = tween(350), label = "startup") { r ->
+                if (r) TableScreen(vm, onQuit = { if (vm.mode != null || vm.pendingMode != null) vm.exitToMenu() else finish() })
+                else LoadingScreen { ready = true }
+            }
         }
     }
 
--- a62/app/src/main/java/com/vclwrnz/tongitstv/audio/SoundFx.kt
+++ b62/app/src/main/java/com/vclwrnz/tongitstv/audio/SoundFx.kt
@@ -29,6 +29,10 @@
     private var appCtx: Context? = null
     private var voice: MediaPlayer? = null
 
+    /** How many of the recorded clips have finished loading (the loading screen shows this). */
+    val soundsLoaded: Int get() = loaded.size
+    val soundsTotal: Int get() = ids.size
+
     fun init(ctx: Context) {
         if (pool != null) return
         appCtx = ctx.applicationContext
--- a62/app/src/main/java/com/vclwrnz/tongitstv/ui/Characters.kt
+++ b62/app/src/main/java/com/vclwrnz/tongitstv/ui/Characters.kt
@@ -150,7 +150,7 @@
 private fun rememberAvatar(name: String): ImageBitmap? {
     val ctx = LocalContext.current
     return remember(name) {
-        avatarCache.getOrPut(name) {
+        avatarCache.getOrPut(name.lowercase()) {
             try {
                 ctx.assets.open("avatars/${name.lowercase()}.jpg").use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
             } catch (_: Exception) { null }
@@ -158,6 +158,13 @@
     }
 }
 
+/** Decodes one avatar file (e.g. "lea.jpg") into the cache ahead of time, so the first table has no hitch. */
+internal fun preloadAvatar(ctx: android.content.Context, file: String) {
+    avatarCache.getOrPut(file.substringBeforeLast('.')) {
+        try { ctx.assets.open("avatars/$file").use { BitmapFactory.decodeStream(it)?.asImageBitmap() } } catch (_: Exception) { null }
+    }
+}
+
 @Composable
 fun Portrait(c: Persona, modifier: Modifier = Modifier) {
     val avatar = rememberAvatar(c.name)
--- a62/app/src/main/java/com/vclwrnz/tongitstv/ui/LoadingScreen.kt
+++ b62/app/src/main/java/com/vclwrnz/tongitstv/ui/LoadingScreen.kt
@@ -0,0 +1,152 @@
+package com.vclwrnz.tongitstv.ui
+
+import android.os.SystemClock
+import androidx.compose.animation.core.Animatable
+import androidx.compose.animation.core.FastOutSlowInEasing
+import androidx.compose.animation.core.animateFloatAsState
+import androidx.compose.animation.core.tween
+import androidx.compose.foundation.Canvas
+import androidx.compose.foundation.background
+import androidx.compose.foundation.layout.Arrangement
+import androidx.compose.foundation.layout.Box
+import androidx.compose.foundation.layout.BoxWithConstraints
+import androidx.compose.foundation.layout.Row
+import androidx.compose.foundation.layout.fillMaxSize
+import androidx.compose.foundation.layout.offset
+import androidx.compose.foundation.layout.padding
+import androidx.compose.foundation.layout.requiredSize
+import androidx.compose.foundation.layout.size
+import androidx.compose.foundation.shape.RoundedCornerShape
+import androidx.compose.runtime.Composable
+import androidx.compose.runtime.LaunchedEffect
+import androidx.compose.runtime.getValue
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.remember
+import androidx.compose.runtime.setValue
+import androidx.compose.ui.Alignment
+import androidx.compose.ui.Modifier
+import androidx.compose.ui.draw.clip
+import androidx.compose.ui.geometry.Offset
+import androidx.compose.ui.graphics.Color
+import androidx.compose.ui.graphics.drawscope.withTransform
+import androidx.compose.ui.graphics.graphicsLayer
+import androidx.compose.ui.graphics.vector.PathParser
+import androidx.compose.ui.platform.LocalContext
+import androidx.compose.ui.text.font.FontWeight
+import androidx.compose.ui.unit.dp
+import com.vclwrnz.tongitstv.BuildConfig
+import com.vclwrnz.tongitstv.audio.SoundFx
+import kotlinx.coroutines.Dispatchers
+import kotlinx.coroutines.cancelAndJoin
+import kotlinx.coroutines.delay
+import kotlinx.coroutines.launch
+
+/** Set once the opening loading screen has finished, so it only runs once per launch (not again when the screen is recreated). */
+internal object Startup { @Volatile var loaded = false }
+
+private const val MIN_MS = 1400f     // the bar never fills faster than this, so the screen never just flashes by
+private const val MAX_MS = 6000L     // and a clip that never loads can't hold the game back
+private val AceThresholds = floatArrayOf(0.02f, 0.33f, 0.66f, 0.999f)
+private val AceInk = Color(0xFF111111)
+private val AceRed = Color(0xFFC8302B)
+private val SuitPaths = listOf(
+    "M12 2C9 6 4 9 4 13a4 4 0 0 0 7 2.5C10.6 18 9.7 19.7 8 21h8c-1.7-1.3-2.6-3-3-5.5A4 4 0 0 0 20 13c0-4-5-7-8-11z",   // spade
+    "M12 21C5 15 3 11.5 3 8.5A4.5 4.5 0 0 1 12 6.5 4.5 4.5 0 0 1 21 8.5C21 11.5 19 15 12 21z",                          // heart
+    "M12 2l7 10-7 10-7-10z",                                                                                          // diamond
+    "M11 14h2l1.5 7h-5z",                                                                                             // club stem (the three circles are drawn)
+)
+
+/**
+ * The opening screen: pure black (AMOLED), the wordmark, a thin gold line and four aces under it. The line follows the REAL loading
+ * (bet photos, avatars, the emoji font and the recorded sounds are prepared here), and each ace lights up as the line passes it.
+ */
+@Composable
+internal fun LoadingScreen(onDone: () -> Unit) {
+    val ctx = LocalContext.current
+    var shown by remember { mutableStateOf(0f) }
+    LaunchedEffect(Unit) {
+        var assets by mutableStateOf(0f)
+        val start = SystemClock.uptimeMillis()
+        val job = launch(Dispatchers.IO) {
+            val avatars = ctx.assets.list("avatars")?.toList() ?: emptyList()
+            val spots = SPOTS.values.map { it.file }.distinct()
+            val total = (avatars.size + spots.size + 1).toFloat()
+            var n = 0
+            for (f in avatars) { preloadAvatar(ctx, f); n++; assets = n / total }
+            for (f in spots) { preloadSpot(ctx, f); n++; assets = n / total }
+            EmojiFonts.get(ctx); n++; assets = n / total
+        }
+        while (true) {
+            val elapsed = SystemClock.uptimeMillis() - start
+            val sTotal = SoundFx.soundsTotal
+            val sounds = if (sTotal == 0) 1f else (SoundFx.soundsLoaded.toFloat() / sTotal).coerceAtMost(1f)
+            val real = if (elapsed > MAX_MS) 1f else 0.8f * assets + 0.2f * sounds
+            val t = (elapsed / MIN_MS).coerceAtMost(1f)
+            shown = minOf(real, t)
+            if (real >= 0.999f && t >= 1f) break
+            delay(16)
+        }
+        shown = 1f
+        job.cancelAndJoin()
+        Startup.loaded = true
+        onDone()
+    }
+    val status = when {
+        shown < 0.33f -> "Shuffling the deck"
+        shown < 0.66f -> "Dealing the cards"
+        shown < 0.999f -> "Setting the table"
+        else -> "Ready"
+    }
+    BoxWithConstraints(Modifier.fillMaxSize().background(Color(0xFF000000))) {
+        val scale = minOf(maxWidth.value / 1920f, maxHeight.value / 1080f)
+        Box(
+            Modifier.align(Alignment.Center).requiredSize(1920.dp, 1080.dp)
+                .graphicsLayer { scaleX = scale; scaleY = scale }
+        ) {
+            Txt("LWRNZ", 168f, Gold, FontWeight.Black, serif = true, spacing = 24f, center = true, modifier = at(0f, 360f, 1920f).padding(start = 24.dp))
+            Txt("CASINO", 30f, Color(0xFFE9E2D0), FontWeight.Medium, spacing = 18.6f, center = true, modifier = at(0f, 590f, 1920f).padding(start = 19.dp))
+            Row(at(700f, 850f, 520f), horizontalArrangement = Arrangement.SpaceBetween) {
+                Txt(status, 24f, Color(0xFFA39A85), FontWeight.Normal)
+                Txt("${(shown * 100).toInt()}%", 24f, Color(0xFFA39A85), FontWeight.Normal)
+            }
+            Box(at(700f, 892f, 520f, 4f).background(Color(0xFF26211A)))
+            Box(at(700f, 892f, 520f * shown, 4f).background(Gold))
+            Row(at(874f, 922f), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
+                for (i in 0..3) LoadAce(i, shown >= AceThresholds[i])
+            }
+            Txt("v${BuildConfig.VERSION_NAME}", 20f, Color(0xFF8C8472), FontWeight.Normal, modifier = at(96f, 990f))
+        }
+    }
+}
+
+/** One small ace card (spades, hearts, diamonds, clubs): dim until the line reaches it, then it lifts a little, settles and stays bright. */
+@Composable
+private fun LoadAce(suit: Int, lit: Boolean) {
+    val a by animateFloatAsState(if (lit) 1f else 0.35f, tween(350), label = "aceAlpha")
+    val lift = remember { Animatable(0f) }
+    LaunchedEffect(lit) {
+        if (lit) {
+            lift.animateTo(-6f, tween(160, easing = FastOutSlowInEasing))
+            lift.animateTo(0f, tween(240, easing = FastOutSlowInEasing))
+        }
+    }
+    val ink = if (suit == 1 || suit == 2) AceRed else AceInk
+    val path = remember(suit) { PathParser().parsePathString(SuitPaths[suit]).toPath() }
+    Box(
+        Modifier.size(34.dp, 48.dp)
+            .graphicsLayer { this.alpha = a; translationY = lift.value * density }
+            .clip(RoundedCornerShape(5.dp)).background(Color(0xFFF4F0E6))
+    ) {
+        Txt("A", 12f, ink, FontWeight.Black, serif = true, modifier = Modifier.offset(5.dp, 3.dp))
+        Canvas(Modifier.offset(9.dp, 21.dp).size(17.dp)) {
+            withTransform({ scale(size.width / 24f, size.height / 24f, Offset.Zero) }) {
+                drawPath(path, ink)
+                if (suit == 3) {
+                    drawCircle(ink, 4.3f, Offset(12f, 7.5f))
+                    drawCircle(ink, 4.3f, Offset(7f, 14f))
+                    drawCircle(ink, 4.3f, Offset(17f, 14f))
+                }
+            }
+        }
+    }
+}
--- a62/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
+++ b62/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
@@ -302,13 +302,19 @@
     1000000 to Spot("PHILIPPINES", "Monte Maria", "philippines"),
 )
 
+private val spotCache = HashMap<String, androidx.compose.ui.graphics.ImageBitmap?>()
+
+private fun decodeSpot(ctx: android.content.Context, file: String): androidx.compose.ui.graphics.ImageBitmap? =
+    try { ctx.assets.open("spots/$file.jpg").use { android.graphics.BitmapFactory.decodeStream(it) }?.asImageBitmap() } catch (_: Exception) { null }
+
+/** Decodes one bet photo ahead of time (the loading screen does this for all of them). */
+internal fun preloadSpot(ctx: android.content.Context, file: String) { spotCache.getOrPut(file) { decodeSpot(ctx, file) } }
+
 /** The photo of a bet's place. */
 @Composable
 internal fun SpotPhoto(file: String, modifier: Modifier, radius: Float = 14f) {
     val ctx = LocalContext.current
-    val bmp = remember(file) {
-        try { ctx.assets.open("spots/$file.jpg").use { android.graphics.BitmapFactory.decodeStream(it) }?.asImageBitmap() } catch (_: Exception) { null }
-    }
+    val bmp = remember(file) { spotCache.getOrPut(file) { decodeSpot(ctx, file) } }
     Box(modifier.clip(RoundedCornerShape(radius.dp)).background(Color(0xFF0B1B3A))) {
         if (bmp != null) androidx.compose.foundation.Image(bmp, null, Modifier.fillMaxSize(), contentScale = androidx.compose.ui.layout.ContentScale.Crop)
     }
PATCH_EOF
patch -p1 < "$T/ui-6_9.patch" || { echo "Patch failed. Is this the 6.8 project?"; rm -f "$T/ui-6_9.patch"; exit 1; }
rm -f "$T/ui-6_9.patch"
find app -name "*.orig" -delete 2>/dev/null   # patch leaves backups when lines moved a little

# The window behind the app is black too, so there is no grey flash before the loading screen appears
THEME=app/src/main/res/values/themes.xml
[ -f "$THEME" ] && sed -i 's|<item name="android:windowBackground">#[0-9A-Fa-f]*</item>|<item name="android:windowBackground">#000000</item>|' "$THEME"

sed -i 's/versionCode = [0-9]*/versionCode = 69/; s/versionName = "[0-9.]*"/versionName = "6.9"/' app/build.gradle.kts
grep -q "Opening loading screen" README.md 2>/dev/null || cat >> README.md <<'RM'

## Opening loading screen
- On every launch a black (AMOLED) loading screen prepares the bet photos, avatars, the emoji font and waits for the recorded sounds, with a thin gold line that follows the real progress and four small aces that light up as it passes them. It lasts at least 1.4 s, never more than 6 s, then fades into the game. Code: `ui/LoadingScreen.kt`; caches in `Characters.kt` (avatars) and `MenuScreen.kt` (bet photos).
RM
echo "Done: 6.9 applied. Commit and push to build:  git add -A && git commit -m 'opening loading screen' && git push"
