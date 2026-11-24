package com.vclwrnz.tongitstv.ui

import androidx.compose.animation.core.FastOutSlowInEasing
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
    val opponents = remember { mutableStateListOf<String>() }   // starts with nobody chosen
    var chosen by remember { mutableStateOf(stake) }              // the bet: the highest one your balance allows, until you pick another
    var notice by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(notice) { if (notice != null) { delay(1800); notice = null } }
    fun say(msg: String) { notice = msg }
    val firstTile = remember { FocusRequester() }
    val playButton = remember { FocusRequester() }
    LaunchedEffect(Unit) {
        repeat(10) { try { firstTile.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }
    BoxWithConstraints(Modifier.fillMaxSize().background(Color(0xFF080506))) {
        val scale = minOf(maxWidth.value / 1920f, maxHeight.value / 1080f)
        Box(
            Modifier.align(Alignment.Center).requiredSize(1920.dp, 1080.dp)
                .graphicsLayer { scaleX = scale; scaleY = scale }
        ) {
            // Same bands as the main page.
            Box(at(0f, 0f, 1920f, 1080f).background(Brush.radialGradient(listOf(Color(0xFF16452D), Color(0xFF07140D)))))
            Box(at(0f, 120f, 1920f, 180f).background(Brush.radialGradient(listOf(Color(0xFFFF2F7E), Color(0xFFB0124F), Color(0xFF5A0820)))))
            Box(at(0f, 0f, 1920f, 120f).background(Color(0xFF14080D)))
            Box(at(0f, 960f, 1920f, 120f).background(Color(0xFF12060A)))
            WideSides(listOf(
                Triple(0f, 1080f, Color(0xFF07140D)),
                Triple(120f, 180f, Color(0xFF5A0820)),
                Triple(0f, 120f, Color(0xFF14080D)),
                Triple(960f, 120f, Color(0xFF12060A)),
            ))

            Txt("LWRNZ CASINO", 40f, Gold, FontWeight.Black, spacing = 6f, center = true, modifier = at(0f, 36f, 1920f))
            Txt("YOUR BET", 70f, Cream, FontWeight.Black, spacing = 4f, center = true, modifier = at(0f, 128f, 1920f))
            Txt("${mode.title}   ·   Your balance ${betMoney(balance)}", 28f, Gold, FontWeight.Bold, spacing = 3f, center = true, modifier = at(0f, 240f, 1920f))

            STAKE_TIERS.forEachIndexed { i, (need, amount) ->
                BetCard(
                    x = 20f + i * 268f, amount = amount, need = need, locked = balance < need, selected = amount == chosen,
                    hard = isHardBet(amount), superHard = isSuperHard(amount), focusRequester = if (i == 0) firstTile else null,
                ) {
                    if (balance >= need) {
                        chosen = amount
                        if (isHardBet(amount)) opponents.removeAll { it !in HARD_NAMES }
                    } else say("Needs a balance of ${betMoney(need)} to play the ${betMoney(amount)} bet")
                }
            }

            Txt("D-pad: choose  ·  OK: select  ·  Back: main page", 24f, Cream, FontWeight.Medium, modifier = at(60f, 1018f))
            PlayButton(playButton) {
                onPick(emptyList(), chosen)
            }
        }
    }
}

/** Two opponents from the roster, leaving out the pair who sat down last time when there are enough others. */
private fun randomPair(exclude: List<String>, from: List<String>): List<String> {
    val fresh = from.filter { it !in exclude }.shuffled()
    return if (fresh.size >= 2) fresh.take(2) else from.shuffled().take(2)
}

private val BetPickFill = Color(0xFF3A2A0E)

/** Width of one bet card (seven fit across the 1920 screen). */
private const val BET_CARD_W = 252f

/** One bet. Every bet is shown; the ones your balance can't reach are dimmed and say what balance they need. */
@Composable
private fun BetCard(x: Float, amount: Int, need: Int, locked: Boolean, selected: Boolean, hard: Boolean, superHard: Boolean, focusRequester: FocusRequester? = null, onPick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(22.dp)
    val spot = SPOTS[amount] ?: Spot("", "")
    Box(
        at(x, 316f, BET_CARD_W, 440f)
            .graphicsLayer { alpha = if (locked) 0.45f else 1f }
            .clip(shape).background(if (selected) BetPickFill else Color(0xFF1A0710))
            .border(if (focused) 6.dp else if (selected) 5.dp else 3.dp, if (focused) Color.White else Gold, shape)
            .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onPick() },
    ) {
        Txt(spot.country, 22f, Gold, FontWeight.Black, center = true, modifier = at(0f, 40f, BET_CARD_W))
        Canvas(at(16f, 72f, BET_CARD_W - 32f, 140f)) { drawSpot(amount) }
        Txt(spot.place, 18f, Cream, FontWeight.Medium, center = true, modifier = at(0f, 218f, BET_CARD_W))
        Txt(betMoney(amount), if (amount >= 1000000) 40f else if (amount >= 100000) 46f else 58f, Gold, FontWeight.Black, center = true, modifier = at(0f, 248f, BET_CARD_W))
        Txt("each player, each round", 18f, Cream, FontWeight.Medium, center = true, modifier = at(0f, 326f, BET_CARD_W))
        Txt("Winner takes ${betMoney(amount * 3)}", if (amount >= 100000) 19f else 22f, Cream, FontWeight.Bold, center = true, modifier = at(0f, 352f, BET_CARD_W))
        if (locked) {
            Txt("LOCKED", 20f, Color(0xFFE57373), FontWeight.Black, center = true, modifier = at(0f, 386f, BET_CARD_W))
            Txt("needs ${betMoney(need)}", 20f, Color(0xFFE57373), FontWeight.Black, center = true, modifier = at(0f, 412f, BET_CARD_W))
        } else if (selected) Txt("SELECTED", 22f, Gold, FontWeight.Black, center = true, modifier = at(0f, 386f, BET_CARD_W))
        if (superHard) Txt("SUPER HARDCORE", 16f, Color(0xFFFF4F6E), FontWeight.Black, modifier = at(14f, 14f, 190f))
        else if (hard) Txt("HARD", 20f, Color(0xFFE57373), FontWeight.Black, modifier = at(14f, 12f, 120f))
        if (selected && !locked) CheckBadge(at(BET_CARD_W - 44f, 10f, 34f, 34f))
    }
}

/** The place each bet is played at. */
private data class Spot(val country: String, val place: String)

private val SPOTS = mapOf(
    100 to Spot("LAS VEGAS", "The Strip"),
    200 to Spot("JAPAN", "Mount Fuji"),
    1000 to Spot("SINGAPORE", "Marina Bay Sands"),
    5000 to Spot("PARIS", "Eiffel Tower"),
    10000 to Spot("DUBAI", "Burj Khalifa"),
    100000 to Spot("ITALY", "Colosseum"),
    1000000 to Spot("PHILIPPINES", "Chocolate Hills"),
)

/** A small postcard of each bet's place, drawn in code with plain shapes. */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawSpot(amount: Int) {
    val w = size.width
    val h = size.height
    val r = androidx.compose.ui.geometry.CornerRadius(14f)
    fun path(vararg pts: Pair<Float, Float>): androidx.compose.ui.graphics.Path =
        androidx.compose.ui.graphics.Path().apply {
            moveTo(pts[0].first * w, pts[0].second * h)
            for (i in 1 until pts.size) lineTo(pts[i].first * w, pts[i].second * h)
            close()
        }
    when (amount) {
        100 -> {   // Las Vegas: a neon marquee on a night sky
            drawRoundRect(Color(0xFF0B1B3A), Offset.Zero, size, r)
            drawRoundRect(Color(0xFFFF2F7E), Offset(w * .14f, h * .2f), Size(w * .72f, h * .44f), androidx.compose.ui.geometry.CornerRadius(12f), style = Stroke(6f))
            for (i in 0..6) drawCircle(Color(0xFFFFD84D), 5f, Offset(w * (.2f + i * .1f), h * .14f))
            drawRect(Color(0xFF2A2F4A), Offset(0f, h * .8f), Size(w, h * .2f))
        }
        200 -> {   // Japan: Mount Fuji under a red sun
            drawRoundRect(Color(0xFFFCE7EC), Offset.Zero, size, r)
            drawCircle(Color(0xFFD9342B), h * .17f, Offset(w * .72f, h * .32f))
            drawPath(path(.08f to .9f, .5f to .24f, .92f to .9f), Color(0xFF4B6584))
            drawPath(path(.38f to .4f, .5f to .24f, .62f to .4f), Color.White)
        }
        1000 -> {  // Singapore: Marina Bay Sands, three towers and the sky deck
            drawRoundRect(Color(0xFF1B2A4E), Offset.Zero, size, r)
            for (i in 0..2) drawRect(Color(0xFF8FA3BF), Offset(w * (.14f + i * .26f), h * .36f), Size(w * .18f, h * .48f))
            drawRoundRect(Color(0xFFC9D6E8), Offset(w * .1f, h * .26f), Size(w * .8f, h * .1f), androidx.compose.ui.geometry.CornerRadius(8f))
            drawRect(Color(0xFF1E4E79), Offset(0f, h * .84f), Size(w, h * .16f))
        }
        5000 -> {  // Paris: the Eiffel Tower at dusk
            drawRoundRect(Color(0xFF2A3C66), Offset.Zero, size, r)
            drawPath(path(.5f to .06f, .6f to .3f, .72f to .92f, .28f to .92f, .4f to .3f), Color(0xFFC9A227))
            drawRect(Color(0xFF2A3C66), Offset(w * .36f, h * .56f), Size(w * .28f, h * .04f))
        }
        10000 -> { // Dubai: Burj Khalifa in the desert
            drawRoundRect(Color(0xFFE8B86A), Offset.Zero, size, r)
            drawPath(path(.44f to .95f, .47f to .22f, .5f to .04f, .53f to .22f, .56f to .95f), Color(0xFFA9C4D9))
            drawRect(Color(0xFFC08A3E), Offset(0f, h * .9f), Size(w, h * .1f))
        }
        100000 -> { // Italy: the Colosseum arches
            drawRoundRect(Color(0xFFF2C078), Offset.Zero, size, r)
            drawRoundRect(Color(0xFFC8A27A), Offset(w * .08f, h * .26f), Size(w * .84f, h * .66f), androidx.compose.ui.geometry.CornerRadius(10f))
            for (i in 0..4) drawRoundRect(Color(0xFF4A2C1A), Offset(w * (.14f + i * .16f), h * .46f), Size(w * .1f, h * .3f), androidx.compose.ui.geometry.CornerRadius(w * .05f))
        }
        else -> {  // Philippines: the Chocolate Hills
            drawRoundRect(Color(0xFF8ED1F5), Offset.Zero, size, r)
            for ((cx, rad) in listOf(.24f to .24f, .5f to .3f, .76f to .22f)) drawCircle(Color(0xFF4E9A3A), h * rad, Offset(w * cx, h * .92f))
            drawRect(Color(0xFF3F8130), Offset(0f, h * .9f), Size(w, h * .1f))
        }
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
    val shape = RoundedCornerShape(16.dp)
    Box(
        at(810f, 990f, 300f, 64f)
            .clip(shape).background(Gold)
            .border(if (focused) 6.dp else 0.dp, if (focused) Color.White else Color.Transparent, shape)
            .focusRequester(focusRequester)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onPlay() },
        contentAlignment = Alignment.Center,
    ) { Txt("PLAY", 34f, Ink, FontWeight.Black, center = true) }
}

private fun betMoney(n: Int): String = String.format(java.util.Locale.US, "%,d", n)
