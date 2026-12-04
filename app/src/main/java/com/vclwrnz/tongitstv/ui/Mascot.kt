package com.vclwrnz.tongitstv.ui

import android.content.Context
import android.graphics.BitmapFactory
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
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
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.vclwrnz.tongitstv.game.GameSettings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.random.Random

/*
 * The menu mascot: Elisabeth, animated from her real 3D rig, then made to react.
 *
 * She stands in the free left half of the menu pages (home page, Choose Mode, the online pages), behind the bottom bar: the gold line
 * at the top of the bar (y = 975) is the floor, and the cut-off part of her render frame is hidden under it. She is ONE composable
 * placed once in TableScreen, so the pages slide without restarting her.
 *
 * Frames (assets/mascot/idle_a|idle_b_00..89.webp): her two idle loops, rendered offline, then
 *   - the painted mouth removed (she has no mouth),
 *   - 2x upscaled (880 wide, only the visible top 272 rows are kept) and sharpened,
 *   - in-between frames made with optical flow, 30 fps; neighbouring frames are cross-faded at the screen's refresh rate.
 * assets/mascot/face.txt holds where her face is in every frame, so the expression pieces stay on it.
 *
 * Reactions (assets/mascot_fx, drawn on top of the frame):
 *   - her eyes follow your navigation: moving focus to a tile, a header button or Swap makes her look there (MascotCue.look);
 *   - tapping her, picking a tile, or just waiting makes her react: happy, love, surprised, shy, wink, cheer; after a long
 *     time without input she falls asleep and wakes up startled when you touch anything;
 *   - emotions are eyes (happy ^ ^, sleepy, wink), blush, floating hearts / notes / "!" / sweat drop / Z, and a little bounce or tilt.
 * In low graphics she shows one still frame and nothing moves.
 */

/** Where she stands (1920 x 1080 page space) and how big. */
internal const val MASCOT_SCALE = 2.0f                     // 1.0 = 440 wide; the tiles stand from x = 840, so this fills the left half
internal const val MASCOT_ROWS = 264f                      // visible rows of her frame; below that the bar hides her
internal const val MASCOT_TOP = 80f                        // headroom above her for hearts, notes and the "!"
internal const val MASCOT_FLOOR = 975f                     // the gold line at the top of the bottom bar
internal const val MASCOT_X = 415f - 220f * MASCOT_SCALE   // her body centre, in the middle of the free left half
internal const val MASCOT_Y = MASCOT_FLOOR - (MASCOT_ROWS + MASCOT_TOP) * MASCOT_SCALE

private const val FRAMES = 90
private const val FPS = 30f
private const val AHEAD = 12          // frames kept decoded in front of the playhead
private const val FRAME_ROWS = 272f   // rows of the 440 x 360 frame that are stored (the pictures are 2x: 880 x 544)
private val IDLES = listOf("idle_a", "idle_b")

// Her eyes and cheeks relative to her tracked face point (frame units).
private val EYE_L = Offset(-17.54f, -28.11f)
private val EYE_R = Offset(20.76f, -28.61f)
private val BLUSH = Offset(1.5f, -11.9f)
private val FX_NAMES = listOf(
    "eyeL_base", "eyeL_lash", "eyeL_happy", "eyeL_sleep", "eyeR_base", "eyeR_lash", "eyeR_happy", "eyeR_sleep",
    "iris", "blush", "fx_heart", "fx_note", "fx_exclaim", "fx_drop", "fx_z",
)

/** Ways the rest of the menu talks to her. Safe to call from anywhere. */
internal object MascotCue {
    internal val queue = ConcurrentLinkedQueue<FloatArray>()   // [kind, x, y]
    /** She looks toward (x, y), each -1..1 (x to the right, y down). */
    fun look(x: Float, y: Float) { queue.add(floatArrayOf(0f, x, y)) }
    /** A tile was picked: she cheers. */
    fun pick() { queue.add(floatArrayOf(1f, 0f, 0f)) }
    /** She was tapped. */
    fun tap() { queue.add(floatArrayOf(2f, 0f, 0f)) }
}

private enum class Emo(val dur: Float) { HAPPY(2.8f), LOVE(3.2f), SURPRISED(2.0f), SHY(3.0f), WINK(2.2f), CHEER(1.6f), SLEEPY(0f) }
private val RANDOM_EMOS = listOf(Emo.HAPPY, Emo.LOVE, Emo.SHY, Emo.WINK, Emo.SURPRISED, Emo.CHEER)

private val frameCache = ConcurrentHashMap<String, ImageBitmap>()
private val fxCache = ConcurrentHashMap<String, ImageBitmap>()
private val faceTrack = ConcurrentHashMap<String, FloatArray>()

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
    if (faceTrack.isEmpty()) {
        try {
            ctx.assets.open("mascot/face.txt").bufferedReader().useLines { lines ->
                for (line in lines) {
                    val p = line.trim().split(' ')
                    if (p.size < 4) continue
                    val arr = faceTrack.getOrPut(p[0]) { FloatArray(FRAMES * 2) }
                    val i = p[1].toIntOrNull() ?: continue
                    if (i in 0 until FRAMES) { arr[i * 2] = p[2].toFloat(); arr[i * 2 + 1] = p[3].toFloat() }
                }
            }
        } catch (_: Throwable) { }
    }
}

private fun mWave(c: Float, cycles: Int, phase: Float = 0f): Float = sin(2.0 * PI * (c * cycles + phase)).toFloat()

// ---- Emotion shapes ---------------------------------------------------------------------------------------------------------

/** 0..1: fades in at the start and out at the end of an emotion (a sleeping emotion has no end). */
private fun emoEnv(e: Emo, t: Float): Float {
    val inn = min(1f, t / 0.2f)
    if (e == Emo.SLEEPY) return min(1f, t / 0.7f)
    return max(0f, min(inn, (e.dur - t) / 0.35f)).coerceAtMost(1f)
}

/** Body bounce (frame rows, upwards) and tilt (degrees) of an emotion at time [t]. */
private fun emoMotion(e: Emo, t: Float): Pair<Float, Float> {
    val fade = max(0f, 1f - t / e.dur.coerceAtLeast(0.1f))
    val tau = (2.0 * PI).toFloat()
    return when (e) {
        Emo.HAPPY -> Pair(7f * abs(sin(tau * 1.1f * t)) * (0.35f + 0.65f * fade), 1.2f * sin(tau * 1.1f * t))
        Emo.CHEER -> Pair(5f * abs(sin(tau * 1.5f * t)) * fade, 0.8f * sin(tau * 1.5f * t))
        Emo.LOVE -> Pair(1.5f * sin(tau * 0.6f * t), 1.8f * sin(tau * 0.5f * t))
        Emo.SURPRISED -> Pair(
            if (t < 0.28f) 8f * sin(PI.toFloat() * t / 0.28f) else 0f,
            if (t > 0.28f) 0.9f * sin(tau * 9f * t) * kotlin.math.exp(-4f * (t - 0.28f)) else 0f,
        )
        Emo.SHY -> Pair(0f, -2.6f * min(1f, t / 0.3f))
        Emo.WINK -> Pair(3f * abs(sin(tau * 1.2f * t)) * fade, 1.0f * sin(tau * 1.2f * t))
        Emo.SLEEPY -> Pair(1.8f * sin(tau * 0.35f * t), 2f * sin(tau * 0.18f * t))
    }
}

/**
 * The mascot, with her visible box 440 * [scale] wide. [visible] fades her in and out; while she is fully hidden nothing is decoded
 * or animated. (x, y) is the top-left of the box, which includes [MASCOT_TOP] units of headroom for the effects.
 */
@Composable
internal fun AnimeMascot(x: Float = MASCOT_X, y: Float = MASCOT_Y, scale: Float = MASCOT_SCALE, visible: Boolean = true) {
    val fade = animateFloatAsState(if (visible) 1f else 0f, tween(380, easing = FastOutSlowInEasing), label = "mascotFade")
    if (!visible && fade.value <= 0.001f) return
    val ctx = LocalContext.current
    val low = GameSettings.lowGraphics
    val clipName = remember { mutableStateOf("idle_a") }
    val nextName = remember { mutableStateOf("idle_b") }
    val pos = remember { mutableStateOf(0f) }
    val spark = remember { mutableStateOf(0f) }
    val held = remember { arrayOfNulls<ImageBitmap>(1) }
    val stillReady = remember { mutableStateOf(false) }
    // Reaction state (written by the scheduler every frame, read only while drawing).
    val emoState = remember { mutableStateOf<Emo?>(null) }
    val emoT = remember { mutableStateOf(0f) }
    val gazeX = remember { mutableStateOf(0f) }
    val gazeY = remember { mutableStateOf(0f) }
    val gazeA = remember { mutableStateOf(0f) }

    // Decoder: keeps the next few frames of the current clip (and the start of the next clip) ready.
    LaunchedEffect(low) {
        if (low) {
            withContext(Dispatchers.Default) { loadFrame(ctx, "idle_a", 0) }
            stillReady.value = true   // she does not move on low graphics, so tell the canvas to draw once the frame is decoded
            return@LaunchedEffect
        }
        withContext(Dispatchers.Default) { loadFx(ctx) }
        while (true) {
            val c = clipName.value
            val nx = nextName.value
            val p = pos.value.toInt().coerceIn(0, FRAMES - 1)
            withContext(Dispatchers.Default) {
                val keep = HashSet<String>()
                for (d in 0..AHEAD) {
                    val i = (p + d) % FRAMES
                    loadFrame(ctx, c, i)
                    keep.add(frameKey(c, i))
                }
                if (p >= FRAMES - AHEAD - 2) {
                    for (i in 0..AHEAD) { loadFrame(ctx, nx, i); keep.add(frameKey(nx, i)) }
                }
                if (frameCache.size > 2 * AHEAD + 8) {
                    val drop = frameCache.keys.filter { it !in keep }
                    for (k in drop) frameCache.remove(k)
                }
            }
            delay(16)
        }
    }

    // Scheduler: advances the clip time and runs her reactions.
    LaunchedEffect(low) {
        if (low) return@LaunchedEffect
        var cur = "idle_a"
        var nxt = "idle_b"
        clipName.value = cur
        nextName.value = nxt
        var t = 0f
        var lastNs = 0L
        var stalledMs = 0f
        // reactions
        var clock = 0f
        var emo: Emo? = null
        var et = 0f
        var lastEmo: Emo? = null
        var sinceCue = 0f
        var randomIn = Random.nextFloat() * 5f + 8f
        var lookUntil = -1f
        var lookX = 0f
        var lookY = 0f
        var gx = 0f
        var gy = 0f
        var ga = 0f
        fun start(e: Emo) { emo = e; et = 0f; lastEmo = e }
        fun randomEmo(): Emo { val pool = RANDOM_EMOS.filter { it != lastEmo }; return pool[Random.nextInt(pool.size)] }
        while (true) {
            val ns = withFrameNanos { it }
            if (lastNs != 0L) {
                val dt = ((ns - lastNs) / 1_000_000_000f).coerceAtMost(0.1f)
                // --- clip time (wait briefly if the frame we are about to show is not decoded yet)
                val ni = t.toInt() + 1
                val needClip = if (ni >= FRAMES) nxt else cur
                val ready = frameCache.containsKey(frameKey(needClip, ni % FRAMES))
                if (ready || stalledMs > 1500f) { t += dt * FPS; stalledMs = 0f } else stalledMs += dt * 1000f
                spark.value = (spark.value + dt / 12f) % 1f
                // --- cues from the menu
                clock += dt
                while (true) {
                    val cue = MascotCue.queue.poll() ?: break
                    sinceCue = 0f
                    val sleeping = emo == Emo.SLEEPY
                    when (cue[0].toInt()) {
                        0 -> { lookX = cue[1]; lookY = cue[2]; lookUntil = clock + 2.4f; if (sleeping) start(Emo.SURPRISED) }
                        1 -> start(if (sleeping) Emo.SURPRISED else Emo.HAPPY)
                        else -> start(if (sleeping) Emo.SURPRISED else randomEmo())
                    }
                }
                // --- emotion timeline
                val e = emo
                if (e == null) {
                    sinceCue += dt
                    randomIn -= dt
                    if (sinceCue > 55f) start(Emo.SLEEPY)
                    else if (randomIn <= 0f) { start(randomEmo()); randomIn = Random.nextFloat() * 6f + 10f }
                } else {
                    et += dt
                    if (e != Emo.SLEEPY && et >= e.dur) { emo = null; randomIn = Random.nextFloat() * 6f + 10f; sinceCue = 0f }
                }
                // --- gaze: follows the menu, looks away when shy; eyes that are closed do not look
                val cur2 = emo
                val closed = cur2 == Emo.HAPPY || cur2 == Emo.CHEER || cur2 == Emo.WINK || cur2 == Emo.SLEEPY
                val looking = clock < lookUntil
                var tx = 0f; var ty = 0f; var ta = 0f
                if (cur2 == Emo.SHY) { tx = -0.9f; ty = 0.6f; ta = 1f }
                else if (!closed && looking) { tx = lookX; ty = lookY; ta = 1f }
                val follow = min(1f, dt * 16f)
                gx += (tx - gx) * follow; gy += (ty - gy) * follow
                ga += (ta - ga) * min(1f, dt * 10f)
                gazeX.value = gx; gazeY.value = gy; gazeA.value = ga
                emoState.value = emo
                emoT.value = et
            }
            lastNs = ns
            if (t >= FRAMES) {
                t -= FRAMES
                cur = nxt
                nxt = if (cur == "idle_a") "idle_b" else "idle_a"
                clipName.value = cur
                nextName.value = nxt
            }
            pos.value = t
        }
    }

    Box(
        at(x, y, 440f * scale, (MASCOT_ROWS + MASCOT_TOP) * scale).clipToBounds().graphicsLayer { alpha = fade.value }
            .pointerInput(low) { if (!low) detectTapGestures { MascotCue.tap() } }
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val ready = stillReady.value   // read so the canvas redraws when the still frame arrives (low graphics)
            val k = size.width / 440f
            val oy = MASCOT_TOP * k
            // 1. Soft gold glow behind her.
            drawGlow(k, oy)
            // 2. Elisabeth, with her reactions: they move together.
            val c = clipName.value
            val p = pos.value
            val i0 = p.toInt().coerceIn(0, FRAMES - 1)
            val f = p - i0
            val e = emoState.value
            val et = emoT.value
            var dy = 0f
            var rot = 0f
            var env = 0f
            if (e != null) { val m = emoMotion(e, et); env = emoEnv(e, et); dy = m.first * env; rot = m.second * env }
            rot += gazeX.value * gazeA.value * 1.0f
            val dst = IntSize((440f * k).roundToInt(), (FRAME_ROWS * k).roundToInt())
            val off = IntOffset(0, oy.roundToInt())
            withTransform({
                translate(0f, -dy * k)
                rotate(rot, Offset(220f * k, oy + MASCOT_ROWS * k))
            }) {
                val a = frameCache[frameKey(c, i0)]
                if (a != null) {
                    held[0] = a
                    drawImage(a, dstOffset = off, dstSize = dst, filterQuality = FilterQuality.Medium)
                    val i1 = i0 + 1
                    val c1 = if (i1 >= FRAMES) nextName.value else c
                    val b = frameCache[frameKey(c1, i1 % FRAMES)]
                    if (b != null && f > 0.02f) drawImage(b, dstOffset = off, dstSize = dst, alpha = f, filterQuality = FilterQuality.Medium)
                } else {
                    val h = held[0]
                    if (h != null) drawImage(h, dstOffset = off, dstSize = dst, filterQuality = FilterQuality.Medium)
                }
                if (!low) {
                    val tr = faceTrack[c]
                    if (tr != null) {
                        val ax = tr[i0 * 2]
                        val ay = tr[i0 * 2 + 1]
                        drawFace(ax, ay, e, et, env, gazeX.value, gazeY.value, gazeA.value, k, oy)
                    }
                }
            }
            // 3. Effects (hearts, notes, "!", sweat drop, Z) and twinkling sparkles, in the open air around her.
            if (!low) {
                if (e != null) drawEffects(e, et, env, k, oy)
                drawSparkles(spark.value, k, oy)
            }
        }
    }
}

// ---- Face and effect drawing ------------------------------------------------------------------------------------------------

private fun fx(name: String): ImageBitmap? = fxCache[name]

/** A picture of 4 pixels per frame unit, centred at ([cx], [cy]) in frame units. */
private fun DrawScope.drawSpr(img: ImageBitmap?, cx: Float, cy: Float, k: Float, oy: Float, alpha: Float = 1f, sc: Float = 1f, rot: Float = 0f) {
    if (img == null || alpha <= 0.003f) return
    val w = img.width * 0.25f * k * sc
    val h = img.height * 0.25f * k * sc
    val px = cx * k
    val py = cy * k + oy
    val off = IntOffset((px - w / 2f).roundToInt(), (py - h / 2f).roundToInt())
    val sz = IntSize(w.roundToInt().coerceAtLeast(1), h.roundToInt().coerceAtLeast(1))
    if (rot != 0f) {
        rotate(rot, Offset(px, py)) { drawImage(img, dstOffset = off, dstSize = sz, alpha = alpha.coerceIn(0f, 1f), filterQuality = FilterQuality.Medium) }
    } else {
        drawImage(img, dstOffset = off, dstSize = sz, alpha = alpha.coerceIn(0f, 1f), filterQuality = FilterQuality.Medium)
    }
}

/** Eyes (looking, closed happy, sleepy, winking) and blush, on the face at ([ax], [ay]). */
private fun DrawScope.drawFace(
    ax: Float, ay: Float, e: Emo?, t: Float, env: Float, gx: Float, gy: Float, ga: Float, k: Float, oy: Float,
) {
    val lx = ax + EYE_L.x; val ly = ay + EYE_L.y
    val rx = ax + EYE_R.x; val ry = ay + EYE_R.y
    when (e) {
        Emo.HAPPY, Emo.CHEER -> {
            drawSpr(fx("eyeL_happy"), lx, ly, k, oy, env); drawSpr(fx("eyeR_happy"), rx, ry, k, oy, env)
        }
        Emo.WINK -> drawSpr(fx("eyeR_happy"), rx, ry, k, oy, env)
        Emo.SLEEPY -> {
            drawSpr(fx("eyeL_sleep"), lx, ly, k, oy, env); drawSpr(fx("eyeR_sleep"), rx, ry, k, oy, env)
        }
        else -> if (ga > 0.01f) drawGaze(lx, ly, rx, ry, gx, gy, ga, k, oy)
    }
    val blush = when (e) {
        Emo.HAPPY -> 0.55f; Emo.LOVE -> 1f; Emo.SHY -> 1f; Emo.CHEER -> 0.35f; Emo.WINK -> 0.4f; Emo.SLEEPY -> 0.3f; else -> 0f
    }
    if (blush > 0f) drawSpr(fx("blush"), ax + BLUSH.x, ay + BLUSH.y, k, oy, blush * env)
}

/** Open eyes whose irises look toward (gx, gy): the white, the iris (kept inside the eye), then the lashes on top. */
private fun DrawScope.drawGaze(lx: Float, ly: Float, rx: Float, ry: Float, gx: Float, gy: Float, a: Float, k: Float, oy: Float) {
    for (side in 0..1) {
        val cx = if (side == 0) lx else rx
        val cy = if (side == 0) ly else ry
        val tag = if (side == 0) "eyeL" else "eyeR"
        val ex = if (side == 0) 7.6f else 7.1f
        val ey = if (side == 0) 4.0f else 3.9f
        drawSpr(fx(tag + "_base"), cx, cy, k, oy, a)
        val clip = Path().apply { addOval(Rect((cx - ex) * k, (cy + 0.2f - ey) * k + oy, (cx + ex) * k, (cy + 0.2f + ey) * k + oy)) }
        clipPath(clip) { drawSpr(fx("iris"), cx + gx * 2.6f, cy + 0.5f + gy * 1.3f, k, oy, a) }
        drawSpr(fx(tag + "_lash"), cx, cy, k, oy, a)
    }
}

private fun DrawScope.drawEffects(e: Emo, t: Float, env: Float, k: Float, oy: Float) {
    val tau = (2.0 * PI).toFloat()
    when (e) {
        Emo.HAPPY, Emo.CHEER -> {
            val bases = floatArrayOf(96f, 340f, 58f)
            for (i in 0..2) {
                val tt = (t * 0.55f + i / 3f) % 1f
                val x = bases[i] + 9f * sin(tau * (tt * 1.4f + i * 0.3f))
                drawSpr(fx("fx_note"), x, 92f - tt * 140f, k, oy, env * sin(PI.toFloat() * tt), 1.6f, 8f * sin(tau * (tt + i * 0.2f)))
            }
        }
        Emo.LOVE -> {
            val bases = floatArrayOf(150f, 292f, 205f, 258f)
            for (i in 0..3) {
                val tt = (t * 0.42f + i / 4f) % 1f
                val x = bases[i] + 12f * sin(tau * (tt * 1.2f + i * 0.25f))
                drawSpr(fx("fx_heart"), x, 170f - tt * 230f, k, oy, env * sin(PI.toFloat() * tt), 1.6f + 0.5f * ((i + 1) % 3) / 2f)
            }
        }
        Emo.SURPRISED -> {
            val s = if (t < 0.2f) t / 0.2f * 1.3f else (1.3f - 0.3f * min(1f, (t - 0.2f) / 0.15f))
            drawSpr(fx("fx_exclaim"), 306f, 20f, k, oy, env, 1.35f * s, 6f * sin(tau * 5f * t))
            if (t > 0.4f) drawSpr(fx("fx_drop"), 150f, 46f + 6f * (t - 0.4f), k, oy, env, 1.6f)
        }
        Emo.SHY -> drawSpr(fx("fx_drop"), 296f, 44f + 3f * sin(t * 3f), k, oy, env, 1.7f)
        Emo.WINK -> {
            val s = sin(PI.toFloat() * min(1f, t / 0.7f)).coerceAtLeast(0f)
            if (s > 0.02f) drawTwinkle(284f * k, 66f * k + oy, 11f * s * k, Color(0xFFFFF0B0))
        }
        Emo.SLEEPY -> {
            for (i in 0..2) {
                val tt = (t * 0.33f + i / 3f) % 1f
                drawSpr(fx("fx_z"), 292f + tt * 46f, 64f - tt * 86f, k, oy, env * sin(PI.toFloat() * tt), 0.8f + tt * 0.9f)
            }
        }
    }
}

private fun DrawScope.drawGlow(k: Float, oy: Float) {
    val c = Offset(220f * k, 190f * k + oy)
    drawCircle(Brush.radialGradient(colors = listOf(Color(0x44F2C14E), Color(0x00F2C14E)), center = c, radius = 190f * k), 190f * k, c)
}

private fun DrawScope.drawSparkles(c: Float, k: Float, oy: Float) {
    drawSparkle(c, 40f, 120f, 10f, 0.00f, k, oy)
    drawSparkle(c, 404f, 96f, 12f, 0.30f, k, oy)
    drawSparkle(c, 24f, 236f, 8f, 0.55f, k, oy)
    drawSparkle(c, 420f, 232f, 9f, 0.80f, k, oy)
    drawSparkle(c, 150f, 14f, 7f, 0.15f, k, oy)
    drawSparkle(c, 430f, 160f, 7f, 0.42f, k, oy)
}

private fun DrawScope.drawSparkle(c: Float, cx: Float, cy: Float, r: Float, phase: Float, k: Float, oy: Float) {
    val s = max(0f, mWave(c, 3, phase))
    if (s > 0.02f) drawTwinkle(cx * k, cy * k + oy, r * s * k, Color(0xFFFFF0B0))
}

/** A four-point twinkle star, in pixels. */
private fun DrawScope.drawTwinkle(cx: Float, cy: Float, r: Float, color: Color) {
    val p = Path().apply {
        moveTo(cx, cy - r)
        quadraticBezierTo(cx, cy, cx + r, cy)
        quadraticBezierTo(cx, cy, cx, cy + r)
        quadraticBezierTo(cx, cy, cx - r, cy)
        quadraticBezierTo(cx, cy, cx, cy - r)
        close()
    }
    drawPath(p, color)
}
