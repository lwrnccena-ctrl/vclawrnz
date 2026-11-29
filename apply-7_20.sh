#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.20: TIME TRIAL mode, a third tile on the main page. 15 seconds a turn (shrinking by 1 s every 3 of your turns, down to 7),
# a clock bar above the action buttons (red over the last 5 s, soft ticks), the game plays for you on a timeout (you pay 10% of the stake
# into the Hitter's Pot), 2 freezes per round (key 9 or tap the bar), hot streak bonus (x1.1 ... x1.5 on what you win), 10 s to answer a
# fight (no answer = fold), faster opponents, and records (best streak, fastest win) shown on the tile.
# Works from 7.19. Run from the project root:  sh apply-7_20.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
python3 -c "import PIL" 2>/dev/null || { echo "Installing Pillow..."; pkg install -y python python-pillow || exit 1; }
[ -f app/src/main/assets/cards/ace_spades.png ] || { echo "Card pictures (assets/cards) not found. Nothing changed."; exit 1; }
J=app/src/main/java/com/vclwrnz/tongitstv
grep -q "TIME_TRIAL" "$J/game/Models.kt" && { echo "Time Trial is already applied. Nothing changed."; exit 0; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/tt_src.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/Models.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/Models.kt
@@ -13,10 +13,11 @@
     JOKER("JK", 14, 15)
 }
 
-/** The two ways to play: the traditional 52-card game, or Joker Saga (two jokers added to the deck). */
+/** The ways to play: the traditional 52-card game, Joker Saga (two jokers added to the deck), or Time Trial (52 cards, a clock on every turn). */
 enum class GameMode(val title: String, val jokers: Boolean) {
     CLASSIC("CLASSIC", false),
     JOKER_SAGA("JOKER SAGA", true),
+    TIME_TRIAL("TIME TRIAL", false),
 }
 
 data class Card(val rank: Rank, val suit: Suit) {
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
@@ -48,6 +48,19 @@
 const val SUPREME_FROM = 50000000
 /** After this many rounds played (counted across launches) the on-screen hint texts disappear for good. */
 const val HINT_ROUNDS = 10
+/** Time Trial: seconds you get for a turn at the start of a round. Every 3 of your turns the clock loses 1 second, down to TRIAL_MIN_SECONDS. */
+const val TRIAL_TURN_SECONDS = 15
+const val TRIAL_MIN_SECONDS = 7
+/** Time Trial: a timeout costs this percent of the stake, paid into the Hitter's Pot (the game then plays the turn for you). */
+const val TRIAL_FINE_PERCENT = 10
+/** Time Trial: freezes per round (key 9, or tap the clock), and how long each one stops your clock. */
+const val TRIAL_FREEZES = 2
+const val TRIAL_FREEZE_SECONDS = 5f
+/** Time Trial: seconds you get to answer a fight (a timeout folds). */
+const val TRIAL_FIGHT_SECONDS = 10f
+/** Time Trial: a turn finished with at least this share of its clock left builds the hot streak (x1.1 per step, up to TRIAL_MAX_STREAK steps = x1.5). */
+const val TRIAL_STREAK_SHARE = 0.5f
+const val TRIAL_MAX_STREAK = 5
 /** Burned (no meld when the deck ran out): you pay the round winner this many times the stake. */
 const val BURN_RATIO = 5
 /** The characters who sit at hard tables. */
@@ -221,6 +234,16 @@
     var justDealt = true
     var dealingNow by mutableStateOf(false)              // the deck is shown big while the cards are being dealt
     var countingCards by mutableStateOf(false)           // "Counting Cards" overlay while the round ends because the deck ran out
+    // ---- Time Trial (the clock itself runs in the view model)
+    var clockOn by mutableStateOf(false)                 // your turn clock is showing
+    var clockLeft by mutableStateOf(0f)                  // seconds left on it
+    var clockTotal by mutableStateOf(TRIAL_TURN_SECONDS.toFloat())   // how long this turn's clock is
+    var clockFrozen by mutableStateOf(0f)                // seconds of freeze left (the clock waits)
+    var freezes by mutableStateOf(TRIAL_FREEZES)         // freezes left this round
+    var streak by mutableStateOf(0)                      // quick turns in a row (a timeout resets it)
+    var challengeLeft by mutableStateOf(0f)              // seconds left to answer a fight (0 = no countdown)
+    var bestStreak by mutableStateOf(0)                  // records, saved between launches
+    var fastestWin by mutableStateOf(0)                  // seconds of a round you won, 0 = none yet
 
     fun reset() {
         for (i in 0..2) { aceCount[i] = 0; aceNet[i] = 0; kingCount[i] = 0; kingNet[i] = 0; quadCount[i] = 0; quadNet[i] = 0; fightNet[i] = 0; burnNet[i] = 0; potNet[i] = 0 }
@@ -228,6 +251,7 @@
         chat.clear(); sprites.clear(); melds.forEach { it.clear() }; dumped.clear(); selected.clear(); fresh.clear()
         stockCount = deckSize; countingCards = false; turn = 0; phase = Phase.DRAW; revealed = false; banner = null
         challenge = null; result = null; showDumped = false; seq = 0; justDealt = true; dealingNow = true; delta = 0; potCarried = false; hitWinner = -1; chipFlights.clear(); fx.clear(); sapawChoice = null; meldChoice = null; sapawedMelds.clear(); viewing = false; showDeck = false; stance.clear()
+        clockOn = false; clockFrozen = 0f; challengeLeft = 0f
     }
 
     /** On-screen rectangle of one exposed meld (same layout as [slots]). */
@@ -552,7 +576,11 @@
     private var controller = GameController(engine, TongitsTableUi(state, ::settle, ::willPayout), viewModelScope, humanIndex = 0, styleOf = { seat -> styleFor(state.cast[seat].name) })
     private var dealer = 0   // you start the first round
 
-    init { state.roundsPlayed = prefs.getInt("rounds_played", 0) }
+    init {
+        state.roundsPlayed = prefs.getInt("rounds_played", 0)
+        state.bestStreak = prefs.getInt("tt_best_streak", 0)
+        state.fastestWin = prefs.getInt("tt_fastest", 0)
+    }
 
     // ------------------------------------------------------------ coins
     /** Coins you own (saved). 1 coin = COIN_CHIPS chips; swap them on the main page. */
@@ -637,7 +665,11 @@
 
     /** Classic keeps the original saved keys; Joker Saga has its own balance and pot. */
     private fun key(name: String) = keyFor(mode, name)
-    private fun keyFor(m: GameMode?, name: String) = if (m == GameMode.JOKER_SAGA) "${name}_joker" else name
+    private fun keyFor(m: GameMode?, name: String) = when (m) {
+        GameMode.JOKER_SAGA -> "${name}_joker"
+        GameMode.TIME_TRIAL -> "${name}_time"
+        else -> name
+    }
 
     /** The main page's pick comes first; the bet screen opens next, and the table after that. */
     var pendingMode by mutableStateOf<GameMode?>(null)
@@ -671,7 +703,14 @@
         state.stake = if (state.chips >= needFor(chosenStake)) chosenStake else stakeFor(state.chips)
         mode = m
         engine = TongitsEngine(players, jokers = m.jokers)
-        controller = GameController(engine, TongitsTableUi(state, ::settle, ::willPayout), viewModelScope, humanIndex = 0, styleOf = { seat -> styleFor(state.cast[seat].name) })
+        // Time Trial: the opponents think and move faster, so the table keeps up with your clock.
+        val trial = m == GameMode.TIME_TRIAL
+        controller = GameController(
+            engine, TongitsTableUi(state, ::settle, ::willPayout), viewModelScope, humanIndex = 0,
+            thinkMs = if (trial) 350L else 700L, stepMs = if (trial) 220L else 450L,
+            styleOf = { seat -> styleFor(state.cast[seat].name) },
+        )
+        state.streak = 0
         state.deckSize = if (m.jokers) 54 else 52
         // The two opponents picked on the bet screen sit down.
         val picked = opponents.mapNotNull { n -> (ROSTER + VIPS).firstOrNull { it.name == n } }.distinct().take(2)
@@ -720,6 +759,7 @@
     /** Back from the table to the main page. */
     fun exitToMenu() {
         controller.stop()
+        clockJob?.cancel(); state.clockOn = false; state.challengeLeft = 0f; state.streak = 0
         // Backed out of a dealt round before touching a card or making any move: the bet and the pot payment come back.
         if (state.anteHeld && !state.humanActed && state.result == null) {
             state.chips = satAdd(state.chips, state.stake + state.potAnte)
@@ -820,6 +860,7 @@
         }
         if (state.chips < 0) state.chips = 0
         for (p in 1..2) if (state.oppChips[p] < 0) state.oppChips[p] = 0
+        if (mode == GameMode.TIME_TRIAL) trialSettle(youWon)
         // Burned (no meld when the deck ran out): each one pays the round winner BURN_RATIO x the stake, up to what they hold.
         for (p in r.burned) {
             val pay = minOf(state.stake * BURN_RATIO, if (p == state.human) state.chips else state.oppChips[p])
@@ -915,6 +956,7 @@
         }
         state.pot = satAdd(state.potCarry, state.potAnte * 3)   // carried Hitter's Pot + everyone's pot payment
         prefs.edit().putInt("bank", state.chips).apply()
+        startClock()
         controller.start(dealer)
     }
 
@@ -925,10 +967,145 @@
 
     private fun act(a: Action) {
         viewModelScope.launch {
-            if (controller.submit(a)) { state.humanActed = true; state.selected.clear() } else flash("That move isn't allowed right now")
+            clockHold = true   // Time Trial: the clock waits while your move plays out
+            try {
+                if (controller.submit(a)) { state.humanActed = true; state.selected.clear() } else flash("That move isn't allowed right now")
+            } finally { clockHold = false }
         }
     }
 
+    // ------------------------------------------------------------ Time Trial
+    private var clockJob: kotlinx.coroutines.Job? = null
+    private var clockHold = false            // one of your moves (or the auto-play) is being played out: the clock waits
+    private var timedOut = false             // this turn ended because the clock ran out
+    private var myTurnsThisRound = 0
+    private var roundClockStartMs = 0L       // when your first clock of the round started (for FASTEST WIN)
+
+    /** Starts the clock loop for a new round (does nothing outside Time Trial). It watches the table; the engine is never touched here except through the controller. */
+    private fun startClock() {
+        clockJob?.cancel()
+        val s = state
+        s.clockOn = false; s.clockFrozen = 0f; s.challengeLeft = 0f; s.freezes = TRIAL_FREEZES
+        myTurnsThisRound = 0; roundClockStartMs = 0L; timedOut = false; clockHold = false
+        if (mode != GameMode.TIME_TRIAL) return
+        clockJob = viewModelScope.launch {
+            var wasMine = false
+            var wasAsked = false
+            while (true) {
+                delay(100)
+                // A fight waits for your answer: 10 seconds, then you fold.
+                val asked = s.challenge != null && s.result == null
+                if (asked) {
+                    if (!wasAsked) s.challengeLeft = TRIAL_FIGHT_SECONDS
+                    s.challengeLeft -= 0.1f
+                    if (s.challengeLeft <= 0f) { s.challengeLeft = 0f; flash("Out of time: you fold"); answerChallenge(false) }
+                } else s.challengeLeft = 0f
+                wasAsked = asked
+                // Your turn clock.
+                val mine = s.turn == s.human && s.revealed && !s.dealingNow && s.result == null && s.challenge == null
+                if (mine && !wasMine) {   // your turn just began
+                    myTurnsThisRound++
+                    val secs = maxOf(TRIAL_MIN_SECONDS, TRIAL_TURN_SECONDS - (myTurnsThisRound - 1) / 3)   // the clock shrinks as the round goes on
+                    s.clockTotal = secs.toFloat(); s.clockLeft = secs.toFloat(); s.clockFrozen = 0f
+                    if (roundClockStartMs == 0L) roundClockStartMs = System.currentTimeMillis()
+                    timedOut = false
+                    s.clockOn = true
+                } else if (!mine && wasMine) {   // your turn is over
+                    s.clockOn = false
+                    if (!timedOut && s.clockLeft >= s.clockTotal * TRIAL_STREAK_SHARE) {
+                        s.streak++
+                        if (s.streak > s.bestStreak) {
+                            s.bestStreak = s.streak
+                            prefs.edit().putInt("tt_best_streak", s.streak).apply()
+                            if (s.streak >= 3) flash("NEW BEST STREAK: ${s.streak}")
+                        }
+                    }
+                }
+                if (mine) {
+                    if (s.clockFrozen > 0f) s.clockFrozen = maxOf(0f, s.clockFrozen - 0.1f)
+                    else if (!clockHold) {
+                        val before = s.clockLeft
+                        s.clockLeft = maxOf(0f, before - 0.1f)
+                        if (s.clockLeft <= 5f && before.toInt() != s.clockLeft.toInt() && s.clockLeft > 0f) SoundFx.click()   // a soft tick over the last 5 seconds
+                        if (s.clockLeft <= 0f) timeUp()
+                    }
+                }
+                wasMine = mine
+            }
+        }
+    }
+
+    /** The clock ran out: the fine goes into the Hitter's Pot, then the game plays your turn (draws if you hadn't, dumps your heaviest loose card). */
+    private fun timeUp() {
+        val s = state
+        clockHold = true; timedOut = true
+        s.streak = 0
+        s.selected.clear(); s.sapawChoice = null; s.meldChoice = null
+        viewModelScope.launch {
+            try {
+                val fine = minOf(maxOf(s.stake * TRIAL_FINE_PERCENT / 100, 1), s.chips)
+                if (fine > 0) {
+                    s.chips -= fine
+                    s.potCarry = satAdd(s.potCarry, fine); s.pot = satAdd(s.pot, fine)
+                    prefs.edit().putInt("bank", s.chips).putInt(key("pot_carry"), s.potCarry).apply()
+                }
+                flash("TIME'S UP: -$fine to the pot, the game plays for you")
+                s.humanActed = true
+                if (engine.current == s.human && engine.phase == Phase.DRAW) controller.submit(Action.DrawStock)
+                if (engine.current == s.human && engine.phase == Phase.ACT) {
+                    for (c in autoDiscardOrder()) {
+                        if (engine.current != s.human || engine.phase == Phase.GAME_OVER) break
+                        if (controller.submit(Action.Discard(c))) break
+                    }
+                }
+            } finally { clockHold = false }
+        }
+    }
+
+    /** The cards the game may dump for you, best first: not in a combo, not fitting a meld on the table, heaviest first. */
+    private fun autoDiscardOrder(): List<Card> {
+        val hand = players[state.human].hand.toList()
+        val inCombo = meldCandidates(hand).flatten().toSet()
+        val sapawable = if (GameSettings.mandatorySapaw) hand.filter { c -> players.any { p -> p.melds.any { it.canSapaw(c) } } }.toSet() else emptySet()
+        return hand.sortedWith(compareBy<Card>({ it in sapawable }, { it in inCombo }).thenByDescending { it.points })
+    }
+
+    /** Key 9 (or a tap on the clock): stops your clock for TRIAL_FREEZE_SECONDS. TRIAL_FREEZES per round. */
+    fun freeze() {
+        val s = state
+        if (mode != GameMode.TIME_TRIAL || !s.clockOn || s.result != null) return
+        if (s.clockFrozen > 0f) return
+        if (s.freezes <= 0) { flash("No freezes left this round"); return }
+        s.freezes--; s.clockFrozen = TRIAL_FREEZE_SECONDS
+        flash("FREEZE: the clock waits ${TRIAL_FREEZE_SECONDS.toInt()} s  ·  ${s.freezes} left")
+    }
+
+    /** Hot streak bonus on a round you won, and the fastest-win record. Called from settle(). */
+    private fun trialSettle(youWon: Boolean) {
+        if (!youWon) return
+        val s = state
+        val level = minOf(s.streak, TRIAL_MAX_STREAK)
+        if (level > 0) {
+            val bonus = ((s.bet - s.stake).toLong() * level / 10L).coerceIn(0L, Int.MAX_VALUE.toLong()).toInt()   // x1.1 per step on what you won
+            if (bonus > 0) {
+                s.chips = satAdd(s.chips, bonus); s.delta += bonus; s.seatDelta[0] += bonus
+                toast("HOT STREAK x1.$level  ·  +$bonus")
+            }
+        }
+        if (roundClockStartMs > 0L) {
+            val secs = ((System.currentTimeMillis() - roundClockStartMs) / 1000L).toInt().coerceAtLeast(1)
+            if (s.fastestWin == 0 || secs < s.fastestWin) {
+                s.fastestWin = secs
+                prefs.edit().putInt("tt_fastest", secs).apply()
+                flash("NEW FASTEST WIN: ${secs}s")
+            }
+        }
+    }
+
+    /** The records line on the Time Trial tile. */
+    fun trialRecordText(): String =
+        "BEST STREAK ${state.bestStreak}   ·   FASTEST WIN " + (if (state.fastestWin > 0) "${state.fastestWin}s" else "--")
+
     fun toggle(c: Card) { state.humanActed = true; SoundFx.select(); if (!state.selected.remove(c)) state.selected.add(c) }
     fun draw() = act(Action.DrawStock)
     fun fight() {
@@ -1084,6 +1261,10 @@
             flash(if (Speech.enabled) "Voices on" else "Voices off")
             return true
         }
+        if (keyCode == KeyEvent.KEYCODE_9 || keyCode == KeyEvent.KEYCODE_NUMPAD_9) {   // 9 = freeze the clock (Time Trial)
+            if (mode == GameMode.TIME_TRIAL) freeze()
+            return true
+        }
         val n = when (keyCode) {
             KeyEvent.KEYCODE_0, KeyEvent.KEYCODE_NUMPAD_0 -> 0
             in KeyEvent.KEYCODE_1..KeyEvent.KEYCODE_6 -> keyCode - KeyEvent.KEYCODE_0
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -117,7 +117,7 @@
     // slide out to the left and the bet selection slides in from the right (`slide` runs 0 -> 1).
     val atMenu = vm.mode == null && vm.pendingMode == null
     var chosen by remember { mutableStateOf(100) }   // opens on Las Vegas
-    var menuFocus by remember { mutableStateOf(0) }   // where D-pad focus lands on the main page: 0 Classic, 1 Joker Saga, 2 Settings
+    var menuFocus by remember { mutableStateOf(0) }   // where D-pad focus lands on the main page: 0 Classic, 1 Joker Saga, 2 Time Trial, 3 Settings
     var settingsOpen by remember { mutableStateOf(false) }
     val reveal = remember { Animatable(if (vm.mode != null && vm.pendingMode == null) 1f else 0f) }
     val t: () -> Float = remember { { reveal.value } }
@@ -228,9 +228,9 @@
             }
             if (showMenu) ModePicker(
                 active = atMenu && !settingsOpen, slide = slideV, focus = menuFocus, settingsOpen = settingsOpen,
-                onSettings = { menuFocus = 2; settingsOpen = true },
-                onPick = { menuFocus = if (it == GameMode.JOKER_SAGA) 1 else 0; vm.choosePending(it) },
-                coins = vm.coins, onSwap = { vm.swapCoin() },
+                onSettings = { menuFocus = 3; settingsOpen = true },
+                onPick = { menuFocus = when (it) { GameMode.JOKER_SAGA -> 1; GameMode.TIME_TRIAL -> 2; else -> 0 }; vm.choosePending(it) },
+                coins = vm.coins, onSwap = { vm.swapCoin() }, trialRecord = vm.trialRecordText(),
             )
             if (showSelection) BetSelection(
                 chosen = chosen, balance = vm.balance(), active = betting, t = t, slide = slideV,
@@ -240,6 +240,7 @@
             SettingsScreen(open = settingsOpen && atMenu)
             for (f in s.fx.toList()) key(f.id) { FxView(f, s) }
             Banner(s)
+            TrialClock(vm)
             CoinToast(vm)
             for (b in s.chipFlights.toList()) key(b.id) { ChipFlight(s, b) }
             DumpedOverlay(s)
@@ -1123,6 +1124,35 @@
 }
 
 /** The turn prompt sits in the dark lane above the deck, clear of every card. */
+/**
+ * Time Trial: your turn clock, a bar above the action buttons that drains as the seconds go (blue while frozen, red over the last
+ * 5 seconds), with the seconds left, your hot streak and the freezes you have. Press 9 or tap the bar to freeze the clock.
+ */
+@Composable
+private fun TrialClock(vm: TableViewModel) {
+    val s = vm.state
+    if (vm.mode != GameMode.TIME_TRIAL || !s.clockOn || s.result != null || s.viewing) return
+    val left = s.clockLeft.coerceAtLeast(0f)
+    val frozen = s.clockFrozen > 0f
+    val urgent = left <= 5f && !frozen
+    val frac = (left / s.clockTotal).coerceIn(0f, 1f)
+    val fill = when { frozen -> Color(0xFF7FD3FF); urgent -> Color(0xFFE5484D); else -> Gold }
+    val level = minOf(s.streak, TRIAL_MAX_STREAK)
+    val info = (if (level > 0) "HOT STREAK ${s.streak}  x1.$level" else "STREAK 0") + "     FREEZE x${s.freezes}" + (if (s.hintsVisible) "  (key 9)" else "")
+    val track = RoundedCornerShape(8.dp)
+    Box(Modifier.fillMaxSize().zIndex(150f)) {
+        Txt(String.format(java.util.Locale.US, "%.1f", left), 40f, if (urgent) Color(0xFFFF6B6B) else Cream, FontWeight.Black, modifier = at(700f, 934f, 160f))
+        Txt(info, 22f, if (frozen) Color(0xFF7FD3FF) else Gold, FontWeight.Black, modifier = at(880f, 946f, 950f))
+        Box(
+            at(700f, 984f, 1130f, 16f).clip(track).background(Color(0xFF2A0F18)).border(2.dp, fill.copy(alpha = 0.7f), track)
+                .focusProperties { canFocus = false }
+                .clickable { vm.freeze() }
+        ) {
+            Box(Modifier.fillMaxHeight().fillMaxWidth(frac).background(fill))
+        }
+    }
+}
+
 @Composable
 private fun Banner(s: TableState) {
     val b = s.banner ?: return
@@ -1985,6 +2015,10 @@
                     TvButton("CHALLENGE", Modifier.size(300.dp, 80.dp).focusRequester(fr), active = true) { vm.answerChallenge(true) }
                     TvButton("FOLD", Modifier.size(300.dp, 80.dp)) { vm.answerChallenge(false) }
                 }
+                if (s.challengeLeft > 0f) {   // Time Trial: no answer in time = fold
+                    Spacer(Modifier.height(20.dp))
+                    Txt("Fold in ${(s.challengeLeft + 0.99f).toInt()} s", 28f, Color(0xFFFF6B6B), FontWeight.Black)
+                }
             }
         }
     }
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
@@ -143,11 +143,12 @@
 @Composable
 internal fun ModePicker(
     active: Boolean, slide: () -> Float, focus: Int, settingsOpen: Boolean, onSettings: () -> Unit, onPick: (GameMode) -> Unit,
-    coins: Int = 0, onSwap: () -> Unit = {},
+    coins: Int = 0, onSwap: () -> Unit = {}, trialRecord: String = "",
 ) {
     val density = LocalDensity.current.density
     val classicFocus = remember { FocusRequester() }
     val jokerFocus = remember { FocusRequester() }
+    val timeFocus = remember { FocusRequester() }
     val settingsFocus = remember { FocusRequester() }
     val hintAlpha by animateFloatAsState(if (settingsOpen) 0f else 1f, tween(200), label = "hintAlpha")
     val liveClock: State<Float> = rememberInfiniteTransition(label = "menu").animateFloat(
@@ -157,12 +158,12 @@
     val clock: State<Float> = if (GameSettings.lowGraphics) remember { mutableStateOf(0f) } else liveClock
     // The tiles and their fan cards are pictures, so they move in low graphics too (moving a picture is cheap). Only if every picture is
     // there; otherwise they are drawn by code and follow the graphics setting like before.
-    val picsReady = listOf("tile_classic", "tile_classic_f", "tile_joker", "tile_joker_f", "card_ace_spades", "card_king_hearts", "card_queen_clubs", "card_joker_spades", "card_joker_hearts")
+    val picsReady = listOf("tile_classic", "tile_classic_f", "tile_joker", "tile_joker_f", "card_ace_spades", "card_king_hearts", "card_queen_clubs", "card_joker_spades", "card_joker_hearts", "tile_time", "tile_time_f")
         .map { rememberTileArt(it) != null }.all { it }
     val tileClock: State<Float> = if (picsReady) liveClock else clock
     LaunchedEffect(active) {
         if (active) {
-            val target = when (focus) { 1 -> jokerFocus; 2 -> settingsFocus; else -> classicFocus }
+            val target = when (focus) { 1 -> jokerFocus; 2 -> timeFocus; 3 -> settingsFocus; else -> classicFocus }
             repeat(10) { try { target.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
         }
     }
@@ -179,7 +180,7 @@
         ScatterCard(clock, 1735f, 760f, 9f, 2, 0.25f, Card(Rank.TEN, Suit.SPADES))
         ScatterCard(clock, 1330f, 800f, 8f, 3, 0.60f, Card(Rank.FIVE, Suit.DIAMONDS))
         ModeCard(
-            x = 230f, y = 345f, mode = GameMode.CLASSIC,
+            x = 16f, y = 345f, mode = GameMode.CLASSIC, scale = 0.8f,
             tagline = "THE TRADITIONAL GAME",
             lines = listOf("52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"),
             clock = tileClock, focusRequester = classicFocus, onPick = onPick,
@@ -194,7 +195,7 @@
             }
         }
         ModeCard(
-            x = 1010f, y = 345f, mode = GameMode.JOKER_SAGA,
+            x = 620f, y = 345f, mode = GameMode.JOKER_SAGA, scale = 0.8f,
             tagline = "TWO JOKERS JOIN THE DECK",
             lines = listOf("54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"),
             clock = tileClock, focusRequester = jokerFocus, onPick = onPick,
@@ -207,6 +208,22 @@
                 )
             }
         }
+        ModeCard(
+            x = 1224f, y = 345f, mode = GameMode.TIME_TRIAL, scale = 0.8f,
+            tagline = "BEAT THE CLOCK",
+            lines = listOf("15 sec a turn, the clock shrinks"),
+            extra = trialRecord,
+            clock = tileClock, focusRequester = timeFocus, onPick = onPick,
+        ) {
+            // The stopwatch is in the picture; two cards float beside it.
+            val duo = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS))
+            duo.forEachIndexed { i, c ->
+                FloatCard(
+                    tileClock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -7f else 9f, sway = if (i == 0) 3f else -3f, bob = 10f,
+                    modifier = Modifier.offset((345 + i * 105).dp, (22 + (if (i == 0) 6 else -6)).dp), card = c,
+                )
+            }
+        }
       }
       // The settings button and the hint stay where they are and just fade out.
       Box(Modifier.fillMaxSize().graphicsLayer { alpha = 1f - slide() }) {
@@ -261,12 +278,13 @@
 @Composable
 private fun ModeCard(
     x: Float, y: Float, mode: GameMode, tagline: String, lines: List<String>,
-    clock: State<Float>, focusRequester: FocusRequester?, onPick: (GameMode) -> Unit, art: @Composable () -> Unit,
+    clock: State<Float>, focusRequester: FocusRequester?, onPick: (GameMode) -> Unit,
+    scale: Float = 1f, extra: String? = null, art: @Composable () -> Unit,
 ) {
     var focused by remember { mutableStateOf(false) }
     // The whole tile (slab, shadow, border and all its text) is a picture, one for the normal and one for the focused look
     // (assets/tiles/tile_classic.png, tile_classic_f.png, tile_joker.png, tile_joker_f.png). The old drawn tile is only the fallback.
-    val tileName = if (mode == GameMode.CLASSIC) "tile_classic" else "tile_joker"
+    val tileName = when (mode) { GameMode.CLASSIC -> "tile_classic"; GameMode.JOKER_SAGA -> "tile_joker"; GameMode.TIME_TRIAL -> "tile_time" }
     val pic = rememberTileArt(tileName)
     val picFocus = rememberTileArt(tileName + "_f")
     val lift = animateFloatAsState(if (focused) 1f else 0f, tween(180, easing = FastOutSlowInEasing), label = "lift")
@@ -276,7 +294,7 @@
             val l = lift.value
             val hover = 10f * (0.5f + 0.5f * wave(clock.value, 4, 0f)) * l
             translationY = -(14f * l + hover).dp.toPx()
-            scaleX = 1f + 0.05f * l; scaleY = 1f + 0.05f * l
+            scaleX = scale * (1f + 0.05f * l); scaleY = scale * (1f + 0.05f * l)
         }
     ) {
         // Gold glow that pulses while focused.
@@ -290,6 +308,7 @@
                 contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = androidx.compose.ui.graphics.FilterQuality.Low,
             )
             Box(at(0f, 20f, 680f, 200f)) { art() }   // the fan: pictures of cards that float and sway
+            if (extra != null) Txt(extra, 27f, Gold, FontWeight.Black, center = true, modifier = at(30f, 442f, 620f))   // the records (Time Trial)
             Box(   // the tile's touch and focus area; everything you see is in the pictures
                 Modifier.size(680.dp, 520.dp).clip(shape)
                     .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
@@ -321,6 +340,7 @@
             lines.forEachIndexed { i, l ->
                 Txt(l, 27f, Cream, FontWeight.Medium, center = true, modifier = at(30f, 398f + i * 44f, 620f))
             }
+            if (extra != null) Txt(extra, 27f, Gold, FontWeight.Black, center = true, modifier = at(30f, 442f, 620f))
         }
     }
 }
PATCH_EOF
cat > "$T/tt_tiles.patch" <<'PATCH_EOF'
--- a/tools/make_tiles.py
+++ b/tools/make_tiles.py
@@ -3,7 +3,7 @@
 #   card_<rank>_<suit>.png: the floating cards of the fans, each with its cast shadow and edge
 # The game moves these pictures (float, sway, lift) and does no text layout or shape drawing for them.
 # Run from the project root:  python tools/make_tiles.py app/src/main/assets
-import os, sys
+import os, sys, math
 from PIL import Image, ImageDraw, ImageFont, ImageChops
 SS = 3
 W, H = 680, 520            # the slab
@@ -39,7 +39,7 @@
     layer.putalpha(m.point(lambda v: v * alpha // 255))
     return layer
 
-def tile(path, title, tagline, lines, focused):
+def tile(path, title, tagline, lines, focused, deco=None):
     size = (CW, CH)
     img = Image.new("RGBA", (CW*SS, CH*SS), (0, 0, 0, 0))
     img = Image.alpha_composite(img, solid(size, (0, 0, 0), round(255 * (0.30 if focused else 0.45)), mask(size, (14, 34, 14+W, 34+H), 22)))   # cast shadow
@@ -65,8 +65,28 @@
     text(title, 253, 64, 900, DK2, 4); text(title, 250, 64, 900, GOLD, 4)
     text(tagline, 336, 26, 700, CREAM, 3)
     for i, l in enumerate(lines): text(l, 398 + i*44, 27, 500, CREAM)
+    if deco: deco(img)
     save(img.resize((CW, CH), Image.LANCZOS), path)
 
+def stopwatch(img):
+    # Time Trial tile: a gold stopwatch on the left of the slab (the floating cards sit on its right)
+    d = ImageDraw.Draw(img)
+    cx, cy, r = 190, 142, 72
+    p = lambda v: round(v * SS)
+    d.rounded_rectangle([p(cx-12), p(cy-r-26), p(cx+12), p(cy-r-4)], p(4), fill=DK + (255,))             # the crown's stem
+    d.rounded_rectangle([p(cx-22), p(cy-r-36), p(cx+22), p(cy-r-24)], p(5), fill=GOLD + (255,))          # the crown's button
+    d.ellipse([p(cx-r-6), p(cy-r-6), p(cx+r+6), p(cy+r+6)], fill=DK2 + (255,))                           # case edge
+    d.ellipse([p(cx-r), p(cy-r), p(cx+r), p(cy+r)], fill=GOLD + (255,))                                  # case
+    d.ellipse([p(cx-r+9), p(cy-r+9), p(cx+r-9), p(cy+r-9)], fill=CREAM + (255,))                         # face
+    d.pieslice([p(cx-r+16), p(cy-r+16), p(cx+r-16), p(cy+r-16)], -90, 10, fill=(0xE5, 0x48, 0x4D, 255))   # the time that ran out
+    for i in range(12):
+        a = math.radians(i * 30); r1 = r - 14; r2 = r - (26 if i % 3 == 0 else 21)
+        d.line([p(cx + r1*math.sin(a)), p(cy - r1*math.cos(a)), p(cx + r2*math.sin(a)), p(cy - r2*math.cos(a))], fill=DK2 + (255,), width=p(3 if i % 3 == 0 else 2))
+    a = math.radians(10)
+    d.line([p(cx), p(cy), p(cx + 50*math.sin(a)), p(cy - 50*math.cos(a))], fill=BG + (255,), width=p(4))   # the hand
+    d.ellipse([p(cx-6), p(cy-6), p(cx+6), p(cy+6)], fill=BG + (255,))                                    # the hub
+
+
 def sprite(path, face_png):
     size = (120, 168)
     img = Image.new("RGBA", (120*SS, 168*SS), (0, 0, 0, 0))
@@ -84,10 +104,11 @@
 
 assets = sys.argv[1] if len(sys.argv) > 1 else "app/src/main/assets"
 out = os.path.join(assets, "tiles")
-TILES = [("classic", "CLASSIC", "THE TRADITIONAL GAME", ["52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"]),
-         ("joker", "JOKER SAGA", "TWO JOKERS JOIN THE DECK", ["54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"])]
-for name, title, tag, lines in TILES:
-    tile(os.path.join(out, "tile_%s.png" % name), title, tag, lines, False)
-    tile(os.path.join(out, "tile_%s_f.png" % name), title, tag, lines, True)
+TILES = [("classic", "CLASSIC", "THE TRADITIONAL GAME", ["52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"], None),
+         ("joker", "JOKER SAGA", "TWO JOKERS JOIN THE DECK", ["54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"], None),
+         ("time", "TIME TRIAL", "BEAT THE CLOCK", ["15 sec a turn, the clock shrinks"], stopwatch)]   # its records line is drawn by the game under this text
+for name, title, tag, lines, deco in TILES:
+    tile(os.path.join(out, "tile_%s.png" % name), title, tag, lines, False, deco)
+    tile(os.path.join(out, "tile_%s_f.png" % name), title, tag, lines, True, deco)
 for c in ("ace_spades", "king_hearts", "queen_clubs", "joker_spades", "joker_hearts"):
     sprite(os.path.join(out, "card_%s.png" % c), os.path.join(assets, "cards", c + ".png"))
PATCH_EOF
cat > "$T/tt_readme.patch" <<'PATCH_EOF'
--- a/README.md
+++ b/README.md
@@ -57,6 +57,16 @@
 - Bogsie is a grandmother (lola). Her lines are all Tagalog and gentle (bogsieLines in Characters.kt). Her picture is assets/avatars/bogsie.jpg.
 - After a round: VIEW hides the result so you can see the whole table with everyone's hand open. The Bet and Hitter's Pot panels are hidden, and the dumped cards (oldest to latest) and the remaining deck are fanned out in two rows in the middle of the table; the last card of each row (latest dump / next draw) is pink. Back / RESULTS returns to the result.
 
+## Time Trial mode (third tile on the main page)
+- The main page now has three tiles: CLASSIC, JOKER SAGA and TIME TRIAL (52 cards, no jokers). The TIME TRIAL tile (assets/tiles/tile_time.png, drawn by tools/make_tiles.py) shows your BEST STREAK and FASTEST WIN. It has its own Hitter's Pot; the balance is shared like the other modes.
+- **Turn clock**: 15 seconds for your whole turn (draw and discard). The bar above the action buttons drains, goes red over the last 5 seconds and ticks softly. Every 3 of your turns in a round the clock loses 1 second, down to 7 (TRIAL_TURN_SECONDS / TRIAL_MIN_SECONDS in TableState.kt).
+- **Timeout**: the game plays the turn for you (draws if you had not, then dumps your heaviest card that is not in a combo and does not fit a meld) and you pay a fine of 10% of the stake into the Hitter's Pot (TRIAL_FINE_PERCENT). The round is never forfeited. A timeout also resets your hot streak.
+- **Freeze**: 2 per round. Key 9 (or tap the clock bar) stops your clock for 5 seconds; the bar turns blue.
+- **Hot streak**: every turn you finish with at least half of its clock left adds one step; when you win a round, what you won gets +10% per step (x1.1 ... x1.5, up to 5 steps).
+- **Fights**: when an opponent calls a fight you have 10 seconds to challenge or fold; no answer folds.
+- **Faster opponents**: they think and move faster in this mode (same difficulty as the bet).
+- **Records**: best streak and fastest win (seconds from your first clock of the round to the end) are saved between launches and shown on the tile.
+
 ## Settings
 - The SETTINGS button (main page, top right) opens a page of switches, saved between launches: Speech, Mandatory sapaw, Value of ace, Value of king, Value of 4 of a kind. D-pad up/down moves, OK switches, Back closes. Switching a value off means that bonus is neither counted nor paid at the end of a round; switching Mandatory sapaw off lets you (and the AI) discard a card that fits a meld.
 
PATCH_EOF
patch -p1 --dry-run < "$T/tt_src.patch" >/dev/null 2>&1 || { echo "The Kotlin files do not match 7.19 (Models, TableState, TableScreen, MenuScreen). Nothing changed."; exit 1; }
patch -p1 < "$T/tt_src.patch" || exit 1
if patch -p1 --dry-run < "$T/tt_tiles.patch" >/dev/null 2>&1; then
  patch -p1 < "$T/tt_tiles.patch" || exit 1
  python3 tools/make_tiles.py app/src/main/assets || { echo "PNG drawing failed (the Time Trial tile will be drawn by code instead)"; }
else
  echo "tools/make_tiles.py is not the 7.19 one: the Time Trial tile PNG was not drawn (the game draws the tile by code instead)."
fi
patch -p1 < "$T/tt_readme.patch" >/dev/null 2>&1 || echo "README not updated (it differs from 7.19), that is fine."
sed -i 's/versionCode = 89/versionCode = 90/; s/versionName = "7.19"/versionName = "7.20"/' app/build.gradle.kts
find . -name '*.orig' -o -name '*.rej' | grep -v '/\.git/' | xargs rm -f 2>/dev/null
echo "Done: 7.20 (versionCode 90), Time Trial mode. Commit and push (git add -A && git commit -m 'time trial mode 7.20' && git push)."
