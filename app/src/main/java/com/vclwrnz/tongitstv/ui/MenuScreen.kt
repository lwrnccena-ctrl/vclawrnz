package com.vclwrnz.tongitstv.ui

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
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

/** Main page: pick Classic or Joker Saga. D-pad left/right moves between the two, OK starts, Back exits the app. */
@Composable
fun MenuScreen(balance: Int, onPick: (GameMode) -> Unit) {
    val first = remember { FocusRequester() }
    val ctx = LocalContext.current
    var voiceOn by remember { mutableStateOf(Speech.enabled) }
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

            Txt("LWRNZ CASINO", 36f, Gold, FontWeight.Black, spacing = 8f, center = true, modifier = at(0f, 20f, 1920f))
            Txt("TONGITS", 110f, Cream, FontWeight.Black, spacing = 14f, center = true, modifier = at(0f, 172f, 1920f))
            Txt("CHOOSE YOUR GAME", 30f, Gold, FontWeight.Bold, spacing = 6f, center = true, modifier = at(0f, 330f, 1920f))
            Txt("BALANCE  ${betMoney(balance)}", 40f, Gold, FontWeight.Black, spacing = 4f, center = true, modifier = at(0f, 76f, 1920f))

            ModeCard(
                x = 230f, mode = GameMode.CLASSIC,
                tagline = "THE TRADITIONAL GAME",
                lines = listOf("52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"),
                focusRequester = first, onPick = onPick,
            ) {
                // A little fan of cards.
                val fan = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS), Card(Rank.QUEEN, Suit.CLUBS))
                fan.forEachIndexed { i, c ->
                    Box(Modifier.offset((95 + i * 70).dp, (22 + (if (i == 1) -8 else 4)).dp).size(110.dp, 154.dp).rotate((i - 1) * 9f)) {
                        CardFace(c, 110f, false, false)
                    }
                }
            }
            ModeCard(
                x = 1010f, mode = GameMode.JOKER_SAGA,
                tagline = "TWO JOKERS JOIN THE DECK",
                lines = listOf("54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"),
                focusRequester = null, onPick = onPick,
            ) {
                val jokers = listOf(Card(Rank.JOKER, Suit.SPADES), Card(Rank.JOKER, Suit.HEARTS))
                jokers.forEachIndexed { i, c ->
                    Box(Modifier.offset((135 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp).size(110.dp, 154.dp).rotate(if (i == 0) -8f else 8f)) {
                        CardFace(c, 110f, false, false)
                    }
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
    Box(
        at(1450f, 34f, 410f, 72f)
            .clip(shape).background(if (on) Gold else Color(0xFF1A0710))
            .border(if (focused) 6.dp else 3.dp, if (focused) Color.White else Gold, shape)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onToggle() },
        contentAlignment = Alignment.Center,
    ) { Txt(if (on) "SPEECH: ON" else "SPEECH: OFF", 32f, if (on) Ink else Gold, FontWeight.Black, center = true) }
}

@Composable
private fun ModeCard(
    x: Float, mode: GameMode, tagline: String, lines: List<String>,
    focusRequester: FocusRequester?, onPick: (GameMode) -> Unit, art: @Composable () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val lift by animateFloatAsState(if (focused) 1f else 0f, tween(180, easing = FastOutSlowInEasing), label = "lift")
    val shape = RoundedCornerShape(22.dp)
    Box(
        at(x, 420f - 14f * lift, 680f, 520f)
            .graphicsLayer { scaleX = 1f + 0.05f * lift; scaleY = 1f + 0.05f * lift }
            .clip(shape).background(Color(0xFF1A0710))
            .border(if (focused) 8.dp else 4.dp, if (focused) Color.White else Gold, shape)
            .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onPick(mode) },
    ) {
        Box(at(0f, 20f, 680f, 200f)) { art() }
        Txt(mode.title, 64f, Gold, FontWeight.Black, spacing = 4f, center = true, modifier = at(0f, 250f, 680f))
        Txt(tagline, 26f, Cream, FontWeight.Bold, spacing = 3f, center = true, modifier = at(0f, 336f, 680f))
        lines.forEachIndexed { i, l ->
            Txt(l, 27f, Cream, FontWeight.Medium, center = true, modifier = at(30f, 398f + i * 44f, 620f))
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
    fun toggle(name: String) {
        when {
            name in opponents -> opponents.remove(name)
            isHardBet(chosen) && name !in HARD_NAMES -> say("Only the casino regulars sit at the ${betMoney(chosen)} bet")
            opponents.size < 2 -> opponents.add(name)
            else -> say("Only 2 opponents can sit down")
        }
    }
    val firstTile = remember { FocusRequester() }
    val playButton = remember { FocusRequester() }
    // As soon as two opponents are chosen, move the focus to PLAY.
    LaunchedEffect(opponents.size) {
        if (opponents.size == 2) repeat(10) { try { playButton.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }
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
                    x = 20f + i * 316f, amount = amount, need = need, locked = balance < need, selected = amount == chosen,
                    hard = isHardBet(amount),
                ) {
                    if (balance >= need) {
                        chosen = amount
                        if (isHardBet(amount)) opponents.removeAll { it !in HARD_NAMES }
                    } else say("Needs a balance of ${betMoney(need)} to play the ${betMoney(amount)} bet")
                }
            }

            Txt("CHOOSE YOUR OPPONENTS", 48f, Cream, FontWeight.Black, spacing = 2f, center = true, modifier = at(0f, 626f, 1920f))
            Txt(
                notice ?: "Pick 2 opponents  ·  ${opponents.size} chosen", 28f,
                if (notice != null) Color(0xFFE57373) else Gold, FontWeight.Bold, center = true, modifier = at(0f, 690f, 1920f),
            )
            ROSTER.forEachIndexed { i, p ->
                PickTile(x = 60f + i * 140f, name = p.name, persona = p, selected = p.name in opponents, focusRequester = if (i == 0) firstTile else null) { toggle(p.name) }
            }
            PickTile(x = 60f + ROSTER.size * 140f, name = "RANDOM", persona = null, selected = false) {
                opponents.clear(); opponents.addAll(randomPair(lastCast, if (isHardBet(chosen)) HARD_NAMES else ROSTER.map { it.name }))
            }

            Txt("D-pad: choose  ·  OK: select  ·  Back: main page", 24f, Cream, FontWeight.Medium, modifier = at(60f, 1018f))
            PlayButton(playButton) {
                if (opponents.size == 2) onPick(opponents.toList(), chosen) else say("Pick 2 opponents first")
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

/** Width of one bet card (six fit across the 1920 screen). */
private const val BET_CARD_W = 300f

/** One bet. Every bet is shown; the ones your balance can't reach are dimmed and say what balance they need. */
@Composable
private fun BetCard(x: Float, amount: Int, need: Int, locked: Boolean, selected: Boolean, hard: Boolean, onPick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(22.dp)
    Box(
        at(x, 316f, BET_CARD_W, 270f)
            .graphicsLayer { alpha = if (locked) 0.45f else 1f }
            .clip(shape).background(if (selected) BetPickFill else Color(0xFF1A0710))
            .border(if (focused) 6.dp else if (selected) 5.dp else 3.dp, if (focused) Color.White else Gold, shape)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onPick() },
    ) {
        Txt(betMoney(amount), 58f, Gold, FontWeight.Black, center = true, modifier = at(0f, 30f, BET_CARD_W))
        Txt("each player, each round", 20f, Cream, FontWeight.Medium, center = true, modifier = at(0f, 120f, BET_CARD_W))
        Txt("Winner takes ${betMoney(amount * 3)}", 22f, Cream, FontWeight.Bold, center = true, modifier = at(0f, 158f, BET_CARD_W))
        if (locked) Txt("LOCKED · needs ${betMoney(need)}", 20f, Color(0xFFE57373), FontWeight.Black, center = true, modifier = at(0f, 208f, BET_CARD_W))
        else if (selected) Txt("SELECTED", 22f, Gold, FontWeight.Black, center = true, modifier = at(0f, 208f, BET_CARD_W))
        if (hard) Txt("HARD", 20f, Color(0xFFE57373), FontWeight.Black, modifier = at(14f, 12f, 120f))
        if (selected && !locked) CheckBadge(at(BET_CARD_W - 44f, 10f, 34f, 34f))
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
