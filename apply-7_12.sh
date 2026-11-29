#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.12: the round-end screens are pre-drawn PNG frames (assets/results/results.png and payout.png) instead of many
# Compose layers redrawn every round. The result screen only draws names, numbers and portraits on top (LWRNZ CASINO on top).
# New PAYOUT button opens the payment breakdown table. CHANGE TABLE is removed from the result screen (it stays on the VIEW bar).
# Run from the project root (needs 7.11):  sh apply-7_12.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
python3 -c "import PIL" 2>/dev/null || { echo "Installing Pillow..."; pkg install -y python python-pillow || exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-7_12.patch" <<'PATCH_EOF'
--- a/app/build.gradle.kts	2026-11-29 02:00:12.160130092 +0000
+++ b/app/build.gradle.kts	2026-11-29 02:00:12.161427663 +0000
@@ -15,8 +15,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 81
-        versionName = "7.11"
+        versionCode = 82
+        versionName = "7.12"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt	2026-11-29 02:00:12.166151745 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt	2026-11-29 02:00:12.167611577 +0000
@@ -143,6 +143,7 @@
     BackHandler(enabled = settingsOpen) { settingsOpen = false }
     BackHandler(enabled = s.showDumped) { s.showDumped = false }
     BackHandler(enabled = s.viewing) { s.viewing = false }
+    BackHandler(enabled = s.showPayout) { s.showPayout = false }
     BackHandler(enabled = s.showDeck) { s.showDeck = false }
     BackHandler(enabled = s.sapawChoice != null) { s.sapawChoice = null }
     BackHandler(enabled = s.meldChoice != null) { s.meldChoice = null }
@@ -1989,95 +1990,143 @@
     }
 }
 
+private val resultArt = HashMap<String, ImageBitmap?>()
+
+/** One of the pre-drawn round-end frames (assets/results/NAME.png), decoded once and kept; null if the file is missing. */
+@Composable
+private fun rememberResultArt(name: String): ImageBitmap? {
+    val ctx = androidx.compose.ui.platform.LocalContext.current
+    return remember(name) {
+        var bmp = resultArt[name]
+        if (bmp == null) {
+            bmp = try {
+                ctx.assets.open("results/$name.png").use { android.graphics.BitmapFactory.decodeStream(it)?.asImageBitmap() }
+            } catch (_: Exception) { null }
+            if (bmp != null) resultArt[name] = bmp
+        }
+        bmp
+    }
+}
+
+private fun chipsText(n: Int) = "${if (n >= 0) "+" else "-"}${fmt(kotlin.math.abs(n))}"
+private val ResultRed = Color(0xFFE57373)
+private val ResultOrange = Color(0xFFF2A63A)
+
+private fun hitterLine(s: TableState) = when {
+    s.hitWinner >= 0 -> "TWO HITS - ${s.names[s.hitWinner]} takes the Hitter’s Pot"
+    s.hits > 0 && s.hitter >= 0 -> "${s.names[s.hitter]} has 1 hit - one more takes the Hitter’s Pot"
+    else -> "Hitter’s Pot carries over to ${fmt(s.potCarry + s.potAnte * 3)}"
+}
+
 @Composable
 private fun ResultOverlay(vm: TableViewModel) {
     val s = vm.state
     val r = s.result
     AnimatedVisibility(r != null && !s.viewing && s.coverStake == 0, Modifier.zIndex(300f), enter = fadeIn(tween(700)), exit = fadeOut()) {
-        val fr = remember { FocusRequester() }
-        LaunchedEffect(Unit) {
-            repeat(10) {
-                try { fr.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) }
-            }
-        }
-        Box(Modifier.requiredSize(1920.dp, 1080.dp).background(Color(0xF2000000)), contentAlignment = Alignment.Center) {
-            if (r != null) Column(horizontalAlignment = Alignment.CenterHorizontally) {
-                Txt("LWRNZ CASINO", 72f, Gold, FontWeight.Black, serif = true, spacing = 12f)
-                val why = when (r.kind) {
-                    ResultKind.TONGITS -> "Tongits!"
-                    ResultKind.FIGHT -> "wins the fight"
-                    ResultKind.FIGHT_ALL_FOLDED -> "everyone folded"
-                    ResultKind.STOCK_EMPTY -> if (r.burned.isEmpty()) "lowest hand when the deck ran out (no meld = burned)" else "lowest hand when the deck ran out. Burned: ${r.burned.joinToString(", ") { s.names[it] }}, each pays ${s.names[r.winner]} up to ${fmt(s.stake * BURN_RATIO)}"
-                }
-                Spacer(Modifier.height(16.dp))
-                Txt("${s.names[r.winner]} wins: $why", 40f)
-                Spacer(Modifier.height(32.dp))
-                r.points.forEachIndexed { i, pts ->
-                    val d = s.seatDelta[i]
-                    val bal = if (i == s.human) s.chips else s.oppChips[i]
-                    Row(
-                        Modifier.width(1400.dp).padding(vertical = 6.dp).clip(RoundedCornerShape(16.dp))
-                            .background(if (i == r.winner) Color(0x40F2C14E) else Color(0x59000000)).padding(horizontal = 28.dp, vertical = 12.dp),
-                        verticalAlignment = Alignment.CenterVertically,
-                    ) {
-                        Portrait(s.cast[i], Modifier.size(56.dp).border(2.dp, Gold))
-                        Spacer(Modifier.width(16.dp))
-                        Txt(s.names[i], 32f, modifier = Modifier.width(190.dp))
-                        Txt("Hand: $pts", 30f, modifier = Modifier.width(170.dp))
-                        fun signed(n: Int) = "${if (n >= 0) "+" else "-"}${fmt(kotlin.math.abs(n))}"
-                        fun line(label: String, count: Int, net: Int) =
-                            if (count > 0) "$label $count ${signed(net)}" else if (net != 0) "$label paid ${signed(net)}" else null
-                        val bonus = listOfNotNull(
-                            line("Aces", s.aceCount[i], s.aceNet[i]),
-                            line("Kings", s.kingCount[i], s.kingNet[i]),
-                            line("Four of a kind", s.quadCount[i], s.quadNet[i]),
-                            if (s.fightNet[i] != 0) "Fight ${signed(s.fightNet[i])}" else null,
-                        )
-                        val bonusNet = s.aceNet[i] + s.kingNet[i] + s.quadNet[i] + s.fightNet[i]
-                        Txt(
-                            if (bonus.isEmpty()) "Bonus: 0" else bonus.joinToString("\n"),
-                            20f, if (bonusNet > 0) Gold else if (bonusNet < 0) Color(0xFFE57373) else Cream, modifier = Modifier.width(280.dp),
-                        )
-                        Txt("${if (d >= 0) "+" else "-"}${fmt(kotlin.math.abs(d))}", 32f, if (d >= 0) Gold else Color(0xFFE57373), FontWeight.Black, modifier = Modifier.width(160.dp))
-                        ChipIcon(30.dp)
-                        Spacer(Modifier.width(8.dp))
-                        Txt(fmt(bal), 30f, modifier = Modifier.width(170.dp))
-                        Txt(if (i == r.winner) "WINNER" else "LOST", 30f, if (i == r.winner) Gold else Color(0xFFE57373), FontWeight.Black)
-                    }
-                }
-                Spacer(Modifier.height(8.dp))
-                val perCard = listOfNotNull(
-                    if (GameSettings.aceBonus) "Ace ${s.aceValue}" else null,
-                    if (GameSettings.kingBonus) "King ${s.kingValue}" else null,
-                ).joinToString(" · ")
-                val paidLine = listOfNotNull(
-                    if (perCard.isNotEmpty()) "Paid by each opponent per card kept (hand or melds): $perCard" else null,
-                    if (GameSettings.quadBonus) "Four of a kind kept in hand: ${s.quadValue}" else null,
-                    "Losing a fight: ${s.fightPenalty} to the winner",
-                ).joinToString("  |  ")
-                Txt(paidLine, 20f, Cream)
-                Spacer(Modifier.height(14.dp))
-                val won = s.delta >= 0
-                Txt(
-                    "${if (won) "+" else "-"}${fmt(kotlin.math.abs(s.delta))} chips   ·   Balance ${fmt(s.chips)}",
-                    34f, if (won) Gold else Color(0xFFE57373), FontWeight.Black,
-                )
-                Spacer(Modifier.height(6.dp))
-                Txt(
-                    when {
-                        s.hitWinner >= 0 -> "TWO HITS - ${s.names[s.hitWinner]} takes the Hitter’s Pot"
-                        s.hits > 0 && s.hitter >= 0 -> "${s.names[s.hitter]} has 1 hit - one more takes the Hitter’s Pot"
-                        else -> "Hitter’s Pot carries over to ${fmt(s.potCarry + s.potAnte * 3)}"
-                    },
-                    28f, Cream,
-                )
-                Spacer(Modifier.height(28.dp))
-                Row(horizontalArrangement = Arrangement.spacedBy(28.dp)) {
-                    TvButton("NEXT ROUND", Modifier.size(380.dp, 84.dp).focusRequester(fr), active = true, fontSp = 30f) { vm.newRound() }
-                    TvButton("CHANGE TABLE", Modifier.size(340.dp, 84.dp), fontSp = 26f) { vm.changeTable() }
-                    TvButton("VIEW", Modifier.size(260.dp, 84.dp), fontSp = 30f) { vm.viewTable() }
-                }
+        Box(Modifier.requiredSize(1920.dp, 1080.dp).background(Color(0xF2000000))) {
+            if (r != null) { if (s.showPayout) PayoutPanel(vm, r) else ResultPanel(vm, r) }
+        }
+    }
+}
+
+/** The round's result: one pre-drawn frame (results.png) with only the names, numbers and portraits drawn on top. */
+@Composable
+private fun ResultPanel(vm: TableViewModel, r: GameResult) {
+    val s = vm.state
+    val fr = remember { FocusRequester() }
+    LaunchedEffect(Unit) {
+        repeat(10) {
+            try { fr.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) }
+        }
+    }
+    val me = s.human
+    val won = r.winner == me
+    Txt("LWRNZ CASINO", 44f, Gold, FontWeight.Black, serif = true, spacing = 10f, center = true, modifier = at(460f, 6f, 1000f))
+    Txt(if (won) "YOU WIN!" else "YOU LOSE!", 70f, if (won) Gold else Color(0xFFF6B8E6), FontWeight.Black, serif = true, center = true, modifier = at(460f, 58f, 1000f))
+    Box(at(210f, 150f, 1500f, 920f)) {
+        val art = rememberResultArt("results")
+        if (art != null) Image(art, null, at(0f, 0f, 1500f, 920f), contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = FilterQuality.Low)
+        else Box(at(0f, 40f, 1500f, 880f).background(Color(0xFF15110F)))
+        val why = when (r.kind) {
+            ResultKind.TONGITS -> "Tongits!"
+            ResultKind.FIGHT -> "wins the fight"
+            ResultKind.FIGHT_ALL_FOLDED -> "everyone folded"
+            ResultKind.STOCK_EMPTY -> "lowest hand when the deck ran out" + if (r.burned.isEmpty()) "" else " (burned: ${r.burned.joinToString(", ") { s.names[it] }})"
+        }
+        Txt("${s.names[r.winner]} wins: $why", 26f, Cream, center = true, modifier = at(50f, 90f, 1400f))
+        for ((cx, i) in listOf(390f to 1, 1110f to 2)) {
+            if (i == r.winner) {
+                Txt("WINNER!", 30f, Color(0xFF6FD36F), FontWeight.Black, center = true, modifier = at(cx - 150f, 122f, 300f))
+                Box(at(cx - 71f, 154f, 142f, 142f).border(4.dp, Gold, RoundedCornerShape(8.dp)))
+            }
+            Portrait(s.cast[i], at(cx - 65f, 160f, 130f, 130f))
+            Txt(s.names[i], 34f, ResultOrange, FontWeight.Black, center = true, modifier = at(cx - 200f, 298f, 400f))
+            Txt("${r.points[i]}", 58f, ResultOrange, FontWeight.Black, center = true, modifier = at(cx - 150f, 380f, 300f))
+            Txt(chipsText(s.seatDelta[i]), 32f, if (s.seatDelta[i] >= 0) Gold else ResultRed, center = true, modifier = at(cx - 200f, 446f, 400f))
+        }
+        if (won) {
+            Txt("WINNER!", 26f, Color(0xFF6FD36F), FontWeight.Black, center = true, modifier = at(600f, 494f, 300f))
+            Box(at(750f - 61f, 522f, 122f, 122f).border(4.dp, Gold, RoundedCornerShape(8.dp)))
+        }
+        Portrait(s.cast[me], at(750f - 55f, 528f, 110f, 110f))
+        Txt(s.names[me], 32f, ResultOrange, FontWeight.Black, center = true, modifier = at(550f, 646f, 400f))
+        Txt("${r.points[me]}", 58f, ResultOrange, FontWeight.Black, center = true, modifier = at(600f, 722f, 300f))
+        ChipIcon(40.dp, modifier = at(150f, 606f))
+        Txt(fmt(s.chips), 46f, Cream, FontWeight.Black, modifier = at(202f, 602f, 340f))
+        Txt(chipsText(s.delta), 64f, if (s.delta >= 0) Gold else ResultRed, FontWeight.Black, center = true, modifier = at(1030f, 606f, 400f))
+        Txt(hitterLine(s), 26f, Cream, center = true, modifier = at(50f, 784f, 1400f))
+        TvButton("VIEW", at(222f, 832f, 240f, 68f), fontSp = 30f) { vm.viewTable() }
+        TvButton("PAYOUT", at(490f, 832f, 340f, 68f), fontSp = 30f) { s.showPayout = true }
+        TvButton("NEXT ROUND", at(858f, 832f, 420f, 68f).focusRequester(fr), active = true, fontSp = 30f) { vm.newRound() }
+    }
+}
+
+/** The payment breakdown (opened by PAYOUT): one pre-drawn table (payout.png) with the amounts drawn on top. */
+@Composable
+private fun PayoutPanel(vm: TableViewModel, r: GameResult) {
+    val s = vm.state
+    val fr = remember { FocusRequester() }
+    LaunchedEffect(Unit) {
+        repeat(10) {
+            try { fr.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) }
+        }
+    }
+    val colX = floatArrayOf(480f, 820f, 1160f)
+    Box(at(200f, 60f, 1520f, 920f)) {
+        val art = rememberResultArt("payout")
+        if (art != null) Image(art, null, at(0f, 0f, 1520f, 920f), contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = FilterQuality.Low)
+        else Box(at(0f, 40f, 1520f, 880f).background(Color(0xFF15110F)))
+        Box(at(colX[r.winner] - 5f, 124f, 340f, 646f).background(Color(0x1FF2C14E)))
+        for (i in 0..2) {
+            val cx = colX[i] + 165f
+            if (i == r.winner) Txt("WINNER!", 28f, Color(0xFF6FD36F), FontWeight.Black, center = true, modifier = at(cx - 150f, 98f, 300f))
+            Portrait(s.cast[i], at(cx - 45f, 136f, 90f, 90f))
+            Txt(s.names[i], 28f, ResultOrange, FontWeight.Black, center = true, modifier = at(cx - 160f, 234f, 320f))
+            val rows = listOf(
+                if (i == r.winner) s.bet - s.stake else -s.stake,
+                s.aceNet[i] + s.kingNet[i],
+                s.quadNet[i],
+                s.fightNet[i],
+                s.burnNet[i],
+                s.potNet[i],
+            )
+            rows.forEachIndexed { k, v ->
+                if (v != 0) Txt(chipsText(v), 30f, if (v > 0) Gold else ResultRed, FontWeight.Black, center = true, modifier = at(cx - 150f, 276f + k * 70f + 12f, 300f))
             }
+            Txt(chipsText(s.seatDelta[i]), 32f, if (s.seatDelta[i] >= 0) Gold else ResultRed, FontWeight.Black, center = true, modifier = at(cx - 150f, 700f + 12f, 300f))
         }
+        val perCard = listOfNotNull(
+            if (GameSettings.aceBonus) "Ace ${s.aceValue}" else null,
+            if (GameSettings.kingBonus) "King ${s.kingValue}" else null,
+        ).joinToString(" · ")
+        val paidLine = listOfNotNull(
+            if (perCard.isNotEmpty()) "Per card kept, paid by each opponent: $perCard" else null,
+            if (GameSettings.quadBonus) "Four of a kind in hand: ${s.quadValue}" else null,
+            "Losing a fight: ${s.fightPenalty}",
+        ).joinToString("  |  ")
+        Txt(paidLine, 22f, Cream, center = true, modifier = at(50f, 772f, 1420f))
+        Txt(hitterLine(s), 24f, Cream, center = true, modifier = at(50f, 802f, 1420f))
+        TvButton("BACK", at(380f, 840f, 360f, 64f).focusRequester(fr), active = true, fontSp = 28f) { s.showPayout = false }
+        TvButton("NEXT ROUND", at(780f, 840f, 360f, 64f), fontSp = 28f) { vm.newRound() }
     }
 }
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt	2026-11-29 02:00:12.171844331 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt	2026-11-29 02:00:12.173048334 +0000
@@ -146,6 +146,9 @@
     val melds: List<MutableList<Meld>> = List(3) { mutableStateListOf<Meld>() }
     val dumped = mutableStateListOf<Pair<Card, Int>>()   // oldest first, with who dumped it
     val selected = mutableStateListOf<Card>()
+    var showPayout by mutableStateOf(false)              // the payout breakdown is open on top of the result
+    val burnNet = mutableStateListOf(0, 0, 0)            // chips each seat won/lost from burned players (included in seatDelta)
+    val potNet = mutableStateListOf(0, 0, 0)             // chips each seat won/lost through the Hitter's Pot (included in seatDelta)
     var viewing by mutableStateOf(false)                 // result screen hidden so you can look at the whole table
     var showDeck by mutableStateOf(false)                // the remaining deck cards are open
     var deckList by mutableStateOf<List<Card>>(emptyList())
@@ -220,7 +223,8 @@
     var countingCards by mutableStateOf(false)           // "Counting Cards" overlay while the round ends because the deck ran out
 
     fun reset() {
-        for (i in 0..2) { aceCount[i] = 0; aceNet[i] = 0; kingCount[i] = 0; kingNet[i] = 0; quadCount[i] = 0; quadNet[i] = 0; fightNet[i] = 0 }
+        for (i in 0..2) { aceCount[i] = 0; aceNet[i] = 0; kingCount[i] = 0; kingNet[i] = 0; quadCount[i] = 0; quadNet[i] = 0; fightNet[i] = 0; burnNet[i] = 0; potNet[i] = 0 }
+        showPayout = false
         chat.clear(); sprites.clear(); melds.forEach { it.clear() }; dumped.clear(); selected.clear(); fresh.clear()
         stockCount = deckSize; countingCards = false; turn = 0; phase = Phase.DRAW; revealed = false; banner = null
         challenge = null; result = null; showDumped = false; seq = 0; justDealt = true; dealingNow = true; delta = 0; potCarried = false; hitWinner = -1; chipFlights.clear(); fx.clear(); sapawChoice = null; meldChoice = null; sapawedMelds.clear(); viewing = false; showDeck = false; stance.clear()
@@ -783,6 +787,7 @@
         if (payout) gain[r.winner] = satAdd(gain[r.winner], potBefore)
         for (p in 1..2) { state.oppChips[p] = satAdd(state.oppChips[p], gain[p]); state.seatDelta[p] = gain[p] - (state.stake + state.potAnte) }
         state.seatDelta[0] = delta
+        for (p in 0..2) { state.potNet[p] = (if (payout && p == r.winner) potBefore else 0) - state.potAnte; state.burnNet[p] = 0 }
         // Side payments, all straight from the losers' balances (not from the bet or the Hitter's Pot):
         //  - every ace / king you kept (in hand or laid down in melds) is paid by EACH opponent,
         //  - every four of a kind you still hold in hand (never dropped) is paid by EACH opponent,
@@ -822,6 +827,8 @@
             if (r.winner == state.human) { state.chips = satAdd(state.chips, pay); state.delta += pay } else state.oppChips[r.winner] = satAdd(state.oppChips[r.winner], pay)
             state.seatDelta[p] -= pay
             state.seatDelta[r.winner] += pay
+            state.burnNet[p] -= pay
+            state.burnNet[r.winner] += pay
         }
         prefs.edit().putInt("bank", state.chips).putInt(key("pot_carry"), state.potCarry)
             .putInt(key("hitter"), state.hitter).putInt(key("hits"), state.hits).apply()
PATCH_EOF
patch -p1 --dry-run < "$T/ui-7_12.patch" >/dev/null || { echo "Patch does not fit this source (needs 7.11). Nothing changed."; exit 1; }
patch -p1 < "$T/ui-7_12.patch" || exit 1
mkdir -p tools
cat > tools/make_results.py <<'PY_EOF'
# Draws the two round-end screens as PNG frames (no text that changes): app/src/main/assets/results/results.png and payout.png
# The game puts only the changing numbers, names and portraits on top, so the panels are one bitmap each instead of many layers.
import os, sys
from PIL import Image, ImageDraw, ImageFont
SS = 3
FONTS = ["/system/fonts/NotoSerif-Bold.ttf", "/system/fonts/NotoSerif-Black.ttf", "/system/fonts/DroidSerif-Bold.ttf",
         "/system/fonts/NotoSerif-Regular.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"]
def font(px):
    for p in FONTS:
        if os.path.exists(p):
            f = ImageFont.truetype(p, int(px))
            try: f.set_variation_by_axes([800])
            except Exception: pass
            return f
    return ImageFont.load_default(int(px))
BODY, CELL, LABEL = (0x15, 0x10, 0x12, 255), (0x0C, 0x08, 0x0A, 255), (0x24, 0x1D, 0x20, 255)
BRONZE, GOLD, CREAM, PINK, LINE = (0x8A, 0x5A, 0x2B, 255), (0xF2, 0xC1, 0x4E, 255), (0xF6, 0xEB, 0xCB, 255), (0xE9, 0xA0, 0xA0, 255), (0x3A, 0x33, 0x38, 255)

class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w*SS, h*SS), (0, 0, 0, 0)); self.d = ImageDraw.Draw(self.img)
    def s(self, v): return [round(x*SS) for x in v]
    def rrect(self, box, r, fill=None, outline=None, width=0):
        self.d.rounded_rectangle(self.s(box), round(r*SS), fill=fill, outline=outline, width=round(width*SS))
    def rect(self, box, fill): self.d.rectangle(self.s(box), fill=fill)
    def line(self, p, fill, width): self.d.line(self.s(p), fill=fill, width=round(width*SS))
    def text(self, xy, t, px, fill, anchor="mm", spacing=0):
        f = font(px*SS)
        if not spacing: self.d.text((xy[0]*SS, xy[1]*SS), t, font=f, fill=fill, anchor=anchor); return
        widths = [self.d.textlength(c, font=f) for c in t]; total = sum(widths) + spacing*SS*(len(t)-1)
        x = xy[0]*SS - total/2
        for c, cw in zip(t, widths): self.d.text((x, xy[1]*SS), c, font=f, fill=fill, anchor="lm"); x += cw + spacing*SS
    def plate(self, cx, top, w, h, title):
        x0, x1, c = cx-w/2, cx+w/2, 26
        pts = [(x0+c, top), (x1-c, top), (x1, top+h/2), (x1-c, top+h), (x0+c, top+h), (x0, top+h/2)]
        self.d.polygon([(round(x*SS), round(y*SS)) for x, y in pts], fill=(0x0C, 0x08, 0x0A, 255), outline=GOLD, width=3*SS)
        self.text((cx, top+h/2+2), title, 44, CREAM, spacing=5)
    def frame(self, top):
        self.rrect((2, top, self.w-2, self.h-2), 16, fill=BODY, outline=BRONZE, width=5)
        self.rrect((11, top+9, self.w-11, self.h-11), 12, outline=(0xF2, 0xC1, 0x4E, 200), width=2)
    def save(self, path):
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        self.img.resize((self.w, self.h), Image.LANCZOS).save(path, optimize=True)
        print("drew", path, os.path.getsize(path)//1024, "KB")

def results(path):
    c = Canvas(1500, 920); c.frame(40)
    for x0, x1 in ((30, 750), (750, 1470)): c.rrect((x0+6, 112, x1-6, 490), 10, fill=CELL, outline=LINE, width=2)
    c.rrect((36, 508, 1464, 774), 10, fill=CELL, outline=LINE, width=2)
    for cx in (390, 1110): c.rrect((cx-71, 154, cx+71, 296), 8, outline=BRONZE, width=4)
    c.rrect((750-61, 522, 750+61, 644), 8, outline=BRONZE, width=4)
    for cx, y in ((390, 358), (1110, 358), (750, 702)): c.text((cx, y), "HAND'S VALUE", 24, (0xD9, 0xCD, 0xB3, 255), spacing=2)
    c.text((270, 574), "BALANCE", 26, (0xD9, 0xCD, 0xB3, 255), spacing=3)
    c.text((1230, 574), "TOTAL EARNINGS", 26, (0xD9, 0xCD, 0xB3, 255), spacing=3)
    c.plate(750, 0, 640, 84, "GAME RESULTS")
    c.save(path)

ROWS = ["Normal Win", "Bonus Cards", "Four of a Kind", "Fight", "Burned Players", "Hitter's Pot"]
def payout(path):
    c = Canvas(1520, 920); c.frame(40)
    for cx in (645, 985, 1325): c.rrect((cx-49, 132, cx+49, 230), 8, outline=BRONZE, width=4)
    for i, name in enumerate(ROWS + ["Total"]):
        y = 276 + i*70 + (4 if i == 6 else 0)
        c.rect((30, y, 470, y+60), (0x1B, 0x15, 0x17, 255))
        c.text((452, y+31), name, 30, PINK if i < 6 else GOLD, anchor="rm")
        for x in (480, 820, 1160): c.rect((x, y, x+330, y+60), LABEL)
    c.plate(760, 0, 700, 84, "PAYOUT DETAILS")
    c.save(path)

out = sys.argv[1] if len(sys.argv) > 1 else "app/src/main/assets/results"
results(os.path.join(out, "results.png")); payout(os.path.join(out, "payout.png"))
PY_EOF
python3 tools/make_results.py app/src/main/assets/results || { echo "PNG drawing failed"; exit 1; }
rm -f app/src/main/java/com/vclwrnz/tongitstv/ui/*.orig
echo "Done: 7.12. Now commit and push (git add -A && git commit -m 'results 7.12' && git push)."
