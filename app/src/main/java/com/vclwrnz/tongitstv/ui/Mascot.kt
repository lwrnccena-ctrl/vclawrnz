package com.vclwrnz.tongitstv.ui

import android.graphics.BitmapFactory
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.IntSize
import com.vclwrnz.tongitstv.game.GameSettings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin
import kotlin.random.Random

/*
 * The main-page mascot: Elisabeth, a 3D character model shown as a turntable sway.
 *
 * The 3D model (mesh + toon textures) was rendered once, offline, into pictures:
 *   assets/mascot/m00..m16.webp  her bust seen from -16 to +16 degrees (the everyday sway),
 *   assets/mascot/s00..s17.webp  a full turn around, every 20 degrees (for the spin).
 * At run time the game only picks the pictures that match the current angle and cross-fades the two nearest ones, so she turns
 * smoothly like a live 3D figure, without a 3D engine (cheap enough for weak TV boxes). On top of that she breathes (a small bob
 * and scale), gold sparkles twinkle around her, and every few seconds she does a RANDOM ACTION: a hop, a head tilt, a full spin,
 * a lean toward you, ducking behind the PLAY OFFLINE tile and popping back up, a head shake, or a burst of sparkles. The next
 * action never repeats the last one. One idle loop is 12 s. In low graphics the clock never starts and she stands still.
 *
 * Design space is 440 x 360. Place it with AnimeMascot(x, y) in the 1920 x 1080 page space.
 */

private const val FRAME_COUNT = 17
private const val SPIN_COUNT = 18
private const val TAU = (2.0 * PI).toFloat()
private const val HALF_TAU = PI.toFloat()

/** The random actions: how long each one lasts in ms. */
private enum class MascotAct(val ms: Int) {
    NONE(0), HOP(1100), TILT(1500), SPIN(1400), LEAN(1300), PEEK(1700), SHAKE(1100), BURST(1500),
}

/** The decoded pictures, kept for the whole run so coming back to the main page is instant. */
@Volatile
private var mascotCache: List<ImageBitmap>? = null
@Volatile
private var spinCache: List<ImageBitmap>? = null

private fun loadSet(ctx: android.content.Context, prefix: String, count: Int): List<ImageBitmap>? {
    val out = ArrayList<ImageBitmap>(count)
    for (i in 0 until count) {
        val name = "mascot/%s%02d.webp".format(prefix, i)
        val bmp = try {
            ctx.assets.open(name).use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
        } catch (_: Throwable) { null } ?: return null
        out.add(bmp)
    }
    return out
}

/** -1..1 wave. [c] runs 0..1 over the 12 s loop; [cycles] is how many times it repeats in that time. */
private fun mWave(c: Float, cycles: Int, phase: Float = 0f): Float =
    sin(2.0 * PI * (c * cycles + phase)).toFloat()

/** 0 -> 1 -> 0 over p = 0..1. */
private fun bell(p: Float): Float = sin(HALF_TAU * p)

/** Goes down fast, stays down in the middle, comes back up (the duck behind the tile). */
private fun hold(p: Float): Float {
    val x = if (p < 0.3f) p / 0.3f else if (p > 0.7f) (1f - p) / 0.3f else 1f
    return x * x * (3f - 2f * x)
}

/** The mascot, 440 x 360 design units with its top-left at ([x], [y]). Put it before the tiles so they cover her bottom edge. */
@Composable
internal fun AnimeMascot(x: Float, y: Float) {
    val ctx = LocalContext.current
    val low = GameSettings.lowGraphics
    val live: State<Float> = rememberInfiniteTransition(label = "mascot").animateFloat(
        0f, 1f, infiniteRepeatable(tween(12000, easing = LinearEasing)), label = "mascotClock",
    )
    val clock: State<Float> = if (low) remember { mutableStateOf(0f) } else live
    // Decode the pictures off the main thread; until they are ready only the glow shows.
    val frames by produceState<List<ImageBitmap>?>(mascotCache) {
        if (value == null) value = withContext(Dispatchers.Default) {
            loadSet(ctx, "m", FRAME_COUNT)?.also { mascotCache = it }
        }
    }
    // The spin set is only needed (and only decoded) when she is allowed to move.
    LaunchedEffect(low) {
        if (!low && spinCache == null) withContext(Dispatchers.Default) { spinCache = loadSet(ctx, "s", SPIN_COUNT) }
    }
    // Random actions: wait a few seconds, pick one that is not the last, play it, repeat.
    val act = remember { mutableStateOf(MascotAct.NONE) }
    val prog = remember { Animatable(0f) }
    LaunchedEffect(low) {
        if (low) return@LaunchedEffect
        val all = MascotAct.values().filter { it != MascotAct.NONE }
        var last: MascotAct? = null
        delay(2500)
        while (true) {
            val pool = all.filter { it != last && (it != MascotAct.SPIN || spinCache != null) }
            val pick = pool[Random.nextInt(pool.size)]
            last = pick
            prog.snapTo(0f)
            act.value = pick
            prog.animateTo(1f, tween(pick.ms, easing = LinearEasing))
            act.value = MascotAct.NONE
            prog.snapTo(0f)
            delay(Random.nextLong(3000L, 7500L))
        }
    }

    Box(at(x, y, 440f, 360f)) {
        // 1. Soft gold glow behind her.
        Canvas(Modifier.fillMaxSize()) { drawGlow() }

        // 2. Elisabeth: breathing bob and scale (anchored at her bottom edge) plus the movement of the current action.
        Box(
            Modifier.fillMaxSize().graphicsLayer {
                val p = prog.value
                var ty = 3f * mWave(clock.value, 4, 0f)
                var tx = 0f
                var rz = 0f
                var s = 1f + 0.008f * mWave(clock.value, 4, 0.1f)
                when (act.value) {
                    MascotAct.HOP -> ty -= 30f * abs(sin(TAU * p))
                    MascotAct.TILT -> { rz = 7f * bell(p); tx = 5f * bell(p) }
                    MascotAct.LEAN -> { s *= 1f + 0.14f * bell(p); ty -= 6f * bell(p) }
                    MascotAct.PEEK -> ty += 300f * hold(p)
                    MascotAct.BURST -> ty -= 12f * bell(p)
                    else -> {}
                }
                translationX = tx * density
                translationY = ty * density
                rotationZ = rz
                scaleX = s
                scaleY = s
                transformOrigin = TransformOrigin(0.5f, 1f)
            }
        ) {
            Canvas(Modifier.fillMaxSize()) {
                val a = act.value
                val p = prog.value
                val dst = IntSize(size.width.toInt(), size.height.toInt())
                val swayYaw = 16f * mWave(clock.value, 2, 0f)   // degrees, a full sway every 6 s
                val spin = spinCache
                if (a == MascotAct.SPIN && spin != null) {
                    // One full turn that starts and ends on the sway angle, so there is no jump.
                    val e = p * p * (3f - 2f * p)
                    val pos = (((swayYaw + 360f * e) / 20f) % SPIN_COUNT + SPIN_COUNT) % SPIN_COUNT
                    drawBlend(spin, pos, true, dst)
                } else {
                    val list = frames ?: return@Canvas
                    val shake = if (a == MascotAct.SHAKE) 15f * sin(TAU * 3f * p) * bell(p) else 0f
                    val pos = ((swayYaw + shake + 16f) / 2f).coerceIn(0f, FRAME_COUNT - 1f)
                    drawBlend(list, pos, false, dst)
                }
            }
        }

        // 3. Twinkling sparkles around her, and the burst when that is the action.
        Canvas(Modifier.fillMaxSize()) {
            drawSparkles(clock.value)
            if (act.value == MascotAct.BURST) drawBurst(prog.value)
        }
    }
}

// ---- Layer drawing -------------------------------------------------------------------------------------------------------

/** Draws picture [pos] of [list], cross-faded with the next one by the fraction of [pos]. [wrap] makes the last one lead to the first. */
private fun DrawScope.drawBlend(list: List<ImageBitmap>, pos: Float, wrap: Boolean, dst: IntSize) {
    val n = list.size
    val lo = pos.toInt().coerceIn(0, n - 1)
    val hi = if (wrap) (lo + 1) % n else (lo + 1).coerceAtMost(n - 1)
    val t = pos - lo
    drawImage(list[lo], dstSize = dst, filterQuality = FilterQuality.Medium)
    if (hi != lo && t > 0.02f) drawImage(list[hi], dstSize = dst, alpha = t, filterQuality = FilterQuality.Medium)
}

private fun DrawScope.drawGlow() {
    val k = size.width / 440f
    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
        drawCircle(
            Brush.radialGradient(colors = listOf(Color(0x50F2C14E), Color(0x00F2C14E)), center = Offset(220f, 170f), radius = 210f),
            210f, Offset(220f, 170f),
        )
    }
}

private fun DrawScope.drawSparkles(c: Float) {
    val k = size.width / 440f
    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
        drawSparkle(c, 70f, 120f, 10f, 0.00f)
        drawSparkle(c, 372f, 96f, 12f, 0.30f)
        drawSparkle(c, 44f, 236f, 8f, 0.55f)
        drawSparkle(c, 396f, 232f, 9f, 0.80f)
        drawSparkle(c, 150f, 22f, 7f, 0.15f)
        drawSparkle(c, 420f, 160f, 7f, 0.42f)
    }
}

/** The sparkle burst: ten big stars fly outward from her and fade. [p] runs 0..1. */
private fun DrawScope.drawBurst(p: Float) {
    val k = size.width / 440f
    scale(scaleX = k, scaleY = k, pivot = Offset.Zero) {
        val e = 1f - (1f - p) * (1f - p)
        for (i in 0 until 10) {
            val ang = (i * 36f + 12f) * HALF_TAU / 180f
            val dist = 70f + 150f * e
            val r = (10f + (i % 3) * 5f) * bell(p)
            if (r > 0.5f) drawTwinkle(220f + cos(ang) * dist * 1.25f, 150f + sin(ang) * dist * 0.85f, r, Color(0xFFFFF0B0))
        }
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
