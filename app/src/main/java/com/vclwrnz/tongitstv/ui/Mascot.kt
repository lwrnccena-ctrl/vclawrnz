package com.vclwrnz.tongitstv.ui

import android.content.Context
import android.graphics.BitmapFactory
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.vclwrnz.tongitstv.game.GameSettings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/*
 * The menu mascot: Elisabeth, rendered straight from her FBX: her own skeleton, skin weights, face shapes and toon textures.
 *
 * What the clips are (assets/mascot/<clip>_NN.webp, 840 x 600, 60 fps, one picture per frame, each rendered, not interpolated):
 *   idle_a, idle_b   she breathes, shifts her weight, blinks; her hair and skirt swing by spring physics (they loop and alternate)
 *   wave, cheer, shy, think, surprised, happy, wink, peace, annoyed   real arm poses (two-bone IK on her arm bones), hand poses on her
 *                    finger bones, and her own face shapes (eyes, brows, blush); the hair and skirt follow her movement
 *   sleepy, petted   loops: eyes closing and nodding off / a head pat (eyes smiling shut, leaning in)
 * She has no mouth (it was painted out of her face texture). Nothing is drawn on top of her pictures: the hearts, notes, "!" and so on
 * are separate little effects around her.
 *
 * How she is used: she stands in the free left half of the menu pages (home, Choose Mode, online), behind the bottom bar: the frame ends
 * at her waist, exactly on the gold line (y = 975). One composable placed once in TableScreen, so the pages slide without restarting her.
 *   - she idles; every 8-14 s she does something by herself;
 *   - tap her: a random reaction; tap quickly many times: she gets annoyed;
 *   - hold her (or stroke her by dragging): she is petted, until you let go;
 *   - pick a tile: she cheers; leave her alone for a minute: she falls asleep and wakes up startled.
 * Clips cross-fade into each other. In low graphics she plays at 30 fps (every second picture is used and shown as is), with no effects and no
 * blending between neighbouring frames: half the decoding and half the drawing, and she still reacts to taps, pats and picks.
 */

/** Where she stands (1920 x 1080 page space). The picture is 840 x 600 and is shown 880 wide. */
internal const val MASCOT_W = 880f
internal const val MASCOT_H = MASCOT_W * 600f / 840f
internal const val MASCOT_X = 415f - MASCOT_W / 2f
internal const val MASCOT_FLOOR = 975f                     // the gold line at the top of the bottom bar: the picture ends here
internal const val MASCOT_Y = MASCOT_FLOOR - MASCOT_H

private const val FPS = 60f
private const val AHEAD = 16          // frames kept decoded in front of the playhead (0.27 s)
private const val FW = 840f           // picture size in pixels
private const val FH = 600f
private const val FADE = 0.2f         // seconds of cross-fade between clips

private val CLIPS = mapOf(
    "idle_a" to 300, "idle_b" to 300, "wave" to 171, "cheer" to 114, "shy" to 180, "think" to 180, "surprised" to 120,
    "happy" to 162, "wink" to 144, "peace" to 150, "sleepy" to 240, "annoyed" to 150, "petted" to 240,
)
private val LOOPING = setOf("idle_a", "idle_b", "sleepy", "petted")
private val REACTIONS = listOf("wave", "cheer", "shy", "think", "surprised", "happy", "wink", "peace")
private val FX_NAMES = listOf("fx_heart", "fx_note", "fx_exclaim", "fx_drop", "fx_z", "fx_anger", "fx_question", "fx_star")

/** Ways the rest of the menu talks to her. Safe to call from anywhere. */
internal object MascotCue {
    internal val queue = ConcurrentLinkedQueue<Int>()   // 1 picked a tile, 2 tapped, 3 hold (head pat), 4 released, 5 drag started, 6 drag ended
    /** How far she is being pulled sideways by a drag, -1..1 (she leans a little and springs back). */
    @Volatile internal var lean = 0f
    /** A tile was picked: she cheers. */
    fun pick() { queue.add(1) }
    /** She was tapped. */
    fun tap() { queue.add(2) }
    internal fun hold() { queue.add(3) }
    internal fun release() { queue.add(4) }
    internal fun dragStart() { queue.add(5) }
    internal fun dragEnd() { queue.add(6) }
    internal fun drag(dx: Float) { lean = (lean + dx * 0.6f).coerceIn(-1f, 1f) }
}

private val frameCache = ConcurrentHashMap<String, ImageBitmap>()
private val fxCache = ConcurrentHashMap<String, ImageBitmap>()

private fun frameKey(clip: String, i: Int): String = "mascot/%s_%02d.webp".format(clip, i)

private fun loadFrame(ctx: Context, clip: String, i: Int) {
    val k = frameKey(clip, i)
    if (frameCache.containsKey(k)) return
    val bmp = try {
        ctx.assets.open(k).use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
    } catch (_: Throwable) { null } ?: return
    frameCache[k] = bmp
}

private fun loadFx(ctx: Context) {
    for (n in FX_NAMES) {
        if (fxCache.containsKey(n)) continue
        val b = try { ctx.assets.open("mascot_fx/$n.png").use { BitmapFactory.decodeStream(it)?.asImageBitmap() } } catch (_: Throwable) { null }
        if (b != null) fxCache[n] = b
    }
}

/**
 * The mascot. (x, y) is the top-left of her picture, [scale] 1 = 880 design units wide. [visible] fades her in and out; while she is
 * fully hidden nothing is decoded or animated.
 */
@Composable
internal fun AnimeMascot(x: Float = MASCOT_X, y: Float = MASCOT_Y, scale: Float = 1f, visible: Boolean = true) {
    val fade = animateFloatAsState(if (visible) 1f else 0f, tween(380, easing = FastOutSlowInEasing), label = "mascotFade")
    if (!visible && fade.value <= 0.001f) return
    val ctx = LocalContext.current
    val low = GameSettings.lowGraphics
    val clipName = remember { mutableStateOf("idle_a") }     // the clip being played
    val pos = remember { mutableStateOf(0f) }                // frame position in that clip
    val fromClip = remember { mutableStateOf("") }           // the clip we are cross-fading out of, and where it stopped
    val fromFrame = remember { mutableStateOf(0) }
    val fromA = remember { mutableStateOf(0f) }              // how much of the old clip is still visible (1 -> 0)
    val spark = remember { mutableStateOf(0f) }
    val held = remember { arrayOfNulls<ImageBitmap>(1) }
    val stillReady = remember { mutableStateOf(false) }
    val leanState = remember { mutableStateOf(0f) }
    val step = if (low) 2 else 1                     // low graphics: 30 fps = every second picture
    val aheadN = if (low) AHEAD / 2 else AHEAD

    // Decoder: keeps the next few frames of the playing clip ready (and the first frames of whatever comes next).
    LaunchedEffect(low) {
        if (!low) withContext(Dispatchers.Default) { loadFx(ctx) }
        while (true) {
            val c = clipName.value
            val n = CLIPS[c] ?: 1
            val p = (pos.value.toInt().coerceIn(0, n - 1) / step) * step
            val fc = fromClip.value
            val ff = fromFrame.value
            withContext(Dispatchers.Default) {
                val keep = HashSet<String>()
                val todo = ArrayList<Int>()
                for (d in 0..aheadN) {
                    val i = if (LOOPING.contains(c)) (p + d * step) % n else min(p + d * step, n - 1)
                    keep.add(frameKey(c, i))
                    if (!frameCache.containsKey(frameKey(c, i))) todo.add(i)
                }
                // decode the missing ones on several threads at once, so 60 frames a second are easy to keep up with
                coroutineScope { todo.map { i -> async { loadFrame(ctx, c, i) } }.awaitAll() }
                if (fc.isNotEmpty()) keep.add(frameKey(fc, ff))
                // idle clips loop into each other: have the start of the other one ready
                if (c.startsWith("idle") && p >= n - (aheadN + 2) * step) {
                    val o = if (c == "idle_a") "idle_b" else "idle_a"
                    for (k in 0..3) { loadFrame(ctx, o, k * step); keep.add(frameKey(o, k * step)) }
                }
                if (frameCache.size > 2 * aheadN + 8) {
                    val drop = frameCache.keys.filter { it !in keep }
                    for (k in drop) frameCache.remove(k)
                }
            }
            delay(12)
        }
    }

    // Scheduler: advances the clip and decides what she does.
    LaunchedEffect(low) {
        var cur = "idle_a"
        var t = 0f
        var lastNs = 0L
        var stalledMs = 0f
        var clock = 0f
        var sinceCue = 0f
        var randomIn = Random8()
        var lastReaction = ""
        val taps = ArrayList<Float>()
        var dragging = false
        var dragTime = 0f
        var leanS = 0f
        var fa = 0f
        fun switchTo(name: String) {
            if (name == cur) return
            fromClip.value = cur; fromFrame.value = (t.toInt().coerceIn(0, (CLIPS[cur] ?: 1) - 1) / step) * step
            fa = 1f; fromA.value = 1f
            cur = name; t = 0f; clipName.value = cur
        }
        fun goIdle() { switchTo(if (kotlin.random.Random.nextBoolean()) "idle_a" else "idle_b") }
        fun react(name: String) { lastReaction = name; switchTo(name) }
        fun randomReaction(): String { val pool = REACTIONS.filter { it != lastReaction }; return pool[kotlin.random.Random.nextInt(pool.size)] }
        while (true) {
            val ns = withFrameNanos { it }
            if (lastNs != 0L) {
                val dt = ((ns - lastNs) / 1_000_000_000f).coerceAtMost(0.1f)
                clock += dt
                val n = CLIPS[cur] ?: 1
                // --- play (wait briefly if the frame we are about to show is not decoded yet)
                val ni = (t.toInt() / step + 1) * step
                val needIdx = if (LOOPING.contains(cur)) ni % n else min(ni, n - 1)
                if (frameCache.containsKey(frameKey(cur, needIdx)) || stalledMs > 1500f) { t += dt * FPS; stalledMs = 0f } else stalledMs += dt * 1000f
                spark.value = (spark.value + dt / 12f) % 1f
                if (fa > 0f) { fa = max(0f, fa - dt / FADE); fromA.value = fa }
                // --- cues from the menu
                while (true) {
                    val cue = MascotCue.queue.poll() ?: break
                    sinceCue = 0f
                    val sleeping = cur == "sleepy"
                    when (cue) {
                        1 -> react(if (sleeping) "surprised" else "cheer")
                        2 -> {
                            taps.add(clock)
                            taps.removeAll { clock - it > 6f }
                            val recent = taps.count { clock - it <= 3f }
                            if (sleeping) react("surprised")
                            else if (taps.size >= 9) { react("annoyed"); taps.clear() }       // poked a lot: annoyed
                            else if (recent >= 5 && cur != "annoyed") react("annoyed")         // poked quickly: annoyed
                            else react(randomReaction())
                        }
                        3 -> if (sleeping) react("surprised") else switchTo("petted")        // held: head pat
                        4 -> if (cur == "petted") goIdle()                                    // let go
                        5 -> { dragging = true; dragTime = 0f }
                        6 -> { dragging = false; if (cur == "petted") goIdle() }
                    }
                }
                // stroking her (dragging) for a moment counts as petting
                if (dragging) {
                    dragTime += dt; sinceCue = 0f
                    if (dragTime > 0.5f && cur != "petted" && cur != "sleepy") switchTo("petted")
                }
                // she leans a little with the drag and springs back
                if (!dragging) MascotCue.lean *= (1f - min(1f, dt * 6f))
                leanS += (MascotCue.lean - leanS) * min(1f, dt * 18f)
                leanState.value = leanS
                // --- what she does by herself
                val busy = !cur.startsWith("idle") && cur != "sleepy" && cur != "petted"
                if (cur.startsWith("idle")) {
                    sinceCue += dt
                    randomIn -= dt
                    if (sinceCue > 55f) switchTo("sleepy")
                    else if (randomIn <= 0f) { react(randomReaction()); randomIn = Random8() }
                } else if (busy && t >= n - 1) {
                    goIdle(); sinceCue = 0f; randomIn = Random8()
                }
            }
            lastNs = ns
            val n2 = CLIPS[cur] ?: 1
            if (t >= n2) {
                if (cur.startsWith("idle")) {            // idle clips alternate
                    val other = if (cur == "idle_a") "idle_b" else "idle_a"
                    fromClip.value = cur; fromFrame.value = ((n2 - 1) / step) * step; fa = 1f; fromA.value = 1f
                    cur = other; t -= n2; clipName.value = cur
                } else t -= n2                            // sleepy / petted loop
            }
            pos.value = t
        }
    }

    Box(
        at(x, y, MASCOT_W * scale, MASCOT_H * scale).clipToBounds().graphicsLayer { alpha = fade.value }
            .pointerInput(low) {
                detectTapGestures(
                    onPress = { tryAwaitRelease(); MascotCue.release() },
                    onLongPress = { MascotCue.hold() },
                    onTap = { MascotCue.tap() },
                )
            }
            .pointerInput(low) {
                detectDragGestures(
                    onDragStart = { MascotCue.dragStart() },
                    onDragEnd = { MascotCue.dragEnd() },
                    onDragCancel = { MascotCue.dragEnd() },
                ) { _, amount -> MascotCue.drag(amount.x / (size.width / 2f)) }
            }
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val ready = stillReady.value   // read so the canvas redraws when the still frame arrives (low graphics)
            val kx = size.width / FW
            val ky = size.height / FH
            val dst = IntSize(size.width.roundToInt(), size.height.roundToInt())
            val c = clipName.value
            val n = CLIPS[c] ?: 1
            val p = pos.value
            val i0 = (p.toInt().coerceIn(0, n - 1) / step) * step
            val f = if (low) 0f else p - i0
            rotate(leanState.value * 3f, Offset(size.width / 2f, size.height)) {
                // the clip we are fading out of (drawn first, the new clip fades in over it)
                val fc = fromClip.value
                if (fc.isNotEmpty() && fromA.value > 0.003f) {
                    val old = frameCache[frameKey(fc, fromFrame.value)]
                    if (old != null) drawImage(old, dstSize = dst, filterQuality = FilterQuality.Medium)
                }
                val a = frameCache[frameKey(c, i0)]
                val fadeIn = if (fc.isNotEmpty() && fromA.value > 0.003f) 1f - fromA.value else 1f
                if (a != null) {
                    held[0] = a
                    drawImage(a, dstSize = dst, alpha = fadeIn, filterQuality = FilterQuality.Medium)
                    val i1 = if (LOOPING.contains(c)) (i0 + step) % n else min(i0 + step, n - 1)
                    val b = frameCache[frameKey(c, i1)]
                    if (b != null && f > 0.02f && i1 != i0) drawImage(b, dstSize = dst, alpha = f * fadeIn, filterQuality = FilterQuality.Medium)
                } else {
                    val h = held[0]
                    if (h != null) drawImage(h, dstSize = dst, filterQuality = FilterQuality.Medium)
                }
            }
            if (!low) drawEffects(c, p / FPS, kx, ky, spark.value)
        }
    }
}

private fun Random8(): Float = kotlin.random.Random.nextFloat() * 6f + 8f

// ---- Little effects around her (separate pictures, not drawn onto her) ----------------------------------------------------

private fun fx(name: String): ImageBitmap? = fxCache[name]

/** A picture of 4 pixels per unit, centred at ([cx], [cy]) in her 840 x 600 picture. */
private fun DrawScope.spr(img: ImageBitmap?, cx: Float, cy: Float, kx: Float, ky: Float, alpha: Float, sc: Float = 1f, rot: Float = 0f) {
    if (img == null || alpha <= 0.003f) return
    val w = img.width * 0.25f * 2f * kx * sc
    val h = img.height * 0.25f * 2f * kx * sc
    val px = cx * kx
    val py = cy * ky
    val off = IntOffset((px - w / 2f).roundToInt(), (py - h / 2f).roundToInt())
    val sz = IntSize(w.roundToInt().coerceAtLeast(1), h.roundToInt().coerceAtLeast(1))
    if (rot != 0f) rotate(rot, Offset(px, py)) { drawImage(img, dstOffset = off, dstSize = sz, alpha = alpha.coerceIn(0f, 1f), filterQuality = FilterQuality.Medium) }
    else drawImage(img, dstOffset = off, dstSize = sz, alpha = alpha.coerceIn(0f, 1f), filterQuality = FilterQuality.Medium)
}

private fun env(t: Float, a: Float, b: Float, c: Float, d: Float): Float =
    if (t <= a || t >= d) 0f else if (t < b) (t - a) / (b - a) else if (t <= c) 1f else 1f - (t - c) / (d - c)

private fun DrawScope.drawEffects(clip: String, t: Float, kx: Float, ky: Float, spark: Float) {
    val tau = (2.0 * PI).toFloat()
    when (clip) {
        "happy", "petted" -> {
            val xs = floatArrayOf(300f, 560f, 380f, 520f)
            val life = if (clip == "petted") 0.5f else 0.7f
            val a0 = if (clip == "petted") 0f else 0.4f
            for (i in 0..3) {
                val tt = (t * life + i / 4f) % 1f
                val e = if (clip == "petted") 1f else env(t, a0, a0 + 0.3f, 2.1f, 2.6f)
                spr(fx("fx_heart"), xs[i] + 14f * sin(tau * (tt * 1.2f + i * 0.25f)), 330f - tt * 280f, kx, ky, e * sin(PI.toFloat() * tt), 1.5f + 0.4f * ((i + 1) % 3) / 2f)
            }
        }
        "cheer" -> {
            val xs = floatArrayOf(190f, 650f, 120f)
            val e = env(t, 0.1f, 0.4f, 1.3f, 1.9f)
            for (i in 0..2) {
                val tt = (t * 0.9f + i / 3f) % 1f
                spr(fx("fx_note"), xs[i] + 16f * sin(tau * (tt * 1.3f + i * 0.3f)), 300f - tt * 240f, kx, ky, e * sin(PI.toFloat() * tt), 1.7f, 8f * sin(tau * (tt + i * 0.2f)))
            }
        }
        "surprised" -> {
            val e = env(t, 0f, 0.08f, 1.3f, 1.9f)
            val s = if (t < 0.2f) t / 0.2f * 1.3f else (1.3f - 0.3f * min(1f, (t - 0.2f) / 0.15f))
            spr(fx("fx_exclaim"), 590f, 150f, kx, ky, e, 1.5f * s, 6f * sin(tau * 5f * t))
            if (t > 0.45f) spr(fx("fx_drop"), 285f, 250f + 10f * (t - 0.45f), kx, ky, e, 1.6f)
        }
        "shy" -> spr(fx("fx_drop"), 585f, 235f + 4f * sin(t * 3f), kx, ky, env(t, 0.2f, 0.8f, 2.4f, 3.0f), 1.7f)
        "think" -> spr(fx("fx_question"), 600f, 140f + 6f * sin(tau * 1.2f * t), kx, ky, env(t, 0.3f, 0.8f, 2.4f, 3.0f), 1.8f, 8f * sin(tau * 0.8f * t))
        "annoyed" -> spr(fx("fx_anger"), 590f, 190f, kx, ky, env(t, 0.1f, 0.4f, 1.9f, 2.5f), 1.7f + 0.3f * sin(tau * 3f * t), 10f * sin(tau * 2f * t))
        "sleepy" -> {
            val e = min(1f, t / 1.5f)
            for (i in 0..2) {
                val tt = (t * 0.3f + i / 3f) % 1f
                spr(fx("fx_z"), 560f + tt * 90f, 250f - tt * 150f, kx, ky, e * sin(PI.toFloat() * tt), 1.0f + tt * 1.0f)
            }
        }
        "wink" -> twinkle(430f, 262f, 22f, env(t, 0.5f, 0.7f, 0.9f, 1.4f), kx, ky)
        "peace" -> {
            twinkle(205f, 300f, 20f, env(t, 0.55f, 0.75f, 0.95f, 1.5f), kx, ky)
            twinkle(150f, 380f, 14f, env(t, 0.7f, 0.9f, 1.1f, 1.7f), kx, ky)
        }
        "wave" -> twinkle(740f, 90f, 16f, env(t, 0.7f, 0.9f, 1.1f, 1.7f), kx, ky)
    }
    // ambient twinkles
    val a = max(0f, sin(tau * (spark * 3f))) 
    if (a > 0.02f) twinkle(90f, 300f, 12f, a, kx, ky)
    val b = max(0f, sin(tau * (spark * 3f + 0.4f)))
    if (b > 0.02f) twinkle(760f, 330f, 14f, b, kx, ky)
}

private fun DrawScope.twinkle(cx: Float, cy: Float, r: Float, a: Float, kx: Float, ky: Float) {
    if (a <= 0.02f) return
    val x = cx * kx
    val y = cy * ky
    val rr = r * 2f * kx * a
    val p = Path().apply {
        moveTo(x, y - rr)
        quadraticBezierTo(x, y, x + rr, y)
        quadraticBezierTo(x, y, x, y + rr)
        quadraticBezierTo(x, y, x - rr, y)
        quadraticBezierTo(x, y, x, y - rr)
        close()
    }
    drawPath(p, Color(0xFFFFF0B0))
}
