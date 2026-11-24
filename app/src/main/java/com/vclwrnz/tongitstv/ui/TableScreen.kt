package com.vclwrnz.tongitstv.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import androidx.lifecycle.viewmodel.compose.viewModel
import com.vclwrnz.tongitstv.audio.SoundFx
import com.vclwrnz.tongitstv.game.*
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

internal val Gold = Color(0xFFF2C14E)
internal val Cream = Color(0xFFF6EBCB)
internal val Ink = Color(0xFF1B1B1B)

/** Everything is laid out in a 1920x1080 design space and scaled to fit the TV. */
@Composable
fun TableScreen(vm: TableViewModel = viewModel(), onQuit: () -> Unit = {}) {
    val s = vm.state
    BackHandler(enabled = true) { onQuit() }
    BackHandler(enabled = s.showDumped) { s.showDumped = false }
    BackHandler(enabled = s.viewing) { s.viewing = false }
    BackHandler(enabled = s.showDeck) { s.showDeck = false }
    BackHandler(enabled = s.sapawChoice != null) { s.sapawChoice = null }
    BoxWithConstraints(Modifier.fillMaxSize().background(Color(0xFF080506))) {
        val scale = minOf(maxWidth.value / 1920f, maxHeight.value / 1080f)
        Box(
            Modifier.align(Alignment.Center).requiredSize(1920.dp, 1080.dp)
                .graphicsLayer { scaleX = scale; scaleY = scale }
        ) {
            // While any overlay is open, nothing underneath can take D-pad focus.
            val locked = s.result != null || s.challenge != null || s.coverStake > 0 || s.showDumped || s.sapawChoice != null || s.viewing || s.showDeck || s.countingCards
            Box(Modifier.fillMaxSize().focusProperties { canFocus = !locked }) {
                Backdrop(s, vm.mode)
                Hud(vm, onQuit)
                val slots = s.slots()
                val chow = s.chowCards()   // hand cards that can take the top discard

                // On your turn (and after each move) D-pad focus goes to your leftmost hand card.
                val handCards = s.handOf(s.human).map { it.card }
                // D-pad focus starts on the card you just drew or took; otherwise on your leftmost card.
                val target = handCards.lastOrNull { it in s.fresh } ?: handCards.minWithOrNull(
                    compareBy<Card>({ slots[it]?.x ?: 9999f }, { -(slots[it]?.z ?: 0f) })
                )
                val requesters = remember { HashMap<Card, FocusRequester>() }
                fun reqOf(c: Card) = requesters.getOrPut(c) { FocusRequester() }
                val myTurn = s.turn == s.human && s.result == null && s.challenge == null && s.revealed && !s.showDumped && s.sapawChoice == null
                LaunchedEffect(myTurn, s.phase, handCards.size, target) {
                    if (myTurn && target != null) {
                        repeat(10) {
                            try { reqOf(target).requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) }
                        }
                    }
                }

                /**
                 * D-pad on your hand moves between CARDS only (focus can never jump to a button or the deck):
                 * LEFT / RIGHT step along the row in display order, so from the last combo card one RIGHT press reaches the first
                 * two-card pair (and LEFT comes back); UP / DOWN switch between the top row (combos + pairs) and the bottom row.
                 */
                fun moveFocus(from: Card, dir: Key) {
                    val rows = handCards.filter { slots[it] != null }.groupBy { slots[it]!!.y }.toSortedMap()   // top row first
                    val fromSlot = slots[from] ?: return
                    val row = (rows[fromSlot.y] ?: return).sortedWith(compareBy({ slots[it]!!.x }, { slots[it]!!.z }))
                    val next: Card? = when (dir) {
                        Key.DirectionLeft -> row.getOrNull(row.indexOf(from) - 1)
                        Key.DirectionRight -> row.getOrNull(row.indexOf(from) + 1)
                        else -> {
                            val ys = rows.keys.toList()
                            val other = ys.getOrNull(ys.indexOf(fromSlot.y) + if (dir == Key.DirectionUp) -1 else 1)
                            other?.let { y -> rows[y]!!.minByOrNull { kotlin.math.abs(slots[it]!!.x - fromSlot.x) } }
                        }
                    }
                    if (next != null) try { reqOf(next).requestFocus() } catch (_: Exception) {}
                }
                val handKeys: (Card) -> (androidx.compose.ui.input.key.KeyEvent) -> Boolean = { card ->
                    { e ->
                        val dir = e.key
                        if (dir == Key.DirectionLeft || dir == Key.DirectionRight || dir == Key.DirectionUp || dir == Key.DirectionDown) {
                            if (e.type == KeyEventType.KeyDown) moveFocus(card, dir)
                            true   // always handled, so focus never leaves the cards
                        } else false
                    }
                }

                for (sp in s.sprites.values.toList()) key(sp.card) {
                    val slot = slots[sp.card]
                    if (slot != null) {
                        val click: (() -> Unit)? = if (sp.zone == Zone.InHand(s.human)) ({ vm.toggle(sp.card) }) else null
                        val standsAs = (sp.zone as? Zone.InMeld)?.let { z -> s.melds.getOrNull(z.p)?.getOrNull(z.i)?.stands?.get(sp.card) }
                        SpriteCard(sp, slot, sp.card in s.selected, click, if (click != null) reqOf(sp.card) else null, sp.card in chow, standsAs, if (click != null) handKeys(sp.card) else null)
                    }
                }
            }
            for (f in s.fx.toList()) key(f.id) { FxView(f, s) }
            Banner(s)
            for (b in s.chipFlights.toList()) key(b.id) { ChipFlight(s, b) }
            DumpedOverlay(s)
            ChallengeOverlay(vm)
            CoverOverlay(vm)
            SapawChooser(vm)
            ResultOverlay(vm)
            ViewBar(vm)
            DeckOverlay(s)
            CountingCardsOverlay(s)
        }
    }
}

// ---------------------------------------------------------------- helpers

private fun fmt(n: Int): String = String.format(java.util.Locale.US, "%,d", n)

/**
 * Places an element at (x, y) in the 1920x1080 design space with an exact size, in ONE layout node.
 *
 * The size is measured as fixed constraints, so it is NOT clamped to the parent's maximum. A plain width()/size() is
 * clamped to the 1920dp design box, which cut the full-width bands (4720dp wide, starting at -1400) off at 1920dp.
 * The element is an equatable ModifierNodeElement, so an unchanged at() causes no re-measure on recomposition.
 * With only a width, the height stays whatever the parent allows; with neither, it only offsets.
 */
internal fun at(x: Float, y: Float, w: Float? = null, h: Float? = null): Modifier = AtElement(x, y, w, h)

private data class AtElement(val x: Float, val y: Float, val w: Float?, val h: Float?) : ModifierNodeElement<AtNode>() {
    override fun create() = AtNode(x, y, w, h)
    override fun update(node: AtNode) { node.x = x; node.y = y; node.w = w; node.h = h }
}

private class AtNode(var x: Float, var y: Float, var w: Float?, var h: Float?) : Modifier.Node(), LayoutModifierNode {
    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        val cw = w?.dp?.roundToPx()
        val ch = h?.dp?.roundToPx()
        val placeable = measurable.measure(
            Constraints(
                minWidth = cw ?: constraints.minWidth, maxWidth = cw ?: constraints.maxWidth,
                minHeight = ch ?: constraints.minHeight, maxHeight = ch ?: constraints.maxHeight,
            )
        )
        val px = x.dp.roundToPx()
        val py = y.dp.roundToPx()
        return layout(constraints.constrainWidth(placeable.width), constraints.constrainHeight(placeable.height)) {
            placeable.placeRelative(px, py)
        }
    }
}

@Composable
internal fun Txt(
    text: String, size: Float, color: Color = Cream, weight: FontWeight = FontWeight.Bold,
    serif: Boolean = false, spacing: Float = 0f, center: Boolean = false, modifier: Modifier = Modifier,
) {
    BasicText(
        text, modifier,
        style = TextStyle(
            color = color, fontSize = size.sp, fontWeight = weight,
            fontFamily = if (serif) FontFamily.Serif else FontFamily.Default,
            letterSpacing = spacing.sp, textAlign = if (center) TextAlign.Center else TextAlign.Start,
        ),
    )
}

@Composable
private fun TvButton(
    label: String, modifier: Modifier, enabled: Boolean = true, active: Boolean = false,
    fontSp: Float = 24f, focusable: Boolean = true, bg: Color? = null, rim: Color? = null, onClick: () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(14.dp)
    Box(
        modifier.then(if (enabled) Modifier else Modifier.alpha(0.4f))   // no alpha layer at all while enabled
            .slab(14.dp, if (active) Color(0xFF8A6418) else Color(0xFF111111), 6.dp).clip(shape)
            .background(if (active) Gold else (bg ?: Color(0xFF2A2A2A))).raised(shape)
            .border(if (focused) 5.dp else 3.dp, if (focused) Color.White else (rim ?: Color(0xFF7A6A3A)), shape)
            .then(if (focusable) Modifier else Modifier.focusProperties { canFocus = false })
            .onFocusChanged { focused = it.isFocused }
            .clickable(enabled = enabled) { SoundFx.click(); onClick() },
        contentAlignment = Alignment.Center,
    ) { Txt(label, fontSp, if (active) Ink else Cream, FontWeight.Black) }
}

/**
 * Frosted-glass look WITHOUT a real blur (blur is far too heavy for TV GPUs): a translucent tinted fill,
 * a soft white sheen fading downward and a thin light rim. Only plain draw calls, no offscreen layers.
 */
private val SheenFill = Brush.verticalGradient(listOf(Color(0x33FFFFFF), Color(0x0DFFFFFF)))
private val SheenRim = Brush.verticalGradient(listOf(Color(0x99FFFFFF), Color(0x22FFFFFF)))
internal fun Modifier.frosted(shape: androidx.compose.ui.graphics.Shape, tint: Color = Color(0x99150A24)): Modifier =
    this.background(tint, shape).background(SheenFill, shape).border(1.5.dp, SheenRim, shape)

/**
 * A raised slab: a soft cast shadow and a darker "side" drawn just below the element, so it looks like a thick piece
 * standing on the table. Two plain rectangles per element, no blur and no offscreen layer. Apply BEFORE clip/background.
 */
internal fun Modifier.slab(corner: Dp, edge: Color, depth: Dp = 6.dp): Modifier = this.drawBehind {
    val r = CornerRadius(corner.toPx().coerceAtMost(size.minDimension / 2f))
    val d = depth.toPx()
    drawRoundRect(Color(0x59000000), Offset(d * 0.6f, d * 1.8f), size, r)   // cast shadow
    drawRoundRect(edge, Offset(0f, d), size, r)                              // the slab's side
}

/** Glossy top and bevelled rim: lit from above, shaded below. One gradient fill and one gradient border. */
internal fun Modifier.raised(shape: androidx.compose.ui.graphics.Shape): Modifier =
    this.background(Brush.verticalGradient(listOf(Color(0x38FFFFFF), Color(0x00FFFFFF), Color(0x40000000))), shape)
        .border(1.5.dp, Brush.verticalGradient(listOf(Color(0x99FFFFFF), Color(0x11FFFFFF), Color(0x66000000))), shape)

/**
 * A soft drop shadow for cards built from three stacked, growing translucent rounded rectangles. It looks like an
 * elevation shadow but is three plain draw calls: Modifier.shadow() makes the GPU render a real blurred shadow per card,
 * which is slow on TV chips with a full table of cards. Apply BEFORE clip.
 */
internal fun Modifier.softShadow(corner: Dp, lift: Dp = 3.dp): Modifier = this.drawBehind {
    val dy = lift.toPx()
    val c = corner.toPx()
    for (i in 0 until 3) {
        val g = (4f - i * 1.5f).dp.toPx()   // grows 1, 2.5, 4 dp outward, darkest in the middle
        drawRoundRect(
            Color.Black.copy(alpha = 0.07f + 0.05f * i),
            Offset(-g, dy - g), Size(size.width + 2f * g, size.height + 2f * g), CornerRadius(c + g),
        )
    }
}

// ---------------------------------------------------------------- table

private val Bronze = Color(0xFF8A5A2B)
private val TableEdge = Color(0xFF4A1A28)
internal val Wine = Color(0xFF12071D)

/** Dark ornate frame: a bronze outer line with a thin gold line inside. */
@Composable
private fun Frame(x: Float, y: Float, w: Float, h: Float, content: @Composable BoxScope.() -> Unit = {}) {
    val shape = RoundedCornerShape(12.dp)
    Box(
        at(x, y, w, h).slab(12.dp, Color(0xFF2A1708), 8.dp).frosted(shape, Color(0xAA150A10)).raised(shape).border(3.dp, Bronze.copy(alpha = 0.85f), shape).padding(5.dp)
            .border(2.dp, Gold.copy(alpha = 0.8f), RoundedCornerShape(9.dp)),
        content = content,
    )
}

/**
 * A small tileable weave texture, painted once into a bitmap (no image file) and repeated over the felt, the velvet and the bars.
 * It is one textured fill per panel, with no blur and no offscreen layers, so even a weak TV GPU handles it.
 */
private val WeaveBitmap: ImageBitmap by lazy {
    val n = 128
    val px = IntArray(n * n)
    val rnd = java.util.Random(7)
    for (y in 0 until n) for (x in 0 until n) {
        val weave = if ((((x shr 1) + (y shr 1)) and 1) == 0) 5f else -5f          // fine criss-cross threads
        val v = weave + (rnd.nextGaussian() * 9.0).toFloat()                        // fibres
        val a = kotlin.math.min(34f, kotlin.math.abs(v) * 1.6f).toInt()
        px[y * n + x] = if (v > 0) android.graphics.Color.argb(a, 255, 255, 255) else android.graphics.Color.argb(a, 0, 0, 0)
    }
    android.graphics.Bitmap.createBitmap(px, n, n, android.graphics.Bitmap.Config.ARGB_8888).asImageBitmap()
}
private val WeaveTexture: Brush by lazy { ShaderBrush(ImageShader(WeaveBitmap, TileMode.Repeated, TileMode.Repeated)) }

/**
 * The whole static table in ONE cached draw pass: opponents' bar, the red lane, the green felt with its weave and black
 * stitches, your bar, the edge lines, the light falling off the table edges and the wooden rail above your bar.
 * The red lane and the green felt are ONE table, so the light only shades the outer edges (under the opponents' bar and
 * above the rail). It spans past both sides of the 1920 design; popups hide the outer parts (the overlay clip).
 *
 * Brushes and the stitch path are built once per size (drawWithCache), and this composable only takes [overlay], so it is
 * skipped on every other state change. It replaces about 35 separate boxes, several of them alpha layers.
 */
@Composable
private fun StaticBackdrop(overlay: Boolean) {
    Box(
        at(-1400f, 0f, 4720f, 1080f).drawWithCache {
            val k = size.width / 4720f
            fun px(v: Float) = (v + 1400f) * k
            fun py(v: Float) = v * k
            val w = size.width
            val lane = Brush.verticalGradient(
                0f to Color(0xFF2A0508), 0.30f to Color(0xFF6E0B15), 0.59f to Color(0xFFD2171F), 0.88f to Color(0xFF6E0B15), 1f to Color(0xFF2A0508),
                startY = py(230f), endY = py(590f),
            )
            val felt = Brush.verticalGradient(listOf(Color(0xFF123D28), Color(0xFF0C2A1B)), startY = py(590f), endY = py(975f))
            val topShade = Brush.verticalGradient(listOf(Color(0x80000000), Color.Transparent), startY = py(230f), endY = py(290f))
            val bottomShade = Brush.verticalGradient(listOf(Color.Transparent, Color(0x80000000)), startY = py(915f), endY = py(975f))
            // Straight black stitches in two rows just inside the top and bottom edges of the felt.
            val stitches = Path().apply {
                var x = 24f
                while (x < 1900f) {
                    for (y in floatArrayOf(610f, 952f)) {
                        moveTo(px(x - 6f), py(y)); lineTo(px(x + 6f), py(y))
                    }
                    x += 26f
                }
            }
            onDrawBehind {
                val left = if (overlay) px(0f) else 0f
                val right = if (overlay) px(1920f) else w
                clipRect(left, 0f, right, size.height) {
                    drawRect(Color(0xFF14080D), Offset(0f, 0f), Size(w, py(230f)))
                    drawRect(lane, Offset(0f, py(230f)), Size(w, py(360f)))
                    drawRect(felt, Offset(0f, py(590f)), Size(w, py(385f)))
                    drawRect(WeaveTexture, Offset(0f, 0f), Size(w, py(230f)), alpha = 0.6f)
                    drawRect(WeaveTexture, Offset(0f, py(230f)), Size(w, py(360f)), alpha = 0.8f)
                    drawRect(WeaveTexture, Offset(0f, py(590f)), Size(w, py(385f)))
                    drawPath(stitches, Color.Black, style = Stroke(3f * k))
                    drawRect(Color(0xFF12060A), Offset(0f, py(975f)), Size(w, py(105f)))
                    drawRect(TableEdge, Offset(0f, py(226f)), Size(w, py(4f)))
                    drawRect(TableEdge, Offset(0f, py(588f)), Size(w, py(4f)))
                    // Light falling off the top and bottom edges of the table.
                    drawRect(topShade, Offset(0f, py(230f)), Size(w, py(60f)))
                    drawRect(bottomShade, Offset(0f, py(915f)), Size(w, py(60f)))
                    // Wooden rail above your bar: body, lit top edge, dark bottom edge.
                    drawRect(Color(0xFF3A2012), Offset(0f, py(975f)), Size(w, py(14f)))
                    drawRect(Color(0xFF9A6A3C), Offset(0f, py(975f)), Size(w, py(3f)))
                    drawRect(Color(0xFF24120A), Offset(0f, py(986f)), Size(w, py(3f)))
                }
            }
        }
    )
}

/**
 * Whoever's turn it is gets a steady rectangle: blue for opponents, yellow for you. The three fade values are States
 * read only while drawing, so a fade repaints this one canvas and never recomposes anything.
 */
@Composable
private fun TurnGlow(g1: State<Float>, g2: State<Float>, gh: State<Float>, overlay: Boolean) {
    Box(
        at(-1400f, 0f, 4720f, 1080f).drawBehind {
            val k = size.width / 4720f
            fun px(v: Float) = (v + 1400f) * k
            fun py(v: Float) = v * k
            val a1 = g1.value
            val a2 = g2.value
            val ah = gh.value
            val blue = Color(0xFF3B82F6)
            if (a1 > 0.004f) {
                drawRect(Color(0x553B82F6), Offset(px(0f), 0f), Size(960f * k, py(226f)), alpha = a1)
                drawRect(blue, Offset(px(8f), py(8f)), Size(944f * k, 210f * k), alpha = a1, style = Stroke(8f * k))
            }
            if (a2 > 0.004f) {
                drawRect(Color(0x553B82F6), Offset(px(960f), 0f), Size(960f * k, py(226f)), alpha = a2)
                drawRect(blue, Offset(px(968f), py(8f)), Size(944f * k, 210f * k), alpha = a2, style = Stroke(8f * k))
            }
            if (ah > 0.004f) {
                val left = if (overlay) px(0f) else 0f
                val right = if (overlay) px(1920f) else size.width
                clipRect(left, 0f, right, size.height) {
                    drawRect(Color(0x44FFD84D), Offset(0f, py(590f)), Size(size.width, py(385f)), alpha = ah)
                }
                drawRect(Color(0xFFFFD84D), Offset(px(10f), py(598f)), Size(1900f * k, 369f * k), alpha = ah, style = Stroke(8f * k))
            }
        }
    )
}

@Composable
private fun Backdrop(s: TableState, mode: GameMode?) {
    // On a screen wider than 16:9 the design is letterboxed. StaticBackdrop continues each band past both sides of the
    // 1920-wide design, so the bars take the same colours: nothing is stretched or cropped, and on 16:9 they sit off-screen.
    // Popups hide the outer parts, so the bars go black behind a popup, as before.
    val overlay = s.result != null || s.challenge != null || s.coverStake > 0 || s.showDumped || s.sapawChoice != null || s.viewing || s.showDeck || s.countingCards
    StaticBackdrop(overlay)

    // The casino name, faint, behind your cards.
    Box(at(0f, 640f, 1690f, 120f), contentAlignment = Alignment.Center) {
        Txt("LWRNZ CASINO", 96f, Gold.copy(alpha = 0.08f), FontWeight.Black, serif = true, spacing = 14f)
    }

    val live = s.result == null
    val g1 = animateFloatAsState(if (live && s.turn == 1) 1f else 0f, label = "g1")
    val g2 = animateFloatAsState(if (live && s.turn == 2) 1f else 0f, label = "g2")
    val gh = animateFloatAsState(if (live && s.turn == s.human && s.revealed) 1f else 0f, label = "gh")
    TurnGlow(g1, g2, gh, overlay)

    Avatar(s, 1, 100f, true, g1)
    Avatar(s, 2, 1710f, false, g2)
    Bubble(s, 1, 540f, true)
    Bubble(s, 2, 1145f, false)
    Shield(s, mode)

    if (!s.viewing) PotPanel(s)   // in the table view the same panel is drawn above the cards (ViewBar)
}

/** The parts of the pot panel that never change: the frame, the chip pile and the title. */
@Composable
private fun PotChrome() {
    Frame(1360f, 385f, 470f, 120f)
    Box(at(1484f, 440f)) { ChipIcon(34.dp) }
    Box(at(1508f, 450f)) { ChipIcon(34.dp) }
    Box(at(1494f, 420f)) { ChipIcon(34.dp) }
    Txt("HITTER’S POT", 26f, Cream, FontWeight.Black, serif = true, center = true, modifier = at(1560f, 396f, 260f))
}

/** Hitter's Pot (two hits) and the Bet (winner takes it every round) are two separate pots. */
@Composable
internal fun PotPanel(s: TableState) {
    val hasHitter = s.hits > 0 && s.hitter >= 0
    PotChrome()
    Box(at(1376f, 400f, 92f, 90f).background(Color(0xFF050205)).border(4.dp, Color(0xFF2EC25E))) {
        if (hasHitter) Portrait(s.cast[s.hitter], Modifier.fillMaxSize().padding(4.dp))
    }
    Row(at(1560f, 440f, 260f, 52f), Arrangement.End, Alignment.CenterVertically) {
        ChipIcon(30.dp)
        Spacer(Modifier.width(10.dp))
        Txt("${s.pot}", 44f, Gold, FontWeight.Black)
    }
    Txt("Hits: ${s.hits}", 18f, Color(0xFFCDB8E8), FontWeight.Medium, modifier = at(1680f, 430f))

    val bar = RoundedCornerShape(10.dp)
    Row(
        at(1360f, 515f, 470f, 56f).frosted(bar, Color(0xAA150A10)).border(3.dp, Bronze.copy(alpha = 0.85f), bar).padding(horizontal = 25.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Txt("BET", 24f, Gold, FontWeight.Black, serif = true)
        Spacer(Modifier.weight(1f))
        ChipIcon(28.dp)
        Spacer(Modifier.width(10.dp))
        Txt("${s.bet}", 38f, Cream, FontWeight.Black)
    }
    Txt(
        if (hasHitter) "${s.names[s.hitter]}: 1 hit - the next one takes the Hitter’s Pot" else "2 hits in a row takes the Hitter’s Pot",
        18f, Cream, FontWeight.Medium, center = true, modifier = at(1360f, 578f, 470f),
    )
}

/** The round badge at the top center: a shield with the round number. */
@Composable
private fun Shield(s: TableState, mode: GameMode?) {
    Box(at(780f, 40f, 360f, 210f)) {
        Canvas(Modifier.fillMaxSize()) {
            val k = size.width / 360f
            val outer = Path().apply {
                moveTo(0f, 0f); lineTo(360f * k, 0f); lineTo(360f * k, 110f * k)
                quadraticBezierTo(360f * k, 165f * k, 180f * k, 210f * k)
                quadraticBezierTo(0f, 165f * k, 0f, 110f * k); close()
            }
            translate(8f * k, 10f * k) { drawPath(outer, Color(0x66000000)) }   // cast shadow
            drawPath(outer, Color(0xFF1D1018))
            drawPath(outer, Bronze, style = Stroke(8f * k))
            drawLine(Color(0x55FFFFFF), Offset(14f * k, 4f * k), Offset(346f * k, 4f * k), 3f * k)   // lit top edge
            val inner = Path().apply {
                moveTo(12f * k, 10f * k); lineTo(348f * k, 10f * k); lineTo(348f * k, 108f * k)
                quadraticBezierTo(348f * k, 156f * k, 180f * k, 198f * k)
                quadraticBezierTo(12f * k, 156f * k, 12f * k, 108f * k); close()
            }
            drawPath(inner, Gold, style = Stroke(3f * k))
        }
        Column(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Txt(mode?.title ?: "", 32f, Gold, FontWeight.Black, serif = true, center = true)   // old Times-style serif
            Txt("CARDS ROYALE", 18f, Color(0xFFFFE98A), FontWeight.Black, center = true)
            Spacer(Modifier.height(2.dp))
            Txt("ROUND", 28f, Cream, FontWeight.Black, center = true)
            val numeral = toRoman(s.round)
            Txt(numeral, if (numeral.length >= 5) 44f else 58f, Color(0xFFFF4F6E), FontWeight.Black, center = true)
        }
    }
}

/** Round numbers as Roman numerals: 1 = I, 4 = IV, 14 = XIV, 39 = XXXIX. Past 3999 (no Roman form) it shows digits. */
private fun toRoman(n: Int): String {
    if (n <= 0 || n > 3999) return n.toString()
    val values = intArrayOf(1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1)
    val symbols = arrayOf("M", "CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I")
    val out = StringBuilder()
    var rest = n
    for (i in values.indices) {
        while (rest >= values[i]) { out.append(symbols[i]); rest -= values[i] }
    }
    return out.toString()
}

private val JollyColors = listOf(
    Color(0xFFFF5FA2), Color(0xFFFF9F1C), Color(0xFFFFD93B), Color(0xFF2EC4B6),
    Color(0xFF4CC9F0), Color(0xFF9B5DE5), Color(0xFF7BD74F), Color(0xFFFF6B6B),
)

/**
 * The font for opponent reactions. The font is app/src/main/assets/fonts/interaction.ttf (Mochibop Bold);
 * if that file is missing, a heavy system font is used.
 */
@Composable
internal fun rememberJollyFont(): FontFamily {
    val ctx = androidx.compose.ui.platform.LocalContext.current
    return remember {
        listOf("fonts/interaction.ttf", "fonts/interaction.otf").firstNotNullOfOrNull { path ->
            try { FontFamily(android.graphics.Typeface.createFromAsset(ctx.assets, path)) } catch (_: Exception) { null }
        } ?: FontFamily(android.graphics.Typeface.create("sans-serif-black", android.graphics.Typeface.NORMAL))
    }
}

/** What an opponent says, e.g. "Sapaw! 😈": plain text (no bubble), a random bright color with a white sticker outline, that pops in and fades by itself. */
@Composable
private fun Bubble(s: TableState, p: Int, x: Float, left: Boolean) {
    val m = s.chat[p]
    LaunchedEffect(m) { if (m != null) { delay(2400); if (s.chat[p] == m) s.chat.remove(p) } }
    val font = rememberJollyFont()
    if (m == null) return
    val pop = remember(m) { Animatable(0.4f) }
    LaunchedEffect(m) { pop.animateTo(1f, tween(260, easing = FastOutSlowInEasing)) }
    val fill = remember(m) { JollyColors.random() }   // a different bright color for every line
    fun style(stroke: Boolean) = TextStyle(
        color = if (stroke) Color.White else fill,
        fontSize = 38.sp, fontFamily = font, fontWeight = FontWeight.Normal, letterSpacing = 1.sp,
        textAlign = if (left) TextAlign.Start else TextAlign.End, lineHeight = 38.sp,
        drawStyle = if (stroke) Stroke(width = 14f, join = androidx.compose.ui.graphics.StrokeJoin.Round) else null,
    )
    Box(
        at(x, 30f, 240f, 80f).graphicsLayer { scaleX = pop.value; scaleY = pop.value; alpha = pop.value.coerceIn(0f, 1f); rotationZ = if (left) -3f else 3f },
        contentAlignment = if (left) Alignment.CenterStart else Alignment.CenterEnd,
    ) {
        BasicText(m.first, style = style(true))
        BasicText(m.first, style = style(false))
    }
}

/** An opponent: portrait with their name below, chips beside it (right before the card fan), and Won / Rounds next to the shield. */
@Composable
private fun Avatar(s: TableState, p: Int, x: Float, left: Boolean, glow: State<Float>) {
    val c = s.cast[p]
    Box(at(x - 5f, 67f, 120f, 120f).slab(0.dp, Color(0xFF14233F), 7.dp).border(5.dp, Color(0xFF2D5BD6)))
    // The gold rim thickens while it is this opponent's turn; the thickness is read only while drawing.
    Box(
        at(x, 72f, 110f, 110f).drawWithContent {
            drawContent()
            val bw = (3f + 3f * glow.value).dp.toPx()
            drawRect(Gold, Offset(bw / 2f, bw / 2f), Size(size.width - bw, size.height - bw), style = Stroke(bw))
        }
    ) { Portrait(c, Modifier.fillMaxSize()) }
    Txt(c.name, 30f, Gold, center = true, modifier = at(x - 15f, 190f, 140f))
    if (left) {
        Row(at(232f, 66f, 300f, 44f), verticalAlignment = Alignment.CenterVertically) {
            ChipIcon(30.dp); Spacer(Modifier.width(10.dp)); Txt(fmt(s.oppChips[p]), 32f, Gold)
        }
    } else {
        Row(at(1390f, 66f, 300f, 44f), Arrangement.End, Alignment.CenterVertically) {
            ChipIcon(30.dp); Spacer(Modifier.width(10.dp)); Txt(fmt(s.oppChips[p]), 32f, Gold)
        }
    }
    val won = s.won(p)
    val stats = "Won: ${if (won > 0) "+" else ""}$won   Rounds: ${s.roundsWon[p]}"
    Box(at(if (left) 430f else 1170f, 194f, 320f, 32f), contentAlignment = if (left) Alignment.CenterEnd else Alignment.CenterStart) {
        Txt(stats, 22f, Cream, FontWeight.Medium)
    }
}

/** The parts of the bottom-left and right panels that never change (frames and their fixed labels). */
@Composable
private fun HudChrome() {
    Frame(100f, 650f, 150f, 150f)
    Txt("hold OK = fight", 17f, Color(0xFFE0A030), FontWeight.Medium, center = true, modifier = at(100f, 752f, 150f))
    Frame(1690f, 620f, 140f, 340f)
    Txt("HAND’S", 19f, Cream, center = true, modifier = at(1690f, 636f, 140f))
    Txt("VALUE", 19f, Cream, center = true, modifier = at(1690f, 658f, 140f))
    Txt("SORT · 1", 24f, Cream, center = true, modifier = at(1690f, 786f, 140f))
    Txt("YOU", 24f, Gold, modifier = at(200f, 1040f))
}

@Composable
private fun Hud(vm: TableViewModel, onQuit: () -> Unit) {
    val s = vm.state
    val myTurn = s.turn == s.human && s.result == null && s.challenge == null && s.revealed
    val draw = myTurn && s.phase == Phase.DRAW
    val act = myTurn && s.phase == Phase.ACT
    val mine = s.handOf(s.human).map { it.card }
    val value = remember(mine) { deadwoodPoints(mine) }   // only the cards outside your combos count, whatever the sort

    HudChrome()
    if (!s.viewing) {
        StockPile(s.stockCount, draw, s.dealingNow) { vm.draw() }
        DiscardPile(s)
    }

    // Left: FIGHT only (hold OK also fights). Back quits.
    TvButton("FIGHT", at(115f, 672f, 120f, 68f), draw, fontSp = 30f, focusable = false, bg = Color(0xFF2A1A08), rim = Color(0xFFE0A030)) { vm.fight() }
    // Your own Won / Rounds, same format as the opponents' line.
    val myWon = s.won(s.human)
    Txt("Won: ${if (myWon > 0) "+" else ""}$myWon  Rounds: ${s.roundsWon[s.human]}", 20f, Cream, FontWeight.Medium, center = true, modifier = at(60f, 810f, 230f))
    if (hasSecretMeld(mine)) {
        Txt("SECRET MELD", 22f, Gold, FontWeight.Black, center = true, modifier = at(60f, 850f, 230f))
        Txt("you can accept fights", 18f, Cream, center = true, modifier = at(60f, 880f, 230f))
    }

    // Right: Hand's Value and the sort button (the 1 key does the same).
    Box(at(1722f, 690f, 76f, 76f).slab(40.dp, Color(0xFF8A6418), 5.dp).clip(CircleShape).background(Wine).border(5.dp, Gold, CircleShape), contentAlignment = Alignment.Center) {
        Txt("$value", if (value >= 100) 30f else 38f, Cream, FontWeight.Black)
    }
    val sortShape = RoundedCornerShape(12.dp)
    Box(
        at(1708f, 824f, 104f, 100f).slab(12.dp, Color(0xFF8A6418), 6.dp).clip(sortShape).background(Color(0xFF1B0B10)).raised(sortShape).border(3.dp, Gold, sortShape)
            .focusProperties { canFocus = false }
            .clickable {
                SoundFx.click()
                s.sort = when (s.sort) { SortMode.BEST -> SortMode.SUITS; SortMode.SUITS -> SortMode.RANKS; SortMode.RANKS -> SortMode.BEST }
                s.fresh.clear()
            },
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Txt("♠ ♦", 32f, Cream, FontWeight.Normal)
            Txt(when (s.sort) { SortMode.BEST -> "BEST"; SortMode.SUITS -> "SUITS"; SortMode.RANKS -> "RANKS" }, 24f, Gold, FontWeight.Black)
        }
    }

    // Bottom bar: you, your chips, and the number-key buttons (keys unchanged).
    Box(at(90f, 982f, 94f, 94f).slab(0.dp, Color(0xFF8A6418), 5.dp).border(4.dp, Gold)) { Portrait(s.cast[s.human], Modifier.fillMaxSize()) }
    Row(at(262f, 1004f, 540f, 70f), verticalAlignment = Alignment.CenterVertically) {
        ChipIcon(38.dp)
        Spacer(Modifier.width(12.dp))
        Txt(fmt(s.chips), 42f, Gold, FontWeight.Black)
        Spacer(Modifier.width(36.dp))
        Txt("0 coins", 30f, Cream, FontWeight.Medium)
    }
    KeyButton("2", "DRAW", at(820f, 1010f, 190f, 60f), draw) { vm.draw() }
    KeyButton("3", "TAKE", at(1025f, 1010f, 190f, 60f), draw && s.dumped.isNotEmpty()) { vm.take() }
    KeyButton("4", "MELD", at(1230f, 1010f, 190f, 60f), act) { vm.meld() }
    KeyButton("5", "SAPAW", at(1435f, 1010f, 190f, 60f), act) { vm.sapaw() }
    KeyButton("6", "DISCARD", at(1640f, 1010f, 190f, 60f), act, fontSp = 22f) { vm.discard() }
}

/** Pill button with its number key on a gold circle. */
@Composable
private fun KeyButton(key: String, label: String, modifier: Modifier, enabled: Boolean, fontSp: Float = 25f, onClick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(30.dp)
    Row(
        modifier.then(if (enabled) Modifier else Modifier.alpha(0.4f))   // no alpha layer at all while enabled
            .slab(30.dp, Color(0xFF160B2A), 6.dp).clip(shape).frosted(shape, Color(0xB32B1744)).raised(shape)
            .border(if (focused) 5.dp else 2.dp, if (focused) Color.White else Gold, shape)
            .focusProperties { canFocus = false }   // D-pad stays on the cards; these work by touch and the number keys
            .onFocusChanged { focused = it.isFocused }
            .clickable(enabled = enabled) { SoundFx.click(); onClick() }
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(36.dp).clip(CircleShape).background(Gold), contentAlignment = Alignment.Center) {
            Txt(key, 22f, Wine, FontWeight.Black)
        }
        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) { Txt(label, fontSp, Cream, FontWeight.Black) }
    }
}

@Composable
private fun StockPile(count: Int, enabled: Boolean, dealing: Boolean, onClick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    // Big while the cards are dealt out of it, then back to its normal size (scaled around its center).
    val grow by animateFloatAsState(if (dealing) DEAL_DECK_SCALE else 1f, tween(300, easing = FastOutSlowInEasing), label = "deckGrow")
    // The deck slot, then the deck on top of it with the remaining-card count above it.
    Box(at(814f, 366f, 304f, 174f).background(Color(0xFF3A0810), RoundedCornerShape(6.dp)).border(3.dp, Color(0x66000000), RoundedCornerShape(6.dp)))
    Box(
        at(STOCK_POS.x, STOCK_POS.y, STOCK_W, STOCK_W * 1.4f).zIndex(1f)
            .border(if (focused) 5.dp else 0.dp, Color.White, RoundedCornerShape(9.dp))
            .focusProperties { canFocus = false }   // D-pad stays on the cards; DRAW is key 2 (or touch)
            .onFocusChanged { focused = it.isFocused }
            .clickable(enabled = enabled) { SoundFx.click(); onClick() },
    ) {
        Box(Modifier.fillMaxSize().graphicsLayer { scaleX = grow; scaleY = grow }) {
            // The deck's thickness: a couple of card edges peeking out below the top card (fewer as it runs out).
            val edges = if (count > 20) 3 else if (count > 6) 2 else if (count > 0) 1 else 0
            for (i in edges downTo 1) {
                Box(Modifier.offset(0.dp, (i * 3).dp).fillMaxSize().clip(RoundedCornerShape((STOCK_W * .09f).dp)).background(if (i % 2 == 0) Color(0xFF5A100C) else Color(0xFFCFC6AE)))
            }
            CardBack(STOCK_W)
        }
        Box(
            Modifier.align(Alignment.Center).size(54.dp)
                .clip(CircleShape).background(Gold).border(4.dp, Wine, CircleShape),
            contentAlignment = Alignment.Center,
        ) { Txt("$count", 28f, Wine, FontWeight.Black) }
    }
}

private val DumpDash = PathEffect.dashPathEffect(floatArrayOf(18f, 16f))

@Composable
private fun DiscardPile(s: TableState) {
    var focused by remember { mutableStateOf(false) }
    Canvas(at(978f, 374f, 116f, 158f)) {
        drawRoundRect(
            Gold.copy(alpha = 0.7f), cornerRadius = androidx.compose.ui.geometry.CornerRadius(14f),
            style = Stroke(3f, pathEffect = DumpDash),
        )
    }
    Box(
        at(970f, 372f, 134f, 162f).zIndex(1f)
            .border(if (focused) 4.dp else 0.dp, Gold, RoundedCornerShape(14.dp))
            .focusProperties { canFocus = false }
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); s.showDumped = true },
    )
    Txt("Dumped: ${s.dumped.size}  ·  press 0 to view", 20f, Cream, FontWeight.Medium, center = true, modifier = at(766f, 548f, 400f))
}

/** The turn prompt sits in the dark lane above the deck, clear of every card. */
@Composable
private fun Banner(s: TableState) {
    val b = s.banner ?: return
    // Right beside the deck and the dump pile, in the gap before the Hitter's Pot; long messages wrap onto a few lines.
    Box(Modifier.zIndex(200f).offset(1132.dp, 380.dp).width(216.dp), contentAlignment = Alignment.CenterStart) {
        Box(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).frosted(RoundedCornerShape(22.dp), Color(0xDD0B0409))
                .border(3.dp, Gold, RoundedCornerShape(22.dp)).padding(horizontal = 14.dp, vertical = 12.dp),
            contentAlignment = Alignment.Center,
        ) { Txt(b, 23f, center = true, modifier = Modifier.fillMaxWidth()) }
    }
}

// ---------------------------------------------------------------- effects

/**
 * A short one-shot effect (no looping, so it stays light on the TV).
 * FIRE: flames rising off the cards and fading orange -> red. SAPAW: a golden ring, sparks and a "SAPAW!" pop.
 * The progress value is read only while drawing, so a running effect never recomposes.
 */
@Composable
private fun FxView(f: Fx, s: TableState) {
    val density = LocalDensity.current.density
    val t = remember { Animatable(0f) }
    val dur = if (f.kind == FxKind.FIRE) 950 else 900
    LaunchedEffect(f.id) {
        delay(f.delayMs)
        t.animateTo(1f, tween(dur, easing = LinearEasing))
        s.fx.remove(f)
    }
    // Per-particle random seeds: x position, birth time, rise speed, sway.
    val seeds = remember { val r = kotlin.random.Random(f.id * 31 + 7); List(32) { floatArrayOf(r.nextFloat(), r.nextFloat(), r.nextFloat(), r.nextFloat()) } }
    Canvas(Modifier.requiredSize(1920.dp, 1080.dp).zIndex(160f)) {
        val u0 = t.value
        if (u0 <= 0f) return@Canvas   // still waiting out its start delay
        val cx = f.center.x * density
        val cy = f.center.y * density
        val w = f.w * density
        val h = f.h * density
        if (f.kind == FxKind.FIRE) {
            seeds.forEach { sd ->
                val birth = sd[1] * 0.45f
                val u = ((u0 - birth) / 0.55f)
                if (u in 0f..1f) {
                    val x = cx + (sd[0] - 0.5f) * w * 1.05f + kotlin.math.sin((u * 6f + sd[3] * 6f)) * w * 0.05f
                    val y = cy + h * 0.38f - u * h * (0.7f + sd[2] * 0.7f)
                    val r = (w * 0.10f * (1f - u * 0.8f)) + 3f
                    val col = androidx.compose.ui.graphics.lerp(Color(0xFFFFE066), Color(0xFFFF3B1F), u)
                    drawCircle(col.copy(alpha = (1f - u) * 0.9f), r, Offset(x, y))
                    drawCircle(Color(0xFFFFF4B0).copy(alpha = (1f - u) * 0.8f), r * 0.45f, Offset(x, y + r * 0.2f))
                }
            }
        } else {
            val e = 1f - (1f - u0) * (1f - u0)            // ease-out
            // Light yellow wash over the card: fades in quickly, then fades out.
            val a = if (u0 < 0.3f) u0 / 0.3f else (1f - u0) / 0.7f
            val wash = Color(0xFFFFF3A6)
            drawRoundRect(wash.copy(alpha = a * 0.35f), Offset(cx - w * 0.58f, cy - h * 0.55f), androidx.compose.ui.geometry.Size(w * 1.16f, h * 1.1f), androidx.compose.ui.geometry.CornerRadius(w * 0.12f))
            drawRoundRect(wash.copy(alpha = a * 0.75f), Offset(cx - w / 2f, cy - h / 2f), androidx.compose.ui.geometry.Size(w, h), androidx.compose.ui.geometry.CornerRadius(w * 0.09f))
            // Small grain sparks drifting off the card.
            seeds.forEachIndexed { i, sd ->
                val ang = sd[3] * 2f * PI.toFloat()
                val dist = (0.25f + 0.75f * sd[2]) * w * 0.9f * e
                val px = cx + (sd[0] - 0.5f) * w * 0.8f + kotlin.math.cos(ang) * dist
                val py = cy + (sd[1] - 0.5f) * h * 0.8f + kotlin.math.sin(ang) * dist - 14f * density * e
                val life = (1f - u0).coerceIn(0f, 1f)
                drawCircle((if (i % 3 == 0) Color.White else Color(0xFFFFE680)).copy(alpha = life), (1.2f + sd[2] * 1.8f) * density, Offset(px, py))
            }
        }
    }
    if (f.kind == FxKind.SAPAW) {
        Box(Modifier.zIndex(161f).offset((f.center.x - 120f).dp, (f.center.y - f.h / 2f - 60f).dp).width(240.dp)
            .graphicsLayer {
                val u = t.value
                val e = 1f - (1f - u) * (1f - u)
                alpha = if (u <= 0f) 0f else if (u < 0.6f) 1f else (1f - u) / 0.4f
                translationY = -50f * e * density
                scaleX = 0.7f + 0.4f * e; scaleY = 0.7f + 0.4f * e
            },
            contentAlignment = Alignment.Center) {
            Txt("SAPAW!", 44f, Gold, FontWeight.Black, serif = true)
        }
    }
}

// ---------------------------------------------------------------- cards

/**
 * One animated card: arcs to its slot, resizes, rotates and flips.
 *
 * The card is laid out ONCE at its final size. Moving, resizing, rotating and flipping are all done in a single
 * graphicsLayer (translation + scale + rotation), so a card in flight is only redrawn: no recomposition, no measure and
 * no layout per frame. The scale is applied around the centre and the translation is corrected so the top-left corner
 * lands exactly where it did when the size itself was animated.
 */
@Composable
private fun SpriteCard(sp: Sprite, slot: Slot, selected: Boolean, onClick: (() -> Unit)?, focusRequester: FocusRequester? = null, chow: Boolean = false, standsAs: Card? = null, onKey: ((androidx.compose.ui.input.key.KeyEvent) -> Boolean)? = null) {
    val density = LocalDensity.current.density
    val target = Offset(slot.x, slot.y - if (selected) 26f else 0f)
    // Dealt cards leave the (enlarged) deck: start at its size, centered on it, and shrink while flying.
    val bigW = STOCK_W * DEAL_DECK_SCALE
    val spawn = if (sp.deal) Offset(sp.spawn.x - (bigW - STOCK_W) / 2f, sp.spawn.y - (bigW - STOCK_W) * 0.7f) else sp.spawn
    var start by remember { mutableStateOf(spawn) }
    var end by remember { mutableStateOf(spawn) }
    var arc by remember { mutableStateOf(0f) }
    val t = remember { Animatable(1f) }
    val w = remember { Animatable(if (sp.deal) STOCK_W * DEAL_DECK_SCALE else STOCK_W) }
    var curve by remember { mutableStateOf(false) }
    var ctrl by remember { mutableStateOf(Offset.Zero) }
    val rot = remember { Animatable(0f) }

    fun pos(): Offset {
        if (curve) {   // dealing: a curved (quadratic) path from the deck to the hand
            val u = t.value; val a = 1f - u
            return Offset(a * a * start.x + 2f * a * u * ctrl.x + u * u * end.x, a * a * start.y + 2f * a * u * ctrl.y + u * u * end.y)
        }
        val p = lerp(start, end, t.value)
        return Offset(p.x, p.y - arc * sin(PI.toFloat() * t.value))
    }

    LaunchedEffect(target) {
        start = pos(); end = target
        val far = (end - start).getDistance() > 160f
        val dealFlight = sp.deal && far
        curve = dealFlight
        arc = if (far && !dealFlight) 70f else 0f
        if (dealFlight) {
            // Bow the path sideways/upward so every card swoops in a curve instead of a straight line.
            val d = end - start
            val mid = lerp(start, end, 0.5f)
            val len = d.getDistance()
            var nx = d.y / len; var ny = -d.x / len                 // one perpendicular
            if (ny > 0f) { nx = -nx; ny = -ny }                      // pick the one that bows upward
            ctrl = Offset(mid.x + nx * len * 0.32f, mid.y + ny * len * 0.32f)
        }
        t.snapTo(0f)
        // Dealing: each card starts slow and accelerates (ease-in); later cards are flung faster (shorter flightMs).
        if (dealFlight) t.animateTo(1f, tween(sp.flightMs, easing = CubicBezierEasing(0.5f, 0f, 0.9f, 0.45f)))
        else t.animateTo(1f, tween(if (far) 430 else 300, easing = FastOutSlowInEasing))
    }
    LaunchedEffect(slot.w) { w.animateTo(slot.w, tween(350)) }
    LaunchedEffect(slot.rot) { rot.animateTo(slot.rot, tween(300)) }

    val ry = animateFloatAsState(if (sp.faceUp) 0f else 180f, tween(260), label = "flip")
    // Only the face/back switch is read in composition; the rotation itself is read while drawing.
    val showFace by remember { derivedStateOf { ry.value <= 90f } }
    var focused by remember { mutableStateOf(false) }
    val cardW = slot.w

    Box(
        Modifier.zIndex(slot.z)
            .size(cardW.dp, (cardW * 1.4f).dp)
            .graphicsLayer {
                val c = pos()
                val sc = w.value / cardW
                translationX = c.x * density + cardW * density * (1f - sc) / 2f
                translationY = c.y * density + cardW * 1.4f * density * (1f - sc) / 2f
                scaleX = sc; scaleY = sc
                rotationZ = rot.value; rotationY = ry.value; cameraDistance = 14f * density
            }
            .then(if (onKey != null) Modifier.onPreviewKeyEvent(onKey) else Modifier)
            .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
    ) {
        if (showFace) CardFace(sp.card, cardW, slot.tint, selected || focused, chow, slot.gray, standsAs, slot.pink)
        else Box(Modifier.fillMaxSize().graphicsLayer { rotationY = 180f }) { CardBack(cardW) }
    }
}

private val CardSheen = Brush.verticalGradient(0f to Color(0x30FFFFFF), 0.5f to Color.Transparent, 1f to Color(0x14000000))
private val CardEdge = Color(0x22000000)

@Composable
internal fun CardFace(card: Card, w: Float, tint: Boolean, highlight: Boolean, chow: Boolean = false, gray: Boolean = false, standsAs: Card? = null, pink: Boolean = false) {
    val red = card.suit == Suit.HEARTS || card.suit == Suit.DIAMONDS
    val ink = if (red) Color(0xFFB3261E) else Ink
    val shape = RoundedCornerShape((w * .09f).dp)
    // One node per card: soft shadow, rounded clip, face colour, printed-card sheen and a thin dark edge.
    Box(
        Modifier.fillMaxSize().softShadow((w * .09f).dp, 3.dp).clip(shape)
            .background(if (pink) Color(0xFFF2A9F0) else if (chow) Color(0xFF9EDBFF) else if (tint) Color(0xFFBFE8B0) else if (gray) Color(0xFFD3D3D3) else Color(0xFFFBF7EE))
            .then(if (highlight) Modifier.border(4.dp, Gold, shape) else Modifier)
            .background(CardSheen)
            .border(1.dp, CardEdge, shape)
    ) {
        if (card.isJoker) {
            // Corner: a star, then JOKER spelled downward - or, once it is laid in a meld, the card it stands for.
            Canvas(Modifier.offset((w * .09f).dp, (w * .06f).dp).size((w * .2f).dp)) { drawStar(ink) }
            if (standsAs != null) {
                val standInk = if (standsAs.suit == Suit.HEARTS || standsAs.suit == Suit.DIAMONDS) Color(0xFFB3261E) else Ink
                BasicText(
                    "${standsAs.rank.label}\n${standsAs.suit.symbol}",
                    Modifier.offset((w * .08f).dp, (w * .28f).dp),
                    style = TextStyle(color = standInk, fontSize = (w * .22f).sp, fontWeight = FontWeight.Bold, lineHeight = (w * .23f).sp, textAlign = TextAlign.Center),
                )
            } else {
                BasicText(
                    "J\nO\nK\nE\nR",
                    Modifier.offset((w * .1f).dp, (w * .29f).dp),
                    style = TextStyle(color = ink, fontSize = (w * .15f).sp, fontWeight = FontWeight.Black, lineHeight = (w * .16f).sp, textAlign = TextAlign.Center),
                )
            }
            Canvas(Modifier.align(Alignment.Center).size((w * .62f).dp, (w * .62f).dp)) { drawJester(ink) }
        } else {
            val corner = remember(card) { "${card.rank.label}\n${card.suit.symbol}" }
            BasicText(
                corner,
                Modifier.offset((w * .08f).dp, (w * .04f).dp),
                style = TextStyle(color = ink, fontSize = (w * .22f).sp, fontWeight = FontWeight.Bold, lineHeight = (w * .23f).sp, textAlign = TextAlign.Center),
            )
            if (card.rank.order >= 11) {
                Canvas(Modifier.align(Alignment.Center).size((w * .5f).dp, (w * .6f).dp)) { drawFigure(ink) }
            } else {
                BasicText(card.suit.symbol, Modifier.align(Alignment.Center), style = TextStyle(color = ink, fontSize = (w * .5f).sp))
            }
        }
    }
}

/** Small five-point star in a joker's corner. */
private fun DrawScope.drawStar(ink: Color) {
    val c = Offset(size.width / 2f, size.height / 2f)
    val path = Path()
    for (i in 0 until 10) {
        val r = if (i % 2 == 0) size.width / 2f else size.width / 4.4f
        val a = (-PI / 2 + i * PI / 5).toFloat()
        val pt = Offset(c.x + r * kotlin.math.cos(a), c.y + r * sin(a))
        if (i == 0) path.moveTo(pt.x, pt.y) else path.lineTo(pt.x, pt.y)
    }
    path.close()
    drawPath(path, ink)
}

/** Jester cap with three bells: the joker's picture (red joker in red ink, black joker in black ink). */
internal fun DrawScope.drawJester(ink: Color) {
    val s = size.width / 70f
    fun horn(x0: Float, cx: Float, tx: Float, ty: Float, x1: Float) = Path().apply {
        moveTo(x0 * s, 52f * s); quadraticBezierTo(cx * s, (ty + 16f) * s, tx * s, ty * s)
        quadraticBezierTo((x1 - 8f) * s, (ty + 22f) * s, x1 * s, 52f * s); close()
    }
    val horns = listOf(horn(6f, 2f, 5f, 14f, 28f), horn(22f, 26f, 35f, 4f, 48f), horn(42f, 52f, 65f, 14f, 64f))
    horns.forEachIndexed { i, h ->
        drawPath(h, if (i == 1) Gold else ink)
        drawPath(h, ink, style = Stroke(2.5f * s))
    }
    listOf(Offset(5f, 14f), Offset(35f, 4f), Offset(65f, 14f)).forEach { p ->
        drawCircle(Gold, 5f * s, Offset(p.x * s, p.y * s))
        drawCircle(ink, 5f * s, Offset(p.x * s, p.y * s), style = Stroke(2f * s))
    }
    drawRoundRect(ink, Offset(6f * s, 50f * s), androidx.compose.ui.geometry.Size(58f * s, 12f * s), androidx.compose.ui.geometry.CornerRadius(5f * s))
    drawRoundRect(Gold, Offset(10f * s, 54f * s), androidx.compose.ui.geometry.Size(50f * s, 4f * s), androidx.compose.ui.geometry.CornerRadius(2f * s))
}

/** Simple crowned figure used for J / Q / K. */
private fun DrawScope.drawFigure(ink: Color) {
    val s = size.width / 70f
    val head = Offset(35f * s, 40f * s)
    drawCircle(Color(0xFFF3D9B1), 14f * s, head)
    drawCircle(ink, 14f * s, head, style = Stroke(3f * s))
    val crown = Path().apply {
        moveTo(14f * s, 26f * s); lineTo(20f * s, 8f * s); lineTo(28f * s, 20f * s); lineTo(35f * s, 4f * s)
        lineTo(42f * s, 20f * s); lineTo(50f * s, 8f * s); lineTo(56f * s, 26f * s); close()
    }
    drawPath(crown, Gold)
    drawPath(crown, ink, style = Stroke(3f * s))
    val body = Path().apply { moveTo(8f * s, 84f * s); quadraticBezierTo(35f * s, 52f * s, 62f * s, 84f * s); close() }
    drawPath(body, ink)
}

private val CardBackStripes = Brush.linearGradient(
    0f to Color(0xFFB3261E), 0.5f to Color(0xFFB3261E), 0.5f to Color(0xFF8C1A14), 1f to Color(0xFF8C1A14),
    start = Offset.Zero, end = Offset(24f, 24f), tileMode = TileMode.Repeated,
)

@Composable
private fun CardBack(w: Float) {
    val shape = RoundedCornerShape((w * .09f).dp)
    Box(
        Modifier.fillMaxSize().softShadow((w * .09f).dp, 2.dp).clip(shape)
            .background(CardBackStripes)
            .border((w * .035f).coerceAtLeast(2f).dp, Color(0xFFFBF7EE), shape)
    )
}

// ---------------------------------------------------------------- chips

@Composable
private fun ChipIcon(size: Dp) {
    Box(
        Modifier.size(size).slab(size, Color(0xFF8A6418), 3.dp).clip(CircleShape).background(Gold)
            .border(size * 0.1f, Color(0xFFB8860B), CircleShape)
            .padding(size * 0.22f).border(2.dp, Color(0xFFFFF3C4), CircleShape)
    )
}

/** Gold chips arcing from one spot to another, one after the other. Each chip moves by layer translation only. */
@Composable
private fun ChipFlight(s: TableState, b: ChipBurst) {
    val density = LocalDensity.current.density
    val prog = remember { List(b.count) { Animatable(0f) } }
    LaunchedEffect(b.id) {
        coroutineScope {
            prog.forEachIndexed { i, a ->
                launch { delay(b.startDelay + i * 55L); a.animateTo(1f, tween(650, easing = FastOutSlowInEasing)) }
            }
        }
        s.chipFlights.remove(b)
    }
    prog.forEachIndexed { i, a ->
        Box(
            Modifier.zIndex(150f).size(40.dp)
                .graphicsLayer {
                    val t = a.value
                    if (t <= 0f || t >= 1f) {
                        alpha = 0f   // not started yet, or already landed
                    } else {
                        val spread = 1f - t
                        val x = b.from.x + (b.to.x - b.from.x) * t + ((i % 3) - 1) * 14f * spread - 20f
                        val y = b.from.y + (b.to.y - b.from.y) * t + (((i / 3) % 3) - 1) * 10f * spread - 20f - 70f * sin(PI.toFloat() * t)
                        translationX = x * density
                        translationY = y * density
                    }
                }
                .clip(CircleShape).background(Gold)
                .border(4.dp, Color(0xFFB8860B), CircleShape)
                .padding(8.dp).border(2.dp, Color(0xFFFFF3C4), CircleShape)
        )
    }
}

// ---------------------------------------------------------------- overlays

/** Shown after VIEW: the table with everyone's cards open, plus buttons for the deck and back to the result. */
@Composable
private fun ViewBar(vm: TableViewModel) {
    val s = vm.state
    if (!s.viewing) return
    val fr = remember { FocusRequester() }
    LaunchedEffect(s.viewing, s.showDeck) {
        if (!s.showDeck) repeat(10) {
            try { fr.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) }
        }
    }
    Box(Modifier.requiredSize(1920.dp, 1080.dp).zIndex(280f)) {
        ViewPiles(s)      // remaining deck and dumped cards, fanned out on the table
        Box(at(0f, 975f, 1920f, 105f).background(Color(0xFF12060A)))
        Txt("TABLE VIEW  ·  everyone’s cards are open  ·  Back = results", 26f, Gold, modifier = at(40f, 1025f))
        TvButton("RESULTS", at(968f, 1009f, 220f, 62f).focusRequester(fr), active = true) { s.viewing = false }
        TvButton("CHANGE TABLE", at(1202f, 1009f, 220f, 62f), fontSp = 22f) { vm.changeTable() }
        TvButton("NEXT ROUND", at(1436f, 1009f, 220f, 62f), fontSp = 22f) { vm.newRound() }
    }
}

/** Table view: remaining deck and dumped cards as overlapping rows, the last card (next draw / latest dump) in pink. */
@Composable
private fun ViewPiles(s: TableState) {
    val cw = VIEW_PILE_W
    @Composable
    fun Fan(label: String, cards: List<Card>, y: Float) {
        Txt(label, 20f, Gold, FontWeight.Bold, modifier = at(VIEW_PILE_X, y - 26f))
        if (cards.isEmpty()) { Txt("empty", 18f, Cream, modifier = at(VIEW_PILE_X, y + 20f)); return }
        val step = minOf(cw * 0.5f, (VIEW_PILE_MAX - cw) / maxOf(1, cards.size - 1)).coerceAtLeast(14f)
        cards.forEachIndexed { i, c ->
            Box(at(VIEW_PILE_X + i * step, y, cw, cw * 1.4f).zIndex(i.toFloat())) {
                CardFace(c, cw, false, false, pink = i == cards.lastIndex)
            }
        }
    }
    Fan("DUMPED CARDS (${s.dumped.size})", s.dumped.map { it.first }, VIEW_DUMP_Y)
    Fan("REMAINING DECK (${s.deckList.size})  ·  pink = next draw", s.deckList.reversed(), VIEW_DECK_Y)
}

/**
 * Shown when the deck runs out: the table fades to a dark backdrop and four aces flip one after the other
 * (face up in turn, then face down in turn) above "Counting Cards". Fades in and out.
 */
@Composable
private fun CountingCardsOverlay(s: TableState) {
    AnimatedVisibility(
        s.countingCards, Modifier.zIndex(400f),
        enter = fadeIn(tween(450)), exit = fadeOut(tween(450)),
    ) {
        Box(
            Modifier.requiredSize(1920.dp, 1080.dp).background(Color(0xE6000000)).pointerInput(Unit) { detectTapGestures { } },   // swallows taps
            contentAlignment = Alignment.Center,
        ) {
            Column(
                Modifier.size(620.dp, 360.dp).clip(RoundedCornerShape(36.dp)).background(Color(0xFF262626)),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                FlippingAces()
                Spacer(Modifier.height(38.dp))
                Txt("Counting Cards", 46f, Color.White, FontWeight.Bold, center = true)
            }
        }
    }
}

/**
 * Four aces (spade, heart, club, diamond) that turn over one by one and then turn back, in a loop.
 * The loop value is read only while drawing; each card recomposes only at the moment it switches between back and face.
 */
@Composable
private fun FlippingAces() {
    val t = rememberInfiniteTransition(label = "aces").animateFloat(
        0f, 1f, infiniteRepeatable(tween(3200, easing = LinearEasing), RepeatMode.Restart), label = "acesT",
    )
    val aces = listOf(Suit.SPADES, Suit.HEARTS, Suit.CLUBS, Suit.DIAMONDS)
    Row(horizontalArrangement = Arrangement.spacedBy(26.dp)) {
        aces.forEachIndexed { i, suit ->
            // 0 = back, 1 = face
            fun faceAmount(tv: Float): Float {
                val up = ((tv - (0.06f + 0.09f * i)) / 0.12f).coerceIn(0f, 1f)      // turning face up
                val down = ((tv - (0.58f + 0.09f * i)) / 0.12f).coerceIn(0f, 1f)    // turning back face down
                return up - down
            }
            val showFace by remember { derivedStateOf { faceAmount(t.value) > 0.5f } }
            Box(
                Modifier.size(100.dp, 140.dp).graphicsLayer {
                    val f = faceAmount(t.value)
                    val face = f > 0.5f
                    val angle = if (face) (1f - f) * 180f else f * 180f
                    rotationY = if (face) -angle else angle
                    cameraDistance = 14f * density
                    translationY = -kotlin.math.sin(f * PI.toFloat()) * 10f * density
                },
            ) {
                if (showFace) AceFace(suit) else CardBack(100f)
            }
        }
    }
}

@Composable
private fun AceFace(suit: Suit) {
    val red = suit == Suit.HEARTS || suit == Suit.DIAMONDS
    val ink = if (red) Color(0xFFB3261E) else Ink
    val shape = RoundedCornerShape(9.dp)
    Box(Modifier.fillMaxSize().softShadow(9.dp, 3.dp).clip(shape).background(Color(0xFFFBF7EE))) {
        Column(Modifier.padding(start = 10.dp, top = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Txt("A", 26f, ink, FontWeight.Medium)
            Txt(suit.symbol, 28f, ink, FontWeight.Black)
        }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Txt(suit.symbol, 64f, ink, FontWeight.Black) }
    }
}

@Composable
private fun DeckOverlay(s: TableState) {
    AnimatedVisibility(
        s.showDeck, Modifier.zIndex(290f),
        enter = fadeIn(tween(200)) + scaleIn(initialScale = 0.92f), exit = fadeOut(tween(150)),
    ) {
        val fr = remember { FocusRequester() }
        LaunchedEffect(Unit) { fr.requestFocus() }
        Box(
            Modifier.requiredSize(1920.dp, 1080.dp).background(Color(0xA6000000))
                .clickable(remember { MutableInteractionSource() }, null) { s.showDeck = false }
        ) {
            Column(
                Modifier.offset(300.dp, 200.dp).size(1320.dp, 680.dp)
                    .clip(RoundedCornerShape(20.dp)).background(Color(0xFF1A0710))
                    .border(4.dp, Gold, RoundedCornerShape(20.dp))
                    .pointerInput(Unit) { detectTapGestures { } }
                    .padding(36.dp)
            ) {
                Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                    Txt("REMAINING DECK (${s.deckList.size})", 40f, Gold, FontWeight.Black, serif = true)
                    TvButton("CLOSE", Modifier.size(170.dp, 64.dp).focusRequester(fr), active = true) { s.showDeck = false }
                }
                Txt(
                    if (s.deckList.isEmpty()) "The deck is empty." else "In drawing order: the first card is the next one to be drawn.",
                    22f, modifier = Modifier.padding(top = 6.dp),
                )
                LazyVerticalGrid(
                    GridCells.Adaptive(130.dp), Modifier.weight(1f).padding(top = 20.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp), horizontalArrangement = Arrangement.spacedBy(20.dp),
                ) {
                    items(s.deckList.withIndex().toList()) { (i, c) ->
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Box(Modifier.size(110.dp, 154.dp)) { CardFace(c, 110f, false, false) }
                            Txt("${i + 1}", 20f)
                        }
                    }
                }
            }
        }
    }
}

/** More than one meld fits your sapaw: highlight them all and let the D-pad pick one. */
@Composable
private fun SapawChooser(vm: TableViewModel) {
    val s = vm.state
    val opts = s.sapawChoice ?: return
    Box(Modifier.requiredSize(1920.dp, 1080.dp).zIndex(260f)) {
        Box(
            at(360f, 420f, 1200f, 56f).clip(RoundedCornerShape(28.dp)).background(Color(0xF0120A0C)),
            contentAlignment = Alignment.Center,
        ) { Txt("Choose the meld for your sapaw  ·  Back to cancel", 28f, Gold, FontWeight.Black) }
        opts.forEachIndexed { idx, o ->
            val r = s.meldRect(o.p, o.i)
            val fr = remember { FocusRequester() }
            var focused by remember { mutableStateOf(false) }
            LaunchedEffect(Unit) {
                if (idx == 0) repeat(10) {
                    try { fr.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) }
                }
            }
            Box(
                at(r.left - 12f, r.top - 12f, r.width + 24f, r.height + 24f)
                    .border(if (focused) 8.dp else 4.dp, if (focused) Gold else Color(0x99F2C14E), RoundedCornerShape(12.dp))
                    .background(if (focused) Color(0x44F2C14E) else Color.Transparent, RoundedCornerShape(12.dp))
                    .focusRequester(fr)
                    .onFocusChanged { focused = it.isFocused }
                    .clickable { vm.chooseSapaw(o) }
            )
        }
    }
}

@Composable
private fun DumpedOverlay(s: TableState) {
    AnimatedVisibility(
        s.showDumped, Modifier.zIndex(250f),
        enter = fadeIn(tween(200)) + scaleIn(initialScale = 0.92f), exit = fadeOut(tween(150)),
    ) {
        val fr = remember { FocusRequester() }
        LaunchedEffect(Unit) { fr.requestFocus() }
        Box(
            Modifier.requiredSize(1920.dp, 1080.dp).background(Color(0xA6000000))
                .clickable(remember { MutableInteractionSource() }, null) { s.showDumped = false }
        ) {
            Column(
                Modifier.offset(300.dp, 230.dp).size(1320.dp, 620.dp)
                    .clip(RoundedCornerShape(20.dp)).background(Color(0xFF1A0710))
                    .border(4.dp, Gold, RoundedCornerShape(20.dp))
                    .pointerInput(Unit) { detectTapGestures { } }
                    .padding(36.dp)
            ) {
                Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                    Txt("DUMPED CARDS (${s.dumped.size})", 40f, Gold, FontWeight.Black, serif = true)
                    TvButton("CLOSE", Modifier.size(170.dp, 64.dp).focusRequester(fr), active = true) { s.showDumped = false }
                }
                Txt("Oldest first. Gold outline = latest dump.", 22f, modifier = Modifier.padding(top = 6.dp))
                LazyVerticalGrid(
                    GridCells.Adaptive(130.dp), Modifier.weight(1f).padding(top = 20.dp),
                    verticalArrangement = Arrangement.spacedBy(20.dp), horizontalArrangement = Arrangement.spacedBy(20.dp),
                ) {
                    items(s.dumped.toList()) { (c, p) ->
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Box(Modifier.size(110.dp, 154.dp)) { CardFace(c, 110f, false, c == s.dumped.last().first) }
                            Txt(s.names[p], 20f)
                        }
                    }
                }
            }
        }
    }
}

/** You can't cover the bet you picked anymore: the only way on is back to the 100 bet game. */
@Composable
private fun CoverOverlay(vm: TableViewModel) {
    val s = vm.state
    AnimatedVisibility(s.coverStake > 0, Modifier.zIndex(400f), enter = fadeIn(), exit = fadeOut()) {
        val fr = remember { FocusRequester() }
        LaunchedEffect(Unit) { repeat(10) { try { fr.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } } }
        Box(Modifier.requiredSize(1920.dp, 1080.dp).background(Color(0xCC000000)), contentAlignment = Alignment.Center) {
            Column(
                Modifier.clip(RoundedCornerShape(24.dp)).background(Color(0xFF1A0710))
                    .border(4.dp, Gold, RoundedCornerShape(24.dp)).padding(48.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Txt("CAN'T COVER THE ${fmt(s.coverStake)} BET", 44f, Gold, FontWeight.Black, serif = true)
                Spacer(Modifier.height(14.dp))
                Txt("You don't have enough chips to keep playing at this bet.", 28f)
                Spacer(Modifier.height(6.dp))
                Txt(
                    if (s.coverRefill) "You go back to the ${fmt(DEFAULT_STAKE)} bet game with a fresh ${fmt(REFILL_BALANCE)} chips."
                    else "You go back to the ${fmt(DEFAULT_STAKE)} bet game.",
                    28f, Cream,
                )
                Spacer(Modifier.height(32.dp))
                TvButton("BACK TO ${fmt(DEFAULT_STAKE)} BET", Modifier.size(420.dp, 84.dp).focusRequester(fr), active = true, fontSp = 28f) { vm.confirmCover() }
            }
        }
    }
}

@Composable
private fun ChallengeOverlay(vm: TableViewModel) {
    val s = vm.state
    AnimatedVisibility(s.challenge != null, Modifier.zIndex(260f), enter = fadeIn(), exit = fadeOut()) {
        val fr = remember { FocusRequester() }
        LaunchedEffect(Unit) { fr.requestFocus() }
        Box(Modifier.requiredSize(1920.dp, 1080.dp).background(Color(0xB3000000)), contentAlignment = Alignment.Center) {
            Column(
                Modifier.clip(RoundedCornerShape(24.dp)).background(Color(0xFF1A0710))
                    .border(4.dp, Gold, RoundedCornerShape(24.dp)).padding(48.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Txt("${s.names[s.challengeCaller]} calls FIGHT!", 44f, Gold, FontWeight.Black, serif = true)
                Spacer(Modifier.height(12.dp))
                Txt("Challenge, or fold and lose the round?", 28f)
                Spacer(Modifier.height(32.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(32.dp)) {
                    TvButton("CHALLENGE", Modifier.size(300.dp, 80.dp).focusRequester(fr), active = true) { vm.answerChallenge(true) }
                    TvButton("FOLD", Modifier.size(300.dp, 80.dp)) { vm.answerChallenge(false) }
                }
            }
        }
    }
}

@Composable
private fun ResultOverlay(vm: TableViewModel) {
    val s = vm.state
    val r = s.result
    AnimatedVisibility(r != null && !s.viewing && s.coverStake == 0, Modifier.zIndex(300f), enter = fadeIn(tween(700)), exit = fadeOut()) {
        val fr = remember { FocusRequester() }
        LaunchedEffect(Unit) {
            repeat(10) {
                try { fr.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) }
            }
        }
        Box(Modifier.requiredSize(1920.dp, 1080.dp).background(Color(0xF2000000)), contentAlignment = Alignment.Center) {
            if (r != null) Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Txt("LWRNZ CASINO", 72f, Gold, FontWeight.Black, serif = true, spacing = 12f)
                val why = when (r.kind) {
                    ResultKind.TONGITS -> "Tongits!"
                    ResultKind.FIGHT -> "wins the fight"
                    ResultKind.FIGHT_ALL_FOLDED -> "everyone folded"
                    ResultKind.STOCK_EMPTY -> if (r.burned.isEmpty()) "lowest hand when the deck ran out (no meld = burned)" else "lowest hand when the deck ran out. Burned: ${r.burned.joinToString(", ") { s.names[it] }}, each pays ${s.names[r.winner]} up to ${fmt(s.stake * BURN_RATIO)}"
                }
                Spacer(Modifier.height(16.dp))
                Txt("${s.names[r.winner]} wins: $why", 40f)
                Spacer(Modifier.height(32.dp))
                r.points.forEachIndexed { i, pts ->
                    val d = s.seatDelta[i]
                    val bal = if (i == s.human) s.chips else s.oppChips[i]
                    Row(
                        Modifier.width(1400.dp).padding(vertical = 6.dp).clip(RoundedCornerShape(16.dp))
                            .background(if (i == r.winner) Color(0x40F2C14E) else Color(0x59000000)).padding(horizontal = 28.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Portrait(s.cast[i], Modifier.size(56.dp).border(2.dp, Gold))
                        Spacer(Modifier.width(16.dp))
                        Txt(s.names[i], 32f, modifier = Modifier.width(190.dp))
                        Txt("Hand: $pts", 30f, modifier = Modifier.width(170.dp))
                        fun signed(n: Int) = "${if (n >= 0) "+" else "-"}${fmt(kotlin.math.abs(n))}"
                        fun line(label: String, count: Int, net: Int) =
                            if (count > 0) "$label $count ${signed(net)}" else if (net != 0) "$label paid ${signed(net)}" else null
                        val bonus = listOfNotNull(
                            line("Aces", s.aceCount[i], s.aceNet[i]),
                            line("Kings", s.kingCount[i], s.kingNet[i]),
                            line("Four of a kind", s.quadCount[i], s.quadNet[i]),
                            if (s.fightNet[i] != 0) "Fight ${signed(s.fightNet[i])}" else null,
                        )
                        val bonusNet = s.aceNet[i] + s.kingNet[i] + s.quadNet[i] + s.fightNet[i]
                        Txt(
                            if (bonus.isEmpty()) "Bonus: 0" else bonus.joinToString("\n"),
                            20f, if (bonusNet > 0) Gold else if (bonusNet < 0) Color(0xFFE57373) else Cream, modifier = Modifier.width(280.dp),
                        )
                        Txt("${if (d >= 0) "+" else "-"}${fmt(kotlin.math.abs(d))}", 32f, if (d >= 0) Gold else Color(0xFFE57373), FontWeight.Black, modifier = Modifier.width(160.dp))
                        ChipIcon(30.dp)
                        Spacer(Modifier.width(8.dp))
                        Txt(fmt(bal), 30f, modifier = Modifier.width(170.dp))
                        Txt(if (i == r.winner) "WINNER" else "LOST", 30f, if (i == r.winner) Gold else Color(0xFFE57373), FontWeight.Black)
                    }
                }
                Spacer(Modifier.height(8.dp))
                Txt("Paid by each opponent per card kept (hand or melds): Ace ${s.aceValue} · King ${s.kingValue}  |  Four of a kind kept in hand: ${s.quadValue}  |  Losing a fight: ${s.fightPenalty} to the winner", 20f, Cream)
                Spacer(Modifier.height(14.dp))
                val won = s.delta >= 0
                Txt(
                    "${if (won) "+" else "-"}${fmt(kotlin.math.abs(s.delta))} chips   ·   Balance ${fmt(s.chips)}",
                    34f, if (won) Gold else Color(0xFFE57373), FontWeight.Black,
                )
                Spacer(Modifier.height(6.dp))
                Txt(
                    when {
                        s.hitWinner >= 0 -> "TWO HITS - ${s.names[s.hitWinner]} takes the Hitter’s Pot"
                        s.hits > 0 && s.hitter >= 0 -> "${s.names[s.hitter]} has 1 hit - one more takes the Hitter’s Pot"
                        else -> "Hitter’s Pot carries over to ${fmt(s.potCarry + s.stake * 3)}"
                    },
                    28f, Cream,
                )
                Spacer(Modifier.height(28.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(28.dp)) {
                    TvButton("NEXT ROUND", Modifier.size(380.dp, 84.dp).focusRequester(fr), active = true, fontSp = 30f) { vm.newRound() }
                    TvButton("CHANGE TABLE", Modifier.size(340.dp, 84.dp), fontSp = 26f) { vm.changeTable() }
                    TvButton("VIEW", Modifier.size(260.dp, 84.dp), fontSp = 30f) { vm.viewTable() }
                }
            }
        }
    }
}
