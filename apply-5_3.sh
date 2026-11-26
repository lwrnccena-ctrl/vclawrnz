#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 5.2 -> 5.3: SETTINGS button on the main page opens a settings page with switches for speech, mandatory sapaw,
# value of ace, value of king and value of 4 of a kind (all saved).
# Run from the project root:  sh apply-5_3.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-5_3.patch" <<'PATCH_EOF'
--- a53/README.md
+++ b53/README.md
@@ -56,3 +56,6 @@
 - CHANGE TABLE (on the result screen, or in the table view after a round) seats two other opponents picked at random, with fresh balances and no hit streak. The Hitter's Pot carries on, and the next round is dealt straight away.
 - Bogsie is a grandmother (lola). Her lines are all Tagalog and gentle (bogsieLines in Characters.kt). Her picture is assets/avatars/bogsie.jpg.
 - After a round: VIEW hides the result so you can see the whole table with everyone's hand open. The Bet and Hitter's Pot panels are hidden, and the dumped cards (oldest to latest) and the remaining deck are fanned out in two rows in the middle of the table; the last card of each row (latest dump / next draw) is pink. Back / RESULTS returns to the result.
+
+## Settings
+- The SETTINGS button (main page, top right) opens a page of switches, saved between launches: Speech, Mandatory sapaw, Value of ace, Value of king, Value of 4 of a kind. D-pad up/down moves, OK switches, Back closes. Switching a value off means that bonus is neither counted nor paid at the end of a round; switching Mandatory sapaw off lets you (and the AI) discard a card that fits a meld.
--- a53/app/build.gradle.kts
+++ b53/app/build.gradle.kts
@@ -12,8 +12,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 52
-        versionName = "5.2"
+        versionCode = 53
+        versionName = "5.3"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
--- a53/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
+++ b53/app/src/main/java/com/vclwrnz/tongitstv/MainActivity.kt
@@ -12,6 +12,7 @@
 import androidx.core.view.WindowInsetsCompat
 import androidx.core.view.WindowInsetsControllerCompat
 import com.vclwrnz.tongitstv.audio.SoundFx
+import com.vclwrnz.tongitstv.game.GameSettings
 import com.vclwrnz.tongitstv.audio.Speech
 import com.vclwrnz.tongitstv.ui.TableScreen
 import com.vclwrnz.tongitstv.ui.TableViewModel
@@ -25,6 +26,7 @@
     override fun onCreate(savedInstanceState: Bundle?) {
         super.onCreate(savedInstanceState)
         SoundFx.init(this)
+        GameSettings.load(this)
         Speech.enabled = getSharedPreferences("tongits", MODE_PRIVATE).getBoolean("voice", true)
         Speech.init(this)
         window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
--- a53/app/src/main/java/com/vclwrnz/tongitstv/game/GameSettings.kt
+++ b53/app/src/main/java/com/vclwrnz/tongitstv/game/GameSettings.kt
@@ -0,0 +1,39 @@
+package com.vclwrnz.tongitstv.game
+
+import android.content.Context
+import android.content.SharedPreferences
+import androidx.compose.runtime.getValue
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.setValue
+
+/** House rules you can switch on or off in the settings page (saved between launches). Everything is on by default. */
+object GameSettings {
+    private var prefs: SharedPreferences? = null
+
+    /** On: you can't discard a card that fits a meld on the table (it has to be sapawed). Off: you can. */
+    var mandatorySapaw by mutableStateOf(true)
+        private set
+    /** On: every ace you keep is paid by each opponent. */
+    var aceBonus by mutableStateOf(true)
+        private set
+    /** On: every king you keep is paid by each opponent. */
+    var kingBonus by mutableStateOf(true)
+        private set
+    /** On: every four of a kind kept in hand is paid by each opponent. */
+    var quadBonus by mutableStateOf(true)
+        private set
+
+    fun load(ctx: Context) {
+        val p = ctx.getSharedPreferences("tongits", Context.MODE_PRIVATE)
+        prefs = p
+        mandatorySapaw = p.getBoolean("set_sapaw", true)
+        aceBonus = p.getBoolean("set_ace", true)
+        kingBonus = p.getBoolean("set_king", true)
+        quadBonus = p.getBoolean("set_quad", true)
+    }
+
+    fun setMandatorySapaw(v: Boolean) { mandatorySapaw = v; prefs?.edit()?.putBoolean("set_sapaw", v)?.apply() }
+    fun setAceBonus(v: Boolean) { aceBonus = v; prefs?.edit()?.putBoolean("set_ace", v)?.apply() }
+    fun setKingBonus(v: Boolean) { kingBonus = v; prefs?.edit()?.putBoolean("set_king", v)?.apply() }
+    fun setQuadBonus(v: Boolean) { quadBonus = v; prefs?.edit()?.putBoolean("set_quad", v)?.apply() }
+}
--- a53/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsEngine.kt
+++ b53/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsEngine.kt
@@ -121,7 +121,7 @@
     }
 
     /** Sapaw is mandatory for the card you dump: you can't discard a card that fits an exposed meld. */
-    fun mustSapaw(card: Card): Boolean = players.any { t -> t.melds.any { m -> m.canSapaw(card) } }
+    fun mustSapaw(card: Card): Boolean = GameSettings.mandatorySapaw && players.any { t -> t.melds.any { m -> m.canSapaw(card) } }
 
     private fun discard(card: Card): Boolean {
         val me = currentPlayer
--- a53/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
+++ b53/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
@@ -131,18 +131,20 @@
  * tiles, OK picks one. Only [active] while it is the page being shown.
  */
 @Composable
-internal fun ModePicker(active: Boolean, slide: () -> Float, focusMode: GameMode, onPick: (GameMode) -> Unit) {
+internal fun ModePicker(
+    active: Boolean, slide: () -> Float, focus: Int, settingsOpen: Boolean, onSettings: () -> Unit, onPick: (GameMode) -> Unit,
+) {
     val density = LocalDensity.current.density
-    val ctx = LocalContext.current
     val classicFocus = remember { FocusRequester() }
     val jokerFocus = remember { FocusRequester() }
-    var voiceOn by remember { mutableStateOf(Speech.enabled) }
+    val settingsFocus = remember { FocusRequester() }
+    val hintAlpha by animateFloatAsState(if (settingsOpen) 0f else 1f, tween(200), label = "hintAlpha")
     val clock = rememberInfiniteTransition(label = "menu").animateFloat(
         0f, 1f, infiniteRepeatable(tween(16000, easing = LinearEasing)), label = "clock",
     )
     LaunchedEffect(active) {
         if (active) {
-            val target = if (focusMode == GameMode.JOKER_SAGA) jokerFocus else classicFocus
+            val target = when (focus) { 1 -> jokerFocus; 2 -> settingsFocus; else -> classicFocus }
             repeat(10) { try { target.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
         }
     }
@@ -188,39 +190,35 @@
             }
         }
       }
-      // The speech button and the hint stay where they are and just fade out.
+      // The settings button and the hint stay where they are and just fade out.
       Box(Modifier.fillMaxSize().graphicsLayer { alpha = 1f - slide() }) {
-        SpeechToggle(voiceOn) {
-            voiceOn = !voiceOn
-            Speech.enabled = voiceOn
-            if (!voiceOn) Speech.stop()
-            ctx.getSharedPreferences("tongits", android.content.Context.MODE_PRIVATE).edit().putBoolean("voice", voiceOn).apply()
-        }
+        SettingsButton(settingsFocus, onSettings)
         // The hint sits in your bar, like on the bet selection.
-        Box(at(1000f, 1020f, 830f, 40f), contentAlignment = Alignment.CenterEnd) {
+        Box(at(1000f, 1020f, 830f, 40f).graphicsLayer { alpha = hintAlpha }, contentAlignment = Alignment.CenterEnd) {
             Txt("D-pad or swipe: choose  ·  OK: play  ·  Back: exit", 24f, Cream, FontWeight.Medium)
         }
       }
     }
 }
 
-/** Top-right button on the main page: turns the opponents' spoken voices on or off (saved). */
+/** Top-right button on the main page: opens the settings page. */
 @Composable
-private fun SpeechToggle(on: Boolean, onToggle: () -> Unit) {
+private fun SettingsButton(focusRequester: FocusRequester, onOpen: () -> Unit) {
     var focused by remember { mutableStateOf(false) }
     val shape = RoundedCornerShape(16.dp)
     Box(at(1450f, 34f, 410f, 80f)) {
-        Box(at(0f, 8f, 410f, 72f).clip(shape).background(if (on) MenuGoldDk else MenuGoldDk2))   // the button's edge
+        Box(at(0f, 8f, 410f, 72f).clip(shape).background(MenuGoldDk))   // the button's edge
         Box(
             Modifier.size(410.dp, 72.dp)
-                .clip(shape).background(if (on) Gold else Color(0xFF1A0710))
+                .clip(shape).background(Gold)
                 .border(if (focused) 6.dp else 3.dp, if (focused) Color.White else Gold, shape)
+                .focusRequester(focusRequester)
                 .onFocusChanged { focused = it.isFocused }
-                .clickable { SoundFx.click(); onToggle() },
+                .clickable { SoundFx.click(); onOpen() },
             contentAlignment = Alignment.Center,
         ) {
-            Box(at(20f, 6f, 370f, 8f).clip(RoundedCornerShape(4.dp)).background(Color.White.copy(alpha = if (on) 0.35f else 0.1f)))
-            Txt(if (on) "SPEECH: ON" else "SPEECH: OFF", 32f, if (on) Ink else Gold, FontWeight.Black, center = true)
+            Box(at(20f, 6f, 370f, 8f).clip(RoundedCornerShape(4.dp)).background(Color.White.copy(alpha = 0.35f)))
+            Txt("SETTINGS", 32f, Ink, FontWeight.Black, spacing = 3f, center = true)
         }
     }
 }
--- a53/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
+++ b53/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
@@ -0,0 +1,120 @@
+package com.vclwrnz.tongitstv.ui
+
+import androidx.compose.animation.core.animateFloatAsState
+import androidx.compose.animation.core.tween
+import androidx.compose.foundation.background
+import androidx.compose.foundation.border
+import androidx.compose.foundation.clickable
+import androidx.compose.foundation.gestures.detectTapGestures
+import androidx.compose.foundation.layout.Box
+import androidx.compose.foundation.layout.fillMaxSize
+import androidx.compose.foundation.layout.size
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
+import com.vclwrnz.tongitstv.audio.Speech
+import com.vclwrnz.tongitstv.game.GameSettings
+import kotlinx.coroutines.delay
+
+private val PanelBg = Color(0xFF1A0710)
+private val PanelEdge = Color(0xFF5A400C)
+private val RowBg = Color(0xFF260C18)
+
+/**
+ * The settings page, laid over the main page: one row per switch. D-pad up/down moves between the rows, OK switches the
+ * focused one, Back closes it. It fades in and out. Everything is saved the moment it changes.
+ */
+@Composable
+internal fun SettingsScreen(open: Boolean) {
+    val ctx = LocalContext.current
+    val fade by animateFloatAsState(if (open) 1f else 0f, tween(220), label = "settingsFade")
+    if (fade <= 0f && !open) return
+    val first = remember { FocusRequester() }
+    var speechOn by remember { mutableStateOf(Speech.enabled) }
+    LaunchedEffect(open) {
+        if (open) repeat(10) { try { first.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
+    }
+    val shape = RoundedCornerShape(26.dp)
+    Box(
+        Modifier.fillMaxSize().graphicsLayer { alpha = fade }
+            .background(Color(0xB0080206))
+            .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the main page behind
+    ) {
+        Box(at(310f, 280f, 1300f, 670f)) {
+            Box(at(0f, 16f, 1300f, 670f).clip(shape).background(PanelEdge))
+            Box(Modifier.size(1300.dp, 670.dp).clip(shape).background(PanelBg).border(4.dp, Gold, shape)) {
+                Box(at(14f, 14f, 1272f, 642f).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(16.dp)))
+                Txt("SETTINGS", 54f, Gold, FontWeight.Black, spacing = 8f, center = true, modifier = at(0f, 24f, 1300f))
+                SettingRow(
+                    "Speech", "Opponents speak their lines out loud", speechOn, at(60f, 112f, 1180f, 94f), first,
+                ) {
+                    speechOn = !speechOn
+                    Speech.enabled = speechOn
+                    if (!speechOn) Speech.stop()
+                    ctx.getSharedPreferences("tongits", android.content.Context.MODE_PRIVATE).edit().putBoolean("voice", speechOn).apply()
+                }
+                SettingRow(
+                    "Mandatory sapaw", "A card that fits a meld on the table can't be discarded", GameSettings.mandatorySapaw,
+                    at(60f, 220f, 1180f, 94f), null,
+                ) { GameSettings.setMandatorySapaw(!GameSettings.mandatorySapaw) }
+                SettingRow(
+                    "Value of ace", "Each ace you keep is paid by every opponent (a tenth of the stake)", GameSettings.aceBonus,
+                    at(60f, 328f, 1180f, 94f), null,
+                ) { GameSettings.setAceBonus(!GameSettings.aceBonus) }
+                SettingRow(
+                    "Value of king", "Each king you keep is paid by every opponent (a twentieth of the stake)", GameSettings.kingBonus,
+                    at(60f, 436f, 1180f, 94f), null,
+                ) { GameSettings.setKingBonus(!GameSettings.kingBonus) }
+                SettingRow(
+                    "Value of 4 of a kind", "Four of a kind kept in hand is paid by every opponent (the stake)", GameSettings.quadBonus,
+                    at(60f, 544f, 1180f, 94f), null,
+                ) { GameSettings.setQuadBonus(!GameSettings.quadBonus) }
+            }
+        }
+        Box(at(1000f, 1020f, 830f, 40f), contentAlignment = Alignment.CenterEnd) {
+            Txt("D-pad: move  ·  OK: switch on / off  ·  Back: close", 24f, Cream, FontWeight.Medium)
+        }
+    }
+}
+
+@Composable
+private fun SettingRow(
+    title: String, note: String, on: Boolean, modifier: Modifier, requester: FocusRequester?, onToggle: () -> Unit,
+) {
+    var focused by remember { mutableStateOf(false) }
+    val shape = RoundedCornerShape(18.dp)
+    Box(
+        modifier.clip(shape).background(RowBg)
+            .border(if (focused) 6.dp else 2.dp, if (focused) Color.White else Gold.copy(alpha = 0.4f), shape)
+            .then(if (requester != null) Modifier.focusRequester(requester) else Modifier)
+            .onFocusChanged { focused = it.isFocused }
+            .clickable { SoundFx.click(); onToggle() },
+    ) {
+        Txt(title, 34f, Cream, FontWeight.Black, modifier = at(30f, 10f, 860f))
+        Txt(note, 22f, Cream.copy(alpha = 0.75f), FontWeight.Medium, modifier = at(30f, 56f, 900f))
+        val pill = RoundedCornerShape(28.dp)
+        Box(
+            at(980f, 17f, 170f, 60f).clip(pill).background(if (on) Gold else PanelBg).border(3.dp, Gold, pill),
+            contentAlignment = Alignment.Center,
+        ) {
+            Txt(if (on) "ON" else "OFF", 32f, if (on) Ink else Gold, FontWeight.Black, center = true)
+        }
+    }
+}
--- a53/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b53/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -110,7 +110,8 @@
     // slide out to the left and the bet selection slides in from the right (`slide` runs 0 -> 1).
     val atMenu = vm.mode == null && vm.pendingMode == null
     var chosen by remember { mutableStateOf(100) }   // opens on Las Vegas
-    var lastPick by remember { mutableStateOf(GameMode.CLASSIC) }
+    var menuFocus by remember { mutableStateOf(0) }   // where D-pad focus lands on the main page: 0 Classic, 1 Joker Saga, 2 Settings
+    var settingsOpen by remember { mutableStateOf(false) }
     val reveal = remember { Animatable(if (vm.mode != null && vm.pendingMode == null) 1f else 0f) }
     val t: () -> Float = remember { { reveal.value } }
     val slide = remember { Animatable(if (atMenu) 0f else 1f) }
@@ -132,6 +133,7 @@
     }
     val showSelection by remember { derivedStateOf { vm.pendingMode != null || reveal.value < 0.3f } }
     BackHandler(enabled = true) { onQuit() }
+    BackHandler(enabled = settingsOpen) { settingsOpen = false }
     BackHandler(enabled = s.showDumped) { s.showDumped = false }
     BackHandler(enabled = s.viewing) { s.viewing = false }
     BackHandler(enabled = s.showDeck) { s.showDeck = false }
@@ -217,14 +219,16 @@
                 }
             }
             if (showMenu) ModePicker(
-                active = atMenu, slide = slideV, focusMode = lastPick,
-                onPick = { lastPick = it; vm.choosePending(it) },
+                active = atMenu && !settingsOpen, slide = slideV, focus = menuFocus, settingsOpen = settingsOpen,
+                onSettings = { menuFocus = 2; settingsOpen = true },
+                onPick = { menuFocus = if (it == GameMode.JOKER_SAGA) 1 else 0; vm.choosePending(it) },
             )
             if (showSelection) BetSelection(
                 chosen = chosen, balance = vm.balance(), active = betting, t = t, slide = slideV,
                 onChoose = { chosen = it },
                 onPlay = { val m = vm.pendingMode; if (m != null) vm.startMode(m, emptyList(), chosen, deal = false) },
             )
+            SettingsScreen(open = settingsOpen && atMenu)
             for (f in s.fx.toList()) key(f.id) { FxView(f, s) }
             Banner(s)
             for (b in s.chipFlights.toList()) key(b.id) { ChipFlight(s, b) }
@@ -1794,7 +1798,16 @@
                     }
                 }
                 Spacer(Modifier.height(8.dp))
-                Txt("Paid by each opponent per card kept (hand or melds): Ace ${s.aceValue} · King ${s.kingValue}  |  Four of a kind kept in hand: ${s.quadValue}  |  Losing a fight: ${s.fightPenalty} to the winner", 20f, Cream)
+                val perCard = listOfNotNull(
+                    if (GameSettings.aceBonus) "Ace ${s.aceValue}" else null,
+                    if (GameSettings.kingBonus) "King ${s.kingValue}" else null,
+                ).joinToString(" · ")
+                val paidLine = listOfNotNull(
+                    if (perCard.isNotEmpty()) "Paid by each opponent per card kept (hand or melds): $perCard" else null,
+                    if (GameSettings.quadBonus) "Four of a kind kept in hand: ${s.quadValue}" else null,
+                    "Losing a fight: ${s.fightPenalty} to the winner",
+                ).joinToString("  |  ")
+                Txt(paidLine, 20f, Cream)
                 Spacer(Modifier.height(14.dp))
                 val won = s.delta >= 0
                 Txt(
--- a53/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
+++ b53/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
@@ -703,9 +703,10 @@
         for (p in 0..2) {
             val hand = state.handOf(p).map { it.card }
             val laid = state.melds[p].flatMap { it.cards }
-            state.aceCount[p] = (hand + laid).count { it.rank == Rank.ACE }
-            state.kingCount[p] = (hand + laid).count { it.rank == Rank.KING }
-            state.quadCount[p] = hand.filter { !it.isJoker }.groupBy { it.rank }.count { it.value.size == 4 }
+            // A bonus switched off in the settings page counts nothing and pays nothing.
+            state.aceCount[p] = if (GameSettings.aceBonus) (hand + laid).count { it.rank == Rank.ACE } else 0
+            state.kingCount[p] = if (GameSettings.kingBonus) (hand + laid).count { it.rank == Rank.KING } else 0
+            state.quadCount[p] = if (GameSettings.quadBonus) hand.filter { !it.isJoker }.groupBy { it.rank }.count { it.value.size == 4 } else 0
         }
         val aceTotal = state.aceCount.sum()
         val kingTotal = state.kingCount.sum()
@@ -856,7 +857,7 @@
     /** Sapaw is mandatory for the card you dump: if the card you picked to discard fits a meld, refuse. */
     private fun selectMandatorySapaw(): Boolean {
         val c = state.selected.singleOrNull() ?: return false
-        if (players.any { pl -> pl.melds.any { it.canSapaw(c) } }) {
+        if (GameSettings.mandatorySapaw && players.any { pl -> pl.melds.any { it.canSapaw(c) } }) {
             flash("That card fits a meld - sapaw it instead of discarding")
             return true   // the card stays selected, so SAPAW works right away
         }
PATCH_EOF
patch -p1 < "$T/ui-5_3.patch" || { echo "Patch failed. Is this the 5.2 project?"; exit 1; }
rm -f "$T/ui-5_3.patch"
echo "Done: 5.3 applied. Commit and push to build."
