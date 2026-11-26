#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 5.3 -> 5.5 in one go: COINS. A rare currency beside your chips (1 coin swaps for 100,000 chips, SWAP on the main page).
# Coins: 1 for a new player's first launch, 1 for each higher bet reached for the first time, and a rare find in the deck.
# The coin is a premium gold coin stamped MVC.
# Run from the project root:  sh apply-5_5.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-5_5.patch" <<'PATCH_EOF'
--- a/README.md
+++ b/README.md
@@ -59,3 +59,9 @@
 
 ## Settings
 - The SETTINGS button (main page, top right) opens a page of switches, saved between launches: Speech, Mandatory sapaw, Value of ace, Value of king, Value of 4 of a kind. D-pad up/down moves, OK switches, Back closes. Switching a value off means that bonus is neither counted nor paid at the end of a round; switching Mandatory sapaw off lets you (and the AI) discard a card that fits a meld.
+
+## Coins
+- Coins are a rare second currency, shown in a pill beside your chip balance. **1 coin swaps for 100,000 chips**: on the main page press D-pad down to SWAP and OK (one coin per press). Coins are saved between launches and shared by both modes.
+- How you get coins: 1 coin as a welcome gift on a brand new player's first launch; 1 coin the first time your balance climbs into each higher bet (200, 1,000, 5,000 and so on, each bet pays once, ever); and a rare chance (about 1 round in 80) that a coin turns up in the deck at the end of a round. Swapping coins into chips does not pay tier coins, those are earned by playing your way up.
+- Tune it at the top of TableState.kt: COIN_CHIPS, COIN_DECK_CHANCE, COIN_WELCOME, COIN_PER_TIER.
+- The coin is drawn in code (CoinIcon in TableScreen.kt): a premium gold coin with a reeded rim, a ring of beads, a small star and the letters MVC engraved on its face.
--- a/app/build.gradle.kts
+++ b/app/build.gradle.kts
@@ -12,8 +12,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 53
-        versionName = "5.3"
+        versionCode = 55
+        versionName = "5.5"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
@@ -133,6 +133,7 @@
 @Composable
 internal fun ModePicker(
     active: Boolean, slide: () -> Float, focus: Int, settingsOpen: Boolean, onSettings: () -> Unit, onPick: (GameMode) -> Unit,
+    coins: Int = 0, onSwap: () -> Unit = {},
 ) {
     val density = LocalDensity.current.density
     val classicFocus = remember { FocusRequester() }
@@ -193,6 +194,7 @@
       // The settings button and the hint stay where they are and just fade out.
       Box(Modifier.fillMaxSize().graphicsLayer { alpha = 1f - slide() }) {
         SettingsButton(settingsFocus, onSettings)
+        SwapButton(coins > 0, onSwap)
         // The hint sits in your bar, like on the bet selection.
         Box(at(1000f, 1020f, 830f, 40f).graphicsLayer { alpha = hintAlpha }, contentAlignment = Alignment.CenterEnd) {
             Txt("D-pad or swipe: choose  ·  OK: play  ·  Back: exit", 24f, Cream, FontWeight.Medium)
@@ -201,6 +203,21 @@
     }
 }
 
+/** Beside your coin count on the main page: swaps 1 coin for 100,000 chips (D-pad down from the tiles, OK). Dimmed with no coins. */
+@Composable
+private fun SwapButton(hasCoins: Boolean, onSwap: () -> Unit) {
+    var focused by remember { mutableStateOf(false) }
+    val shape = RoundedCornerShape(30.dp)
+    Box(
+        at(700f, 1004f, 112f, 70f)
+            .clip(shape).background(if (hasCoins) Gold else Color(0xFF6B5A3A))
+            .border(if (focused) 5.dp else 2.dp, if (focused) Color.White else Gold, shape)
+            .onFocusChanged { focused = it.isFocused }
+            .clickable { SoundFx.click(); onSwap() },
+        contentAlignment = Alignment.Center,
+    ) { Txt("SWAP", 26f, Ink, FontWeight.Black, center = true) }
+}
+
 /** Top-right button on the main page: opens the settings page. */
 @Composable
 private fun SettingsButton(focusRequester: FocusRequester, onOpen: () -> Unit) {
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -63,6 +63,7 @@
 import androidx.compose.ui.text.font.FontWeight
 import androidx.compose.ui.text.style.TextAlign
 import androidx.compose.ui.unit.IntOffset
+import androidx.compose.ui.graphics.nativeCanvas
 import androidx.compose.ui.unit.Dp
 import androidx.compose.ui.unit.dp
 import androidx.compose.ui.unit.sp
@@ -222,6 +223,7 @@
                 active = atMenu && !settingsOpen, slide = slideV, focus = menuFocus, settingsOpen = settingsOpen,
                 onSettings = { menuFocus = 2; settingsOpen = true },
                 onPick = { menuFocus = if (it == GameMode.JOKER_SAGA) 1 else 0; vm.choosePending(it) },
+                coins = vm.coins, onSwap = { vm.swapCoin() },
             )
             if (showSelection) BetSelection(
                 chosen = chosen, balance = vm.balance(), active = betting, t = t, slide = slideV,
@@ -231,6 +233,7 @@
             SettingsScreen(open = settingsOpen && atMenu)
             for (f in s.fx.toList()) key(f.id) { FxView(f, s) }
             Banner(s)
+            CoinToast(vm)
             for (b in s.chipFlights.toList()) key(b.id) { ChipFlight(s, b) }
             DumpedOverlay(s)
             ChallengeOverlay(vm)
@@ -906,6 +909,16 @@
         Spacer(Modifier.width(12.dp))
         Txt(fmt(if (betting) vm.balance() else s.chips), 42f, Gold, FontWeight.Black)
     }
+    // Your coins (a rare currency: 1 coin swaps for 100,000 chips on the main page), in a pill beside the balance.
+    Row(
+        at(516f, 1004f, 170f, 70f).slab(30.dp, Color(0xFF160B2A), 6.dp).clip(balShape).frosted(balShape, Color(0xB32B1744)).raised(balShape)
+            .border(2.dp, Gold, balShape).padding(horizontal = 16.dp),
+        verticalAlignment = Alignment.CenterVertically,
+    ) {
+        CoinIcon(52.dp)
+        Spacer(Modifier.width(12.dp))
+        Txt(fmt(vm.coins), 42f, Gold, FontWeight.Black)
+    }
     // The number-key buttons come in last.
     Box(Modifier.fillMaxSize().graphicsLayer { alpha = seg(t(), 0.7f, 0.9f) }) {
     KeyButton("2", "DRAW", at(820f, 1010f, 190f, 60f), draw) { vm.draw() }
@@ -1012,6 +1025,108 @@
     }
 }
 
+/**
+ * A premium gold coin stamped MVC: a rim lit like brushed metal, a reeded edge, a groove and a ring of beads around a raised
+ * face with a soft sheen, the letters MVC engraved (dark letters, light lower edge) under a small star, and a sparkle on the rim.
+ */
+@Composable
+private fun CoinIcon(size: Dp, modifier: Modifier = Modifier) {
+    val paint = remember {
+        android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
+            typeface = android.graphics.Typeface.create(android.graphics.Typeface.SERIF, android.graphics.Typeface.BOLD)
+            textAlign = android.graphics.Paint.Align.CENTER
+            letterSpacing = 0.03f
+        }
+    }
+    Canvas(modifier.size(size)) {
+        val d = this.size.minDimension
+        val side = d * 0.08f                         // visible thickness under the coin
+        val r = (d - side) / 2f
+        val c = Offset(d / 2f, r)
+        val deep = Color(0xFF7A4E06)
+        val mid = Color(0xFFB07A12)
+        val light = Color(0xFFFFF0B0)
+        drawCircle(Color(0x66000000), r, Offset(c.x + d * 0.03f, c.y + side + d * 0.04f))   // cast shadow
+        drawCircle(deep, r, Offset(c.x, c.y + side))                                        // the coin's side
+        drawCircle(                                                                         // rim: light sweeping round like polished metal
+            Brush.sweepGradient(
+                listOf(
+                    Color(0xFFFFE9A0), Color(0xFFD79D2C), Color(0xFF9A6A0C), Color(0xFFF2C14E),
+                    Color(0xFFFFF0B0), Color(0xFFD79D2C), Color(0xFF9A6A0C), Color(0xFFFFE9A0),
+                ),
+                center = c,
+            ), r, c,
+        )
+        drawCircle(deep, r, c, style = Stroke(d * 0.025f))                                  // outline
+        drawCircle(                                                                         // reeded edge
+            deep.copy(alpha = 0.55f), r * 0.93f, c,
+            style = Stroke(d * 0.045f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(d * 0.012f, d * 0.022f))),
+        )
+        drawCircle(deep, r * 0.80f, c, style = Stroke(d * 0.03f))                           // groove round the face
+        drawCircle(                                                                         // raised face with a sheen
+            Brush.radialGradient(
+                listOf(Color(0xFFFFE08A), Gold, Color(0xFFC98E22)),
+                center = Offset(c.x - r * 0.3f, c.y - r * 0.35f), radius = r * 1.1f,
+            ), r * 0.78f, c,
+        )
+        drawCircle(                                                                         // ring of beads
+            mid, r * 0.70f, c,
+            style = Stroke(d * 0.025f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(d * 0.014f, d * 0.03f))),
+        )
+        // Small star above the letters.
+        val star = Path()
+        val sc = Offset(c.x, c.y - r * 0.36f)
+        for (k in 0 until 10) {
+            val rad = if (k % 2 == 0) r * 0.11f else r * 0.045f
+            val a = (-PI / 2 + k * PI / 5).toFloat()
+            val pt = Offset(sc.x + rad * cos(a), sc.y + rad * sin(a))
+            if (k == 0) star.moveTo(pt.x, pt.y) else star.lineTo(pt.x, pt.y)
+        }
+        star.close()
+        drawPath(star, deep)
+        // MVC, engraved: a light lower edge first, then the dark letters on top.
+        val ts = r * 0.52f
+        paint.textSize = ts
+        val base = c.y + r * 0.30f
+        val nc = drawContext.canvas.nativeCanvas
+        paint.color = 0xCCFFF0B0.toInt()
+        nc.drawText("MVC", c.x + d * 0.012f, base + d * 0.016f, paint)
+        paint.color = 0xFF5E3A04.toInt()
+        nc.drawText("MVC", c.x, base, paint)
+        // A four-point sparkle on the rim and a soft light from the top left.
+        val g = Offset(c.x - r * 0.62f, c.y - r * 0.64f)
+        val gl = r * 0.17f
+        drawPath(
+            Path().apply {
+                moveTo(g.x, g.y - gl); lineTo(g.x + gl * 0.22f, g.y - gl * 0.22f); lineTo(g.x + gl, g.y); lineTo(g.x + gl * 0.22f, g.y + gl * 0.22f)
+                lineTo(g.x, g.y + gl); lineTo(g.x - gl * 0.22f, g.y + gl * 0.22f); lineTo(g.x - gl, g.y); lineTo(g.x - gl * 0.22f, g.y - gl * 0.22f); close()
+            },
+            Color(0xDDFFFFFF),
+        )
+        drawArc(
+            Color(0x55FFFFFF), startAngle = 200f, sweepAngle = 70f, useCenter = false,
+            topLeft = Offset(c.x - r * 0.9f, c.y - r * 0.9f), size = Size(r * 1.8f, r * 1.8f), style = Stroke(d * 0.04f),
+        )
+    }
+}
+
+/** Slides over everything for a few seconds when you earn or swap coins. */
+@Composable
+private fun CoinToast(vm: TableViewModel) {
+    val msg = vm.coinToast ?: return
+    Box(Modifier.zIndex(600f).offset(410.dp, 905.dp).width(1100.dp), contentAlignment = Alignment.Center) {
+        Row(
+            Modifier.clip(RoundedCornerShape(36.dp)).frosted(RoundedCornerShape(36.dp), Color(0xEE0B0409))
+                .border(3.dp, Gold, RoundedCornerShape(36.dp)).padding(horizontal = 28.dp, vertical = 12.dp),
+            verticalAlignment = Alignment.CenterVertically,
+        ) {
+            CoinIcon(52.dp)
+            Spacer(Modifier.width(16.dp))
+            Txt(msg, 30f, Gold, FontWeight.Black)
+        }
+    }
+}
+
 // ---------------------------------------------------------------- effects
 
 /**
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
@@ -31,6 +31,13 @@
 /** When you can't cover the ante at the 100 bet, your chips refill to this. */
 const val REFILL_BALANCE = 1000
 const val DEFAULT_STAKE = 100
+/** Coins: a rare second currency. One coin swaps for this many chips (SWAP on the main page). */
+const val COIN_CHIPS = 100_000
+/** Chance per finished round that a coin turns up in the deck (0.012 = about 1 round in 80). Lower it to make coins rarer. */
+const val COIN_DECK_CHANCE = 0.012
+/** Coins for a new player's first launch, and for reaching each new bet tier for the first time. */
+const val COIN_WELCOME = 1
+const val COIN_PER_TIER = 1
 /** Bets from this one up are hard tables: the casino regulars only, and sharper AI (AiStyles.hard). */
 const val HARD_FROM = 10000
 /** The 1,000,000 bet and up: super hardcore tables (AiStyles.superHard). It needs a balance of 50,000,000. */
@@ -531,6 +538,65 @@
 
     init { state.roundsPlayed = prefs.getInt("rounds_played", 0) }
 
+    // ------------------------------------------------------------ coins
+    /** Coins you own (saved). 1 coin = COIN_CHIPS chips; swap them on the main page. */
+    var coins by mutableStateOf(prefs.getInt("coins", 0))
+        private set
+    /** Bumped when the saved balance changes outside a round (a swap) so the balance on screen refreshes. */
+    private var bankTick by mutableStateOf(0)
+    /** A short message about coins (earned or swapped), shown for a few seconds. */
+    var coinToast by mutableStateOf<String?>(null)
+        private set
+
+    private fun toast(msg: String) {
+        coinToast = msg
+        viewModelScope.launch { delay(3500); if (coinToast == msg) coinToast = null }
+    }
+
+    private fun addCoins(n: Int) {
+        coins += n
+        prefs.edit().putInt("coins", coins).apply()
+    }
+
+    /** The highest bet tier (index in STAKE_TIERS) a balance reaches. */
+    private fun tierOf(balance: Int): Int = STAKE_TIERS.indexOfLast { balance >= it.first }.coerceAtLeast(0)
+
+    /** Coins owed for bet tiers reached for the first time (each tier pays once, ever). Marks them as paid. */
+    private fun claimTierCoins(balance: Int): Int {
+        val reached = tierOf(balance)
+        val paid = prefs.getInt("coin_tier", 0)
+        if (reached <= paid) return 0
+        prefs.edit().putInt("coin_tier", reached).apply()
+        return (reached - paid) * COIN_PER_TIER
+    }
+
+    init {
+        // A brand new player (nothing saved yet) gets a welcome coin; the flag keeps it from ever being given twice.
+        if (!prefs.getBoolean("coin_welcome", false)) {
+            val brandNew = !prefs.contains("bank") && prefs.getInt("rounds_played", 0) == 0
+            prefs.edit().putBoolean("coin_welcome", true).apply()
+            if (brandNew) { addCoins(COIN_WELCOME); toast("+$COIN_WELCOME COIN  ·  Welcome to LWRNZ Casino") }
+        }
+        // Someone who already climbed to a higher bet before this update gets those tier coins once.
+        val owed = claimTierCoins(prefs.getInt("bank", START_BALANCE))
+        if (owed > 0) { addCoins(owed); toast("+$owed COIN  ·  For the bets you reached") }
+    }
+
+    /** SWAP on the main page: 1 coin becomes COIN_CHIPS chips on your balance. Returns true if it swapped. */
+    fun swapCoin(): Boolean {
+        if (mode != null || pendingMode != null) return false
+        if (coins < 1) { toast("You have no coins to swap"); return false }
+        val base = balance()
+        val next = (base.toLong() + COIN_CHIPS).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
+        coins -= 1
+        // Tiers reached by swapping don't pay a coin: those coins are earned by playing your way up.
+        prefs.edit().putInt("coins", coins).putInt("bank", next)
+            .putInt("coin_tier", maxOf(prefs.getInt("coin_tier", 0), tierOf(next))).apply()
+        bankTick++
+        toast("Swapped 1 coin for ${String.format(java.util.Locale.US, "%,d", COIN_CHIPS)} chips")
+        return true
+    }
+
     /** Which playstyle a seat uses: normal, hard table, or the super hardcore 1,000,000 table. */
     private fun styleFor(name: String): AiStyle = when {
         isSuperHard(state.stake) -> AiStyles.superHard(name)
@@ -559,7 +625,7 @@
 
     /** The one balance shown on the main page and used in both modes; a balance too low to ante shows as the refill. */
     fun balance(): Int {
-        val b = prefs.getInt("bank", START_BALANCE)
+        val b = prefs.getInt("bank", START_BALANCE) + 0 * bankTick   // reading bankTick makes the screen refresh after a swap
         return if (b < stakeFor(b) + stakeFor(b) / 2) REFILL_BALANCE else b
     }
 
@@ -737,6 +803,17 @@
         }
         prefs.edit().putInt("bank", state.chips).putInt(key("pot_carry"), state.potCarry)
             .putInt(key("hitter"), state.hitter).putInt(key("hits"), state.hits).apply()
+        // Coins: one for each new bet tier your balance has reached, and now and then one turns up in the deck.
+        val tierCoins = claimTierCoins(state.chips)
+        val deckCoin = if (Math.random() < COIN_DECK_CHANCE) 1 else 0
+        if (tierCoins + deckCoin > 0) {
+            addCoins(tierCoins + deckCoin)
+            val why = listOfNotNull(
+                if (tierCoins > 0) "You reached a higher bet" else null,
+                if (deckCoin > 0) "Found in the deck" else null,
+            ).joinToString(" · ")
+            toast("+${tierCoins + deckCoin} COIN  ·  $why")
+        }
     }
 
     /**
PATCH_EOF
patch -p1 < "$T/ui-5_5.patch" || { echo "Patch failed. Is this the 5.3 project?"; exit 1; }
rm -f "$T/ui-5_5.patch"
echo "Done: 5.5 applied. Commit and push to build."
