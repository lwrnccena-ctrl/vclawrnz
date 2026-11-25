package com.vclwrnz.tongitstv.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.produceState
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.platform.LocalDensity
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.State
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import kotlin.math.PI
import kotlin.math.sin
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.activity.compose.BackHandler
import com.vclwrnz.tongitstv.audio.SoundFx
import com.vclwrnz.tongitstv.audio.Speech
import com.vclwrnz.tongitstv.game.Card
import com.vclwrnz.tongitstv.game.GameMode
import com.vclwrnz.tongitstv.game.Rank
import com.vclwrnz.tongitstv.game.Suit
import kotlinx.coroutines.delay

/**
 * On a screen wider than 16:9 the 1920x1080 design is letterboxed. This continues each band past both sides of the
 * design in the same colour, so the page fills the whole screen. Nothing is stretched, and on 16:9 it sits off-screen.
 * Each band is (y, height, colour).
 */
@Composable
private fun WideSides(bands: List<Triple<Float, Float, Color>>) {
    val side = 1400f
    for ((y, h, c) in bands) {
        Box(at(-side, y, side, h).background(c))
        Box(at(1920f, y, side, h).background(c))
    }
}

private val MenuGoldDk = Color(0xFF8A6418)
private val MenuGoldDk2 = Color(0xFF5A400C)
private val MenuCardBg = Color(0xFF1A0710)
private val MenuRail = Color(0xFF3A2012)

/** One full-width band that also runs past both sides of the design (see [WideSides]). */
@Composable
private fun Band(y: Float, h: Float, c: Color) {
    Box(at(-1400f, y, 4720f, h).background(c))
}

/** -1..1 wave. [clock] runs 0..1 over 16 s; [cycles] is how many times it repeats in that time. */
private fun wave(clock: Float, cycles: Int, phase: Float): Float =
    sin(2.0 * PI * (clock * cycles + phase)).toFloat()

/** Lettering with a solid extruded edge (stacked copies stepping down and right) and a soft cast shadow. */
@Composable
private fun Extruded(text: String, size: Float, y: Float, spacing: Float, face: Color, depth: Int) {
    Txt(text, size, Color.Black.copy(alpha = 0.35f), FontWeight.Black, spacing = spacing, center = true, modifier = at(depth * 2f + 4f, y + depth * 2f + 4f, 1920f))
    for (i in depth downTo 1) {
        Txt(text, size, lerp(MenuGoldDk, MenuGoldDk2, i / depth.toFloat()), FontWeight.Black, spacing = spacing, center = true, modifier = at(i.toFloat(), y + i, 1920f))
    }
    Txt(text, size, face, FontWeight.Black, spacing = spacing, center = true, modifier = at(0f, y, 1920f))
}

/** A short stack of casino chips seen from a slight angle. */
@Composable
private fun ChipStack(x: Float, y: Float, face: Color, side: Color, ring: Color, count: Int = 3) {
    Canvas(at(x, y, 120f, 100f)) {
        val k = size.width / 120f
        fun oval(cx: Float, cy: Float, rx: Float, ry: Float, c: Color) =
            drawOval(c, Offset((cx - rx) * k, (cy - ry) * k), Size(2f * rx * k, 2f * ry * k))
        oval(66f, 92f, 56f, 8f, Color.Black.copy(alpha = 0.45f))
        for (i in 0 until count) {
            val cy = 76f - i * 14f
            oval(60f, cy + 14f, 38f, 14f, side)
            drawRect(side, Offset(22f * k, cy * k), Size(76f * k, 14f * k))
            oval(60f, cy, 38f, 14f, face)
        }
        val top = 76f - (count - 1) * 14f
        drawOval(
            ring, Offset(34f * k, (top - 9f) * k), Size(52f * k, 18f * k),
            style = Stroke(3f * k, pathEffect = PathEffect.dashPathEffect(floatArrayOf(9f * k, 7f * k))),
        )
        oval(60f, top, 10f, 4f, ring)
    }
}

/** A playing card that floats up and down and sways. It has a cast shadow and a visible edge. Moves only its layer, so it's cheap. */
@Composable
private fun FloatCard(
    clock: State<Float>, cycles: Int, phase: Float, baseRot: Float, sway: Float, bob: Float,
    modifier: Modifier, card: Card,
) {
    val corner = RoundedCornerShape(12.dp)
    Box(
        modifier.size(110.dp, 154.dp).graphicsLayer {
            val w = wave(clock.value, cycles, phase)
            translationY = -(bob * (0.5f + 0.5f * w)).dp.toPx()
            rotationZ = baseRot + sway * w
        }
    ) {
        Box(Modifier.offset(6.dp, 10.dp).size(110.dp, 154.dp).clip(corner).background(Color.Black.copy(alpha = 0.35f)))
        Box(Modifier.offset(0.dp, 5.dp).size(110.dp, 154.dp).clip(corner).background(Color(0xFFCFC6AE)))
        CardFace(card, 110f, false, false)
    }
}

/** Main page: pick Classic or Joker Saga. D-pad left/right moves between the two, OK starts, Back exits the app. */
@Composable
fun MenuScreen(balance: Int, onPick: (GameMode) -> Unit) {
    val first = remember { FocusRequester() }
    val ctx = LocalContext.current
    var voiceOn by remember { mutableStateOf(Speech.enabled) }
    val clock = rememberInfiniteTransition(label = "menu").animateFloat(
        0f, 1f, infiniteRepeatable(tween(16000, easing = LinearEasing)), label = "clock",
    )
    LaunchedEffect(Unit) {
        repeat(10) { try { first.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }
    BoxWithConstraints(Modifier.fillMaxSize().background(Color(0xFF080506))) {
        val scale = minOf(maxWidth.value / 1920f, maxHeight.value / 1080f)
        Box(
            Modifier.align(Alignment.Center).requiredSize(1920.dp, 1080.dp)
                .graphicsLayer { scaleX = scale; scaleY = scale }
        ) {
            // Same bands as the table: dark bar, crimson spotlight, green felt.
            Box(at(0f, 0f, 1920f, 1080f).background(Brush.radialGradient(listOf(Color(0xFF16452D), Color(0xFF07140D)))))
            Box(at(0f, 150f, 1920f, 170f).background(Brush.radialGradient(listOf(Color(0xFFFF2F7E), Color(0xFFB0124F), Color(0xFF5A0820)))))
            Box(at(0f, 0f, 1920f, 150f).background(Color(0xFF14080D)))
            Box(at(0f, 1000f, 1920f, 80f).background(Color(0xFF12060A)))
            WideSides(listOf(
                Triple(0f, 1080f, Color(0xFF07140D)),     // felt: the gradient ends in this colour at its edges
                Triple(150f, 170f, Color(0xFF5A0820)),    // crimson band
                Triple(0f, 150f, Color(0xFF14080D)),      // top bar
                Triple(1000f, 80f, Color(0xFF12060A)),    // bottom bar
            ))

            // Depth: shadows under the bars, gold trim lines, and a wooden table rail along the bottom.
            Band(152f, 14f, Color.Black.copy(alpha = 0.30f))
            Band(306f, 14f, Color.Black.copy(alpha = 0.30f))
            Band(148f, 4f, Gold.copy(alpha = 0.7f))
            Band(318f, 4f, Gold.copy(alpha = 0.7f))
            Band(960f, 12f, Color.Black.copy(alpha = 0.32f))
            Band(972f, 28f, MenuRail)
            Band(972f, 4f, Color(0xFF9A6A3C))
            Band(992f, 8f, Color(0xFF24120A))
            Band(998f, 4f, Gold.copy(alpha = 0.7f))

            // Faint suit marks on the felt (the outer two only show on wide screens).
            val mark = Color.White.copy(alpha = 0.05f)
            Txt("♠", 220f, mark, FontWeight.Normal, center = true, modifier = at(-300f, 440f, 240f))
            Txt("♥", 220f, mark, FontWeight.Normal, center = true, modifier = at(-180f, 700f, 240f))
            Txt("♦", 220f, mark, FontWeight.Normal, center = true, modifier = at(1860f, 440f, 240f))
            Txt("♣", 220f, mark, FontWeight.Normal, center = true, modifier = at(1740f, 700f, 240f))

            ChipStack(90f, 860f, Color(0xFFC62828), Color(0xFF7A1414), Cream)
            ChipStack(1710f, 860f, Gold, MenuGoldDk, MenuCardBg)

            Txt("LWRNZ CASINO", 32f, Gold, FontWeight.Black, spacing = 9f, center = true, modifier = at(0f, 14f, 1920f))
            // Balance pill, raised on its own edge.
            Box(at(680f, 62f, 560f, 76f)) {
                val pill = RoundedCornerShape(32.dp)
                Box(at(0f, 8f, 560f, 64f).clip(pill).background(MenuGoldDk2))
                Box(Modifier.size(560.dp, 64.dp).clip(pill).background(MenuCardBg).border(3.dp, Gold, pill)) {
                    Box(at(40f, 6f, 480f, 8f).clip(RoundedCornerShape(4.dp)).background(Color.White.copy(alpha = 0.12f)))
                    Txt("BALANCE  ${betMoney(balance)}", 36f, Gold, FontWeight.Black, spacing = 4f, center = true, modifier = at(0f, 11f, 560f))
                }
            }
            Extruded("TONGITS", 110f, 172f, 14f, Cream, 7)
            Txt("CHOOSE YOUR GAME", 30f, Color.Black.copy(alpha = 0.4f), FontWeight.Bold, spacing = 6f, center = true, modifier = at(0f, 333f, 1920f))
            Txt("CHOOSE YOUR GAME", 30f, Gold, FontWeight.Bold, spacing = 6f, center = true, modifier = at(0f, 330f, 1920f))

            ModeCard(
                x = 230f, mode = GameMode.CLASSIC,
                tagline = "THE TRADITIONAL GAME",
                lines = listOf("52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"),
                clock = clock, focusRequester = first, onPick = onPick,
            ) {
                // A little fan of cards that sways and floats.
                val fan = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS), Card(Rank.QUEEN, Suit.CLUBS))
                fan.forEachIndexed { i, c ->
                    FloatCard(
                        clock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
                        modifier = Modifier.offset((95 + i * 70).dp, (22 + (if (i == 1) -8 else 4)).dp), card = c,
                    )
                }
            }
            ModeCard(
                x = 1010f, mode = GameMode.JOKER_SAGA,
                tagline = "TWO JOKERS JOIN THE DECK",
                lines = listOf("54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"),
                clock = clock, focusRequester = null, onPick = onPick,
            ) {
                val jokers = listOf(Card(Rank.JOKER, Suit.SPADES), Card(Rank.JOKER, Suit.HEARTS))
                jokers.forEachIndexed { i, c ->
                    FloatCard(
                        clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
                        modifier = Modifier.offset((135 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp), card = c,
                    )
                }
            }
            SpeechToggle(voiceOn) {
                voiceOn = !voiceOn
                Speech.enabled = voiceOn
                if (!voiceOn) Speech.stop()
                ctx.getSharedPreferences("tongits", android.content.Context.MODE_PRIVATE).edit().putBoolean("voice", voiceOn).apply()
            }
            Txt("D-pad: choose  ·  OK: play  ·  Back: exit", 24f, Cream, FontWeight.Medium, center = true, modifier = at(0f, 1026f, 1920f))
        }
    }
}

/** Top-right button on the main page: turns the opponents' spoken voices on or off (saved). */
@Composable
private fun SpeechToggle(on: Boolean, onToggle: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(16.dp)
    Box(at(1450f, 34f, 410f, 80f)) {
        Box(at(0f, 8f, 410f, 72f).clip(shape).background(if (on) MenuGoldDk else MenuGoldDk2))   // the button's edge
        Box(
            Modifier.size(410.dp, 72.dp)
                .clip(shape).background(if (on) Gold else Color(0xFF1A0710))
                .border(if (focused) 6.dp else 3.dp, if (focused) Color.White else Gold, shape)
                .onFocusChanged { focused = it.isFocused }
                .clickable { SoundFx.click(); onToggle() },
            contentAlignment = Alignment.Center,
        ) {
            Box(at(20f, 6f, 370f, 8f).clip(RoundedCornerShape(4.dp)).background(Color.White.copy(alpha = if (on) 0.35f else 0.1f)))
            Txt(if (on) "SPEECH: ON" else "SPEECH: OFF", 32f, if (on) Ink else Gold, FontWeight.Black, center = true)
        }
    }
}

/** A raised slab: cast shadow, a visible edge, a glossy top and an inner bevel. The focused one lifts, hovers and glows. */
@Composable
private fun ModeCard(
    x: Float, mode: GameMode, tagline: String, lines: List<String>,
    clock: State<Float>, focusRequester: FocusRequester?, onPick: (GameMode) -> Unit, art: @Composable () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val lift = animateFloatAsState(if (focused) 1f else 0f, tween(180, easing = FastOutSlowInEasing), label = "lift")
    val shape = RoundedCornerShape(22.dp)
    Box(
        at(x, 420f, 680f, 520f).graphicsLayer {
            val l = lift.value
            val hover = 10f * (0.5f + 0.5f * wave(clock.value, 4, 0f)) * l
            translationY = -(14f * l + hover).dp.toPx()
            scaleX = 1f + 0.05f * l; scaleY = 1f + 0.05f * l
        }
    ) {
        // Gold glow that pulses while focused.
        Box(
            at(-14f, -14f, 708f, 548f).graphicsLayer { alpha = lift.value * (0.14f + 0.20f * (0.5f + 0.5f * wave(clock.value, 4, 0f))) }
                .clip(RoundedCornerShape(34.dp)).background(Gold)
        )
        // Cast shadow on the felt.
        Box(at(14f, 34f, 680f, 520f).graphicsLayer { alpha = 0.45f - 0.15f * lift.value }.clip(shape).background(Color.Black))
        // The slab's edge.
        Box(at(0f, 16f, 680f, 520f).clip(shape).background(if (focused) MenuGoldDk else MenuGoldDk2))
        // The face.
        Box(
            Modifier.size(680.dp, 520.dp)
                .clip(shape).background(MenuCardBg)
                .border(if (focused) 8.dp else 4.dp, if (focused) Color.White else Gold, shape)
                .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
                .onFocusChanged { focused = it.isFocused }
                .clickable { SoundFx.click(); onPick(mode) },
        ) {
            Box(Modifier.size(680.dp, 170.dp).background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.09f), Color.Transparent))))
            Box(Modifier.size(680.dp, 520.dp).padding(14.dp).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(14.dp)))
            Box(at(0f, 20f, 680f, 200f)) { art() }
            Txt(mode.title, 64f, MenuGoldDk2, FontWeight.Black, spacing = 4f, center = true, modifier = at(3f, 253f, 680f))
            Txt(mode.title, 64f, Gold, FontWeight.Black, spacing = 4f, center = true, modifier = at(0f, 250f, 680f))
            Txt(tagline, 26f, Cream, FontWeight.Bold, spacing = 3f, center = true, modifier = at(0f, 336f, 680f))
            lines.forEachIndexed { i, l ->
                Txt(l, 27f, Cream, FontWeight.Medium, center = true, modifier = at(30f, 398f + i * 44f, 620f))
            }
        }
    }
}

/**
 * Bet and opponent screen, laid out for the TV's landscape screen. Pick the stake (one card), then two opponents
 * (tiles, or RANDOM), then PLAY. D-pad moves between the cards, the tiles and PLAY; OK selects; Back returns to the main page.
 */
@Composable
fun BetScreen(
    mode: GameMode, balance: Int, stake: Int, lastCast: List<String>,
    onPick: (opponents: List<String>, stake: Int) -> Unit, onBack: () -> Unit,
) {
    BackHandler(enabled = true) { onBack() }
    val opponents = remember { mutableStateListOf<String>() }   // nobody is chosen: the opponents are drawn at random
    var chosen by remember { mutableStateOf(stake) }              // the bet: the highest one your balance allows, until you pick another
    var notice by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(notice) { if (notice != null) { delay(1800); notice = null } }
    fun say(msg: String) { notice = msg }
    val firstTile = remember { FocusRequester() }
    val playButton = remember { FocusRequester() }
    LaunchedEffect(Unit) {
        repeat(10) { try { firstTile.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }
    val spot = SPOTS[chosen] ?: Spot("", "", "")
    val chosenNeed = STAKE_TIERS.firstOrNull { it.second == chosen }?.first ?: chosen

    // The screen takes its colours from the photo of the chosen bet and fades to the next one's when you move.
    val ctx = LocalContext.current
    val palettes by produceState(emptyMap<Int, SpotColors>()) {
        value = withContext(Dispatchers.Default) { SPOTS.mapValues { spotColors(ctx, it.value.file) } }
    }
    val sc = palettes[chosen] ?: NeutralSpot
    // Colour fade by hand (no extra library): blend from the colours on screen when you moved to the new bet's colours.
    var fromC by remember { mutableStateOf(NeutralSpot) }
    var toC by remember { mutableStateOf(NeutralSpot) }
    val fade = remember { Animatable(1f) }
    LaunchedEffect(sc) {
        fromC = SpotColors(lerp(fromC.mid, toC.mid, fade.value), lerp(fromC.dark, toC.dark, fade.value), lerp(fromC.glow, toC.glow, fade.value), lerp(fromC.side, toC.side, fade.value))
        toC = sc
        fade.snapTo(0f)
        fade.animateTo(1f, tween(900, easing = FastOutSlowInEasing))
    }
    val cMid = remember { derivedStateOf { lerp(fromC.mid, toC.mid, fade.value) } }     // read only while drawing, so a fade
    val cDark = remember { derivedStateOf { lerp(fromC.dark, toC.dark, fade.value) } }  // redraws the background without recomposing the screen
    val cGlow = remember { derivedStateOf { lerp(fromC.glow, toC.glow, fade.value) } }
    val cSide = remember { derivedStateOf { lerp(fromC.side, toC.side, fade.value) } }
    val loop = rememberInfiniteTransition(label = "bet")
    val clock = loop.animateFloat(0f, 1f, infiniteRepeatable(tween(16000, easing = LinearEasing), RepeatMode.Restart), label = "clock")
    val bob = loop.animateFloat(-9f, 9f, infiniteRepeatable(tween(3200, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "bob")
    val burst = remember { Animatable(1f) }                          // the soft glow that ripples out when the bet changes
    LaunchedEffect(chosen) { burst.snapTo(0f); burst.animateTo(1f, tween(1100, easing = FastOutSlowInEasing)) }
    val pop = remember { Animatable(1f) }                            // the photo card squashes in and springs back when the bet changes
    LaunchedEffect(chosen) { pop.snapTo(0.93f); pop.animateTo(1f, spring(Spring.DampingRatioMediumBouncy, Spring.StiffnessMediumLow)) }
    val density = LocalDensity.current.density

    BoxWithConstraints(Modifier.fillMaxSize().background(Color(0xFF080506))) {
        // Background: drawn at real screen size, so it fills any aspect ratio. Tinted by the photo, with light beams, drifting lights and the burst.
        Box(Modifier.fillMaxSize().drawBehind {
            val w = size.width; val h = size.height
            val breath = 0.9f + 0.1f * wave(clock.value, 2, 0f)
            drawRect(cDark.value)
            drawRect(Brush.radialGradient(listOf(cMid.value.copy(alpha = breath), cMid.value.copy(alpha = 0.55f * breath), Color.Transparent), Offset(w / 2f, h * 0.38f), w * 0.62f))
            drawRect(Brush.radialGradient(listOf(cSide.value.copy(alpha = 0.8f), Color.Transparent), Offset(w * 0.04f, h), w * 0.4f))
            drawRect(Brush.radialGradient(listOf(cSide.value.copy(alpha = 0.7f), Color.Transparent), Offset(w * 0.98f, h * 0.96f), w * 0.4f))
            for ((bx, lean) in listOf(0.14f to -0.1f, 0.5f to 0f, 0.86f to 0.1f)) {
                val x = w * bx; val spread = h * 0.28f; val dx = h * lean
                val beam = Path().apply {
                    moveTo(x - 40f, 0f); lineTo(x + 40f, 0f)
                    lineTo(x + spread + dx, h * 0.8f); lineTo(x - spread + dx, h * 0.8f); close()
                }
                drawPath(beam, Brush.verticalGradient(listOf(cGlow.value.copy(alpha = 0.3f * breath), Color.Transparent), 0f, h * 0.8f))
            }
            for (i in 0 until 12) {   // slow floating lights
                val c = Offset(w * ((i * 0.137f + 0.05f) % 1f), h * ((i * 0.291f + 0.1f) % 1f) + 22f * wave(clock.value, 1 + i % 3, i * 0.17f))
                val r = h * (0.016f + 0.02f * ((i * 7) % 5) / 4f)
                drawCircle(Brush.radialGradient(listOf(cGlow.value.copy(alpha = 0.5f), Color.Transparent), c, r), r, c)
            }
            val e = burst.value
            if (e < 1f) {
                val r = h * (0.12f + 1.1f * e); val c = Offset(w / 2f, h * 0.41f)
                drawCircle(Brush.radialGradient(listOf(cGlow.value.copy(alpha = 0.6f * (1f - e)), cGlow.value.copy(alpha = 0.2f * (1f - e)), Color.Transparent), c, r), r, c)
            }
            drawRect(Brush.radialGradient(0.55f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.7f), center = Offset(w / 2f, h * 0.48f), radius = w * 0.75f))
        })
        val scale = minOf(maxWidth.value / 1920f, maxHeight.value / 1080f)
        Box(
            Modifier.align(Alignment.Center).requiredSize(1920.dp, 1080.dp)
                .graphicsLayer { scaleX = scale; scaleY = scale }
        ) {
            // Header: a floating pill.
            Box(
                at(440f, 20f, 1040f, 192f).shadow(20.dp, RoundedCornerShape(96.dp)).drawBehind {
                    val r = CornerRadius(size.height / 2f)
                    drawRoundRect(Brush.verticalGradient(listOf(cMid.value.copy(alpha = 0.8f), cDark.value.copy(alpha = 0.95f))), cornerRadius = r)
                    drawRoundRect(cGlow.value.copy(alpha = 0.5f), cornerRadius = r, style = Stroke(3.dp.toPx()))
                }
            )
            Txt("LWRNZ CASINO", 28f, Gold, FontWeight.Black, spacing = 8f, center = true, modifier = at(0f, 36f, 1920f))
            Txt("Choose your bet", 56f, Cream, FontWeight.Black, spacing = 2f, center = true, modifier = at(0f, 72f, 1920f))
            Txt("${mode.title}  ·  Your balance ${betMoney(balance)}", 26f, Gold, FontWeight.Bold, spacing = 2f, center = true, modifier = at(0f, 150f, 1920f))

            // The photo card: rounded, floating, with a glow in the photo's colour.
            val heroShape = RoundedCornerShape(44.dp)
            Box(
                at(60f, 232f, 1800f, 430f)
                    .graphicsLayer { translationY = bob.value * density; scaleX = pop.value; scaleY = pop.value }
                    .drawBehind {
                        drawRoundRect(
                            Brush.radialGradient(listOf(cGlow.value.copy(alpha = 0.38f), Color.Transparent), center, size.width * 0.55f),
                            topLeft = Offset(-120f, -120f), size = Size(size.width + 240f, size.height + 240f), cornerRadius = CornerRadius(160f),
                        )
                    }
            ) {
                Box(Modifier.fillMaxSize().shadow(28.dp, heroShape, clip = true)) {
                    SpotPhoto(spot.file, Modifier.fillMaxSize(), 44f)
                    Box(Modifier.fillMaxSize().background(Brush.horizontalGradient(0f to Color(0xE0060C09), 0.4f to Color(0x8C060C09), 0.72f to Color.Transparent)))
                    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0f to Color.White.copy(alpha = 0.12f), 0.3f to Color.Transparent)))
                    Box(Modifier.fillMaxSize().drawBehind {
                        drawRoundRect(cGlow.value.copy(alpha = 0.7f), cornerRadius = CornerRadius(44.dp.toPx()), style = Stroke(3.dp.toPx()))
                    })
                    Txt(spot.country, 26f, Gold, FontWeight.Black, spacing = 3f, modifier = at(56f, 32f, 800f))
                    Txt(spot.place, 46f, Cream, FontWeight.Black, modifier = at(56f, 68f, 800f))
                    Txt(betMoney(chosen), 110f, Gold, FontWeight.Black, modifier = at(56f, 122f, 800f))
                    Txt("Winner takes ${betMoney(chosen * 3)}", 32f, Cream, FontWeight.Bold, modifier = at(56f, 282f, 800f))
                    Txt("Each player pays ${betMoney(chosen + chosen / 2)}", 26f, Cream, FontWeight.Medium, modifier = at(56f, 330f, 800f))
                    if (balance < chosenNeed) Txt("Locked: needs ${betMoney(chosenNeed)}", 24f, Color(0xFFE57373), FontWeight.Black, modifier = at(56f, 372f, 800f))
                }
            }

            // The chip rail: a rounded glass tray holding one floating photo chip per bet, in the bet's colour.
            Box(
                at(60f, 688f, 1800f, 282f).shadow(22.dp, RoundedCornerShape(64.dp)).drawBehind {
                    val r = CornerRadius(64.dp.toPx())
                    drawRoundRect(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.13f), cDark.value.copy(alpha = 0.45f))), cornerRadius = r)
                    drawRoundRect(cGlow.value.copy(alpha = 0.35f), cornerRadius = r, style = Stroke(2.dp.toPx()))
                }
            )
            STAKE_TIERS.forEachIndexed { i, (tierNeed, amount) ->
                val cx = 210f + 250f * i
                val sel = amount == chosen
                val locked = balance < tierNeed
                PhotoChip(
                    cx, 820f, 66f, SPOTS[amount] ?: Spot("", "", ""), betPalette(amount).bright,
                    sel, locked, if (i == 0) firstTile else null,
                ) {
                    if (!locked) {
                        chosen = amount
                        if (isHardBet(amount)) opponents.removeAll { it !in HARD_NAMES }
                    } else say("Needs a balance of ${betMoney(tierNeed)} to play the ${betMoney(amount)} bet")
                }
                if (isSuperHard(amount)) Txt("Super hardcore", 18f, Color(0xFFFF4F6E), FontWeight.Black, center = true, modifier = at(cx - 150f, 726f, 300f))
                else if (isHardBet(amount)) Txt("Hard", 20f, Color(0xFFE57373), FontWeight.Black, center = true, modifier = at(cx - 150f, 726f, 300f))
                Txt(betMoney(amount), 24f, Cream, FontWeight.Medium, center = true, modifier = at(cx - 150f, 900f, 300f))
                if (sel) Txt("Selected", 22f, Gold, FontWeight.Black, center = true, modifier = at(cx - 150f, 930f, 300f))
                else if (locked) Txt("Needs ${betMoney(tierNeed)}", 20f, Color(0xFFE57373), FontWeight.Black, center = true, modifier = at(cx - 150f, 930f, 300f))
            }

            val msg = notice
            Txt(msg ?: "D-pad: choose  ·  OK: select  ·  Back: main page", 24f, if (msg != null) Color(0xFFE57373) else Cream, FontWeight.Medium, modifier = at(60f, 1018f))
            PlayButton(playButton) { onPick(emptyList(), chosen) }
        }
    }
}

/** The colours a bet's photo gives the screen: [mid] its main tint, [dark] the base, [glow] a bright accent, [side] a second hue from the photo. */
internal class SpotColors(val mid: Color, val dark: Color, val glow: Color, val side: Color)

private val NeutralSpot = SpotColors(Color(0xFF3A2A20), Color(0xFF0A0806), Color(0xFFFFC88C), Color(0xFF3F1F1F))

/** Picks a photo's main hue and a second, different hue: a 24-bin hue histogram weighted by saturation and brightness, skipping the sky strip. */
private fun spotColors(ctx: android.content.Context, file: String): SpotColors {
    val bmp = try { ctx.assets.open("spots/$file.jpg").use { android.graphics.BitmapFactory.decodeStream(it) } } catch (_: Exception) { null }
        ?: return NeutralSpot
    val small = android.graphics.Bitmap.createScaledBitmap(bmp, 64, 36, true)
    val px = IntArray(64 * 36)
    small.getPixels(px, 0, 64, 0, 0, 64, 36)
    val bins = FloatArray(24)
    val hsv = FloatArray(3)
    for (i in 7 * 64 until px.size) {
        android.graphics.Color.colorToHSV(px[i], hsv)
        if (hsv[1] > 0.25f && hsv[2] > 0.25f) bins[(hsv[0] / 15f).toInt().coerceIn(0, 23)] += hsv[1] * hsv[1] * hsv[2]
    }
    var p = 0
    for (k in 1 until 24) if (bins[k] > bins[p]) p = k
    var s = -1
    var sv = 0f
    for (k in 0 until 24) {
        val d = minOf(abs(k - p), 24 - abs(k - p))
        if (d >= 3 && bins[k] > sv) { sv = bins[k]; s = k }
    }
    val hp = if (bins[p] <= 0f) 40f else (p + 0.5f) * 15f   // a grey photo falls back to gold
    val hs = if (s >= 0 && sv > bins[p] * 0.12f) (s + 0.5f) * 15f else (hp + 29f) % 360f
    return SpotColors(Color.hsv(hp, 0.82f, 0.78f), Color.hsv(hp, 0.8f, 0.09f), Color.hsv(hp, 0.5f, 1f), Color.hsv(hs, 0.8f, 0.8f))
}

/** Two opponents from the roster, leaving out the pair who sat down last time when there are enough others. */
private fun randomPair(exclude: List<String>, from: List<String>): List<String> {
    val fresh = from.filter { it !in exclude }.shuffled()
    return if (fresh.size >= 2) fresh.take(2) else from.shuffled().take(2)
}

private val BetPickFill = Color(0xFF3A2A0E)

/** Width of one bet card (seven fit across the 1920 screen). */
private const val BET_CARD_W = 252f

/** One bet as a round photo chip: the place's picture inside a ring in the bet's colour. Dimmed when your balance can't reach it. */
@Composable
private fun PhotoChip(
    cx: Float, cy: Float, r: Float, spot: Spot, ring: Color, selected: Boolean, locked: Boolean,
    focusRequester: FocusRequester? = null, onPick: () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val ctx = LocalContext.current
    val bmp = remember(spot.file) {
        try { ctx.assets.open("spots/${spot.file}.jpg").use { android.graphics.BitmapFactory.decodeStream(it) }?.asImageBitmap() } catch (_: Exception) { null }
    }
    // Springs with a little overshoot: the chip jumps up and settles, and the one you left shrinks back with a wobble.
    val bounce = spring<Float>(Spring.DampingRatioMediumBouncy, Spring.StiffnessMediumLow)
    val lift = animateFloatAsState(if (selected || focused) -18f else 0f, bounce, label = "chipLift")
    val grow = animateFloatAsState(if (selected) 1f else if (focused) 0.95f else 0.88f, bounce, label = "chipGrow")
    val density = LocalDensity.current.density
    Box(
        at(cx - r, cy - r, 2 * r, 2 * r)
            .graphicsLayer { alpha = if (locked) 0.4f else 1f; translationY = lift.value * density; scaleX = grow.value; scaleY = grow.value }
            .shadow(if (selected) 20.dp else 10.dp, CircleShape, ambientColor = ring, spotColor = ring)
            .clip(CircleShape).background(Color(0xFF0B1B3A))
            .border(if (focused) 8.dp else if (selected) 7.dp else 5.dp, if (focused) Color.White else ring, CircleShape)
            .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onPick() },
    ) {
        if (bmp != null) androidx.compose.foundation.Image(bmp, null, Modifier.fillMaxSize(), contentScale = androidx.compose.ui.layout.ContentScale.Crop)
    }
}

/** The place each bet is played at, with its photo (app/src/main/assets/spots/<file>.jpg). */
internal data class Spot(val country: String, val place: String, val file: String)

internal val SPOTS = mapOf(
    100 to Spot("LAS VEGAS", "The Strip", "vegas"),
    200 to Spot("JAPAN", "Mount Fuji", "japan"),
    1000 to Spot("SINGAPORE", "Marina Bay Sands", "singapore"),
    5000 to Spot("PARIS", "Eiffel Tower", "paris"),
    10000 to Spot("DUBAI", "Burj Khalifa", "dubai"),
    100000 to Spot("ITALY", "Colosseum", "italy"),
    1000000 to Spot("PHILIPPINES", "Monte Maria", "philippines"),
)

/** The photo of a bet's place. */
@Composable
private fun SpotPhoto(file: String, modifier: Modifier, radius: Float = 14f) {
    val ctx = LocalContext.current
    val bmp = remember(file) {
        try { ctx.assets.open("spots/$file.jpg").use { android.graphics.BitmapFactory.decodeStream(it) }?.asImageBitmap() } catch (_: Exception) { null }
    }
    Box(modifier.clip(RoundedCornerShape(radius.dp)).background(Color(0xFF0B1B3A))) {
        if (bmp != null) androidx.compose.foundation.Image(bmp, null, Modifier.fillMaxSize(), contentScale = androidx.compose.ui.layout.ContentScale.Crop)
    }
}

@Composable
private fun PickTile(x: Float, name: String, persona: Persona?, selected: Boolean, focusRequester: FocusRequester? = null, onPick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val lift by animateFloatAsState(if (focused) 1f else 0f, tween(180, easing = FastOutSlowInEasing), label = "tile")
    val shape = RoundedCornerShape(16.dp)
    Box(
        at(x, 730f - 8f * lift, 120f, 190f)
            .graphicsLayer { scaleX = 1f + 0.05f * lift; scaleY = 1f + 0.05f * lift }
            .clip(shape).background(if (selected) BetPickFill else Color(0xFF1A0710))
            .border(if (focused) 6.dp else 3.dp, if (focused) Color.White else Gold, shape)
            .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onPick() },
    ) {
        Box(at(18f, 20f, 84f, 84f).clip(CircleShape).background(Color(0xFF2A2A2A)), contentAlignment = Alignment.Center) {
            if (persona != null) Portrait(persona, Modifier.fillMaxSize())   // the character's own avatar
            else Txt("?", 36f, Cream, FontWeight.Black, center = true)
        }
        Txt(name, 24f, Gold, FontWeight.Black, center = true, modifier = at(0f, 118f, 120f))
        if (selected) CheckBadge(at(82f, 6f, 32f, 32f))
    }
}

@Composable
private fun CheckBadge(modifier: Modifier) {
    Box(modifier.clip(CircleShape).background(Gold), contentAlignment = Alignment.Center) {
        Txt("✓", 20f, Ink, FontWeight.Black, center = true)
    }
}

@Composable
private fun PlayButton(focusRequester: FocusRequester, onPlay: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(34.dp)
    Box(
        at(800f, 988f, 320f, 68f)
            .shadow(18.dp, shape, ambientColor = Gold, spotColor = Gold)
            .clip(shape).background(Brush.verticalGradient(listOf(Color(0xFFFFE08A), Gold, Color(0xFFD79D2C))))
            .border(if (focused) 6.dp else 0.dp, if (focused) Color.White else Color.Transparent, shape)
            .focusRequester(focusRequester)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onPlay() },
        contentAlignment = Alignment.Center,
    ) { Txt("PLAY", 34f, Ink, FontWeight.Black, center = true) }
}

private fun betMoney(n: Int): String = String.format(java.util.Locale.US, "%,d", n)
