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

/** The waiting room: shows the room code and who has sat down. The table opens by itself when the server deals. */
@Composable
internal fun OnlineScreen(open: Boolean, link: OnlineLink?, onStart: () -> Unit, onCancel: () -> Unit) {
    val fade by animateFloatAsState(if (open) 1f else 0f, tween(220), label = "onlineFade")
    if (fade <= 0f && !open) return
    val first = remember { FocusRequester() }
    LaunchedEffect(open) {
        if (open) repeat(10) { try { first.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }
    val code = link?.code
    val host = link != null && link.you == 0 && code != null && link.error == null
    Box(
        Modifier.fillMaxSize().graphicsLayer { alpha = fade }.background(Color(0xFF1A0710))
            .pointerInput(Unit) { detectTapGestures { } }
    ) {
        Txt("ONLINE", 72f, Gold, FontWeight.Black, serif = true, spacing = 10f, center = true, modifier = at(0f, 90f, 1920f))
        Txt(onlineModeTitle(link?.mode), 34f, OnlineSoft, FontWeight.Bold, spacing = 6f, center = true, modifier = at(0f, 178f, 1920f))
        Txt(link?.error ?: link?.status ?: "", 40f, if (link?.error != null) Color(0xFFF09595) else Cream, FontWeight.Medium, center = true, modifier = at(0f, 230f, 1920f))
        if (code != null) {
            Txt("ROOM CODE  ·  share it with friends", 28f, OnlineSoft, FontWeight.Medium, center = true, modifier = at(0f, 330f, 1920f))
            Txt(code, 130f, Gold, FontWeight.Black, spacing = 24f, center = true, modifier = at(0f, 380f, 1920f))
        }
        link?.seats?.forEachIndexed { i, s ->
            val label = if (s.name == "(empty)") "waiting..." else s.name + (if (i == link.you) "  (you)" else "")
            Txt(label, 38f, if (s.name == "(empty)") OnlineSoft else Cream, FontWeight.Bold, center = true, modifier = at(0f, 590f + i * 64f, 1920f))
        }
        if (host) OnlineButton("START NOW", at(620f, 850f, 320f, 90f), null, onStart)
        OnlineButton("CANCEL", at(if (host) 980f else 800f, 850f, 320f, 90f), first, onCancel)
        Txt(if (host) "START NOW fills empty seats with bots" else "The game starts by itself", 26f, OnlineSoft, FontWeight.Medium, center = true, modifier = at(0f, 980f, 1920f))
    }
}

@Composable
private fun OnlineButton(text: String, modifier: Modifier, requester: FocusRequester?, onClick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(24.dp)
    Box(
        modifier.clip(shape).background(Gold)
            .border(if (focused) 8.dp else 3.dp, if (focused) Color.White else Gold, shape)
            .then(if (requester != null) Modifier.focusRequester(requester) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .clickable { SoundFx.click(); onClick() },
        contentAlignment = Alignment.Center,
    ) { Txt(text, 36f, Color(0xFF1B1B1B), FontWeight.Black, center = true) }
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
