#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 4.5 -> 4.6: refund the bet when you back out before touching anything.
# Run from the project root (the folder that has app/ and gradle files):  sh apply-4_6.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
cat > $PREFIX/tmp/refund-4_6.patch <<'PATCH_EOF'
diff -ru a/app/build.gradle.kts b/app/build.gradle.kts
--- a/app/build.gradle.kts	2026-11-26 00:38:43.000000000 +0000
+++ b/app/build.gradle.kts	2026-11-26 01:08:53.933610493 +0000
@@ -12,8 +12,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 45
-        versionName = "4.5"
+        versionCode = 46
+        versionName = "4.6"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
diff -ru a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt	2026-11-26 00:38:43.000000000 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt	2026-11-26 01:08:53.933104520 +0000
@@ -173,6 +173,8 @@
     val seatDelta = mutableStateListOf(0, 0, 0)          // chips each seat won/lost in the finished round
     var chips by mutableStateOf(START_BALANCE)             // your balance (kept between rounds and launches)
     var round by mutableStateOf(0)
+    var anteHeld by mutableStateOf(false)                 // this round's bet + pot payment was taken and the round isn't finished yet
+    var humanActed by mutableStateOf(false)               // you touched a card or made a move this round (no refund after that)
     var roundsPlayed by mutableStateOf(0)                 // rounds finished since the app was installed (saved between launches)
     /** The helper texts on the table ("press 0 to view", "SORT · 1", "hold OK = fight", ...) show only for your first HINT_ROUNDS rounds. */
     val hintsVisible: Boolean get() = roundsPlayed < HINT_ROUNDS
@@ -622,6 +624,12 @@
     /** Back from the table to the main page. */
     fun exitToMenu() {
         controller.stop()
+        // Backed out of a dealt round before touching a card or making any move: the bet and the pot payment come back.
+        if (state.anteHeld && !state.humanActed && state.result == null) {
+            state.chips += state.stake + state.potAnte
+            prefs.edit().putInt("bank", state.chips).apply()
+        }
+        state.anteHeld = false
         state.challenge?.complete(false)
         state.coverStake = 0
         pendingMode = null
@@ -641,6 +649,7 @@
      * else's win breaks the streak but does not reset the pot. The ante was paid when the round started.
      */
     private fun settle(r: GameResult) {
+        state.anteHeld = false
         dealer = r.winner   // the winner deals next: first card, 13 cards, first to dump
         state.roundsPlayed++
         prefs.edit().putInt("rounds_played", state.roundsPlayed).apply()
@@ -771,6 +780,7 @@
         if (state.chips < state.stake + state.potAnte) { state.chips = REFILL_BALANCE; refilled = true }   // out of chips at the 100 game: refill 1,000
         val swapped = replaceBrokeOpponents()
         state.chips -= state.stake + state.potAnte
+        state.anteHeld = true; state.humanActed = false
         for (p in 1..2) {
             if (state.oppChips[p] < state.stake + state.potAnte) state.oppChips[p] = oppStartFor(state.stake)   // broke with nobody to swap in: refill
             state.oppChips[p] -= state.stake + state.potAnte
@@ -796,11 +806,11 @@
 
     private fun act(a: Action) {
         viewModelScope.launch {
-            if (controller.submit(a)) state.selected.clear() else flash("That move isn't allowed right now")
+            if (controller.submit(a)) { state.humanActed = true; state.selected.clear() } else flash("That move isn't allowed right now")
         }
     }
 
-    fun toggle(c: Card) { SoundFx.select(); if (!state.selected.remove(c)) state.selected.add(c) }
+    fun toggle(c: Card) { state.humanActed = true; SoundFx.select(); if (!state.selected.remove(c)) state.selected.add(c) }
     fun draw() = act(Action.DrawStock)
     fun fight() {
         val me = players[state.human]
PATCH_EOF
patch -p1 --dry-run < $PREFIX/tmp/refund-4_6.patch >/dev/null || { echo "Patch does not fit this code. Nothing changed."; exit 1; }
patch -p1 < $PREFIX/tmp/refund-4_6.patch && echo "Done: version 4.6 (code 46) with refund."
