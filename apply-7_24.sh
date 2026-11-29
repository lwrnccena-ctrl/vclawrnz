#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.24: PROFILE. Press your portrait in the bottom bar (main page or bet selection) or the new Profile row in Settings to
# open a full-screen profile: press the big picture to choose a photo, press the name to type a new one. It shows rank, games
# played, win rate, wins, losses, best win streak and time played (days, hours, mins). Your picture and name also show in game.
# Games, wins and time are counted from this update on. Works from 7.23.
# Run from the project root:  sh apply-7_24.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
grep -q 'versionName = "7.24"' app/build.gradle.kts && { echo "7.24 is already applied. Nothing changed."; exit 0; }
grep -q 'versionName = "7.23"' app/build.gradle.kts || { echo "Apply 7.23 first. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/profile.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
@@ -39,6 +39,7 @@
         super.onCreate(savedInstanceState)
         SoundFx.init(this)
         GameSettings.load(this)
+        com.vclwrnz.tongitstv.game.Profile.load(this)
         CardArt.init(this)
         Speech.enabled = getSharedPreferences("tongits", MODE_PRIVATE).getBoolean("voice", true)
         Speech.init(this)
@@ -79,9 +80,9 @@
         return super.dispatchKeyEvent(event)
     }
 
-    override fun onResume() { super.onResume(); MenuMusic.resume(); CloudSave.refresh() }
+    override fun onResume() { super.onResume(); MenuMusic.resume(); CloudSave.refresh(); com.vclwrnz.tongitstv.game.Profile.onResume() }
 
-    override fun onPause() { MenuMusic.suspend(); super.onPause() }
+    override fun onPause() { com.vclwrnz.tongitstv.game.Profile.onPause(); MenuMusic.suspend(); super.onPause() }
 
     override fun onDestroy() { handler.removeCallbacks(longPress); if (isFinishing) { Speech.shutdown(); MenuMusic.release() }; super.onDestroy() }
 
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/Profile.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/Profile.kt
@@ -0,0 +1,127 @@
+package com.vclwrnz.tongitstv.game
+
+import android.content.Context
+import android.content.SharedPreferences
+import android.graphics.Bitmap
+import android.graphics.BitmapFactory
+import android.net.Uri
+import android.os.SystemClock
+import androidx.compose.runtime.getValue
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.setValue
+import androidx.compose.ui.graphics.ImageBitmap
+import androidx.compose.ui.graphics.asImageBitmap
+import java.io.File
+import kotlin.math.roundToInt
+
+/** Ranks, by total wins. */
+enum class PlayerRank(val title: String, val minWins: Int) {
+    ROOKIE("ROOKIE", 0), REGULAR("REGULAR", 25), HIGH_ROLLER("HIGH ROLLER", 75), SHARK("SHARK", 200), LEGEND("LEGEND", 500)
+}
+
+/**
+ * Your profile (saved between launches): username, picture, games played, wins, best win streak, rank and the time you have
+ * spent in the game. Games are counted from the update that added the profile. Time counts while the app is on screen.
+ */
+object Profile {
+    const val DEFAULT_NAME = "You"
+    const val MAX_NAME = 14
+
+    private var prefs: SharedPreferences? = null
+    private var dir: File? = null
+
+    var username by mutableStateOf(DEFAULT_NAME)
+        private set
+    var picture by mutableStateOf<ImageBitmap?>(null)
+        private set
+    var games by mutableStateOf(0)
+        private set
+    var wins by mutableStateOf(0)
+        private set
+    var bestStreak by mutableStateOf(0)
+        private set
+
+    private var streak = 0
+    private var playMs = 0L
+    private var startedAt = 0L
+
+    val losses: Int get() = games - wins
+    /** Whole percent of games won (0 with no games). */
+    val winRate: Int get() = if (games == 0) 0 else (wins * 100f / games).roundToInt()
+    val rank: PlayerRank get() = PlayerRank.values().last { wins >= it.minWins }
+    val nextRank: PlayerRank? get() = PlayerRank.values().firstOrNull { it.minWins > wins }
+    /** How far you are from your rank to the next one, 0..1 (1 at the top rank). */
+    val rankProgress: Float
+        get() {
+            val n = nextRank ?: return 1f
+            val r = rank
+            return ((wins - r.minWins).toFloat() / (n.minWins - r.minWins)).coerceIn(0f, 1f)
+        }
+
+    fun load(ctx: Context) {
+        val app = ctx.applicationContext
+        val p = app.getSharedPreferences("tongits", Context.MODE_PRIVATE)
+        prefs = p
+        dir = app.filesDir
+        username = (p.getString("pf_name", DEFAULT_NAME) ?: DEFAULT_NAME).ifBlank { DEFAULT_NAME }
+        games = p.getInt("pf_games", 0)
+        wins = p.getInt("pf_wins", 0)
+        bestStreak = p.getInt("pf_best", 0)
+        streak = p.getInt("pf_streak", 0)
+        playMs = p.getLong("pf_ms", 0L)
+        picture = try {
+            val f = File(app.filesDir, "profile.jpg")
+            if (f.exists()) BitmapFactory.decodeFile(f.absolutePath)?.asImageBitmap() else null
+        } catch (_: Exception) { null }
+    }
+
+    /** A round finished: [won] is true when you won it. */
+    fun recordGame(won: Boolean) {
+        games++
+        if (won) { wins++; streak++; if (streak > bestStreak) bestStreak = streak } else streak = 0
+        prefs?.edit()?.putInt("pf_games", games)?.putInt("pf_wins", wins)?.putInt("pf_best", bestStreak)?.putInt("pf_streak", streak)?.apply()
+    }
+
+    fun setName(v: String) {
+        val n = v.trim().take(MAX_NAME)
+        username = if (n.isEmpty()) DEFAULT_NAME else n
+        prefs?.edit()?.putString("pf_name", username)?.apply()
+    }
+
+    /** Takes the picked photo, crops the middle square, shrinks it to 256x256 and keeps it. Returns false if it could not be read. */
+    fun setPicture(ctx: Context, uri: Uri): Boolean {
+        return try {
+            val cr = ctx.contentResolver
+            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
+            cr.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
+            var sample = 1
+            while (bounds.outWidth / (sample * 2) >= 512 && bounds.outHeight / (sample * 2) >= 512) sample *= 2
+            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
+            val src = cr.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) } ?: return false
+            val side = minOf(src.width, src.height)
+            val square = Bitmap.createBitmap(src, (src.width - side) / 2, (src.height - side) / 2, side, side)
+            val out = Bitmap.createScaledBitmap(square, 256, 256, true)
+            File(dir ?: ctx.applicationContext.filesDir, "profile.jpg").outputStream().use { out.compress(Bitmap.CompressFormat.JPEG, 90, it) }
+            picture = out.asImageBitmap()
+            true
+        } catch (_: Exception) { false }
+    }
+
+    fun onResume() { startedAt = SystemClock.elapsedRealtime() }
+
+    fun onPause() {
+        if (startedAt > 0L) {
+            playMs += SystemClock.elapsedRealtime() - startedAt
+            startedAt = 0L
+            prefs?.edit()?.putLong("pf_ms", playMs)?.apply()
+        }
+    }
+
+    /** Total time in the game, including the session that is running now ([now] is SystemClock.elapsedRealtime()). */
+    fun totalMs(now: Long): Long = playMs + (if (startedAt > 0L) now - startedAt else 0L)
+
+    fun formatTime(ms: Long): String {
+        val m = ms / 60000L
+        return "${m / 1440L}d ${(m % 1440L) / 60L}h ${m % 60L}m"
+    }
+}
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/Characters.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/Characters.kt
@@ -1,6 +1,7 @@
 package com.vclwrnz.tongitstv.ui
 
 import android.graphics.BitmapFactory
+import com.vclwrnz.tongitstv.game.Profile
 import androidx.compose.foundation.Canvas
 import androidx.compose.foundation.Image
 import androidx.compose.runtime.remember
@@ -187,6 +188,13 @@
 
 @Composable
 fun Portrait(c: Persona, modifier: Modifier = Modifier) {
+    if (c.name == YOU.name) {   // your own picture, if you chose one in the profile
+        val mine = Profile.picture
+        if (mine != null) {
+            Image(mine, c.name, modifier.clipToBounds(), contentScale = ContentScale.Crop, filterQuality = FilterQuality.Low)
+            return
+        }
+    }
     val avatar = rememberAvatar(c.name)
     if (avatar != null) {
         Image(avatar, c.name, modifier.clipToBounds(), contentScale = ContentScale.Crop, filterQuality = FilterQuality.Low)
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/ProfileScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/ProfileScreen.kt
@@ -0,0 +1,184 @@
+package com.vclwrnz.tongitstv.ui
+
+import android.app.AlertDialog
+import android.content.Context
+import android.os.SystemClock
+import android.text.InputFilter
+import android.view.WindowManager
+import android.widget.EditText
+import android.widget.Toast
+import androidx.activity.compose.rememberLauncherForActivityResult
+import androidx.activity.result.contract.ActivityResultContracts
+import androidx.compose.animation.core.animateFloatAsState
+import androidx.compose.animation.core.tween
+import androidx.compose.foundation.background
+import androidx.compose.foundation.border
+import androidx.compose.foundation.clickable
+import androidx.compose.foundation.gestures.detectTapGestures
+import androidx.compose.foundation.layout.Box
+import androidx.compose.foundation.layout.fillMaxHeight
+import androidx.compose.foundation.layout.fillMaxSize
+import androidx.compose.foundation.layout.width
+import androidx.compose.foundation.shape.RoundedCornerShape
+import androidx.compose.runtime.Composable
+import androidx.compose.runtime.LaunchedEffect
+import androidx.compose.runtime.getValue
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.remember
+import androidx.compose.runtime.setValue
+import androidx.compose.ui.Alignment
+import androidx.compose.ui.Modifier
+import androidx.compose.ui.draw.clip
+import androidx.compose.ui.focus.FocusRequester
+import androidx.compose.ui.focus.focusRequester
+import androidx.compose.ui.focus.onFocusChanged
+import androidx.compose.ui.graphics.Color
+import androidx.compose.ui.graphics.graphicsLayer
+import androidx.compose.ui.input.pointer.pointerInput
+import androidx.compose.ui.platform.LocalContext
+import androidx.compose.ui.text.font.FontWeight
+import androidx.compose.ui.unit.dp
+import com.vclwrnz.tongitstv.audio.SoundFx
+import com.vclwrnz.tongitstv.game.Profile
+import kotlinx.coroutines.delay
+
+private val Felt = Color(0xFF4A0E18)
+private val Band = Color(0xFF120609)
+private val Edge = Color(0xFF5A400C)
+private val TileBg = Color(0xFF260C18)
+private val Soft = Color(0xFFE8D9B0)
+
+/** The portrait in your bottom bar on the main page and the bet selection: press it (OK or touch) to open the profile. */
+@Composable
+internal fun ProfileButton(onOpen: () -> Unit) {
+    var focused by remember { mutableStateOf(false) }
+    Box(
+        at(90f, 982f, 94f, 94f)
+            .then(if (focused) Modifier.border(6.dp, Color.White) else Modifier)
+            .onFocusChanged { focused = it.isFocused }
+            .clickable { SoundFx.click(); onOpen() },
+    )
+}
+
+private fun askName(ctx: Context) {
+    val input = EditText(ctx).apply {
+        setText(Profile.username)
+        setSingleLine(true)
+        filters = arrayOf(InputFilter.LengthFilter(Profile.MAX_NAME))
+        setSelection(text.length)
+    }
+    val dialog = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)
+        .setTitle("Your name")
+        .setView(input)
+        .setPositiveButton("Save") { _, _ -> Profile.setName(input.text.toString()) }
+        .setNegativeButton("Cancel", null)
+        .create()
+    dialog.window?.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE)
+    dialog.show()
+}
+
+/**
+ * The full-screen profile page. The big picture and the name are the two things you can press: the picture opens the photo
+ * picker, the name opens a box to type a new one. Beside them: rank, games, win rate, wins, losses, best streak, time played.
+ */
+@Composable
+internal fun ProfileScreen(open: Boolean, onClose: () -> Unit) {
+    val ctx = LocalContext.current
+    val fade by animateFloatAsState(if (open) 1f else 0f, tween(220), label = "profileFade")
+    if (fade <= 0f && !open) return
+    val first = remember { FocusRequester() }
+    var now by remember { mutableStateOf(SystemClock.elapsedRealtime()) }
+    LaunchedEffect(open) {
+        if (open) repeat(10) { try { first.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
+    }
+    LaunchedEffect(open) {
+        while (open) { now = SystemClock.elapsedRealtime(); delay(1000) }
+    }
+    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
+        if (uri != null && !Profile.setPicture(ctx, uri)) Toast.makeText(ctx, "Couldn't use that picture", Toast.LENGTH_SHORT).show()
+    }
+    val pickPhoto: () -> Unit = {
+        try { picker.launch("image/*") } catch (_: Exception) { Toast.makeText(ctx, "No photo picker on this device", Toast.LENGTH_SHORT).show() }
+    }
+    var avFocus by remember { mutableStateOf(false) }
+    var nameFocus by remember { mutableStateOf(false) }
+    var backFocus by remember { mutableStateOf(false) }
+    val avShape = RoundedCornerShape(18.dp)
+    val nameShape = RoundedCornerShape(16.dp)
+    Box(
+        Modifier.fillMaxSize().graphicsLayer { alpha = fade }.background(Felt)
+            .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the page behind
+    ) {
+        Box(at(0f, 0f, 1920f, 120f).background(Band))
+        Box(at(0f, 120f, 1920f, 4f).background(Edge))
+        Txt("PROFILE", 54f, Gold, FontWeight.Black, spacing = 10f, center = true, modifier = at(0f, 28f, 1920f))
+        val backShape = RoundedCornerShape(14.dp)
+        Box(
+            at(50f, 30f, 190f, 60f).clip(backShape)
+                .border(if (backFocus) 5.dp else 2.dp, if (backFocus) Color.White else Gold.copy(alpha = 0.6f), backShape)
+                .onFocusChanged { backFocus = it.isFocused }
+                .clickable { SoundFx.click(); onClose() },
+            contentAlignment = Alignment.Center,
+        ) { Txt("< BACK", 28f, Cream, FontWeight.Black, center = true) }
+
+        // The big picture (press to change it)
+        Box(
+            at(200f, 210f, 380f, 380f).clip(avShape).background(Color(0xFF3A2F6B))
+                .border(if (avFocus) 8.dp else 4.dp, if (avFocus) Color.White else Gold, avShape)
+                .focusRequester(first)
+                .onFocusChanged { avFocus = it.isFocused }
+                .clickable { SoundFx.click(); pickPhoto() },
+        ) { Portrait(YOU, Modifier.fillMaxSize()) }
+        Box(at(536f, 546f, 76f, 76f).clip(RoundedCornerShape(38.dp)).background(Gold), contentAlignment = Alignment.Center) {
+            Txt("+", 58f, Ink, FontWeight.Black, center = true)
+        }
+
+        // The name (press to type a new one)
+        Box(
+            at(130f, 650f, 520f, 100f).clip(nameShape).background(TileBg)
+                .border(if (nameFocus) 6.dp else 3.dp, if (nameFocus) Color.White else Gold.copy(alpha = 0.6f), nameShape)
+                .onFocusChanged { nameFocus = it.isFocused }
+                .clickable { SoundFx.click(); askName(ctx) },
+        ) {
+            FitTxt(Profile.username, 46f, Cream, FontWeight.Black, modifier = at(30f, 22f, 360f))
+            Txt("EDIT", 22f, Gold, FontWeight.Black, spacing = 2f, modifier = at(420f, 36f, 90f))
+        }
+
+        // Rank and the way to the next one
+        val pill = RoundedCornerShape(30.dp)
+        Box(at(240f, 780f, 300f, 60f).clip(pill).background(Gold), contentAlignment = Alignment.Center) {
+            Txt(Profile.rank.title, 28f, Ink, FontWeight.Black, spacing = 2f, center = true)
+        }
+        Box(at(130f, 870f, 520f, 18f).clip(RoundedCornerShape(9.dp)).background(Color(0xFF2A0F1A))) {
+            Box(Modifier.fillMaxHeight().width((520f * Profile.rankProgress).dp).background(Gold))
+        }
+        val next = Profile.nextRank
+        Txt(
+            if (next != null) "${next.minWins - Profile.wins} wins to ${next.title}" else "TOP RANK",
+            26f, Soft, FontWeight.Medium, center = true, modifier = at(130f, 900f, 520f),
+        )
+
+        // The stats
+        StatTile(760f, 200f, "Games played", Profile.games.toString())
+        StatTile(1310f, 200f, "Win rate", if (Profile.games == 0) "-" else "${Profile.winRate}%")
+        StatTile(760f, 450f, "Wins", Profile.wins.toString())
+        StatTile(1310f, 450f, "Losses", Profile.losses.toString())
+        StatTile(760f, 700f, "Best win streak", Profile.bestStreak.toString())
+        StatTile(1310f, 700f, "Time played", Profile.formatTime(Profile.totalMs(now)))
+
+        Box(at(0f, 1006f, 1920f, 4f).background(Edge))
+        Box(at(0f, 1010f, 1920f, 70f).background(Band))
+        Box(at(900f, 1025f, 930f, 40f), contentAlignment = Alignment.CenterEnd) {
+            Txt("D-pad: move  ·  OK: change picture or name  ·  Back: close", 24f, Cream, FontWeight.Medium)
+        }
+    }
+}
+
+@Composable
+private fun StatTile(x: Float, y: Float, label: String, value: String) {
+    val shape = RoundedCornerShape(20.dp)
+    Box(at(x, y, 520f, 220f).clip(shape).background(TileBg).border(3.dp, Gold.copy(alpha = 0.5f), shape)) {
+        Txt(label, 28f, Soft, FontWeight.Medium, modifier = at(32f, 34f, 456f))
+        FitTxt(value, 84f, Gold, FontWeight.Black, modifier = at(32f, 86f, 456f))
+    }
+}
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
@@ -55,7 +55,7 @@
  * focused one, Back closes it. It fades in and out. Everything is saved the moment it changes.
  */
 @Composable
-internal fun SettingsScreen(open: Boolean) {
+internal fun SettingsScreen(open: Boolean, onProfile: () -> Unit = {}) {
     val ctx = LocalContext.current
     val fade by animateFloatAsState(if (open) 1f else 0f, tween(220), label = "settingsFade")
     if (fade <= 0f && !open) return
@@ -67,35 +67,38 @@
     val shape = RoundedCornerShape(26.dp)
     // The TV build has no Google account row (no cloud save there), so its panel is the shorter one.
     val tv = BuildConfig.IS_TV
-    val panelH = if (tv) 876f else 968f
+    val panelH = if (tv) 892f else 976f
     Box(
         Modifier.fillMaxSize().graphicsLayer { alpha = fade }
             .background(Color(0xB0080206))
             .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the main page behind
     ) {
-        Box(at(310f, if (tv) 90f else 40f, 1300f, panelH)) {
+        Box(at(310f, if (tv) 70f else 20f, 1300f, panelH)) {
             Box(at(0f, 16f, 1300f, panelH).clip(shape).background(PanelEdge))
             Box(Modifier.size(1300.dp, panelH.dp).clip(shape).background(PanelBg).border(4.dp, Gold, shape)) {
                 Box(at(14f, 14f, 1272f, panelH - 28f).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(16.dp)))
                 Txt("SETTINGS", 54f, Gold, FontWeight.Black, spacing = 8f, center = true, modifier = at(0f, 24f, 1300f))
                 // Volume (master: music, voices, effects) and SFX (card sounds only). Left/right changes it, or touch and drag.
                 SliderCell(
-                    "Volume", GameSettings.masterVolume, at(60f, 112f, 580f, 88f), first,
+                    "Volume", GameSettings.masterVolume, at(60f, 112f, 580f, 80f), first,
                     { GameSettings.updateVolume(it); MenuMusic.applyVolume() }, { SoundFx.click() },
                 )
                 SliderCell(
-                    "SFX", GameSettings.sfxVolume, at(660f, 112f, 580f, 88f), null,
+                    "SFX", GameSettings.sfxVolume, at(660f, 112f, 580f, 80f), null,
                     { GameSettings.updateSfx(it) }, { SoundFx.click() },
                 )
                 SettingRow(
+                    "Profile", "Your picture, name, rank and stats", true, at(60f, 196f, 1180f, 80f), null, pillText = "OPEN",
+                ) { onProfile() }
+                SettingRow(
                     "Interaction", "Opponents react during play with short lines and reactions", GameSettings.interaction,
-                    at(60f, 208f, 1180f, 88f), null,
+                    at(60f, 280f, 1180f, 80f), null,
                 ) {
                     GameSettings.updateInteraction(!GameSettings.interaction)
                     if (!GameSettings.interaction) Speech.stop()
                 }
                 SettingRow(
-                    "Speech", "Opponents speak their lines out loud (needs Interaction on)", speechOn, at(60f, 300f, 1180f, 88f), null,
+                    "Speech", "Opponents speak their lines out loud (needs Interaction on)", speechOn, at(60f, 364f, 1180f, 80f), null,
                 ) {
                     speechOn = !speechOn
                     Speech.enabled = speechOn
@@ -104,23 +107,23 @@
                 }
                 SettingRow(
                     "Mandatory sapaw", "A card that fits a meld on the table can't be discarded", GameSettings.mandatorySapaw,
-                    at(60f, 392f, 1180f, 88f), null,
+                    at(60f, 448f, 1180f, 80f), null,
                 ) { GameSettings.updateMandatorySapaw(!GameSettings.mandatorySapaw) }
                 SettingRow(
                     "Value of ace", "Each ace you keep is paid by every opponent (a tenth of the stake)", GameSettings.aceBonus,
-                    at(60f, 484f, 1180f, 88f), null,
+                    at(60f, 532f, 1180f, 80f), null,
                 ) { GameSettings.updateAceBonus(!GameSettings.aceBonus) }
                 SettingRow(
                     "Value of king", "Each king you keep is paid by every opponent (a twentieth of the stake)", GameSettings.kingBonus,
-                    at(60f, 576f, 1180f, 88f), null,
+                    at(60f, 616f, 1180f, 80f), null,
                 ) { GameSettings.updateKingBonus(!GameSettings.kingBonus) }
                 SettingRow(
                     "Value of 4 of a kind", "Four of a kind kept in hand is paid by every opponent (the stake)", GameSettings.quadBonus,
-                    at(60f, 668f, 1180f, 88f), null,
+                    at(60f, 700f, 1180f, 80f), null,
                 ) { GameSettings.updateQuadBonus(!GameSettings.quadBonus) }
                 SettingRow(
                     "Graphics", "Low: plain table, still menu, lighter shadows. Smoother on a slow TV",
-                    !GameSettings.lowGraphics, at(60f, 760f, 1180f, 88f), null, pillText = if (GameSettings.lowGraphics) "LOW" else "HIGH",
+                    !GameSettings.lowGraphics, at(60f, 784f, 1180f, 80f), null, pillText = if (GameSettings.lowGraphics) "LOW" else "HIGH",
                 ) { GameSettings.updateGraphics(if (GameSettings.lowGraphics) GraphicsLevel.HIGH else GraphicsLevel.LOW) }
                 if (!tv) SettingRow(
                     "Google account",
@@ -129,7 +132,7 @@
                         CloudSave.signedIn -> "Saving to ${CloudSave.account ?: "your Google account"}: loads when you sign in"
                         else -> "Sign in to save your progress and load it on any device"
                     },
-                    CloudSave.signedIn, at(60f, 852f, 1180f, 88f), null, pillText = if (CloudSave.signedIn) "LINKED" else "SIGN IN",
+                    CloudSave.signedIn, at(60f, 868f, 1180f, 80f), null, pillText = if (CloudSave.signedIn) "LINKED" else "SIGN IN",
                 ) { CloudSave.signIn() }
             }
         }
@@ -153,10 +156,10 @@
             .clickable { SoundFx.click(); onToggle() },
     ) {
         Txt(title, 34f, Cream, FontWeight.Black, modifier = at(30f, 10f, 860f))
-        Txt(note, 22f, Cream.copy(alpha = 0.75f), FontWeight.Medium, modifier = at(30f, 56f, 900f))
+        Txt(note, 21f, Cream.copy(alpha = 0.75f), FontWeight.Medium, modifier = at(30f, 52f, 900f))
         val pill = RoundedCornerShape(28.dp)
         Box(
-            at(980f, 14f, 170f, 60f).clip(pill).background(if (on) Gold else PanelBg).border(3.dp, Gold, pill),
+            at(980f, 10f, 170f, 60f).clip(pill).background(if (on) Gold else PanelBg).border(3.dp, Gold, pill),
             contentAlignment = Alignment.Center,
         ) {
             Txt(pillText ?: (if (on) "ON" else "OFF"), 32f, if (on) Ink else Gold, FontWeight.Black, center = true)
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -119,6 +119,7 @@
     var chosen by remember { mutableStateOf(100) }   // opens on Las Vegas
     var menuFocus by remember { mutableStateOf(0) }   // where D-pad focus lands on the main page: 0 Classic, 1 Joker Saga, 2 Time Trial, 3 Settings
     var settingsOpen by remember { mutableStateOf(false) }
+    var profileOpen by remember { mutableStateOf(false) }   // the full-screen profile (press your portrait in the bottom bar)
     val reveal = remember { Animatable(if (vm.mode != null && vm.pendingMode == null) 1f else 0f) }
     val t: () -> Float = remember { { reveal.value } }
     val slide = remember { Animatable(if (atMenu) 0f else 1f) }
@@ -141,6 +142,7 @@
     val showSelection by remember { derivedStateOf { vm.pendingMode != null || reveal.value < 0.3f } }
     BackHandler(enabled = true) { onQuit() }
     BackHandler(enabled = settingsOpen) { settingsOpen = false }
+    BackHandler(enabled = profileOpen) { profileOpen = false }
     BackHandler(enabled = s.showDumped) { s.showDumped = false }
     BackHandler(enabled = s.viewing) { s.viewing = false }
     BackHandler(enabled = s.showPayout) { s.showPayout = false }
@@ -227,17 +229,19 @@
                 }
             }
             if (showMenu) ModePicker(
-                active = atMenu && !settingsOpen, slide = slideV, focus = menuFocus, settingsOpen = settingsOpen,
+                active = atMenu && !settingsOpen && !profileOpen, slide = slideV, focus = menuFocus, settingsOpen = settingsOpen,
                 onSettings = { menuFocus = 3; settingsOpen = true },
                 onPick = { menuFocus = when (it) { GameMode.JOKER_SAGA -> 1; GameMode.TIME_TRIAL -> 2; else -> 0 }; vm.choosePending(it) },
                 coins = vm.coins, onSwap = { vm.swapCoin() }, trialBest = vm.state.bestStreak, trialFastest = vm.state.fastestWin,
             )
             if (showSelection) BetSelection(
-                chosen = chosen, balance = vm.balance(), active = betting, t = t, slide = slideV,
+                chosen = chosen, balance = vm.balance(), active = betting && !profileOpen, t = t, slide = slideV,
                 onChoose = { chosen = it },
                 onPlay = { val m = vm.pendingMode; if (m != null) vm.startMode(m, emptyList(), chosen, deal = false) },
             )
-            SettingsScreen(open = settingsOpen && atMenu)
+            if ((atMenu || betting) && !settingsOpen && !profileOpen) ProfileButton { profileOpen = true }
+            ProfileScreen(open = profileOpen && (atMenu || betting), onClose = { profileOpen = false })
+            SettingsScreen(open = settingsOpen && atMenu, onProfile = { settingsOpen = false; profileOpen = true })
             for (f in s.fx.toList()) key(f.id) { FxView(f, s) }
             Banner(s)
             TrialClock(vm)
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
@@ -154,7 +154,7 @@
 
 class TableState(val human: Int = 0) {
     var cast by mutableStateOf(listOf(YOU, ROSTER[0], ROSTER[1]))   // you + the two opponents (look + name)
-    val names: List<String> get() = cast.map { it.name }
+    val names: List<String> get() = cast.mapIndexed { i, c -> if (i == human) com.vclwrnz.tongitstv.game.Profile.username else c.name }
     val sprites = mutableStateMapOf<Card, Sprite>()
     val melds: List<MutableList<Meld>> = List(3) { mutableStateListOf<Meld>() }
     val dumped = mutableStateListOf<Pair<Card, Int>>()   // oldest first, with who dumped it
@@ -804,6 +804,7 @@
             state.hitter = -1; state.hits = 0
         }
         val youWon = r.winner == state.human
+        com.vclwrnz.tongitstv.game.Profile.recordGame(youWon)
         state.roundsWon[r.winner]++
         // The bet is separate: whoever wins the round takes it, every round.
         var delta = if (youWon) state.bet - state.stake else -state.stake
PATCH_EOF
patch -p1 --dry-run < "$T/profile.patch" >/dev/null 2>&1 || { echo "Files do not match 7.23. Nothing changed."; exit 1; }
patch -p1 < "$T/profile.patch" || exit 1
sed -i 's/versionCode = 93/versionCode = 94/; s/versionName = "7.23"/versionName = "7.24"/' app/build.gradle.kts
find . -name '*.orig' -o -name '*.rej' | grep -v '/\.git/' | xargs rm -f 2>/dev/null
echo "Done: 7.24 (versionCode 94). Commit and push (git add -A && git commit -m 'profile screen 7.24' && git push)."
