#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.22: Settings gets a VOLUME slider (menu music, opponent voices, effects) and an SFX slider (card sounds, win / lose clips).
# D-pad left/right moves a slider 5% at a time, touch taps or drags the bar. Both are saved. Works from 7.21.
# Run from the project root:  sh apply-7_22.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
J=app/src/main/java/com/vclwrnz/tongitstv
grep -q "masterVolume" "$J/game/GameSettings.kt" && { echo "7.22 is already applied. Nothing changed."; exit 0; }
grep -q 'versionName = "7.21"' app/build.gradle.kts || { echo "Apply 7.21 first. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/vol_src.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/audio/MenuMusic.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/audio/MenuMusic.kt
@@ -7,6 +7,7 @@
 import android.media.AudioAttributes
 import android.media.MediaPlayer
 import com.vclwrnz.tongitstv.R
+import com.vclwrnz.tongitstv.game.GameSettings
 
 /**
  * Quiet looping music (res/raw/menu_music.mp3) for the pages outside the game: the mode pick and the bet selection.
@@ -57,6 +58,12 @@
         level = 0f
     }
 
+    /** Re-applies the current fade level times the master volume (called when the settings slider moves). */
+    fun applyVolume() {
+        val v = level * GameSettings.masterVolume
+        try { player?.setVolume(v, v) } catch (_: Exception) {}
+    }
+
     private fun prepare() {
         val app = appCtx ?: return
         try {
@@ -92,7 +99,7 @@
         val a = ValueAnimator.ofFloat(level, target).setDuration(ms)
         a.addUpdateListener {
             level = it.animatedValue as Float
-            try { player?.setVolume(level, level) } catch (_: Exception) {}
+            applyVolume()
         }
         a.addListener(object : AnimatorListenerAdapter() {
             private var cancelled = false
--- a/app/src/main/java/com/vclwrnz/tongitstv/audio/SoundFx.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/audio/SoundFx.kt
@@ -7,6 +7,7 @@
 import android.media.SoundPool
 import android.content.Context
 import com.vclwrnz.tongitstv.R
+import com.vclwrnz.tongitstv.game.GameSettings
 import java.util.concurrent.CopyOnWriteArraySet
 import kotlin.math.PI
 import kotlin.math.exp
@@ -18,6 +19,9 @@
     private const val SR = 22050
     var enabled = true
 
+    /** Master volume times the SFX slider (both 0..1, from the settings page). */
+    private val vol: Float get() = GameSettings.masterVolume * GameSettings.sfxVolume
+
     private fun n(ms: Int) = SR * ms / 1000
 
     // ---- recorded clips (res/raw), played with a SoundPool so they can overlap
@@ -47,7 +51,7 @@
         p.setOnLoadCompleteListener { sp, id, status ->
             if (status == 0) {
                 loaded.add(id)
-                if (pendingId == id) { pendingId = -1; sp.play(id, 1f, 1f, 1, 0, 1f) }
+                if (pendingId == id) { pendingId = -1; val v = vol; sp.play(id, v, v, 1, 0, 1f) }
             }
         }
         val app = ctx.applicationContext
@@ -69,7 +73,7 @@
         if (!enabled) return
         val p = pool ?: return
         val id = ids[name] ?: return
-        if (id in loaded) p.play(id, 1f, 1f, 1, 0, 1f) else pendingId = id
+        if (id in loaded) { val v = vol; p.play(id, v, v, 1, 0, 1f) } else pendingId = id
     }
 
     private fun sine(freq: Float, ms: Int, vol: Float, decay: Float): FloatArray =
@@ -124,6 +128,7 @@
                 .setBufferSizeInBytes(buf.size * 2)
                 .setTransferMode(AudioTrack.MODE_STATIC)
                 .build()
+            t.setVolume(vol)
             t.write(buf, 0, buf.size)
             t.setNotificationMarkerPosition(buf.size - 1)
             t.setPlaybackPositionUpdateListener(object : AudioTrack.OnPlaybackPositionUpdateListener {
@@ -167,6 +172,7 @@
             val mp = MediaPlayer.create(c, res) ?: return
             mp.setOnCompletionListener { it.release(); if (voice === it) voice = null }
             voice = mp
+            mp.setVolume(vol, vol)
             mp.start()
         } catch (e: Exception) {
             play(if (res == R.raw.win) winClip else loseClip)
--- a/app/src/main/java/com/vclwrnz/tongitstv/audio/Speech.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/audio/Speech.kt
@@ -4,6 +4,7 @@
 import android.os.Handler
 import android.os.Looper
 import android.speech.tts.TextToSpeech
+import com.vclwrnz.tongitstv.game.GameSettings
 import android.speech.tts.UtteranceProgressListener
 import android.speech.tts.Voice
 import java.util.Locale
@@ -145,7 +146,8 @@
         t.setPitch(pitch)
         t.setSpeechRate(rate)
         // Only the newest line is spoken: a new line replaces any line still queued or playing.
-        t.speak(clean, TextToSpeech.QUEUE_FLUSH, null, "tongits-${System.nanoTime()}")
+        val prm = android.os.Bundle().apply { putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, GameSettings.masterVolume) }
+        t.speak(clean, TextToSpeech.QUEUE_FLUSH, prm, "tongits-${System.nanoTime()}")
     }
 
     fun stop() { handler.removeCallbacks(sayNow); queuedLine = null; live.clear(); tts?.stop() }
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/GameSettings.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/GameSettings.kt
@@ -31,6 +31,12 @@
     /** The graphics level (HIGH by default). */
     var graphics by mutableStateOf(GraphicsLevel.HIGH)
         private set
+    /** Master volume 0..1: the menu music, the opponents' voices and the sound effects all follow it. */
+    var masterVolume by mutableStateOf(1f)
+        private set
+    /** Sound effects volume 0..1 (the card sounds, win and lose clips), on top of the master volume. */
+    var sfxVolume by mutableStateOf(1f)
+        private set
     /** True on LOW. Read it anywhere in the UI: it updates the screen when the level changes. */
     val lowGraphics: Boolean get() = graphics == GraphicsLevel.LOW
 
@@ -43,6 +49,8 @@
         kingBonus = p.getBoolean("set_king", true)
         quadBonus = p.getBoolean("set_quad", true)
         graphics = if (p.getBoolean("set_low_gfx", false)) GraphicsLevel.LOW else GraphicsLevel.HIGH
+        masterVolume = p.getFloat("set_volume", 1f).coerceIn(0f, 1f)
+        sfxVolume = p.getFloat("set_sfx", 1f).coerceIn(0f, 1f)
     }
 
     fun updateInteraction(v: Boolean) { interaction = v; prefs?.edit()?.putBoolean("set_interaction", v)?.apply() }
@@ -50,5 +58,7 @@
     fun updateAceBonus(v: Boolean) { aceBonus = v; prefs?.edit()?.putBoolean("set_ace", v)?.apply() }
     fun updateKingBonus(v: Boolean) { kingBonus = v; prefs?.edit()?.putBoolean("set_king", v)?.apply() }
     fun updateQuadBonus(v: Boolean) { quadBonus = v; prefs?.edit()?.putBoolean("set_quad", v)?.apply() }
+    fun updateVolume(v: Float) { masterVolume = v.coerceIn(0f, 1f); prefs?.edit()?.putFloat("set_volume", masterVolume)?.apply() }
+    fun updateSfx(v: Float) { sfxVolume = v.coerceIn(0f, 1f); prefs?.edit()?.putFloat("set_sfx", sfxVolume)?.apply() }
     fun updateGraphics(v: GraphicsLevel) { graphics = v; prefs?.edit()?.putBoolean("set_low_gfx", v == GraphicsLevel.LOW)?.apply() }
 }
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
@@ -5,10 +5,13 @@
 import androidx.compose.foundation.background
 import androidx.compose.foundation.border
 import androidx.compose.foundation.clickable
+import androidx.compose.foundation.gestures.detectHorizontalDragGestures
 import androidx.compose.foundation.gestures.detectTapGestures
 import androidx.compose.foundation.layout.Box
+import androidx.compose.foundation.layout.fillMaxHeight
 import androidx.compose.foundation.layout.fillMaxSize
 import androidx.compose.foundation.layout.size
+import androidx.compose.foundation.layout.width
 import androidx.compose.foundation.shape.RoundedCornerShape
 import androidx.compose.runtime.Composable
 import androidx.compose.runtime.LaunchedEffect
@@ -24,17 +27,24 @@
 import androidx.compose.ui.focus.onFocusChanged
 import androidx.compose.ui.graphics.Color
 import androidx.compose.ui.graphics.graphicsLayer
+import androidx.compose.ui.input.key.Key
+import androidx.compose.ui.input.key.KeyEventType
+import androidx.compose.ui.input.key.key
+import androidx.compose.ui.input.key.onKeyEvent
+import androidx.compose.ui.input.key.type
 import androidx.compose.ui.input.pointer.pointerInput
 import androidx.compose.ui.platform.LocalContext
 import androidx.compose.ui.text.font.FontWeight
 import androidx.compose.ui.unit.dp
 import com.vclwrnz.tongitstv.BuildConfig
+import com.vclwrnz.tongitstv.audio.MenuMusic
 import com.vclwrnz.tongitstv.audio.SoundFx
 import com.vclwrnz.tongitstv.audio.Speech
 import com.vclwrnz.tongitstv.game.CloudSave
 import com.vclwrnz.tongitstv.game.GameSettings
 import com.vclwrnz.tongitstv.game.GraphicsLevel
 import kotlinx.coroutines.delay
+import kotlin.math.roundToInt
 
 private val PanelBg = Color(0xFF1A0710)
 private val PanelEdge = Color(0xFF5A400C)
@@ -57,26 +67,35 @@
     val shape = RoundedCornerShape(26.dp)
     // The TV build has no Google account row (no cloud save there), so its panel is the shorter one.
     val tv = BuildConfig.IS_TV
-    val panelH = if (tv) 834f else 934f
+    val panelH = if (tv) 876f else 968f
     Box(
         Modifier.fillMaxSize().graphicsLayer { alpha = fade }
             .background(Color(0xB0080206))
             .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the main page behind
     ) {
-        Box(at(310f, if (tv) 105f else 60f, 1300f, panelH)) {
+        Box(at(310f, if (tv) 90f else 40f, 1300f, panelH)) {
             Box(at(0f, 16f, 1300f, panelH).clip(shape).background(PanelEdge))
             Box(Modifier.size(1300.dp, panelH.dp).clip(shape).background(PanelBg).border(4.dp, Gold, shape)) {
                 Box(at(14f, 14f, 1272f, panelH - 28f).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(16.dp)))
                 Txt("SETTINGS", 54f, Gold, FontWeight.Black, spacing = 8f, center = true, modifier = at(0f, 24f, 1300f))
+                // Volume (master: music, voices, effects) and SFX (card sounds only). Left/right changes it, or touch and drag.
+                SliderCell(
+                    "Volume", GameSettings.masterVolume, at(60f, 112f, 580f, 88f), first,
+                    { GameSettings.updateVolume(it); MenuMusic.applyVolume() }, { SoundFx.click() },
+                )
+                SliderCell(
+                    "SFX", GameSettings.sfxVolume, at(660f, 112f, 580f, 88f), null,
+                    { GameSettings.updateSfx(it) }, { SoundFx.click() },
+                )
                 SettingRow(
                     "Interaction", "Opponents react during play with short lines and reactions", GameSettings.interaction,
-                    at(60f, 112f, 1180f, 94f), first,
+                    at(60f, 208f, 1180f, 88f), null,
                 ) {
                     GameSettings.updateInteraction(!GameSettings.interaction)
                     if (!GameSettings.interaction) Speech.stop()
                 }
                 SettingRow(
-                    "Speech", "Opponents speak their lines out loud (needs Interaction on)", speechOn, at(60f, 212f, 1180f, 94f), null,
+                    "Speech", "Opponents speak their lines out loud (needs Interaction on)", speechOn, at(60f, 300f, 1180f, 88f), null,
                 ) {
                     speechOn = !speechOn
                     Speech.enabled = speechOn
@@ -85,23 +104,23 @@
                 }
                 SettingRow(
                     "Mandatory sapaw", "A card that fits a meld on the table can't be discarded", GameSettings.mandatorySapaw,
-                    at(60f, 312f, 1180f, 94f), null,
+                    at(60f, 392f, 1180f, 88f), null,
                 ) { GameSettings.updateMandatorySapaw(!GameSettings.mandatorySapaw) }
                 SettingRow(
                     "Value of ace", "Each ace you keep is paid by every opponent (a tenth of the stake)", GameSettings.aceBonus,
-                    at(60f, 412f, 1180f, 94f), null,
+                    at(60f, 484f, 1180f, 88f), null,
                 ) { GameSettings.updateAceBonus(!GameSettings.aceBonus) }
                 SettingRow(
                     "Value of king", "Each king you keep is paid by every opponent (a twentieth of the stake)", GameSettings.kingBonus,
-                    at(60f, 512f, 1180f, 94f), null,
+                    at(60f, 576f, 1180f, 88f), null,
                 ) { GameSettings.updateKingBonus(!GameSettings.kingBonus) }
                 SettingRow(
                     "Value of 4 of a kind", "Four of a kind kept in hand is paid by every opponent (the stake)", GameSettings.quadBonus,
-                    at(60f, 612f, 1180f, 94f), null,
+                    at(60f, 668f, 1180f, 88f), null,
                 ) { GameSettings.updateQuadBonus(!GameSettings.quadBonus) }
                 SettingRow(
                     "Graphics", "Low: plain table, still menu, lighter shadows. Smoother on a slow TV",
-                    !GameSettings.lowGraphics, at(60f, 712f, 1180f, 94f), null, pillText = if (GameSettings.lowGraphics) "LOW" else "HIGH",
+                    !GameSettings.lowGraphics, at(60f, 760f, 1180f, 88f), null, pillText = if (GameSettings.lowGraphics) "LOW" else "HIGH",
                 ) { GameSettings.updateGraphics(if (GameSettings.lowGraphics) GraphicsLevel.HIGH else GraphicsLevel.LOW) }
                 if (!tv) SettingRow(
                     "Google account",
@@ -110,12 +129,12 @@
                         CloudSave.signedIn -> "Saving to ${CloudSave.account ?: "your Google account"}: loads when you sign in"
                         else -> "Sign in to save your progress and load it on any device"
                     },
-                    CloudSave.signedIn, at(60f, 812f, 1180f, 94f), null, pillText = if (CloudSave.signedIn) "LINKED" else "SIGN IN",
+                    CloudSave.signedIn, at(60f, 852f, 1180f, 88f), null, pillText = if (CloudSave.signedIn) "LINKED" else "SIGN IN",
                 ) { CloudSave.signIn() }
             }
         }
         Box(at(1000f, 1020f, 830f, 40f), contentAlignment = Alignment.CenterEnd) {
-            Txt("D-pad: move  ·  OK: switch on / off  ·  Back: close", 24f, Cream, FontWeight.Medium)
+            Txt("D-pad: move  ·  OK: switch  ·  Left / Right: sliders  ·  Back: close", 24f, Cream, FontWeight.Medium)
         }
     }
 }
@@ -137,10 +156,50 @@
         Txt(note, 22f, Cream.copy(alpha = 0.75f), FontWeight.Medium, modifier = at(30f, 56f, 900f))
         val pill = RoundedCornerShape(28.dp)
         Box(
-            at(980f, 17f, 170f, 60f).clip(pill).background(if (on) Gold else PanelBg).border(3.dp, Gold, pill),
+            at(980f, 14f, 170f, 60f).clip(pill).background(if (on) Gold else PanelBg).border(3.dp, Gold, pill),
             contentAlignment = Alignment.Center,
         ) {
             Txt(pillText ?: (if (on) "ON" else "OFF"), 32f, if (on) Ink else Gold, FontWeight.Black, center = true)
         }
     }
 }
+
+/** A volume slider: D-pad left/right moves it 5% at a time, touch taps or drags the bar, OK / tap plays a test click. */
+@Composable
+private fun SliderCell(
+    title: String, value: Float, modifier: Modifier, requester: FocusRequester?, onChange: (Float) -> Unit, onTest: () -> Unit,
+) {
+    var focused by remember { mutableStateOf(false) }
+    val shape = RoundedCornerShape(18.dp)
+    val track = RoundedCornerShape(12.dp)
+    Box(
+        modifier.clip(shape).background(RowBg)
+            .border(if (focused) 6.dp else 2.dp, if (focused) Color.White else Gold.copy(alpha = 0.4f), shape)
+            .then(if (requester != null) Modifier.focusRequester(requester) else Modifier)
+            .onFocusChanged { focused = it.isFocused }
+            .onKeyEvent { e ->
+                if (e.type == KeyEventType.KeyDown && (e.key == Key.DirectionLeft || e.key == Key.DirectionRight)) {
+                    val step = if (e.key == Key.DirectionLeft) -0.05f else 0.05f
+                    onChange((((value + step) * 20f).roundToInt() / 20f).coerceIn(0f, 1f))
+                    onTest()
+                    true
+                } else false
+            }
+            .clickable { onTest() },
+    ) {
+        Txt(title, 30f, Cream, FontWeight.Black, modifier = at(26f, 8f, 360f))
+        Txt("${(value * 100f).roundToInt()}%", 30f, Gold, FontWeight.Black, center = true, modifier = at(440f, 8f, 114f))
+        Box(
+            at(26f, 54f, 528f, 22f).clip(track).background(PanelBg).border(2.dp, Gold, track)
+                .pointerInput(Unit) { detectTapGestures { o -> onChange((o.x / size.width).coerceIn(0f, 1f)); onTest() } }
+                .pointerInput(Unit) {
+                    detectHorizontalDragGestures(onDragEnd = { onTest() }) { change, _ ->
+                        change.consume()
+                        onChange((change.position.x / size.width).coerceIn(0f, 1f))
+                    }
+                },
+        ) {
+            Box(Modifier.fillMaxHeight().width((528f * value).dp).background(Gold))
+        }
+    }
+}
PATCH_EOF
patch -p1 --dry-run < "$T/vol_src.patch" >/dev/null 2>&1 || { echo "Files do not match 7.21. Nothing changed."; exit 1; }
patch -p1 < "$T/vol_src.patch" || exit 1
sed -i 's/versionCode = 91/versionCode = 92/; s/versionName = "7.21"/versionName = "7.22"/' app/build.gradle.kts
find . -name '*.orig' -o -name '*.rej' | grep -v '/\.git/' | xargs rm -f 2>/dev/null
echo "Done: 7.22 (versionCode 92). Commit and push (git add -A && git commit -m 'volume and sfx sliders 7.22' && git push)."
