package com.vclwrnz.tongitstv.ui

import android.content.Context
import android.graphics.BitmapFactory
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.IntSize
import com.vclwrnz.tongitstv.game.GameSettings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.sin
import kotlin.random.Random

/*
 * The menu mascot: Elisabeth, animated from her real 3D rig.
 *
 * She stands on top of your portrait in the bottom-left corner and stays there while the pages slide (home, mode selection and
 * the online page), so she never restarts or jumps. She is ONE composable placed once in TableScreen, above the pages.
 *
 * Every clip was rendered offline from her FBX skeleton and face shapes (idle_a / idle_b, wave, peace, wink, laugh, shy, kiss),
 * then post-processed:
 *   - the left, right, top and bottom edges of every frame are feathered, so the hair and dress fade out softly instead of
 *     ending in a hard cut line;
 *   - four in-between frames were generated for every pair (optical flow), so each clip is 180 frames at 60 fps (3 s) instead of
 *     36 frames at 12 fps. On top of that, neighbouring frames are cross-faded at the screen's refresh rate.
 * Frames are in assets/mascot/<clip>_000..179.webp, 440 x 360, and every clip starts and ends on the same rest pose, so clips join
 * without a jump. She loops idle for a few seconds, plays a random action (never the same twice in a row), then goes back to idle.
 * A sliding window of frames is decoded in the background, so it stays light on weak TV boxes. In low graphics she shows one still frame and nothing moves.
 */

/**
 * Where she stands (1920 x 1080 page space) and how big. She is behind the bottom bar, so the bar and your portrait are drawn over her feet. Only the top 272 of the frame's 360 rows are shown: her hair and dress are
 * cut off by the render frame below that, so the lower part is hidden behind the bottom bar. The bottom of the visible box (y = 984)
 * is the top of your portrait / the bottom bar, which is drawn over her.
 */
internal const val MASCOT_SCALE = 1.7f    // 1.0 = 440 wide. The left half of the menu pages is hers; the tiles stand in a column on the right (from x = 840).
internal const val MASCOT_VIS = 272f / 360f
internal const val MASCOT_X = 430f - 220f * MASCOT_SCALE   // her body centre, in the middle of the free left half
internal const val MASCOT_Y = 984f - 360f * MASCOT_SCALE * MASCOT_VIS

private const val FRAMES = 180
private const val FPS = 60f
private const val AHEAD = 24   // frames kept decoded in front of the playhead
private val IDLES = listOf("idle_a", "idle_b")
// Action clips (wave, peace, wink, laugh, shy, kiss) are switched off: their arms and hair run off the render frame, so they look cut.
// Put them back here once they are re-rendered with a wider camera.
private val ACTIONS = emptyList<String>()

private val frameCache = ConcurrentHashMap<String, ImageBitmap>()

private fun frameKey(clip: String, i: Int): String = "mascot/%s_%02d.webp".format(clip, i)

private fun loadFrame(ctx: Context, clip: String, i: Int) {
    val k = frameKey(clip, i)
    if (frameCache.containsKey(k)) return
    val bmp = try {
        ctx.assets.open(k).use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
    } catch (_: Throwable) { null } ?: return
    frameCache[k] = bmp
}

/** -1..1 wave. [c] runs 0..1; [cycles] is how many times it repeats. */
private fun mWave(c: Float, cycles: Int, phase: Float = 0f): Float =
    sin(2.0 * PI * (c * cycles + phase)).toFloat()

/**
 * The mascot, 440 x 360 design units times [scale], with its top-left at ([x], [y]). [visible] fades her in and out; while she is
 * fully hidden nothing is decoded or animated.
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

    // Decoder: keeps the next few frames of the current clip (and the start of the next clip) ready.
    LaunchedEffect(low) {
        if (low) {
            withContext(Dispatchers.Default) { loadFrame(ctx, "idle_a", 0) }
            stillReady.value = true   // she does not move on low graphics, so tell the canvas to draw once the frame is decoded
            return@LaunchedEffect
        }
        while (true) {
            val c = clipName.value
            val nx = nextName.value
            val p = pos.value.toInt().coerceIn(0, FRAMES - 1)
            withContext(Dispatchers.Default) {
                val keep = HashSet<String>()
                val looping = c in IDLES
                for (d in 0..AHEAD) {
                    val idx = p + d
                    if (idx >= FRAMES && !looping) break
                    val i = idx % FRAMES
                    loadFrame(ctx, c, i)
                    keep.add(frameKey(c, i))
                }
                if (p >= FRAMES - AHEAD - 2) {
                    for (i in 0..AHEAD) { loadFrame(ctx, nx, i); keep.add(frameKey(nx, i)) }
                }
                if (frameCache.size > 2 * AHEAD + 10) {
                    val drop = frameCache.keys.filter { it !in keep }
                    for (k in drop) frameCache.remove(k)
                }
            }
            delay(16)
        }
    }

    // Scheduler: advances the clip time and chooses what plays next.
    LaunchedEffect(low) {
        if (low) return@LaunchedEffect
        var cur = "idle_a"
        var last: String? = null
        var idleLoops = 0
        var target = Random.nextInt(1, 3)
        fun pickNext(from: String): String {
            if (from in ACTIONS) {
                idleLoops = 0
                target = Random.nextInt(2, 5)
                return IDLES[Random.nextInt(IDLES.size)]
            }
            idleLoops++
            if (ACTIONS.isNotEmpty() && idleLoops >= target) {
                val pool = ACTIONS.filter { it != last }
                val pick = pool[Random.nextInt(pool.size)]
                last = pick
                return pick
            }
            return if (from == "idle_a") "idle_b" else "idle_a"
        }
        var nxt = pickNext(cur)
        clipName.value = cur
        nextName.value = nxt
        var t = 0f
        var lastNs = 0L
        var stalledMs = 0f
        while (true) {
            val ns = withFrameNanos { it }
            if (lastNs != 0L) {
                val dt = ((ns - lastNs) / 1_000_000_000f).coerceAtMost(0.1f)
                // Wait (briefly) if the frame we are about to show is not decoded yet.
                val ni = t.toInt() + 1
                val needClip = if (ni >= FRAMES) nxt else cur
                val ready = frameCache.containsKey(frameKey(needClip, ni % FRAMES))
                if (ready || stalledMs > 1500f) {
                    t += dt * FPS
                    stalledMs = 0f
                } else {
                    stalledMs += dt * 1000f
                }
                spark.value = (spark.value + dt / 12f) % 1f
            }
            lastNs = ns
            if (t >= FRAMES) {
                t -= FRAMES
                cur = nxt
                nxt = pickNext(cur)
                clipName.value = cur
                nextName.value = nxt
            }
            pos.value = t
        }
    }

    Box(at(x, y, 440f * scale, 360f * scale * MASCOT_VIS).clipToBounds().graphicsLayer { alpha = fade.value }) {
        // 1. Soft gold glow behind her.
        Canvas(Modifier.fillMaxSize()) { drawGlow() }

        // 2. Elisabeth: the current frame, cross-faded with the next one.
        Canvas(Modifier.fillMaxSize()) {
            val ready = stillReady.value   // read so the canvas redraws when the still frame arrives (low graphics)
            val c = clipName.value
            val p = pos.value
            val i0 = p.toInt().coerceIn(0, FRAMES - 1)
            val f = p - i0
            val dst = IntSize(size.width.toInt(), (size.width * 360f / 440f).toInt())   // full frame height; the box below clips it
            val a = frameCache[frameKey(c, i0)]
            if (a != null) {
                held[0] = a
                drawImage(a, dstSize = dst, filterQuality = FilterQuality.Medium)
                val i1 = i0 + 1
                val c1 = if (i1 >= FRAMES) nextName.value else c
                val b = frameCache[frameKey(c1, i1 % FRAMES)]
                if (b != null && f > 0.02f) drawImage(b, dstSize = dst, alpha = f, filterQuality = FilterQuality.Medium)
            } else {
                val h = held[0]
                if (h != null) drawImage(h, dstSize = dst, filterQuality = FilterQuality.Medium)
            }
        }

        // 3. Twinkling sparkles around her.
        if (!low) Canvas(Modifier.fillMaxSize()) { drawSparkles(spark.value) }
    }
}

// ---- Layer drawing -------------------------------------------------------------------------------------------------------

private fun DrawScope.drawGlow() {
    val k = size.width / 440f
    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
        drawCircle(
            Brush.radialGradient(colors = listOf(Color(0x50F2C14E), Color(0x00F2C14E)), center = Offset(220f, 190f), radius = 170f),
            170f, Offset(220f, 190f),
        )
    }
}

private fun DrawScope.drawSparkles(c: Float) {
    val k = size.width / 440f
    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
        drawSparkle(c, 40f, 120f, 10f, 0.00f)
        drawSparkle(c, 404f, 96f, 12f, 0.30f)
        drawSparkle(c, 24f, 236f, 8f, 0.55f)
        drawSparkle(c, 420f, 232f, 9f, 0.80f)
        drawSparkle(c, 150f, 14f, 7f, 0.15f)
        drawSparkle(c, 430f, 160f, 7f, 0.42f)
    }
}

private fun DrawScope.drawSparkle(c: Float, cx: Float, cy: Float, r: Float, phase: Float) {
    val s = max(0f, mWave(c, 3, phase))
    if (s > 0.02f) drawTwinkle(cx, cy, r * s, Color(0xFFFFF0B0))
}

/** A four-point twinkle star. */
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
