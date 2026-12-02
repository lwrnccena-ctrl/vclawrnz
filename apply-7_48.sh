#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.48: HOW TO PLAY, a live tutorial. A new HOW TO PLAY button on the main page (under SETTINGS) opens three intro pages
# (the screens, the game modes, the controls), then a PRACTICE table against two computer players. A coach panel at the top reads the
# live game (whose turn, draw or act, which cards you picked) and says what to do next: DRAW, MELD, SAPAW, DISCARD, FIGHT. Practice
# rounds save nothing and pay nothing: balance, coins, Hitter's Pot, profile stats and rounds played stay as they were.
# Run from the project root:  sh apply-7_48.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
TS=app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
[ -f "$TS" ] || { echo "TableState.kt not found."; exit 1; }
grep -q 'fun startTutorial' "$TS" && { echo "Already applied. Nothing changed."; exit 0; }
grep -q 'versionName = "7.47"' app/build.gradle.kts || { echo "This patch is for 7.47. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/tutorial.patch" <<'PATCH_EOF'
diff -ruN a/app/build.gradle.kts b/app/build.gradle.kts
--- a/app/build.gradle.kts	2026-12-02 21:53:53.365454250 +0000
+++ b/app/build.gradle.kts	2026-12-02 21:53:53.417000104 +0000
@@ -15,8 +15,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 117
-        versionName = "7.47"
+        versionCode = 118
+        versionName = "7.48"
         // Where the online server lives (set serverUrl in gradle.properties, e.g. wss://tongits-xxxx.a.run.app/ws)
         buildConfigField("String", "SERVER_URL", "\"${project.findProperty("serverUrl") ?: "wss://YOUR-SERVER/ws"}\"")
     }
diff -ruN a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-12-02 21:53:53.365611543 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-12-02 21:53:53.420128970 +0000
@@ -274,6 +274,28 @@
     }
 }
 
+/** Under SETTINGS on the main page: opens the HOW TO PLAY tutorial. */
+@Composable
+private fun HowToButton(focusRequester: FocusRequester, onOpen: () -> Unit) {
+    var focused by remember { mutableStateOf(false) }
+    val shape = RoundedCornerShape(16.dp)
+    Box(at(1450f, 134f, 410f, 80f)) {
+        Box(at(0f, 8f, 410f, 72f).clip(shape).background(MenuGoldDk))   // the button's edge
+        Box(
+            Modifier.size(410.dp, 72.dp)
+                .clip(shape).background(Gold)
+                .border(if (focused) 6.dp else 3.dp, if (focused) Color.White else Gold, shape)
+                .focusRequester(focusRequester)
+                .onFocusChanged { focused = it.isFocused }
+                .clickable { SoundFx.click(); onOpen() },
+            contentAlignment = Alignment.Center,
+        ) {
+            Box(at(20f, 6f, 370f, 8f).clip(RoundedCornerShape(4.dp)).background(Color.White.copy(alpha = 0.35f)))
+            Txt("HOW TO PLAY", 32f, Ink, FontWeight.Black, spacing = 3f, center = true)
+        }
+    }
+}
+
 /** A raised slab: cast shadow, a visible edge, a glossy top and an inner bevel. The focused one lifts, hovers and glows. */
 @Composable
 private fun ModeCard(
@@ -489,19 +511,20 @@
 @Composable
 internal fun HomePicker(
     active: Boolean, slide: () -> Float, focus: Int, settingsOpen: Boolean, onSettings: () -> Unit,
-    onOffline: () -> Unit, onOnline: () -> Unit, coins: Int = 0, onSwap: () -> Unit = {},
+    onOffline: () -> Unit, onOnline: () -> Unit, coins: Int = 0, onSwap: () -> Unit = {}, onTutorial: () -> Unit = {},
 ) {
     val density = LocalDensity.current.density
     val offlineFocus = remember { FocusRequester() }
     val onlineFocus = remember { FocusRequester() }
     val settingsFocus = remember { FocusRequester() }
+    val howFocus = remember { FocusRequester() }
     val hintAlpha by animateFloatAsState(if (settingsOpen) 0f else 1f, tween(200), label = "homeHint")
     val clock: State<Float> = rememberInfiniteTransition(label = "home").animateFloat(
         0f, 1f, infiniteRepeatable(tween(16000, easing = LinearEasing)), label = "homeClock",
     )
     LaunchedEffect(active) {
         if (active) {
-            val target = when (focus) { 1 -> onlineFocus; 3 -> settingsFocus; else -> offlineFocus }
+            val target = when (focus) { 1 -> onlineFocus; 3 -> settingsFocus; 4 -> howFocus; else -> offlineFocus }
             repeat(10) { try { target.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
         }
     }
@@ -540,6 +563,7 @@
       }
       Box(Modifier.fillMaxSize().graphicsLayer { alpha = 1f - slide() }) {
         SettingsButton(settingsFocus, onSettings)
+        HowToButton(howFocus, onTutorial)
         SwapButton(coins > 0, onSwap)
         Box(at(1000f, 1020f, 830f, 40f).graphicsLayer { alpha = hintAlpha }, contentAlignment = Alignment.CenterEnd) {
             Txt("D-pad or swipe: choose  ·  OK: select  ·  Back: exit", 24f, Cream, FontWeight.Medium)
diff -ruN a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt	2026-12-02 21:53:53.365574651 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt	2026-12-02 21:53:53.419747395 +0000
@@ -121,6 +121,7 @@
     var settingsOpen by remember { mutableStateOf(false) }
     var profileOpen by remember { mutableStateOf(false) }   // the full-screen profile (press your portrait in the bottom bar)
     var onlineOpen by remember { mutableStateOf(false) }    // the online waiting room
+    var tutorialOpen by remember { mutableStateOf(false) }  // the HOW TO PLAY introduction pages (on top of the main page)
     val ctx = androidx.compose.ui.platform.LocalContext.current
     val onlineLink = Online.link
     var connecting by remember { mutableStateOf(false) }   // PLAY ONLINE pressed: the game is connecting to its server
@@ -278,8 +279,9 @@
                 }
             }
             if (showHome) HomePicker(
-                active = atMenu && menuPage == 0 && !settingsOpen && !profileOpen && !onlineOpen, slide = homeV, focus = homeFocus, settingsOpen = settingsOpen,
+                active = atMenu && menuPage == 0 && !settingsOpen && !profileOpen && !onlineOpen && !tutorialOpen, slide = homeV, focus = homeFocus, settingsOpen = settingsOpen,
                 onSettings = { homeFocus = 3; settingsOpen = true },
+                onTutorial = { homeFocus = 4; tutorialOpen = true },
                 onOffline = { homeFocus = 0; menuFocus = 0; menuSub = 1; menuPage = 1 },
                 onOnline = { if (!connecting) needNet { connecting = true; Online.prepare(ctx) } },
                 coins = vm.coins, onSwap = { vm.swapCoin() },
@@ -305,7 +307,7 @@
                 onChoose = { chosen = it },
                 onPlay = { val m = vm.pendingMode; if (m != null) vm.startMode(m, emptyList(), chosen, deal = false) },
             )
-            if ((atMenu || betting) && !settingsOpen && !profileOpen && !onlineOpen) ProfileButton { profileOpen = true }
+            if ((atMenu || betting) && !settingsOpen && !profileOpen && !onlineOpen && !tutorialOpen) ProfileButton { profileOpen = true }
             ProfileScreen(open = profileOpen && (atMenu || betting), onClose = { profileOpen = false })
             SettingsScreen(
                 open = settingsOpen && atMenu, onProfile = { settingsOpen = false; profileOpen = true }, onClose = { settingsOpen = false },
@@ -316,8 +318,10 @@
                 onStart = { Online.link?.send(org.json.JSONObject().put("t", "start")) },
                 onCancel = { Online.cancel(); onlineOpen = false },
             )
+            TutorialIntro(open = tutorialOpen && atMenu, onClose = { tutorialOpen = false }, onStart = { tutorialOpen = false; vm.startTutorial() })
             for (f in s.fx.toList()) key(f.id) { FxView(f, s) }
             Banner(s)
+            TutorialCoach(vm)
             ConnectionBar(onlineLink)
             Notice(noticeText, noticeTick)
             TrialClock(vm)
diff -ruN a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt	2026-12-02 21:53:53.365542197 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt	2026-12-02 21:53:53.417935649 +0000
@@ -156,6 +156,7 @@
 
 class TableState(val human: Int = 0) {
     var online by mutableStateOf(false)                   // an online table: no chips change hands, opponents are real people
+    var tutorial by mutableStateOf(false)                 // the HOW TO PLAY practice table: a coach explains each move and nothing is saved or paid
     var cast by mutableStateOf(listOf(YOU, ROSTER[0], ROSTER[1]))   // you + the two opponents (look + name)
     val names: List<String> get() = cast.mapIndexed { i, c -> if (i == human) com.vclwrnz.tongitstv.game.Profile.username else c.name }
     val sprites = mutableStateMapOf<Card, Sprite>()
@@ -709,6 +710,7 @@
     fun startMode(m: GameMode, opponents: List<String>, chosenStake: Int = currentStake(), deal: Boolean = true) {
         controller.stop()
         state.online = false
+        state.tutorial = false
         pendingMode = null
         state.chips = balance()
         state.coverStake = 0
@@ -745,6 +747,41 @@
     }
 
     /**
+     * HOW TO PLAY: a practice Classic table against two computer players at the 100 bet. Nothing is saved or paid: the balance, the
+     * coins, the Hitter's Pot, your profile stats and the rounds count stay exactly as they were (see the `tutorial` checks in
+     * settle / startRound / exitToMenu). A coach panel (TutorialCoach) explains each move as the game reaches it. The table screen
+     * deals the first round, as it does after the bet selection.
+     */
+    fun startTutorial() {
+        controller.stop()
+        state.online = false
+        state.tutorial = true
+        pendingMode = null
+        state.chips = balance()
+        state.coverStake = 0
+        state.stake = DEFAULT_STAKE
+        mode = GameMode.CLASSIC
+        engine = TongitsEngine(players, jokers = false, mandatorySapaw = { GameSettings.mandatorySapaw })
+        controller = GameController(
+            engine, TongitsTableUi(state, ::settle, ::willPayout), viewModelScope, humanIndex = 0,
+            thinkMs = 900L, stepMs = 600L,   // a little slower than normal, so a new player can follow
+            styleOf = { seat -> styleFor(state.cast[seat].name) },
+        )
+        state.streak = 0
+        state.deckSize = 52
+        state.cast = listOf(YOU, ROSTER[0], ROSTER[1])
+        state.sessionStart = listOf(state.chips, oppStartFor(state.stake), oppStartFor(state.stake))
+        state.potCarry = 0
+        state.hitter = -1; state.hits = 0
+        for (p in 1..2) state.oppChips[p] = oppStartFor(state.stake)
+        for (p in 0..2) state.roundsWon[p] = 0
+        state.round = 0
+        dealer = 0
+        state.reset(); state.dealingNow = false
+        state.pot = satAdd(state.potCarry, state.potAnte * 3)
+    }
+
+    /**
      * Opens an ONLINE table from a connected [link] (the table screen calls this once the server has dealt). A friendly game:
      * the stake is 0, so no chips change hands. The opponents are real players (or the server's bots); you always sit at seat 0
      * and the others are turned around to match.
@@ -753,6 +790,7 @@
         controller.stop()
         pendingMode = null
         state.online = true
+        state.tutorial = false
         state.chips = link.startBals.getOrNull(link.you) ?: OnlineAccount.chips   // the online balance, never the offline one
         state.coverStake = 0
         state.stake = ONLINE_STAKE
@@ -806,23 +844,25 @@
     fun exitToMenu() {
         controller.stop()
         val wasOnline = state.online
+        val wasTutorial = state.tutorial
         state.online = false
         clockJob?.cancel(); state.clockOn = false; state.challengeLeft = 0f; state.streak = 0
         // Backed out of a dealt round before touching a card or making any move: the bet and the pot payment come back.
         if (state.anteHeld && !state.humanActed && state.result == null) {
             state.chips = satAdd(state.chips, state.stake + state.potAnte)
-            if (!wasOnline) prefs.edit().putInt("bank", state.chips).apply()
+            if (!wasOnline && !wasTutorial) prefs.edit().putInt("bank", state.chips).apply()
         }
         state.anteHeld = false
         // Leaving the game room: the Hitter's Pot and the hit streak start over next time.
         if (mode != null) {
             state.potCarry = 0; state.hitter = -1; state.hits = 0
-            if (!wasOnline) prefs.edit().putInt(key("pot_carry"), 0).putInt(key("hitter"), -1).putInt(key("hits"), 0).apply()
+            if (!wasOnline && !wasTutorial) prefs.edit().putInt(key("pot_carry"), 0).putInt(key("hitter"), -1).putInt(key("hits"), 0).apply()
         }
         state.challenge?.complete(false)
         state.coverStake = 0
         pendingMode = null
         mode = null
+        state.tutorial = false
         // The main page is drawn by the table screen now, so nothing of the old round may stay behind it.
         state.reset(); state.dealingNow = false
     }
@@ -842,8 +882,10 @@
     private fun settle(r: GameResult) {
         state.anteHeld = false
         dealer = r.winner   // the winner deals next: first card, 13 cards, first to dump
-        state.roundsPlayed++
-        prefs.edit().putInt("rounds_played", state.roundsPlayed).apply()
+        if (!state.tutorial) {
+            state.roundsPlayed++
+            prefs.edit().putInt("rounds_played", state.roundsPlayed).apply()
+        }
         val payout = willPayout(r)
         val potBefore = state.pot
         if (isHit(r)) {
@@ -852,7 +894,7 @@
             state.hitter = -1; state.hits = 0
         }
         val youWon = r.winner == state.human
-        if (!state.online) com.vclwrnz.tongitstv.game.Profile.recordGame(youWon)   // online games count in your online stats (the server keeps them)
+        if (!state.online && !state.tutorial) com.vclwrnz.tongitstv.game.Profile.recordGame(youWon)   // online games count in your online stats (the server keeps them)
         state.roundsWon[r.winner]++
         // The bet is separate: whoever wins the round takes it, every round.
         var delta = if (youWon) state.bet - state.stake else -state.stake
@@ -920,11 +962,11 @@
             state.burnNet[p] -= pay
             state.burnNet[r.winner] += pay
         }
-        if (!state.online) prefs.edit().putInt("bank", state.chips).putInt(key("pot_carry"), state.potCarry)
+        if (!state.online && !state.tutorial) prefs.edit().putInt("bank", state.chips).putInt(key("pot_carry"), state.potCarry)
             .putInt(key("hitter"), state.hitter).putInt(key("hits"), state.hits).apply()
         // Coins: one for each new bet tier your balance has reached, and now and then one turns up in the deck.
-        val tierCoins = if (state.online) 0 else claimTierCoins(state.chips)
-        val deckCoin = if (!state.online && Math.random() < COIN_DECK_CHANCE) 1 else 0
+        val tierCoins = if (state.online || state.tutorial) 0 else claimTierCoins(state.chips)
+        val deckCoin = if (!state.online && !state.tutorial && Math.random() < COIN_DECK_CHANCE) 1 else 0
         if (tierCoins + deckCoin > 0) {
             addCoins(tierCoins + deckCoin)
             val why = listOfNotNull(
@@ -933,7 +975,7 @@
             ).joinToString(" · ")
             toast("+${tierCoins + deckCoin} COIN  ·  $why")
         }
-        CloudSave.sync()   // saves your progress to your Google account when you are signed in
+        if (!state.tutorial) CloudSave.sync()   // saves your progress to your Google account when you are signed in
     }
 
     /**
@@ -987,7 +1029,7 @@
         state.round++
         var refilled = false
         if (state.chips < state.stake + state.potAnte) { state.chips = REFILL_BALANCE; refilled = true }   // out of chips at the 100 game: refill 1,000
-        val swapped = if (state.online) null else replaceBrokeOpponents()   // online: the opponents are real players
+        val swapped = if (state.online || state.tutorial) null else replaceBrokeOpponents()   // online: the opponents are real players
         state.chips -= state.stake + state.potAnte
         state.anteHeld = true; state.humanActed = false
         for (p in 1..2) {
@@ -1004,7 +1046,7 @@
             state.burst(seatChipPos(p), HIT_POS, 5, p * 250L + 120L)  // and adds the stake to the Hitter's Pot
         }
         state.pot = satAdd(state.potCarry, state.potAnte * 3)   // carried Hitter's Pot + everyone's pot payment
-        if (!state.online) prefs.edit().putInt("bank", state.chips).apply()   // the online balance is kept by the server
+        if (!state.online && !state.tutorial) prefs.edit().putInt("bank", state.chips).apply()   // the online balance is kept by the server
         startClock()
         controller.start(dealer)
     }
diff -ruN a/app/src/main/java/com/vclwrnz/tongitstv/ui/TutorialCoach.kt b/app/src/main/java/com/vclwrnz/tongitstv/ui/TutorialCoach.kt
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TutorialCoach.kt	1970-01-01 00:00:00.000000000 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TutorialCoach.kt	2026-12-02 21:54:19.885269874 +0000
@@ -0,0 +1,157 @@
+package com.vclwrnz.tongitstv.ui
+
+import androidx.activity.compose.BackHandler
+import androidx.compose.foundation.Image
+import androidx.compose.foundation.background
+import androidx.compose.foundation.border
+import androidx.compose.foundation.clickable
+import androidx.compose.foundation.layout.Box
+import androidx.compose.foundation.layout.Column
+import androidx.compose.foundation.layout.fillMaxSize
+import androidx.compose.foundation.layout.offset
+import androidx.compose.foundation.layout.padding
+import androidx.compose.foundation.layout.size
+import androidx.compose.foundation.layout.width
+import androidx.compose.foundation.shape.RoundedCornerShape
+import androidx.compose.runtime.Composable
+import androidx.compose.runtime.LaunchedEffect
+import androidx.compose.runtime.getValue
+import androidx.compose.runtime.mutableStateOf
+import androidx.compose.runtime.remember
+import androidx.compose.runtime.setValue
+import androidx.compose.ui.Modifier
+import androidx.compose.ui.draw.clip
+import androidx.compose.ui.focus.FocusRequester
+import androidx.compose.ui.focus.focusRequester
+import androidx.compose.ui.graphics.Color
+import androidx.compose.ui.layout.ContentScale
+import androidx.compose.ui.text.font.FontWeight
+import androidx.compose.ui.unit.dp
+import androidx.compose.ui.zIndex
+import com.vclwrnz.tongitstv.audio.SoundFx
+import com.vclwrnz.tongitstv.game.Meld
+import com.vclwrnz.tongitstv.game.Phase
+import com.vclwrnz.tongitstv.game.meldCandidates
+import kotlinx.coroutines.delay
+
+// ---------------------------------------------------------------------------------------------------------------------
+// HOW TO PLAY. Two parts:
+//  1. TutorialIntro: three full-screen pages on top of the main page (the screens, the game modes, the controls). The last OK
+//     calls vm.startTutorial(), which opens a practice table.
+//  2. TutorialCoach: a panel at the top of that table. It reads the live game (whose turn, which phase, which cards you picked)
+//     and says what to do next, so it works with any deal; nothing is scripted.
+// ---------------------------------------------------------------------------------------------------------------------
+
+/** Title and text for the coach panel, from the state of the table right now. */
+internal fun coachText(s: TableState): Pair<String, String> {
+    val me = s.human
+    val mine = s.handOf(me).map { it.card }
+    val myTurn = s.turn == me && s.result == null && s.challenge == null && s.revealed
+    val sel = s.selected.toList()
+    val fitsTable: (com.vclwrnz.tongitstv.game.Card) -> Boolean = { c -> s.melds.any { ml -> ml.any { m -> Meld.isValid(m.cards + c) } } }
+    return when {
+        s.result != null ->
+            "ROUND OVER" to "The winner takes the bet. VIEW lets you look at every hand. NEXT ROUND deals again. Practice rounds never use your chips."
+        s.dealingNow || !s.revealed ->
+            "DEALING" to "The dealer gets 13 cards and plays first. Everyone else gets 12. Your hand turns face up when the dealing is done."
+        !myTurn ->
+            "${s.names.getOrNull(s.turn) ?: "Opponent"}'S TURN" to "Watch what they take, lay down and throw away. The cards they discard pile up in the middle, and you may TAKE the top one if it helps."
+        s.phase == Phase.DRAW -> {
+            val fight = if (s.melds[me].isNotEmpty()) " You have a meld down, so you may also FIGHT: hold OK to end the round on points." else ""
+            "YOUR TURN: DRAW" to "Press DRAW (2) or select the deck for a new card. TAKE (3) grabs the top discard, but only if it makes a meld with your cards (they light up blue).$fight"
+        }
+        sel.isEmpty() -> when {
+            meldCandidates(mine).any { m -> m.none { it.isJoker } } ->
+                "YOU CAN MELD" to "A meld is 3 or 4 of a kind, or 3 or more in a row of one suit. Select the cards with OK, then press MELD (4). MELD with nothing selected lists your options."
+            mine.any(fitsTable) ->
+                "YOU CAN SAPAW" to "A card in your hand fits a meld on the table. Select it, then press SAPAW (5) to add it."
+            else ->
+                "NO MELD YET" to "Every turn ends with a DISCARD. Select the card you need least and press DISCARD (6). HAND'S VALUE on the right counts the cards outside combos: lowest wins a fight."
+        }
+        sel.size >= 3 && Meld.isValid(sel) -> "READY TO MELD" to "Those cards make a meld. Press MELD (4) to lay them on the table."
+        sel.size == 1 && fitsTable(sel[0]) -> "SAPAW" to "That card fits a meld on the table. Press SAPAW (5) to add it there."
+        sel.size == 1 -> "DISCARD" to "Press DISCARD (6) to throw that card away and end your turn. Select a different card to change your mind."
+        else -> "NOT A MELD YET" to "Those cards don't make a set or a run. Select a card again to unselect it."
+    }
+}
+
+/** The coach panel, top centre of the practice table. */
+@Composable
+internal fun TutorialCoach(vm: TableViewModel) {
+    val s = vm.state
+    if (!s.tutorial || vm.mode == null) return
+    val (title, body) = coachText(s)
+    val shape = RoundedCornerShape(24.dp)
+    Box(
+        Modifier.zIndex(250f).offset(430.dp, 10.dp).width(960.dp)
+            .clip(shape).frosted(shape, Color(0xE60B0409)).border(3.dp, Gold, shape)
+            .padding(horizontal = 26.dp, vertical = 12.dp),
+    ) {
+        Column {
+            Txt(title, 30f, Gold, FontWeight.Black, spacing = 2f)
+            Txt(body, 22f, Cream, FontWeight.Medium)
+            Txt("HOW TO PLAY  ·  practice table, no chips are won or lost  ·  Back: leave", 17f, Color(0xFFE0A030), FontWeight.Medium)
+        }
+    }
+}
+
+/** The three introduction pages. [open] is true while they are showing; OK goes on, Back goes back (and closes on the first page). */
+@Composable
+internal fun TutorialIntro(open: Boolean, onClose: () -> Unit, onStart: () -> Unit) {
+    var page by remember { mutableStateOf(0) }
+    val focus = remember { FocusRequester() }
+    val offline = rememberTileArt("tile_offline")
+    val online = rememberTileArt("tile_online")
+    val classic = rememberTileArt("tile_classic")
+    val joker = rememberTileArt("tile_joker")
+    val time = rememberTileArt("tile_time")
+    LaunchedEffect(open) { if (open) page = 0 }
+    LaunchedEffect(open, page) {
+        if (open) repeat(10) { try { focus.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
+    }
+    if (!open) return
+    BackHandler(enabled = true) { if (page > 0) page-- else onClose() }
+    @Composable
+    fun pic(bmp: androidx.compose.ui.graphics.ImageBitmap?, x: Float, y: Float, w: Float, h: Float) {
+        if (bmp != null) Image(bmp, null, Modifier.offset(x.dp, y.dp).size(w.dp, h.dp), contentScale = ContentScale.Fit)
+    }
+    Box(
+        Modifier.zIndex(300f).fillMaxSize().background(Color(0xF20B0409))
+            .focusRequester(focus)
+            .clickable { SoundFx.click(); if (page < 2) page++ else onStart() },
+    ) {
+        Txt("HOW TO PLAY", 28f, Color(0xFFE0A030), FontWeight.Bold, spacing = 6f, center = true, modifier = at(0f, 54f, 1920f))
+        when (page) {
+            0 -> {
+                Txt("TWO WAYS TO PLAY", 64f, Gold, FontWeight.Black, spacing = 3f, center = true, modifier = at(0f, 110f, 1920f))
+                pic(offline, 250f, 250f, 560f, 447f)
+                pic(online, 1110f, 250f, 560f, 447f)
+                Txt("PLAY OFFLINE: against two computer players", 30f, Cream, FontWeight.Bold, center = true, modifier = at(190f, 720f, 680f))
+                Txt("PLAY ONLINE: real players, by quick match or a room code", 30f, Cream, FontWeight.Bold, center = true, modifier = at(1050f, 720f, 680f))
+                Txt("SETTINGS is at the top right. Your chips, coins and SWAP are at the bottom. Select your portrait for your profile.", 26f, Cream, FontWeight.Medium, center = true, modifier = at(260f, 840f, 1400f))
+            }
+            1 -> {
+                Txt("CHOOSE YOUR GAME", 64f, Gold, FontWeight.Black, spacing = 3f, center = true, modifier = at(0f, 110f, 1920f))
+                pic(classic, 170f, 270f, 460f, 367f)
+                pic(joker, 730f, 270f, 460f, 367f)
+                pic(time, 1290f, 270f, 460f, 367f)
+                Txt("CLASSIC: 52 cards, no jokers", 28f, Cream, FontWeight.Bold, center = true, modifier = at(150f, 660f, 500f))
+                Txt("JOKER SAGA: jokers join the deck", 28f, Cream, FontWeight.Bold, center = true, modifier = at(710f, 660f, 500f))
+                Txt("TIME TRIAL: a clock on every turn", 28f, Cream, FontWeight.Bold, center = true, modifier = at(1270f, 660f, 500f))
+                Txt("Then pick your bet. Every player puts it in each round and the winner takes it. Higher bets unlock new places.", 26f, Cream, FontWeight.Medium, center = true, modifier = at(260f, 800f, 1400f))
+            }
+            else -> {
+                Txt("THE CONTROLS", 64f, Gold, FontWeight.Black, spacing = 3f, center = true, modifier = at(0f, 110f, 1920f))
+                Txt("D-pad or swipe: move   ·   OK or tap: select", 36f, Cream, FontWeight.Bold, center = true, modifier = at(0f, 290f, 1920f))
+                Txt("2 DRAW   ·   3 TAKE   ·   4 MELD   ·   5 SAPAW   ·   6 DISCARD   ·   1 SORT", 36f, Cream, FontWeight.Bold, center = true, modifier = at(0f, 370f, 1920f))
+                Txt("Hold OK: call FIGHT (you need a meld on the table)", 36f, Cream, FontWeight.Bold, center = true, modifier = at(0f, 450f, 1920f))
+                Txt("Back: leave the table", 36f, Cream, FontWeight.Bold, center = true, modifier = at(0f, 530f, 1920f))
+                Txt("Next is a practice round on a real table. A coach tells you what to do at every step, and no chips are won or lost.", 28f, Gold, FontWeight.Medium, center = true, modifier = at(260f, 700f, 1400f))
+            }
+        }
+        Txt(
+            "${page + 1} / 3   ·   " + (if (page < 2) "OK: next" else "OK: START PRACTICE") + "   ·   Back: " + (if (page > 0) "previous" else "close"),
+            26f, Cream, FontWeight.Medium, center = true, modifier = at(0f, 990f, 1920f),
+        )
+    }
+}
PATCH_EOF
patch -p1 --dry-run < "$T/tutorial.patch" >/dev/null || { echo "Patch doesn't fit your files. Nothing changed."; rm -f "$T/tutorial.patch"; exit 1; }
patch -p1 < "$T/tutorial.patch" && echo "Done: 7.48 applied." || echo "Patch failed."
rm -f "$T/tutorial.patch"
