#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.13: (1) your hand value no longer overlaps on the result screen, (2) the payout table is the same size and
# position as the result screen, with LWRNZ CASINO and YOU WIN/LOSE on top. Works from 7.12 (or from the earlier 7.13).
# Run from the project root:  sh apply-7_13.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
python3 -c "import PIL" 2>/dev/null || { echo "Installing Pillow..."; pkg install -y python python-pillow || exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/full.patch" <<'PATCH_EOF'
--- a/app/build.gradle.kts	2026-11-29 02:13:20.328764426 +0000
+++ b/app/build.gradle.kts	2026-11-29 02:13:20.329716576 +0000
@@ -15,8 +15,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 82
-        versionName = "7.12"
+        versionCode = 83
+        versionName = "7.13"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt	2026-11-29 02:13:20.326553055 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt	2026-11-29 02:13:20.327625299 +0000
@@ -2065,12 +2065,12 @@
             Txt(chipsText(s.seatDelta[i]), 32f, if (s.seatDelta[i] >= 0) Gold else ResultRed, center = true, modifier = at(cx - 200f, 446f, 400f))
         }
         if (won) {
-            Txt("WINNER!", 26f, Color(0xFF6FD36F), FontWeight.Black, center = true, modifier = at(600f, 494f, 300f))
-            Box(at(750f - 61f, 522f, 122f, 122f).border(4.dp, Gold, RoundedCornerShape(8.dp)))
+            Txt("WINNER!", 26f, Color(0xFF6FD36F), FontWeight.Black, center = true, modifier = at(600f, 508f, 300f))
+            Box(at(750f - 56f, 534f, 112f, 112f).border(4.dp, Gold, RoundedCornerShape(8.dp)))
         }
-        Portrait(s.cast[me], at(750f - 55f, 528f, 110f, 110f))
-        Txt(s.names[me], 32f, ResultOrange, FontWeight.Black, center = true, modifier = at(550f, 646f, 400f))
-        Txt("${r.points[me]}", 58f, ResultOrange, FontWeight.Black, center = true, modifier = at(600f, 722f, 300f))
+        Portrait(s.cast[me], at(750f - 50f, 540f, 100f, 100f))
+        Txt(s.names[me], 30f, ResultOrange, FontWeight.Black, center = true, modifier = at(550f, 648f, 400f))
+        Txt("${r.points[me]}", 46f, ResultOrange, FontWeight.Black, center = true, modifier = at(600f, 716f, 300f))
         ChipIcon(40.dp, modifier = at(150f, 606f))
         Txt(fmt(s.chips), 46f, Cream, FontWeight.Black, modifier = at(202f, 602f, 340f))
         Txt(chipsText(s.delta), 64f, if (s.delta >= 0) Gold else ResultRed, FontWeight.Black, center = true, modifier = at(1030f, 606f, 400f))
@@ -2091,11 +2091,14 @@
             try { fr.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) }
         }
     }
-    val colX = floatArrayOf(480f, 820f, 1160f)
-    Box(at(200f, 60f, 1520f, 920f)) {
+    val colX = floatArrayOf(460f, 800f, 1140f)
+    val won = r.winner == s.human
+    Txt("LWRNZ CASINO", 44f, Gold, FontWeight.Black, serif = true, spacing = 10f, center = true, modifier = at(460f, 6f, 1000f))
+    Txt(if (won) "YOU WIN!" else "YOU LOSE!", 70f, if (won) Gold else Color(0xFFF6B8E6), FontWeight.Black, serif = true, center = true, modifier = at(460f, 58f, 1000f))
+    Box(at(210f, 150f, 1500f, 920f)) {
         val art = rememberResultArt("payout")
-        if (art != null) Image(art, null, at(0f, 0f, 1520f, 920f), contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = FilterQuality.Low)
-        else Box(at(0f, 40f, 1520f, 880f).background(Color(0xFF15110F)))
+        if (art != null) Image(art, null, at(0f, 0f, 1500f, 920f), contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = FilterQuality.Low)
+        else Box(at(0f, 40f, 1500f, 880f).background(Color(0xFF15110F)))
         Box(at(colX[r.winner] - 5f, 124f, 340f, 646f).background(Color(0x1FF2C14E)))
         for (i in 0..2) {
             val cx = colX[i] + 165f
@@ -2124,9 +2127,9 @@
             if (GameSettings.quadBonus) "Four of a kind in hand: ${s.quadValue}" else null,
             "Losing a fight: ${s.fightPenalty}",
         ).joinToString("  |  ")
-        Txt(paidLine, 22f, Cream, center = true, modifier = at(50f, 772f, 1420f))
-        Txt(hitterLine(s), 24f, Cream, center = true, modifier = at(50f, 802f, 1420f))
-        TvButton("BACK", at(380f, 840f, 360f, 64f).focusRequester(fr), active = true, fontSp = 28f) { s.showPayout = false }
-        TvButton("NEXT ROUND", at(780f, 840f, 360f, 64f), fontSp = 28f) { vm.newRound() }
+        Txt(paidLine, 22f, Cream, center = true, modifier = at(50f, 772f, 1400f))
+        Txt(hitterLine(s), 24f, Cream, center = true, modifier = at(50f, 802f, 1400f))
+        TvButton("BACK", at(370f, 840f, 360f, 64f).focusRequester(fr), active = true, fontSp = 28f) { s.showPayout = false }
+        TvButton("NEXT ROUND", at(770f, 840f, 360f, 64f), fontSp = 28f) { vm.newRound() }
     }
 }
--- a/tools/make_results.py	2026-11-29 02:13:20.330671517 +0000
+++ b/tools/make_results.py	2026-11-29 02:13:20.331622474 +0000
@@ -49,7 +49,7 @@
     for x0, x1 in ((30, 750), (750, 1470)): c.rrect((x0+6, 112, x1-6, 490), 10, fill=CELL, outline=LINE, width=2)
     c.rrect((36, 508, 1464, 774), 10, fill=CELL, outline=LINE, width=2)
     for cx in (390, 1110): c.rrect((cx-71, 154, cx+71, 296), 8, outline=BRONZE, width=4)
-    c.rrect((750-61, 522, 750+61, 644), 8, outline=BRONZE, width=4)
+    c.rrect((750-56, 534, 750+56, 646), 8, outline=BRONZE, width=4)
     for cx, y in ((390, 358), (1110, 358), (750, 702)): c.text((cx, y), "HAND'S VALUE", 24, (0xD9, 0xCD, 0xB3, 255), spacing=2)
     c.text((270, 574), "BALANCE", 26, (0xD9, 0xCD, 0xB3, 255), spacing=3)
     c.text((1230, 574), "TOTAL EARNINGS", 26, (0xD9, 0xCD, 0xB3, 255), spacing=3)
@@ -58,14 +58,14 @@
 
 ROWS = ["Normal Win", "Bonus Cards", "Four of a Kind", "Fight", "Burned Players", "Hitter's Pot"]
 def payout(path):
-    c = Canvas(1520, 920); c.frame(40)
-    for cx in (645, 985, 1325): c.rrect((cx-49, 132, cx+49, 230), 8, outline=BRONZE, width=4)
+    c = Canvas(1500, 920); c.frame(40)
+    for cx in (625, 965, 1305): c.rrect((cx-49, 132, cx+49, 230), 8, outline=BRONZE, width=4)
     for i, name in enumerate(ROWS + ["Total"]):
         y = 276 + i*70 + (4 if i == 6 else 0)
-        c.rect((30, y, 470, y+60), (0x1B, 0x15, 0x17, 255))
-        c.text((452, y+31), name, 30, PINK if i < 6 else GOLD, anchor="rm")
-        for x in (480, 820, 1160): c.rect((x, y, x+330, y+60), LABEL)
-    c.plate(760, 0, 700, 84, "PAYOUT DETAILS")
+        c.rect((30, y, 450, y+60), (0x1B, 0x15, 0x17, 255))
+        c.text((432, y+31), name, 30, PINK if i < 6 else GOLD, anchor="rm")
+        for x in (460, 800, 1140): c.rect((x, y, x+330, y+60), LABEL)
+    c.plate(750, 0, 700, 84, "PAYOUT DETAILS")
     c.save(path)
 
 out = sys.argv[1] if len(sys.argv) > 1 else "app/src/main/assets/results"
PATCH_EOF
cat > "$T/inc.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt	2026-11-29 02:13:20.340166403 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt	2026-11-29 02:13:20.341182512 +0000
@@ -2091,11 +2091,14 @@
             try { fr.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) }
         }
     }
-    val colX = floatArrayOf(480f, 820f, 1160f)
-    Box(at(200f, 60f, 1520f, 920f)) {
+    val colX = floatArrayOf(460f, 800f, 1140f)
+    val won = r.winner == s.human
+    Txt("LWRNZ CASINO", 44f, Gold, FontWeight.Black, serif = true, spacing = 10f, center = true, modifier = at(460f, 6f, 1000f))
+    Txt(if (won) "YOU WIN!" else "YOU LOSE!", 70f, if (won) Gold else Color(0xFFF6B8E6), FontWeight.Black, serif = true, center = true, modifier = at(460f, 58f, 1000f))
+    Box(at(210f, 150f, 1500f, 920f)) {
         val art = rememberResultArt("payout")
-        if (art != null) Image(art, null, at(0f, 0f, 1520f, 920f), contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = FilterQuality.Low)
-        else Box(at(0f, 40f, 1520f, 880f).background(Color(0xFF15110F)))
+        if (art != null) Image(art, null, at(0f, 0f, 1500f, 920f), contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = FilterQuality.Low)
+        else Box(at(0f, 40f, 1500f, 880f).background(Color(0xFF15110F)))
         Box(at(colX[r.winner] - 5f, 124f, 340f, 646f).background(Color(0x1FF2C14E)))
         for (i in 0..2) {
             val cx = colX[i] + 165f
@@ -2124,9 +2127,9 @@
             if (GameSettings.quadBonus) "Four of a kind in hand: ${s.quadValue}" else null,
             "Losing a fight: ${s.fightPenalty}",
         ).joinToString("  |  ")
-        Txt(paidLine, 22f, Cream, center = true, modifier = at(50f, 772f, 1420f))
-        Txt(hitterLine(s), 24f, Cream, center = true, modifier = at(50f, 802f, 1420f))
-        TvButton("BACK", at(380f, 840f, 360f, 64f).focusRequester(fr), active = true, fontSp = 28f) { s.showPayout = false }
-        TvButton("NEXT ROUND", at(780f, 840f, 360f, 64f), fontSp = 28f) { vm.newRound() }
+        Txt(paidLine, 22f, Cream, center = true, modifier = at(50f, 772f, 1400f))
+        Txt(hitterLine(s), 24f, Cream, center = true, modifier = at(50f, 802f, 1400f))
+        TvButton("BACK", at(370f, 840f, 360f, 64f).focusRequester(fr), active = true, fontSp = 28f) { s.showPayout = false }
+        TvButton("NEXT ROUND", at(770f, 840f, 360f, 64f), fontSp = 28f) { vm.newRound() }
     }
 }
--- a/tools/make_results.py	2026-11-29 02:13:20.344168310 +0000
+++ b/tools/make_results.py	2026-11-29 02:13:20.345107817 +0000
@@ -58,14 +58,14 @@
 
 ROWS = ["Normal Win", "Bonus Cards", "Four of a Kind", "Fight", "Burned Players", "Hitter's Pot"]
 def payout(path):
-    c = Canvas(1520, 920); c.frame(40)
-    for cx in (645, 985, 1325): c.rrect((cx-49, 132, cx+49, 230), 8, outline=BRONZE, width=4)
+    c = Canvas(1500, 920); c.frame(40)
+    for cx in (625, 965, 1305): c.rrect((cx-49, 132, cx+49, 230), 8, outline=BRONZE, width=4)
     for i, name in enumerate(ROWS + ["Total"]):
         y = 276 + i*70 + (4 if i == 6 else 0)
-        c.rect((30, y, 470, y+60), (0x1B, 0x15, 0x17, 255))
-        c.text((452, y+31), name, 30, PINK if i < 6 else GOLD, anchor="rm")
-        for x in (480, 820, 1160): c.rect((x, y, x+330, y+60), LABEL)
-    c.plate(760, 0, 700, 84, "PAYOUT DETAILS")
+        c.rect((30, y, 450, y+60), (0x1B, 0x15, 0x17, 255))
+        c.text((432, y+31), name, 30, PINK if i < 6 else GOLD, anchor="rm")
+        for x in (460, 800, 1140): c.rect((x, y, x+330, y+60), LABEL)
+    c.plate(750, 0, 700, 84, "PAYOUT DETAILS")
     c.save(path)
 
 out = sys.argv[1] if len(sys.argv) > 1 else "app/src/main/assets/results"
PATCH_EOF
if grep -q 'versionName = "7.12"' app/build.gradle.kts; then P="$T/full.patch"
elif grep -q 'versionName = "7.13"' app/build.gradle.kts; then P="$T/inc.patch"
else echo "Needs 7.12 (or 7.13). Nothing changed."; exit 1; fi
patch -p1 --dry-run < "$P" >/dev/null || { echo "Source does not match. Nothing changed."; exit 1; }
patch -p1 < "$P" || exit 1
python3 tools/make_results.py app/src/main/assets/results || { echo "PNG drawing failed"; exit 1; }
rm -f app/src/main/java/com/vclwrnz/tongitstv/ui/*.orig tools/*.orig
echo "Done: 7.13. Commit and push (git add -A && git commit -m 'results 7.13' && git push)."
