#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.21: the Time Trial tile is all pictures. The labels BEST STREAK / FASTEST WIN are in the tile PNG, and the two record
# numbers are drawn from digit pictures (assets/tiles/num_0..9.png, num_dash.png, num_s.png) instead of text. Works from 7.20.
# Run from the project root:  sh apply-7_21.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
python3 -c "import PIL" 2>/dev/null || { echo "Installing Pillow..."; pkg install -y python python-pillow || exit 1; }
J=app/src/main/java/com/vclwrnz/tongitstv
grep -q "TIME_TRIAL" "$J/game/Models.kt" || { echo "Apply 7.20 (Time Trial) first. Nothing changed."; exit 1; }
grep -q "NumPics" "$J/ui/MenuScreen.kt" && { echo "7.21 is already applied. Nothing changed."; exit 0; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/n_src.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
@@ -143,7 +143,7 @@
 @Composable
 internal fun ModePicker(
     active: Boolean, slide: () -> Float, focus: Int, settingsOpen: Boolean, onSettings: () -> Unit, onPick: (GameMode) -> Unit,
-    coins: Int = 0, onSwap: () -> Unit = {}, trialRecord: String = "",
+    coins: Int = 0, onSwap: () -> Unit = {}, trialBest: Int = 0, trialFastest: Int = 0,
 ) {
     val density = LocalDensity.current.density
     val classicFocus = remember { FocusRequester() }
@@ -212,7 +212,7 @@
             x = 1224f, y = 345f, mode = GameMode.TIME_TRIAL, scale = 0.8f,
             tagline = "BEAT THE CLOCK",
             lines = listOf("15 sec a turn, the clock shrinks"),
-            extra = trialRecord,
+            streak = trialBest, fastest = trialFastest,
             clock = tileClock, focusRequester = timeFocus, onPick = onPick,
         ) {
             // The stopwatch is in the picture; two cards float beside it.
@@ -279,7 +279,7 @@
 private fun ModeCard(
     x: Float, y: Float, mode: GameMode, tagline: String, lines: List<String>,
     clock: State<Float>, focusRequester: FocusRequester?, onPick: (GameMode) -> Unit,
-    scale: Float = 1f, extra: String? = null, art: @Composable () -> Unit,
+    scale: Float = 1f, streak: Int = -1, fastest: Int = -1, art: @Composable () -> Unit,
 ) {
     var focused by remember { mutableStateOf(false) }
     // The whole tile (slab, shadow, border and all its text) is a picture, one for the normal and one for the focused look
@@ -308,7 +308,10 @@
                 contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = androidx.compose.ui.graphics.FilterQuality.Low,
             )
             Box(at(0f, 20f, 680f, 200f)) { art() }   // the fan: pictures of cards that float and sway
-            if (extra != null) Txt(extra, 27f, Gold, FontWeight.Black, center = true, modifier = at(30f, 442f, 620f))   // the records (Time Trial)
+            if (streak >= 0) {   // Time Trial: the two record numbers are digit pictures placed after the labels that are in the tile picture
+                NumPics(streak.toString(), 312f, 438f)
+                NumPics(if (fastest > 0) "${fastest}s" else "-", 557f, 438f)
+            }
             Box(   // the tile's touch and focus area; everything you see is in the pictures
                 Modifier.size(680.dp, 520.dp).clip(shape)
                     .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
@@ -340,13 +343,30 @@
             lines.forEachIndexed { i, l ->
                 Txt(l, 27f, Cream, FontWeight.Medium, center = true, modifier = at(30f, 398f + i * 44f, 620f))
             }
-            if (extra != null) Txt(extra, 27f, Gold, FontWeight.Black, center = true, modifier = at(30f, 442f, 620f))
+            if (streak >= 0) Txt("BEST STREAK $streak  ·  FASTEST WIN " + (if (fastest > 0) "${fastest}s" else "-"), 27f, Gold, FontWeight.Black, center = true, modifier = at(30f, 442f, 620f))
         }
     }
 }
 
 private val tileArt = HashMap<String, androidx.compose.ui.graphics.ImageBitmap?>()
 
+/** A number written with pictures (assets/tiles/num_0..9.png, num_dash.png, num_s.png), each 18 x 34, starting at (x, y) of the tile. */
+@Composable
+private fun NumPics(text: String, x: Float, y: Float) {
+    val ctx = LocalContext.current
+    text.forEachIndexed { i, ch ->
+        val name = when (ch) { '-' -> "num_dash"; 's' -> "num_s"; else -> "num_$ch" }
+        val pic = tileArt[name] ?: try { ctx.assets.open("tiles/$name.png").use { android.graphics.BitmapFactory.decodeStream(it) }?.asImageBitmap() } catch (_: Exception) { null }
+        if (pic != null) {
+            tileArt[name] = pic
+            androidx.compose.foundation.Image(
+                pic, null, at(x + i * 18f, y, 18f, 34f),
+                contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = androidx.compose.ui.graphics.FilterQuality.Low,
+            )
+        } else Txt(ch.toString(), 24f, Gold, FontWeight.Black, center = true, modifier = at(x + i * 18f, y, 18f))
+    }
+}
+
 /** A picture of the main page (assets/tiles/NAME.png), decoded once and kept; null if the file is missing. */
 @Composable
 private fun rememberTileArt(name: String): androidx.compose.ui.graphics.ImageBitmap? {
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -230,7 +230,7 @@
                 active = atMenu && !settingsOpen, slide = slideV, focus = menuFocus, settingsOpen = settingsOpen,
                 onSettings = { menuFocus = 3; settingsOpen = true },
                 onPick = { menuFocus = when (it) { GameMode.JOKER_SAGA -> 1; GameMode.TIME_TRIAL -> 2; else -> 0 }; vm.choosePending(it) },
-                coins = vm.coins, onSwap = { vm.swapCoin() }, trialRecord = vm.trialRecordText(),
+                coins = vm.coins, onSwap = { vm.swapCoin() }, trialBest = vm.state.bestStreak, trialFastest = vm.state.fastestWin,
             )
             if (showSelection) BetSelection(
                 chosen = chosen, balance = vm.balance(), active = betting, t = t, slide = slideV,
PATCH_EOF
cat > "$T/n_tiles.patch" <<'PATCH_EOF'
--- a/tools/make_tiles.py
+++ b/tools/make_tiles.py
@@ -68,6 +68,20 @@
     if deco: deco(img)
     save(img.resize((CW, CH), Image.LANCZOS), path)
 
+def records_labels(img):
+    # Time Trial tile: the two labels of the records line; the numbers are the pictures num_*.png placed by the game after them
+    d = ImageDraw.Draw(img); f = font(24*SS, 700)
+    for label, right in (("BEST STREAK", 300), ("FASTEST WIN", 545)):
+        d.text((right*SS - d.textlength(label, font=f), (442 + ASC*24)*SS), label, font=f, fill=CREAM + (255,), anchor="ls")
+
+def time_deco(img):
+    stopwatch(img); records_labels(img)
+
+def numeral(path, ch):
+    img = Image.new("RGBA", (18*SS, 34*SS), (0, 0, 0, 0)); d = ImageDraw.Draw(img)
+    d.text((9*SS, 26*SS), ch, font=font(24*SS, 900), fill=GOLD + (255,), anchor="ms")
+    save(img.resize((18, 34), Image.LANCZOS), path)
+
 def stopwatch(img):
     # Time Trial tile: a gold stopwatch on the left of the slab (the floating cards sit on its right)
     d = ImageDraw.Draw(img)
@@ -106,9 +120,11 @@
 out = os.path.join(assets, "tiles")
 TILES = [("classic", "CLASSIC", "THE TRADITIONAL GAME", ["52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"], None),
          ("joker", "JOKER SAGA", "TWO JOKERS JOIN THE DECK", ["54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"], None),
-         ("time", "TIME TRIAL", "BEAT THE CLOCK", ["15 sec a turn, the clock shrinks"], stopwatch)]   # its records line is drawn by the game under this text
+         ("time", "TIME TRIAL", "BEAT THE CLOCK", ["15 sec a turn, the clock shrinks"], time_deco)]   # records line: labels here, numbers are num_*.png
 for name, title, tag, lines, deco in TILES:
     tile(os.path.join(out, "tile_%s.png" % name), title, tag, lines, False, deco)
     tile(os.path.join(out, "tile_%s_f.png" % name), title, tag, lines, True, deco)
 for c in ("ace_spades", "king_hearts", "queen_clubs", "joker_spades", "joker_hearts"):
     sprite(os.path.join(out, "card_%s.png" % c), os.path.join(assets, "cards", c + ".png"))
+for name, ch in [(str(i), str(i)) for i in range(10)] + [("dash", "-"), ("s", "s")]:
+    numeral(os.path.join(out, "num_%s.png" % name), ch)
PATCH_EOF
patch -p1 --dry-run < "$T/n_src.patch" >/dev/null 2>&1 && patch -p1 --dry-run < "$T/n_tiles.patch" >/dev/null 2>&1 || { echo "Files do not match 7.20. Nothing changed."; exit 1; }
patch -p1 < "$T/n_src.patch" || exit 1
patch -p1 < "$T/n_tiles.patch" || exit 1
python3 tools/make_tiles.py app/src/main/assets || { echo "PNG drawing failed"; exit 1; }
sed -i 's/versionCode = 90/versionCode = 91/; s/versionName = "7.20"/versionName = "7.21"/' app/build.gradle.kts
find . -name '*.orig' -o -name '*.rej' | grep -v '/\.git/' | xargs rm -f 2>/dev/null
echo "Done: 7.21 (versionCode 91). Commit and push (git add -A && git commit -m 'time trial tile all png 7.21' && git push)."
