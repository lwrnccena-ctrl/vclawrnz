#!/bin/bash
# Fixes the dumped card hiding under the deck/dump pad. Run from the project root (the folder that contains app/).
set -e
F=app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
[ -f "$F" ] || { echo "Run this from the project root (the folder with app/)."; exit 1; }
command -v patch >/dev/null || pkg install -y patch
P="${TMPDIR:-/tmp}/dumpfix.$$.patch"
cat > "$P" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -134,6 +134,7 @@
             val locked = betting || s.result != null || s.challenge != null || s.coverStake > 0 || s.showDumped || s.sapawChoice != null || s.meldChoice != null || s.viewing || s.showDeck || s.countingCards
             Box(Modifier.fillMaxSize().focusProperties { canFocus = !locked }) {
                 Backdrop(s, vm.mode, if (betting) chosen else s.stake, t)
+                if (!s.viewing) SlotPadLayer(t)   // under the cards, so the dumped card shows on top of its pad
                 Hud(vm, onQuit, betting, t)
                 val slots = s.slots()
                 val plain = isHardBet(s.stake)   // hard and super hardcore tables: plain cards, no colour hints at all
@@ -898,14 +899,30 @@
     }
 }
 
+/**
+ * The pad under the deck and the dump, with the dump's dashed outline. It is drawn below the cards (the Hud group that holds the
+ * deck sits above them), so a card dumped onto the pile is no longer hidden under the pad. Fades in with the deck and the dump.
+ */
+@Composable
+private fun SlotPadLayer(t: () -> Float) {
+    val slotPad = LocalSlotPad.current
+    Box(Modifier.fillMaxSize().graphicsLayer { alpha = seg(t(), 0.375f, 0.575f) }) {
+        Box(at(814f, 366f, 304f, 174f).background(slotPad, RoundedCornerShape(6.dp)).border(3.dp, Color(0x66000000), RoundedCornerShape(6.dp)))
+        Canvas(at(978f, 374f, 116f, 158f)) {
+            drawRoundRect(
+                Gold.copy(alpha = 0.7f), cornerRadius = androidx.compose.ui.geometry.CornerRadius(14f),
+                style = Stroke(3f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(18f, 16f))),
+            )
+        }
+    }
+}
+
 @Composable
 private fun StockPile(count: Int, enabled: Boolean, dealing: Boolean, onClick: () -> Unit) {
     var focused by remember { mutableStateOf(false) }
     // Big while the cards are dealt out of it, then back to its normal size (scaled around its center).
     val grow by animateFloatAsState(if (dealing) DEAL_DECK_SCALE else 1f, tween(300, easing = FastOutSlowInEasing), label = "deckGrow")
     // The deck slot, then the deck on top of it with the remaining-card count above it.
-    val slotPad = LocalSlotPad.current
-    Box(at(814f, 366f, 304f, 174f).background(slotPad, RoundedCornerShape(6.dp)).border(3.dp, Color(0x66000000), RoundedCornerShape(6.dp)))
     Box(
         at(STOCK_POS.x, STOCK_POS.y, STOCK_W, STOCK_W * 1.4f).zIndex(100f)   // over the cards, so a dealt card comes out from under the deck
             .border(if (focused) 5.dp else 0.dp, Color.White, RoundedCornerShape(9.dp))   // white edge around the deck
@@ -932,12 +949,6 @@
 @Composable
 private fun DiscardPile(s: TableState) {
     var focused by remember { mutableStateOf(false) }
-    Canvas(at(978f, 374f, 116f, 158f)) {
-        drawRoundRect(
-            Gold.copy(alpha = 0.7f), cornerRadius = androidx.compose.ui.geometry.CornerRadius(14f),
-            style = Stroke(3f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(18f, 16f))),
-        )
-    }
     Box(
         at(970f, 372f, 134f, 162f).zIndex(1f)
             .border(if (focused) 4.dp else 0.dp, Gold, RoundedCornerShape(14.dp))
PATCH_EOF
echo "Checking..."
patch -p1 --dry-run < "$P"
mkdir -p .dumpfix_backup && cp "$F" .dumpfix_backup/TableScreen.kt
patch -p1 < "$P"
rm -f "$P"
echo "Done. Original saved in .dumpfix_backup/TableScreen.kt"
