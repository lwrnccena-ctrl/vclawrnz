package com.vclwrnz.tongitstv.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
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
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.vclwrnz.tongitstv.BuildConfig
import com.vclwrnz.tongitstv.audio.MenuMusic
import com.vclwrnz.tongitstv.audio.SoundFx
import com.vclwrnz.tongitstv.audio.Speech
import com.vclwrnz.tongitstv.game.CloudSave
import com.vclwrnz.tongitstv.game.GameSettings
import com.vclwrnz.tongitstv.game.GraphicsLevel
import kotlinx.coroutines.delay
import kotlin.math.roundToInt

private val PanelBg = Color(0xFF1A0710)
private val PanelEdge = Color(0xFF5A400C)
private val RowBg = Color(0xFF260C18)

/**
 * The settings page, laid over the main page: one row per switch. D-pad up/down moves between the rows, OK switches the
 * focused one, Back closes it. It fades in and out. Everything is saved the moment it changes.
 */
@Composable
internal fun SettingsScreen(open: Boolean, onProfile: () -> Unit = {}) {
    val ctx = LocalContext.current
    val fade by animateFloatAsState(if (open) 1f else 0f, tween(220), label = "settingsFade")
    if (fade <= 0f && !open) return
    val first = remember { FocusRequester() }
    var speechOn by remember { mutableStateOf(Speech.enabled) }
    LaunchedEffect(open) {
        if (open) repeat(10) { try { first.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }
    val shape = RoundedCornerShape(26.dp)
    // The TV build has no Google account row (no cloud save there), so its panel is the shorter one.
    val tv = BuildConfig.IS_TV
    val panelH = if (tv) 892f else 976f
    Box(
        Modifier.fillMaxSize().graphicsLayer { alpha = fade }
            .background(Color(0xB0080206))
            .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the main page behind
    ) {
        Box(at(310f, if (tv) 70f else 20f, 1300f, panelH)) {
            Box(at(0f, 16f, 1300f, panelH).clip(shape).background(PanelEdge))
            Box(Modifier.size(1300.dp, panelH.dp).clip(shape).background(PanelBg).border(4.dp, Gold, shape)) {
                Box(at(14f, 14f, 1272f, panelH - 28f).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(16.dp)))
                Txt("SETTINGS", 54f, Gold, FontWeight.Black, spacing = 8f, center = true, modifier = at(0f, 24f, 1300f))
                // Volume (master: music, voices, effects) and SFX (card sounds only). Left/right changes it, or touch and drag.
                SliderCell(
                    "Volume", GameSettings.masterVolume, at(60f, 112f, 580f, 80f), first,
                    { GameSettings.updateVolume(it); MenuMusic.applyVolume() }, { SoundFx.click() },
                )
                SliderCell(
                    "SFX", GameSettings.sfxVolume, at(660f, 112f, 580f, 80f), null,
                    { GameSettings.updateSfx(it) }, { SoundFx.click() },
                )
                SettingRow(
                    "Profile", "Your picture, name, rank and stats", true, at(60f, 196f, 1180f, 80f), null, pillText = "OPEN",
                ) { onProfile() }
                SettingRow(
                    "Interaction", "Opponents react during play with short lines and reactions", GameSettings.interaction,
                    at(60f, 280f, 1180f, 80f), null,
                ) {
                    GameSettings.updateInteraction(!GameSettings.interaction)
                    if (!GameSettings.interaction) Speech.stop()
                }
                SettingRow(
                    "Speech", "Opponents speak their lines out loud (needs Interaction on)", speechOn, at(60f, 364f, 1180f, 80f), null,
                ) {
                    speechOn = !speechOn
                    Speech.enabled = speechOn
                    if (!speechOn) Speech.stop()
                    ctx.getSharedPreferences("tongits", android.content.Context.MODE_PRIVATE).edit().putBoolean("voice", speechOn).apply()
                }
                SettingRow(
                    "Mandatory sapaw", "A card that fits a meld on the table can't be discarded", GameSettings.mandatorySapaw,
                    at(60f, 448f, 1180f, 80f), null,
                ) { GameSettings.updateMandatorySapaw(!GameSettings.mandatorySapaw) }
                SettingRow(
                    "Value of ace", "Each ace you keep is paid by every opponent (a tenth of the stake)", GameSettings.aceBonus,
                    at(60f, 532f, 1180f, 80f), null,
                ) { GameSettings.updateAceBonus(!GameSettings.aceBonus) }
                SettingRow(
                    "Value of king", "Each king you keep is paid by every opponent (a twentieth of the stake)", GameSettings.kingBonus,
                    at(60f, 616f, 1180f, 80f), null,
                ) { GameSettings.updateKingBonus(!GameSettings.kingBonus) }
                SettingRow(
                    "Value of 4 of a kind", "Four of a kind kept in hand is paid by every opponent (the stake)", GameSettings.quadBonus,
                    at(60f, 700f, 1180f, 80f), null,
                ) { GameSettings.updateQuadBonus(!GameSettings.quadBonus) }
                SettingRow(
                    "Graphics", "Low: plain table, still menu, lighter shadows. Smoother on a slow TV",
                    !GameSettings.lowGraphics, at(60f, 784f, 1180f, 80f), null, pillText = if (GameSettings.lowGraphics) "LOW" else "HIGH",
                ) { GameSettings.updateGraphics(if (GameSettings.lowGraphics) GraphicsLevel.HIGH else GraphicsLevel.LOW) }
                if (!tv) SettingRow(
                    "Google account",
                    CloudSave.message ?: when {
                        !CloudSave.available -> "Not set up yet: add google-services.json from Firebase (see the README)"
                        CloudSave.signedIn -> "Saving to ${CloudSave.account ?: "your Google account"}: loads when you sign in"
                        else -> "Sign in to save your progress and load it on any device"
                    },
                    CloudSave.signedIn, at(60f, 868f, 1180f, 80f), null, pillText = if (CloudSave.signedIn) "LINKED" else "SIGN IN",
                ) { CloudSave.signIn() }
            }
        }
        Box(at(1000f, 1020f, 830f, 40f), contentAlignment = Alignment.CenterEnd) {
            Txt("D-pad: move  ·  OK: switch  ·  Left / Right: sliders  ·  Back: close", 24f, Cream, FontWeight.Medium)
        }
    }
}

@Composable
private fun SettingRow(
    title: String, note: String, on: Boolean, modifier: Modifier, requester: FocusRequester?, pillText: String? = null, onToggle: () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(18.dp)
    Box(
        modifier.clip(shape).background(RowBg)
            .border(if (focused) 6.dp else 2.dp, if (focused) Color.White else Gold.copy(alpha = 0.4f), shape)
            .then(if (requester != null) Modifier.focusRequester(requester) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onToggle() },
    ) {
        Txt(title, 34f, Cream, FontWeight.Black, modifier = at(30f, 10f, 860f))
        Txt(note, 21f, Cream.copy(alpha = 0.75f), FontWeight.Medium, modifier = at(30f, 52f, 900f))
        val pill = RoundedCornerShape(28.dp)
        Box(
            at(980f, 10f, 170f, 60f).clip(pill).background(if (on) Gold else PanelBg).border(3.dp, Gold, pill),
            contentAlignment = Alignment.Center,
        ) {
            Txt(pillText ?: (if (on) "ON" else "OFF"), 32f, if (on) Ink else Gold, FontWeight.Black, center = true)
        }
    }
}

/** A volume slider: D-pad left/right moves it 5% at a time, touch taps or drags the bar, OK / tap plays a test click. */
@Composable
private fun SliderCell(
    title: String, value: Float, modifier: Modifier, requester: FocusRequester?, onChange: (Float) -> Unit, onTest: () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(18.dp)
    val track = RoundedCornerShape(12.dp)
    Box(
        modifier.clip(shape).background(RowBg)
            .border(if (focused) 6.dp else 2.dp, if (focused) Color.White else Gold.copy(alpha = 0.4f), shape)
            .then(if (requester != null) Modifier.focusRequester(requester) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .onKeyEvent { e ->
                if (e.type == KeyEventType.KeyDown && (e.key == Key.DirectionLeft || e.key == Key.DirectionRight)) {
                    val step = if (e.key == Key.DirectionLeft) -0.05f else 0.05f
                    onChange((((value + step) * 20f).roundToInt() / 20f).coerceIn(0f, 1f))
                    onTest()
                    true
                } else false
            }
            .clickable { onTest() },
    ) {
        Txt(title, 30f, Cream, FontWeight.Black, modifier = at(26f, 8f, 360f))
        Txt("${(value * 100f).roundToInt()}%", 30f, Gold, FontWeight.Black, center = true, modifier = at(440f, 8f, 114f))
        Box(
            at(26f, 54f, 528f, 22f).clip(track).background(PanelBg).border(2.dp, Gold, track)
                .pointerInput(Unit) { detectTapGestures { o -> onChange((o.x / size.width).coerceIn(0f, 1f)); onTest() } }
                .pointerInput(Unit) {
                    detectHorizontalDragGestures(onDragEnd = { onTest() }) { change, _ ->
                        change.consume()
                        onChange((change.position.x / size.width).coerceIn(0f, 1f))
                    }
                },
        ) {
            Box(Modifier.fillMaxHeight().width((528f * value).dp).background(Gold))
        }
    }
}
