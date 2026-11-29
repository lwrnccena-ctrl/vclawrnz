#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.16: quiet looping menu music (paper_on_wood.mp3) on the pages outside the game (mode pick and bet selection).
# It fades in there, fades out when a table opens, stays silent during play, and pauses when the app goes to the background.
# Needs 7.15 (versionCode 85). Save paper_on_wood.mp3 to your phone's Download folder first, then run from the project root:  sh apply-7_16.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
[ -f app/src/main/java/com/vclwrnz/tongitstv/audio/MenuMusic.kt ] && { echo "Menu music is already installed. Nothing changed."; exit 1; }
grep -q 'versionName = "7.15"' app/build.gradle.kts && grep -q 'versionCode = 85' app/build.gradle.kts || { echo "Needs 7.15 / versionCode 85. Nothing changed."; exit 1; }
MP3=""
for f in ./paper_on_wood.mp3 "$HOME/storage/downloads/paper_on_wood.mp3" /sdcard/Download/paper_on_wood.mp3 /sdcard/Downloads/paper_on_wood.mp3; do
  [ -f "$f" ] && { MP3="$f"; break; }
done
[ -n "$MP3" ] || { echo "paper_on_wood.mp3 not found. Put it in your Download folder (or this folder) and run again. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/music2.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt	2026-11-29 07:26:18.787845278 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt	2026-11-29 07:26:18.788888716 +0000
@@ -10,6 +10,7 @@
 import androidx.activity.viewModels
 import androidx.compose.animation.Crossfade
 import androidx.compose.animation.core.tween
+import androidx.compose.runtime.LaunchedEffect
 import androidx.compose.runtime.getValue
 import androidx.compose.runtime.mutableStateOf
 import androidx.compose.runtime.remember
@@ -17,6 +18,7 @@
 import androidx.core.view.WindowCompat
 import androidx.core.view.WindowInsetsCompat
 import androidx.core.view.WindowInsetsControllerCompat
+import com.vclwrnz.tongitstv.audio.MenuMusic
 import com.vclwrnz.tongitstv.audio.SoundFx
 import com.vclwrnz.tongitstv.game.CloudSave
 import com.vclwrnz.tongitstv.game.GameSettings
@@ -52,6 +54,9 @@
             // Back on the table or the bet selection returns to the main page; Back on the main page leaves the app.
             // The opening loading screen preloads the photos, fonts and sounds first, then fades into the game (only once per launch).
             var ready by remember { mutableStateOf(Startup.loaded) }
+            // Quiet music on the pages outside the game (mode pick, bet selection); silent once a table is open.
+            val outsideGame = vm.mode == null
+            LaunchedEffect(ready, outsideGame) { if (ready && outsideGame) MenuMusic.start(this@MainActivity) else MenuMusic.stop() }
             Crossfade(ready, animationSpec = tween(350), label = "startup") { r ->
                 if (r) TableScreen(vm, onQuit = { if (vm.mode != null || vm.pendingMode != null) vm.exitToMenu() else finish() })
                 else LoadingScreen { ready = true }
@@ -74,9 +79,11 @@
         return super.dispatchKeyEvent(event)
     }
 
-    override fun onResume() { super.onResume(); CloudSave.refresh() }
+    override fun onResume() { super.onResume(); MenuMusic.resume(); CloudSave.refresh() }
 
-    override fun onDestroy() { handler.removeCallbacks(longPress); if (isFinishing) Speech.shutdown(); super.onDestroy() }
+    override fun onPause() { MenuMusic.suspend(); super.onPause() }
+
+    override fun onDestroy() { handler.removeCallbacks(longPress); if (isFinishing) { Speech.shutdown(); MenuMusic.release() }; super.onDestroy() }
 
     override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean =
         if (event.repeatCount == 0 && vm.hotkey(keyCode)) true else super.onKeyDown(keyCode, event)
PATCH_EOF
patch -p1 --dry-run < "$T/music2.patch" >/dev/null || { echo "MainActivity.kt does not match. Nothing changed."; exit 1; }
patch -p1 < "$T/music2.patch" || exit 1
mkdir -p app/src/main/res/raw
cp "$MP3" app/src/main/res/raw/menu_music.mp3
cat > app/src/main/java/com/vclwrnz/tongitstv/audio/MenuMusic.kt <<'KT_EOF'
package com.vclwrnz.tongitstv.audio

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import com.vclwrnz.tongitstv.R

/**
 * Quiet looping music (res/raw/menu_music.mp3) for the pages outside the game: the mode pick and the bet selection.
 * It fades in there, fades out when a table opens, and stays silent during play. Everything runs on the main thread.
 */
object MenuMusic {
    private const val VOLUME = 0.18f   // low on purpose, it sits under the voices and the card sounds

    private var appCtx: Context? = null
    private var player: MediaPlayer? = null
    private var ready = false
    private var wanted = false      // we are outside the game and music should be playing
    private var suspended = false   // the app is in the background
    private var level = 0f
    private var fade: ValueAnimator? = null

    fun start(ctx: Context) {
        appCtx = ctx.applicationContext
        wanted = true
        if (suspended) return
        if (player == null) prepare() else if (ready) play()
    }

    /** A table is opening (or sound is off): fade out and pause. */
    fun stop() {
        wanted = false
        fadeTo(0f, 600) { try { player?.pause() } catch (_: Exception) {} }
    }

    fun suspend() {
        suspended = true
        fade?.cancel()
        try { player?.pause() } catch (_: Exception) {}
    }

    fun resume() {
        suspended = false
        if (!wanted) return
        if (player == null) prepare() else if (ready) play()
    }

    fun release() {
        wanted = false
        fade?.cancel()
        try { player?.release() } catch (_: Exception) {}
        player = null
        ready = false
        level = 0f
    }

    private fun prepare() {
        val app = appCtx ?: return
        try {
            val afd = app.resources.openRawResourceFd(R.raw.menu_music)
            val mp = MediaPlayer()
            mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            afd.close()
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            mp.isLooping = true
            mp.setVolume(0f, 0f)
            mp.setOnPreparedListener { ready = true; if (wanted && !suspended) play() }
            mp.setOnErrorListener { _, _, _ -> release(); true }
            player = mp
            mp.prepareAsync()
        } catch (_: Exception) {
            player = null
        }
    }

    private fun play() {
        val p = player ?: return
        try { if (!p.isPlaying) p.start() } catch (_: Exception) { return }
        fadeTo(VOLUME, 1500)
    }

    private fun fadeTo(target: Float, ms: Long, done: (() -> Unit)? = null) {
        fade?.cancel()
        val a = ValueAnimator.ofFloat(level, target).setDuration(ms)
        a.addUpdateListener {
            level = it.animatedValue as Float
            try { player?.setVolume(level, level) } catch (_: Exception) {}
        }
        a.addListener(object : AnimatorListenerAdapter() {
            private var cancelled = false
            override fun onAnimationCancel(animation: Animator) { cancelled = true }
            override fun onAnimationEnd(animation: Animator) { if (!cancelled) done?.invoke() }
        })
        fade = a
        a.start()
    }
}
KT_EOF
sed -i 's/versionCode = 85/versionCode = 86/; s/versionName = "7.15"/versionName = "7.16"/' app/build.gradle.kts
rm -f app/src/main/java/com/vclwrnz/tongitstv/*.orig
echo "Done: 7.16 (versionCode 86). Commit and push (git add -A && git commit -m 'menu music 7.16' && git push)."
