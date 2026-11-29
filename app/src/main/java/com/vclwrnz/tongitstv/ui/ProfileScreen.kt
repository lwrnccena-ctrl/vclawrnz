package com.vclwrnz.tongitstv.ui

import android.app.AlertDialog
import android.content.Context
import android.os.SystemClock
import android.text.InputFilter
import android.view.WindowManager
import android.widget.EditText
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.vclwrnz.tongitstv.audio.SoundFx
import com.vclwrnz.tongitstv.game.Profile
import kotlinx.coroutines.delay

private val Felt = Color(0xFF4A0E18)
private val Band = Color(0xFF120609)
private val Edge = Color(0xFF5A400C)
private val TileBg = Color(0xFF260C18)
private val Soft = Color(0xFFE8D9B0)

/** The portrait in your bottom bar on the main page and the bet selection: press it (OK or touch) to open the profile. */
@Composable
internal fun ProfileButton(onOpen: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    Box(
        at(90f, 982f, 94f, 94f)
            .then(if (focused) Modifier.border(6.dp, Color.White) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onOpen() },
    )
}

private fun askName(ctx: Context) {
    val input = EditText(ctx).apply {
        setText(Profile.username)
        setSingleLine(true)
        filters = arrayOf(InputFilter.LengthFilter(Profile.MAX_NAME))
        setSelection(text.length)
    }
    val dialog = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)
        .setTitle("Your name")
        .setView(input)
        .setPositiveButton("Save") { _, _ -> Profile.setName(input.text.toString()) }
        .setNegativeButton("Cancel", null)
        .create()
    dialog.window?.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE)
    dialog.show()
}

/**
 * The full-screen profile page. The big picture and the name are the two things you can press: the picture opens the photo
 * picker, the name opens a box to type a new one. Beside them: rank, games, win rate, wins, losses, best streak, time played.
 */
@Composable
internal fun ProfileScreen(open: Boolean, onClose: () -> Unit) {
    val ctx = LocalContext.current
    val fade by animateFloatAsState(if (open) 1f else 0f, tween(220), label = "profileFade")
    if (fade <= 0f && !open) return
    val first = remember { FocusRequester() }
    var now by remember { mutableStateOf(SystemClock.elapsedRealtime()) }
    LaunchedEffect(open) {
        if (open) repeat(10) { try { first.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }
    LaunchedEffect(open) {
        while (open) { now = SystemClock.elapsedRealtime(); delay(1000) }
    }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null && !Profile.setPicture(ctx, uri)) Toast.makeText(ctx, "Couldn't use that picture", Toast.LENGTH_SHORT).show()
    }
    val pickPhoto: () -> Unit = {
        try { picker.launch("image/*") } catch (_: Exception) { Toast.makeText(ctx, "No photo picker on this device", Toast.LENGTH_SHORT).show() }
    }
    var avFocus by remember { mutableStateOf(false) }
    var nameFocus by remember { mutableStateOf(false) }
    var backFocus by remember { mutableStateOf(false) }
    val avShape = RoundedCornerShape(18.dp)
    val nameShape = RoundedCornerShape(16.dp)
    Box(
        Modifier.fillMaxSize().graphicsLayer { alpha = fade }.background(Felt)
            .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the page behind
    ) {
        Box(at(0f, 0f, 1920f, 120f).background(Band))
        Box(at(0f, 120f, 1920f, 4f).background(Edge))
        Txt("PROFILE", 54f, Gold, FontWeight.Black, spacing = 10f, center = true, modifier = at(0f, 28f, 1920f))
        val backShape = RoundedCornerShape(14.dp)
        Box(
            at(50f, 30f, 190f, 60f).clip(backShape)
                .border(if (backFocus) 5.dp else 2.dp, if (backFocus) Color.White else Gold.copy(alpha = 0.6f), backShape)
                .onFocusChanged { backFocus = it.isFocused }
                .clickable { SoundFx.click(); onClose() },
            contentAlignment = Alignment.Center,
        ) { Txt("< BACK", 28f, Cream, FontWeight.Black, center = true) }

        // The big picture (press to change it)
        Box(
            at(200f, 210f, 380f, 380f).clip(avShape).background(Color(0xFF3A2F6B))
                .border(if (avFocus) 8.dp else 4.dp, if (avFocus) Color.White else Gold, avShape)
                .focusRequester(first)
                .onFocusChanged { avFocus = it.isFocused }
                .clickable { SoundFx.click(); pickPhoto() },
        ) { Portrait(YOU, Modifier.fillMaxSize()) }
        Box(at(536f, 546f, 76f, 76f).clip(RoundedCornerShape(38.dp)).background(Gold), contentAlignment = Alignment.Center) {
            Txt("+", 58f, Ink, FontWeight.Black, center = true)
        }

        // The name (press to type a new one)
        Box(
            at(130f, 650f, 520f, 100f).clip(nameShape).background(TileBg)
                .border(if (nameFocus) 6.dp else 3.dp, if (nameFocus) Color.White else Gold.copy(alpha = 0.6f), nameShape)
                .onFocusChanged { nameFocus = it.isFocused }
                .clickable { SoundFx.click(); askName(ctx) },
        ) {
            FitTxt(Profile.username, 46f, Cream, FontWeight.Black, modifier = at(30f, 22f, 360f))
            Txt("EDIT", 22f, Gold, FontWeight.Black, spacing = 2f, modifier = at(420f, 36f, 90f))
        }

        // Rank and the way to the next one
        val pill = RoundedCornerShape(30.dp)
        Box(at(240f, 780f, 300f, 60f).clip(pill).background(Gold), contentAlignment = Alignment.Center) {
            Txt(Profile.rank.title, 28f, Ink, FontWeight.Black, spacing = 2f, center = true)
        }
        Box(at(130f, 870f, 520f, 18f).clip(RoundedCornerShape(9.dp)).background(Color(0xFF2A0F1A))) {
            Box(Modifier.fillMaxHeight().width((520f * Profile.rankProgress).dp).background(Gold))
        }
        val next = Profile.nextRank
        Txt(
            if (next != null) "${next.minWins - Profile.wins} wins to ${next.title}" else "TOP RANK",
            26f, Soft, FontWeight.Medium, center = true, modifier = at(130f, 900f, 520f),
        )

        // The stats
        StatTile(760f, 200f, "Games played", Profile.games.toString())
        StatTile(1310f, 200f, "Win rate", if (Profile.games == 0) "-" else "${Profile.winRate}%")
        StatTile(760f, 450f, "Wins", Profile.wins.toString())
        StatTile(1310f, 450f, "Losses", Profile.losses.toString())
        StatTile(760f, 700f, "Best win streak", Profile.bestStreak.toString())
        StatTile(1310f, 700f, "Time played", Profile.formatTime(Profile.totalMs(now)))

        Box(at(0f, 1006f, 1920f, 4f).background(Edge))
        Box(at(0f, 1010f, 1920f, 70f).background(Band))
        Box(at(900f, 1025f, 930f, 40f), contentAlignment = Alignment.CenterEnd) {
            Txt("D-pad: move  ·  OK: change picture or name  ·  Back: close", 24f, Cream, FontWeight.Medium)
        }
    }
}

@Composable
private fun StatTile(x: Float, y: Float, label: String, value: String) {
    val shape = RoundedCornerShape(20.dp)
    Box(at(x, y, 520f, 220f).clip(shape).background(TileBg).border(3.dp, Gold.copy(alpha = 0.5f), shape)) {
        Txt(label, 28f, Soft, FontWeight.Medium, modifier = at(32f, 34f, 456f))
        FitTxt(value, 84f, Gold, FontWeight.Black, modifier = at(32f, 86f, 456f))
    }
}
