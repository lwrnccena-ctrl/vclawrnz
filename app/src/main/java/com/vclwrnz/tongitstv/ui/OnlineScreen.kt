package com.vclwrnz.tongitstv.ui


import android.app.AlertDialog
import android.content.Context
import android.text.InputFilter
import android.view.WindowManager
import android.widget.EditText
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.vclwrnz.tongitstv.audio.SoundFx
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.State
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import com.vclwrnz.tongitstv.game.GameSettings
import kotlinx.coroutines.delay

/** Asks for the 4-letter code of a friend's room. */
internal fun askRoomCode(ctx: Context, onCode: (String) -> Unit) {
    val input = EditText(ctx).apply {
        hint = "ABCD"
        setSingleLine(true)
        filters = arrayOf(InputFilter.LengthFilter(4), InputFilter.AllCaps())
    }
    val dialog = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)
        .setTitle("Room code")
        .setView(input)
        .setPositiveButton("Join") { _, _ -> input.text.toString().trim().takeIf { it.length == 4 }?.let(onCode) }
        .setNegativeButton("Cancel", null)
        .create()
    dialog.window?.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE)
    dialog.show()
}

private val Ice = Color(0xFFBFE9FF)
private val Cyan = Color(0xFF3FC8FF)
private val Steel = Color(0xFF2E78C7)
private val Mist = Color(0xFF8FB8DC)
private const val SLANT = 0.12f

/** Every panel of the lobby leans to the right, like the hero panels of a battle lobby. */
private val SlantShape = GenericShape { s, _ ->
    val k = s.width * SLANT
    moveTo(k, 0f); lineTo(s.width, 0f); lineTo(s.width - k, s.height); lineTo(0f, s.height); close()
}

private fun slantOf(w: Float, h: Float): Path = Path().apply {
    val k = w * SLANT
    moveTo(k, 0f); lineTo(w, 0f); lineTo(w - k, h); lineTo(0f, h); close()
}

/**
 * The waiting room, laid out like a battle lobby: a navy stage with light beams, the mode and the room code at the top, three
 * hero panels standing on glowing platforms (you in the middle and a little bigger; an empty seat is a "+" INVITE panel with a
 * searching ring), a name banner under each hero, LEAVE at the bottom left and a big orange START at the bottom right (host).
 * The table opens by itself when the server deals.
 */
@Composable
internal fun OnlineScreen(open: Boolean, link: OnlineLink?, onStart: () -> Unit, onCancel: () -> Unit) {
    val fade by animateFloatAsState(if (open) 1f else 0f, tween(220), label = "onlineFade")
    if (fade <= 0f && !open) return
    val first = remember { FocusRequester() }
    LaunchedEffect(open) {
        if (open) repeat(10) { try { first.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }
    // Low graphics: the glow and the searching ring stay still. Both values are only READ while drawing, so nothing recomposes per frame.
    val low = GameSettings.lowGraphics
    val pulseS: State<Float> = if (low) remember { mutableStateOf(0.7f) } else rememberInfiniteTransition(label = "lobbyPulse").animateFloat(
        0.3f, 1f, infiniteRepeatable(tween(1100, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "lobbyPulseT",
    )
    val spinS: State<Float> = if (low) remember { mutableStateOf(0f) } else rememberInfiniteTransition(label = "lobbySpin").animateFloat(
        0f, 360f, infiniteRepeatable(tween(1600, easing = LinearEasing), RepeatMode.Restart), label = "lobbySpinT",
    )
    val code = link?.code
    val host = link != null && link.you == 0 && code != null && link.error == null
    val seats = link?.seats ?: emptyList()
    val n = if (seats.isEmpty()) 3 else seats.size
    val here = seats.count { it.name != "(empty)" }
    val youIdx = link?.you ?: -1
    // With three seats you stand in the middle and the others on either side.
    val order: List<Int> = if (n == 3 && youIdx in 0..2) { val o = (0 until 3).filter { it != youIdx }; listOf(o[0], youIdx, o[1]) } else (0 until n).toList()
    Box(
        Modifier.fillMaxSize().graphicsLayer { alpha = fade }
            .pointerInput(Unit) { detectTapGestures { } }
    ) {
        LobbyBackdrop()
        // ---- top: the mode on the left, the room code on the right
        Txt("ONLINE", 22f, Color(0xFF7FD4FF), FontWeight.Bold, spacing = 10f, modifier = at(96f, 36f))
        Txt(onlineModeTitle(link?.mode), 58f, Color.White, FontWeight.Black, spacing = 4f, modifier = at(96f, 62f))
        Box(at(96f, 134f, 200f, 5f).background(Gold))
        Box(at(1380f, 34f, 440f, 84f).clip(SlantShape).background(Color(0xCC0B1E3F))) {
            Canvas(Modifier.fillMaxSize()) { drawPath(slantOf(size.width, size.height), Steel, style = Stroke(3.dp.toPx())) }
            if (code != null) {
                Txt("ROOM CODE", 20f, Ice, FontWeight.Medium, spacing = 8f, center = true, modifier = at(0f, 8f, 440f).padding(start = 8.dp))
                Txt(code, 44f, Gold, FontWeight.Black, spacing = 14f, center = true, modifier = at(0f, 32f, 440f).padding(start = 14.dp))
            } else {
                Txt("CREATING ROOM...", 30f, Ice, FontWeight.Black, center = true, modifier = at(0f, 26f, 440f))
            }
        }

        // ---- the heroes
        for (p in order.indices) {
            val i = order[p]
            val big = n == 3 && p == 1
            val w = if (n == 3) (if (big) 520f else 440f) else 420f
            val h = if (n == 3) (if (big) 700f else 620f) else 620f
            val x = if (n == 3) (if (p == 0) 200f else if (p == 1) 700f else 1280f) else (1920f - (n * 420f + (n - 1) * 60f)) / 2f + p * 480f
            LobbySlot(x, if (big) 150f else 210f, w, h, i, seats.getOrNull(i), youIdx == i, code != null, pulseS, spinS)
        }

        // ---- bottom: LEAVE, the status, START (host)
        OnlineButton("LEAVE", at(96f, 888f, 300f, 96f), first, false, onCancel)
        Txt(link?.error ?: link?.status ?: "", 30f, if (link?.error != null) Color(0xFFF09595) else Color.White, FontWeight.Bold, center = true, modifier = at(560f, 896f, 800f))
        Txt(if (host) "$here / $n players" else "$here / $n players  ·  the game starts by itself", 24f, Cyan, FontWeight.Medium, center = true, modifier = at(460f, 944f, 1000f))
        if (host) OnlineButton("START", at(1360f, 860f, 464f, 132f), null, true, onStart, sub = "fills empty seats with bots")
        else Box(at(1360f, 884f, 464f, 100f).clip(SlantShape).background(Color(0x990B1E3F))) {
            Canvas(Modifier.fillMaxSize()) { drawPath(slantOf(size.width, size.height), Steel.copy(alpha = 0.7f), style = Stroke(3.dp.toPx())) }
            Txt("WAITING FOR HOST", 32f, Ice, FontWeight.Black, spacing = 3f, center = true, modifier = at(0f, 32f, 464f))
        }
    }
}

/** The stage: a navy fade, slanted beams of light, a cold glow behind the heroes and a dark floor at the bottom. Drawn once, nothing moves. */
@Composable
private fun LobbyBackdrop() {
    Canvas(Modifier.fillMaxSize()) {
        val w = size.width
        val h = size.height
        drawRect(Brush.verticalGradient(listOf(Color(0xFF0A1633), Color(0xFF0C2A5E), Color(0xFF06101F))))
        for (k in 0 until 3) {
            val x = w * (0.05f + k * 0.32f)
            val beam = Path().apply { moveTo(x + w * 0.14f, 0f); lineTo(x + w * 0.20f, 0f); lineTo(x - h * 0.30f, h); lineTo(x - h * 0.50f, h); close() }
            drawPath(beam, Cyan.copy(alpha = 0.07f))
        }
        val c = Offset(w / 2f, h * 0.45f)
        drawCircle(Brush.radialGradient(listOf(Color(0x553FC8FF), Color.Transparent), center = c, radius = w * 0.40f), radius = w * 0.40f, center = c)
        drawRect(Brush.verticalGradient(listOf(Color.Transparent, Color(0xDD030812)), startY = h * 0.72f, endY = h))
    }
}

/** Someone who has no picture in the game yet (an online player) gets a drawn face made from their name, so it is always the same one. */
private fun lobbyPersona(name: String, you: Boolean): Persona {
    if (you) return YOU
    (ROSTER + VIPS).firstOrNull { it.name.equals(name, ignoreCase = true) }?.let { return it }
    val h = name.hashCode() and 0x7fffffff
    val bgs = longArrayOf(0xFF3A2F6B, 0xFF1F3A6B, 0xFF1E4D3A, 0xFF5E2A4A, 0xFF5E3A2A, 0xFF1F5E5E)
    val skins = longArrayOf(0xFFE0AC69, 0xFFC68642, 0xFFF1C27D, 0xFFFFDBAC, 0xFF8D5524)
    val shirts = longArrayOf(0xFFF2C14E, 0xFF3B82F6, 0xFFE8639A, 0xFF2E9B5F, 0xFF8E5CD6, 0xFFEF8A2E)
    return Persona(name, bgs[h % bgs.size], skins[(h / 7) % skins.size], 0xFF2B1B10, shirts[(h / 13) % shirts.size], (h / 3) % 6)
}

/**
 * One seat: the hero (portrait in a slanted panel) standing on a glowing platform with a name banner at its feet; you get a pulsing
 * gold outline. An empty seat is a faint panel with a "+" INVITE circle and a searching ring.
 */
@Composable
private fun LobbySlot(
    x: Float, y: Float, w: Float, h: Float, i: Int, seat: SeatInfo?, you: Boolean, hasCode: Boolean,
    pulseS: State<Float>, spinS: State<Float>,
) {
    val empty = seat == null || seat.name == "(empty)"
    val bannerH = 96f
    val ph = h - bannerH + 24f      // the portrait runs a little behind the name banner
    Box(at(x, y, w, h)) {
        Canvas(Modifier.fillMaxSize()) {
            val c = Offset(size.width / 2f, size.height * 0.97f)
            drawOval(
                Brush.radialGradient(listOf(Color(0x883FC8FF), Color.Transparent), center = c, radius = size.width * 0.5f),
                topLeft = Offset(size.width * 0.02f, size.height * 0.93f), size = Size(size.width * 0.96f, size.height * 0.08f),
            )
        }
        Box(
            at(0f, 0f, w, ph).clip(SlantShape).background(
                if (empty) Brush.verticalGradient(listOf(Color(0x381E5AA8), Color(0x380A1A3A)))
                else Brush.verticalGradient(listOf(Color(0xFF1B4F94), Color(0xFF0B1E3F)))
            )
        ) {
            if (seat != null && !empty) {
                Portrait(lobbyPersona(seat.name, you), Modifier.fillMaxSize())
                Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Transparent, Color.Transparent, Color(0xCC081327)))))
            }
        }
        Canvas(Modifier.fillMaxSize()) {
            val p = pulseS.value
            val wPx = size.width
            val hPx = ph.dp.toPx()
            if (empty) {
                drawPath(slantOf(wPx, hPx), Steel.copy(alpha = 0.35f + 0.4f * p), style = Stroke(4.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(28f, 18f))))
                val r = wPx * 0.15f
                val mid = Offset(wPx / 2f, hPx * 0.42f)
                drawCircle(Steel.copy(alpha = 0.45f), r, mid, style = Stroke(8f))
                drawArc(Cyan, spinS.value, 90f, false, Offset(mid.x - r, mid.y - r), Size(2f * r, 2f * r), style = Stroke(8f, cap = StrokeCap.Round))
                val a = r * 0.45f
                drawLine(Ice, Offset(mid.x - a, mid.y), Offset(mid.x + a, mid.y), 8f, StrokeCap.Round)
                drawLine(Ice, Offset(mid.x, mid.y - a), Offset(mid.x, mid.y + a), 8f, StrokeCap.Round)
            } else if (you) {
                drawPath(slantOf(wPx, hPx), Gold.copy(alpha = 0.6f + 0.4f * p), style = Stroke(5.dp.toPx()))
            } else {
                drawPath(slantOf(wPx, hPx), Cyan.copy(alpha = 0.8f), style = Stroke(3.dp.toPx()))
            }
        }
        if (empty) {
            val ty = ph * 0.42f + w * 0.15f + 30f
            Txt("INVITE", 32f, Ice, FontWeight.Black, spacing = 6f, center = true, modifier = at(0f, ty, w).padding(start = 6.dp))
            if (hasCode) Txt("Share the room code", 22f, Mist, FontWeight.Medium, center = true, modifier = at(0f, ty + 46f, w))
        }
        // The name banner.
        val bw = w * 0.9f
        Box(at(w * 0.05f, h - bannerH, bw, bannerH).clip(SlantShape).background(Brush.verticalGradient(listOf(Color(0xFF123566), Color(0xFF091A38))))) {
            Canvas(Modifier.fillMaxSize()) {
                drawPath(slantOf(size.width, size.height), if (you) Gold else if (empty) Steel.copy(alpha = 0.5f) else Steel, style = Stroke(3.dp.toPx()))
            }
            Canvas(at(34f, 18f, 60f, 60f)) {
                val r = size.width / 2f
                val c = Offset(r, r)
                val u = floatArrayOf(0.866f, 0.5f, 0f, 1f, -0.866f, 0.5f, -0.866f, -0.5f, 0f, -1f, 0.866f, -0.5f)
                val hex = Path().apply {
                    for (k in 0 until 6) { val px = c.x + u[k * 2] * r; val py = c.y + u[k * 2 + 1] * r; if (k == 0) moveTo(px, py) else lineTo(px, py) }
                    close()
                }
                drawPath(hex, if (empty) Color(0xFF3A5B8C) else Gold)
            }
            Txt("P${i + 1}", 24f, if (empty) Ice else Color(0xFF2B1A00), FontWeight.Black, center = true, modifier = at(34f, 33f, 60f))
            if (seat != null && !empty) {
                val tags = buildList { if (you) add("YOU"); if (i == 0) add("HOST"); if (seat.bot) add("BOT") }.joinToString("  ·  ").ifEmpty { "PLAYER" }
                Txt(seat.name, 36f, Color.White, FontWeight.Black, modifier = at(112f, 10f))
                Txt(tags, 22f, if (you) Gold else Ice, FontWeight.Bold, spacing = 1f, modifier = at(112f, 56f))
                Canvas(at(bw - 100f, 14f, 44f, 44f)) {
                    drawCircle(Color(0xFF4ADE80))
                    drawLine(Color(0xFF052E16), Offset(size.width * 0.27f, size.height * 0.52f), Offset(size.width * 0.44f, size.height * 0.68f), 6f, StrokeCap.Round)
                    drawLine(Color(0xFF052E16), Offset(size.width * 0.44f, size.height * 0.68f), Offset(size.width * 0.74f, size.height * 0.34f), 6f, StrokeCap.Round)
                }
            } else {
                Txt("Waiting...", 34f, Mist, FontWeight.Bold, modifier = at(112f, 10f))
                Txt("Seat ${i + 1}", 22f, Mist, FontWeight.Medium, modifier = at(112f, 56f))
            }
        }
    }
}

@Composable
private fun OnlineButton(text: String, modifier: Modifier, requester: FocusRequester?, primary: Boolean, onClick: () -> Unit, sub: String? = null) {
    var focused by remember { mutableStateOf(false) }
    val fill = if (primary) Brush.verticalGradient(listOf(Color(0xFFFFD36B), Color(0xFFE08A12)))
    else Brush.verticalGradient(listOf(Color(0xFF123566), Color(0xFF091A38)))
    val edge = if (focused) Color.White else if (primary) Color(0xFFFFD36B) else Steel
    val line = if (focused) 8.dp else 3.dp
    Box(
        modifier.clip(SlantShape).background(fill)
            .then(if (requester != null) Modifier.focusRequester(requester) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onClick() },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.fillMaxSize()) { drawPath(slantOf(size.width, size.height), edge, style = Stroke(line.toPx())) }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Txt(text, if (primary) 58f else 38f, if (primary) Color(0xFF3A1E00) else Color.White, FontWeight.Black, spacing = 3f, center = true)
            if (sub != null) Txt(sub, 20f, Color(0xFF5A3300), FontWeight.Bold, center = true)
        }
    }
}
private val OnlineSoft = androidx.compose.ui.graphics.Color(0xFFE8D9B0)

internal fun onlineModeTitle(m: String?): String = when (m) { "joker" -> "JOKER SAGA"; "time" -> "TIME TRIAL"; else -> "CLASSIC" }

/** Asks which mode to play online (Quick match and Create room). */
internal fun askOnlineMode(ctx: Context, onMode: (String) -> Unit) {
    val modes = listOf("classic", "joker", "time")
    val labels = arrayOf("Classic", "Joker Saga  (2 wild jokers)", "Time Trial  (15 second turns)")
    val dialog = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)
        .setTitle("Online mode")
        .setItems(labels) { _, which -> onMode(modes[which]) }
        .setNegativeButton("Cancel", null)
        .create()
    dialog.show()
}
