#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.19: the main page tiles and their fan cards are pictures (one PNG per tile with all its text, one PNG per card with its
# shadow), and they now keep moving in LOW graphics too (tile hover and glow, floating and swaying cards), because moving a picture is
# cheap. The cards scattered over the band still stand still in low graphics. If a picture is missing, the old drawn tile is used and
# follows the graphics setting. Works from 7.16, from the earlier 7.17 tiles script, or from 7.18. Run from the project root:  sh apply-7_19.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
python3 -c "import PIL" 2>/dev/null || { echo "Installing Pillow..."; pkg install -y python python-pillow || exit 1; }
[ -f app/src/main/assets/cards/ace_spades.png ] || { echo "Card pictures (assets/cards) not found. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/u_a.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-11-29 11:51:26.307344503 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-11-29 11:51:26.308314961 +0000
@@ -90,6 +90,8 @@
     modifier: Modifier, card: Card,
 ) {
     val corner = RoundedCornerShape(12.dp)
+    // The card with its cast shadow and edge is one picture (assets/tiles/card_<rank>_<suit>.png); it only moves and tilts.
+    val sprite = rememberTileArt("card_${card.rank.name.lowercase()}_${card.suit.name.lowercase()}")
     Box(
         modifier.size(110.dp, 154.dp).graphicsLayer {
             val w = wave(clock.value, cycles, phase)
@@ -97,9 +99,16 @@
             rotationZ = baseRot + sway * w
         }
     ) {
-        Box(Modifier.offset(6.dp, 10.dp).size(110.dp, 154.dp).clip(corner).background(Color.Black.copy(alpha = 0.35f)))
-        Box(Modifier.offset(0.dp, 5.dp).size(110.dp, 154.dp).clip(corner).background(Color(0xFFCFC6AE)))
-        CardFace(card, 110f, false, false)
+        if (sprite != null) {
+            androidx.compose.foundation.Image(
+                sprite, null, at(0f, 0f, 120f, 168f),
+                contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = androidx.compose.ui.graphics.FilterQuality.Low,
+            )
+        } else {
+            Box(Modifier.offset(6.dp, 10.dp).size(110.dp, 154.dp).clip(corner).background(Color.Black.copy(alpha = 0.35f)))
+            Box(Modifier.offset(0.dp, 5.dp).size(110.dp, 154.dp).clip(corner).background(Color(0xFFCFC6AE)))
+            CardFace(card, 110f, false, false)
+        }
     }
 }
 
@@ -141,10 +150,16 @@
     val jokerFocus = remember { FocusRequester() }
     val settingsFocus = remember { FocusRequester() }
     val hintAlpha by animateFloatAsState(if (settingsOpen) 0f else 1f, tween(200), label = "hintAlpha")
-    // Low graphics: the clock never starts, so the floating cards, the fans and the tile glow stand still.
-    val clock: State<Float> = if (GameSettings.lowGraphics) remember { mutableStateOf(0f) } else rememberInfiniteTransition(label = "menu").animateFloat(
+    val liveClock: State<Float> = rememberInfiniteTransition(label = "menu").animateFloat(
         0f, 1f, infiniteRepeatable(tween(16000, easing = LinearEasing)), label = "clock",
     )
+    // Low graphics: this clock never starts, so the cards scattered over the band stand still.
+    val clock: State<Float> = if (GameSettings.lowGraphics) remember { mutableStateOf(0f) } else liveClock
+    // The tiles and their fan cards are pictures, so they move in low graphics too (moving a picture is cheap). Only if every picture is
+    // there; otherwise they are drawn by code and follow the graphics setting like before.
+    val picsReady = listOf("tile_classic", "tile_classic_f", "tile_joker", "tile_joker_f", "card_ace_spades", "card_king_hearts", "card_queen_clubs", "card_joker_spades", "card_joker_hearts")
+        .map { rememberTileArt(it) != null }.all { it }
+    val tileClock: State<Float> = if (picsReady) liveClock else clock
     LaunchedEffect(active) {
         if (active) {
             val target = when (focus) { 1 -> jokerFocus; 2 -> settingsFocus; else -> classicFocus }
@@ -167,13 +182,13 @@
             x = 230f, y = 345f, mode = GameMode.CLASSIC,
             tagline = "THE TRADITIONAL GAME",
             lines = listOf("52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"),
-            clock = clock, focusRequester = classicFocus, onPick = onPick,
+            clock = tileClock, focusRequester = classicFocus, onPick = onPick,
         ) {
             // A little fan of cards that sways and floats.
             val fan = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS), Card(Rank.QUEEN, Suit.CLUBS))
             fan.forEachIndexed { i, c ->
                 FloatCard(
-                    clock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
+                    tileClock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
                     modifier = Modifier.offset((95 + i * 70).dp, (22 + (if (i == 1) -8 else 4)).dp), card = c,
                 )
             }
@@ -182,12 +197,12 @@
             x = 1010f, y = 345f, mode = GameMode.JOKER_SAGA,
             tagline = "TWO JOKERS JOIN THE DECK",
             lines = listOf("54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"),
-            clock = clock, focusRequester = jokerFocus, onPick = onPick,
+            clock = tileClock, focusRequester = jokerFocus, onPick = onPick,
         ) {
             val jokers = listOf(Card(Rank.JOKER, Suit.SPADES), Card(Rank.JOKER, Suit.HEARTS))
             jokers.forEachIndexed { i, c ->
                 FloatCard(
-                    clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
+                    tileClock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
                     modifier = Modifier.offset((135 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp), card = c,
                 )
             }
@@ -249,6 +264,11 @@
     clock: State<Float>, focusRequester: FocusRequester?, onPick: (GameMode) -> Unit, art: @Composable () -> Unit,
 ) {
     var focused by remember { mutableStateOf(false) }
+    // The whole tile (slab, shadow, border and all its text) is a picture, one for the normal and one for the focused look
+    // (assets/tiles/tile_classic.png, tile_classic_f.png, tile_joker.png, tile_joker_f.png). The old drawn tile is only the fallback.
+    val tileName = if (mode == GameMode.CLASSIC) "tile_classic" else "tile_joker"
+    val pic = rememberTileArt(tileName)
+    val picFocus = rememberTileArt(tileName + "_f")
     val lift = animateFloatAsState(if (focused) 1f else 0f, tween(180, easing = FastOutSlowInEasing), label = "lift")
     val shape = RoundedCornerShape(22.dp)
     Box(
@@ -264,6 +284,21 @@
             at(-14f, -14f, 708f, 548f).graphicsLayer { alpha = lift.value * (0.14f + 0.20f * (0.5f + 0.5f * wave(clock.value, 4, 0f))) }
                 .clip(RoundedCornerShape(34.dp)).background(Gold)
         )
+        if (pic != null && picFocus != null) {
+            androidx.compose.foundation.Image(
+                if (focused) picFocus else pic, null, at(0f, 0f, 700f, 560f),
+                contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = androidx.compose.ui.graphics.FilterQuality.Low,
+            )
+            Box(at(0f, 20f, 680f, 200f)) { art() }   // the fan: pictures of cards that float and sway
+            Box(   // the tile's touch and focus area; everything you see is in the pictures
+                Modifier.size(680.dp, 520.dp).clip(shape)
+                    .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
+                    .onFocusChanged { focused = it.isFocused }
+                    .clickable { SoundFx.click(); onPick(mode) },
+            )
+            return@Box
+        }
+        // Fallback (a picture is missing): the tile drawn by code.
         // Cast shadow on the felt.
         Box(at(14f, 34f, 680f, 520f).graphicsLayer { alpha = 0.45f - 0.15f * lift.value }.clip(shape).background(Color.Black))
         // The slab's edge.
@@ -290,6 +325,22 @@
     }
 }
 
+private val tileArt = HashMap<String, androidx.compose.ui.graphics.ImageBitmap?>()
+
+/** A picture of the main page (assets/tiles/NAME.png), decoded once and kept; null if the file is missing. */
+@Composable
+private fun rememberTileArt(name: String): androidx.compose.ui.graphics.ImageBitmap? {
+    val ctx = LocalContext.current
+    return remember(name) {
+        var bmp = tileArt[name]
+        if (bmp == null) {
+            bmp = try { ctx.assets.open("tiles/$name.png").use { android.graphics.BitmapFactory.decodeStream(it) }?.asImageBitmap() } catch (_: Exception) { null }
+            if (bmp != null) tileArt[name] = bmp
+        }
+        bmp
+    }
+}
+
 /** The place each bet is played at, with its photo (app/src/main/assets/spots/<file>.jpg). */
 internal data class Spot(val country: String, val place: String, val file: String)
 
PATCH_EOF
cat > "$T/u_b.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-11-29 11:51:26.320122701 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-11-29 11:51:26.321114171 +0000
@@ -90,6 +90,8 @@
     modifier: Modifier, card: Card,
 ) {
     val corner = RoundedCornerShape(12.dp)
+    // The card with its cast shadow and edge is one picture (assets/tiles/card_<rank>_<suit>.png); it only moves and tilts.
+    val sprite = rememberTileArt("card_${card.rank.name.lowercase()}_${card.suit.name.lowercase()}")
     Box(
         modifier.size(110.dp, 154.dp).graphicsLayer {
             val w = wave(clock.value, cycles, phase)
@@ -97,9 +99,16 @@
             rotationZ = baseRot + sway * w
         }
     ) {
-        Box(Modifier.offset(6.dp, 10.dp).size(110.dp, 154.dp).clip(corner).background(Color.Black.copy(alpha = 0.35f)))
-        Box(Modifier.offset(0.dp, 5.dp).size(110.dp, 154.dp).clip(corner).background(Color(0xFFCFC6AE)))
-        CardFace(card, 110f, false, false)
+        if (sprite != null) {
+            androidx.compose.foundation.Image(
+                sprite, null, at(0f, 0f, 120f, 168f),
+                contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = androidx.compose.ui.graphics.FilterQuality.Low,
+            )
+        } else {
+            Box(Modifier.offset(6.dp, 10.dp).size(110.dp, 154.dp).clip(corner).background(Color.Black.copy(alpha = 0.35f)))
+            Box(Modifier.offset(0.dp, 5.dp).size(110.dp, 154.dp).clip(corner).background(Color(0xFFCFC6AE)))
+            CardFace(card, 110f, false, false)
+        }
     }
 }
 
@@ -141,10 +150,16 @@
     val jokerFocus = remember { FocusRequester() }
     val settingsFocus = remember { FocusRequester() }
     val hintAlpha by animateFloatAsState(if (settingsOpen) 0f else 1f, tween(200), label = "hintAlpha")
-    // Low graphics: the clock never starts, so the floating cards, the fans and the tile glow stand still.
-    val clock: State<Float> = if (GameSettings.lowGraphics) remember { mutableStateOf(0f) } else rememberInfiniteTransition(label = "menu").animateFloat(
+    val liveClock: State<Float> = rememberInfiniteTransition(label = "menu").animateFloat(
         0f, 1f, infiniteRepeatable(tween(16000, easing = LinearEasing)), label = "clock",
     )
+    // Low graphics: this clock never starts, so the cards scattered over the band stand still.
+    val clock: State<Float> = if (GameSettings.lowGraphics) remember { mutableStateOf(0f) } else liveClock
+    // The tiles and their fan cards are pictures, so they move in low graphics too (moving a picture is cheap). Only if every picture is
+    // there; otherwise they are drawn by code and follow the graphics setting like before.
+    val picsReady = listOf("tile_classic", "tile_classic_f", "tile_joker", "tile_joker_f", "card_ace_spades", "card_king_hearts", "card_queen_clubs", "card_joker_spades", "card_joker_hearts")
+        .map { rememberTileArt(it) != null }.all { it }
+    val tileClock: State<Float> = if (picsReady) liveClock else clock
     LaunchedEffect(active) {
         if (active) {
             val target = when (focus) { 1 -> jokerFocus; 2 -> settingsFocus; else -> classicFocus }
@@ -167,13 +182,13 @@
             x = 230f, y = 345f, mode = GameMode.CLASSIC,
             tagline = "THE TRADITIONAL GAME",
             lines = listOf("52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"),
-            clock = clock, focusRequester = classicFocus, onPick = onPick,
+            clock = tileClock, focusRequester = classicFocus, onPick = onPick,
         ) {
             // A little fan of cards that sways and floats.
             val fan = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS), Card(Rank.QUEEN, Suit.CLUBS))
             fan.forEachIndexed { i, c ->
                 FloatCard(
-                    clock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
+                    tileClock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
                     modifier = Modifier.offset((95 + i * 70).dp, (22 + (if (i == 1) -8 else 4)).dp), card = c,
                 )
             }
@@ -182,12 +197,12 @@
             x = 1010f, y = 345f, mode = GameMode.JOKER_SAGA,
             tagline = "TWO JOKERS JOIN THE DECK",
             lines = listOf("54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"),
-            clock = clock, focusRequester = jokerFocus, onPick = onPick,
+            clock = tileClock, focusRequester = jokerFocus, onPick = onPick,
         ) {
             val jokers = listOf(Card(Rank.JOKER, Suit.SPADES), Card(Rank.JOKER, Suit.HEARTS))
             jokers.forEachIndexed { i, c ->
                 FloatCard(
-                    clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
+                    tileClock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
                     modifier = Modifier.offset((135 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp), card = c,
                 )
             }
@@ -249,8 +264,11 @@
     clock: State<Float>, focusRequester: FocusRequester?, onPick: (GameMode) -> Unit, art: @Composable () -> Unit,
 ) {
     var focused by remember { mutableStateOf(false) }
-    // The tile's face with all its text is a picture (assets/tiles/classic.png, joker.png); the old drawn version is only the fallback.
-    val faceArt = rememberTileArt(if (mode == GameMode.CLASSIC) "classic" else "joker")
+    // The whole tile (slab, shadow, border and all its text) is a picture, one for the normal and one for the focused look
+    // (assets/tiles/tile_classic.png, tile_classic_f.png, tile_joker.png, tile_joker_f.png). The old drawn tile is only the fallback.
+    val tileName = if (mode == GameMode.CLASSIC) "tile_classic" else "tile_joker"
+    val pic = rememberTileArt(tileName)
+    val picFocus = rememberTileArt(tileName + "_f")
     val lift = animateFloatAsState(if (focused) 1f else 0f, tween(180, easing = FastOutSlowInEasing), label = "lift")
     val shape = RoundedCornerShape(22.dp)
     Box(
@@ -266,6 +284,21 @@
             at(-14f, -14f, 708f, 548f).graphicsLayer { alpha = lift.value * (0.14f + 0.20f * (0.5f + 0.5f * wave(clock.value, 4, 0f))) }
                 .clip(RoundedCornerShape(34.dp)).background(Gold)
         )
+        if (pic != null && picFocus != null) {
+            androidx.compose.foundation.Image(
+                if (focused) picFocus else pic, null, at(0f, 0f, 700f, 560f),
+                contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = androidx.compose.ui.graphics.FilterQuality.Low,
+            )
+            Box(at(0f, 20f, 680f, 200f)) { art() }   // the fan: pictures of cards that float and sway
+            Box(   // the tile's touch and focus area; everything you see is in the pictures
+                Modifier.size(680.dp, 520.dp).clip(shape)
+                    .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
+                    .onFocusChanged { focused = it.isFocused }
+                    .clickable { SoundFx.click(); onPick(mode) },
+            )
+            return@Box
+        }
+        // Fallback (a picture is missing): the tile drawn by code.
         // Cast shadow on the felt.
         Box(at(14f, 34f, 680f, 520f).graphicsLayer { alpha = 0.45f - 0.15f * lift.value }.clip(shape).background(Color.Black))
         // The slab's edge.
@@ -279,22 +312,14 @@
                 .onFocusChanged { focused = it.isFocused }
                 .clickable { SoundFx.click(); onPick(mode) },
         ) {
-            if (faceArt != null) {
-                androidx.compose.foundation.Image(
-                    faceArt, null, Modifier.size(680.dp, 520.dp),
-                    contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, filterQuality = androidx.compose.ui.graphics.FilterQuality.Low,
-                )
-                Box(at(0f, 20f, 680f, 200f)) { art() }
-            } else {
-                Box(Modifier.size(680.dp, 170.dp).background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.09f), Color.Transparent))))
-                Box(Modifier.size(680.dp, 520.dp).padding(14.dp).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(14.dp)))
-                Box(at(0f, 20f, 680f, 200f)) { art() }
-                Txt(mode.title, 64f, MenuGoldDk2, FontWeight.Black, spacing = 4f, center = true, modifier = at(3f, 253f, 680f))
-                Txt(mode.title, 64f, Gold, FontWeight.Black, spacing = 4f, center = true, modifier = at(0f, 250f, 680f))
-                Txt(tagline, 26f, Cream, FontWeight.Bold, spacing = 3f, center = true, modifier = at(0f, 336f, 680f))
-                lines.forEachIndexed { i, l ->
-                    Txt(l, 27f, Cream, FontWeight.Medium, center = true, modifier = at(30f, 398f + i * 44f, 620f))
-                }
+            Box(Modifier.size(680.dp, 170.dp).background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.09f), Color.Transparent))))
+            Box(Modifier.size(680.dp, 520.dp).padding(14.dp).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(14.dp)))
+            Box(at(0f, 20f, 680f, 200f)) { art() }
+            Txt(mode.title, 64f, MenuGoldDk2, FontWeight.Black, spacing = 4f, center = true, modifier = at(3f, 253f, 680f))
+            Txt(mode.title, 64f, Gold, FontWeight.Black, spacing = 4f, center = true, modifier = at(0f, 250f, 680f))
+            Txt(tagline, 26f, Cream, FontWeight.Bold, spacing = 3f, center = true, modifier = at(0f, 336f, 680f))
+            lines.forEachIndexed { i, l ->
+                Txt(l, 27f, Cream, FontWeight.Medium, center = true, modifier = at(30f, 398f + i * 44f, 620f))
             }
         }
     }
@@ -302,7 +327,7 @@
 
 private val tileArt = HashMap<String, androidx.compose.ui.graphics.ImageBitmap?>()
 
-/** A mode tile's picture (assets/tiles/NAME.png), decoded once and kept; null if the file is missing. */
+/** A picture of the main page (assets/tiles/NAME.png), decoded once and kept; null if the file is missing. */
 @Composable
 private fun rememberTileArt(name: String): androidx.compose.ui.graphics.ImageBitmap? {
     val ctx = LocalContext.current
PATCH_EOF
cat > "$T/u_c.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-11-29 11:51:26.329452055 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt	2026-11-29 11:51:26.330351808 +0000
@@ -150,10 +150,16 @@
     val jokerFocus = remember { FocusRequester() }
     val settingsFocus = remember { FocusRequester() }
     val hintAlpha by animateFloatAsState(if (settingsOpen) 0f else 1f, tween(200), label = "hintAlpha")
-    // Low graphics: the clock never starts, so the floating cards, the fans and the tile glow stand still.
-    val clock: State<Float> = if (GameSettings.lowGraphics) remember { mutableStateOf(0f) } else rememberInfiniteTransition(label = "menu").animateFloat(
+    val liveClock: State<Float> = rememberInfiniteTransition(label = "menu").animateFloat(
         0f, 1f, infiniteRepeatable(tween(16000, easing = LinearEasing)), label = "clock",
     )
+    // Low graphics: this clock never starts, so the cards scattered over the band stand still.
+    val clock: State<Float> = if (GameSettings.lowGraphics) remember { mutableStateOf(0f) } else liveClock
+    // The tiles and their fan cards are pictures, so they move in low graphics too (moving a picture is cheap). Only if every picture is
+    // there; otherwise they are drawn by code and follow the graphics setting like before.
+    val picsReady = listOf("tile_classic", "tile_classic_f", "tile_joker", "tile_joker_f", "card_ace_spades", "card_king_hearts", "card_queen_clubs", "card_joker_spades", "card_joker_hearts")
+        .map { rememberTileArt(it) != null }.all { it }
+    val tileClock: State<Float> = if (picsReady) liveClock else clock
     LaunchedEffect(active) {
         if (active) {
             val target = when (focus) { 1 -> jokerFocus; 2 -> settingsFocus; else -> classicFocus }
@@ -176,13 +182,13 @@
             x = 230f, y = 345f, mode = GameMode.CLASSIC,
             tagline = "THE TRADITIONAL GAME",
             lines = listOf("52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"),
-            clock = clock, focusRequester = classicFocus, onPick = onPick,
+            clock = tileClock, focusRequester = classicFocus, onPick = onPick,
         ) {
             // A little fan of cards that sways and floats.
             val fan = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS), Card(Rank.QUEEN, Suit.CLUBS))
             fan.forEachIndexed { i, c ->
                 FloatCard(
-                    clock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
+                    tileClock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
                     modifier = Modifier.offset((95 + i * 70).dp, (22 + (if (i == 1) -8 else 4)).dp), card = c,
                 )
             }
@@ -191,12 +197,12 @@
             x = 1010f, y = 345f, mode = GameMode.JOKER_SAGA,
             tagline = "TWO JOKERS JOIN THE DECK",
             lines = listOf("54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"),
-            clock = clock, focusRequester = jokerFocus, onPick = onPick,
+            clock = tileClock, focusRequester = jokerFocus, onPick = onPick,
         ) {
             val jokers = listOf(Card(Rank.JOKER, Suit.SPADES), Card(Rank.JOKER, Suit.HEARTS))
             jokers.forEachIndexed { i, c ->
                 FloatCard(
-                    clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
+                    tileClock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
                     modifier = Modifier.offset((135 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp), card = c,
                 )
             }
PATCH_EOF
P=""
for c in "$T/u_a.patch" "$T/u_b.patch" "$T/u_c.patch"; do
  if patch -p1 --dry-run < "$c" >/dev/null 2>&1; then P="$c"; break; fi
done
[ -n "$P" ] || { echo "MenuScreen.kt does not match 7.16, the earlier 7.17 or 7.18. Nothing changed."; exit 1; }
patch -p1 < "$P" || exit 1
mkdir -p tools
cat > tools/make_tiles.py <<'PY_EOF'
# Draws the pictures of the main page tiles: app/src/main/assets/tiles/
#   tile_classic.png, tile_joker.png (+ _f for the focused look): the whole slab with its shadow, edge, border and ALL its text
#   card_<rank>_<suit>.png: the floating cards of the fans, each with its cast shadow and edge
# The game moves these pictures (float, sway, lift) and does no text layout or shape drawing for them.
# Run from the project root:  python tools/make_tiles.py app/src/main/assets
import os, sys
from PIL import Image, ImageDraw, ImageFont, ImageChops
SS = 3
W, H = 680, 520            # the slab
CW, CH = 700, 560          # the picture: the slab plus its cast shadow
BG, GOLD, CREAM, DK, DK2 = (0x1A, 0x07, 0x10), (0xF2, 0xC1, 0x4E), (0xF6, 0xEB, 0xCB), (0x8A, 0x64, 0x18), (0x5A, 0x40, 0x0C)
STATIC = {900: ["Roboto-Black.ttf", "Roboto-Bold.ttf"], 700: ["Roboto-Bold.ttf"], 500: ["Roboto-Medium.ttf", "Roboto-Regular.ttf"]}
DIRS = ["/system/fonts", "/system/product/fonts", "/usr/share/fonts/truetype/dejavu"]
def font(px, weight):
    for n in STATIC[weight]:
        for d in DIRS:
            p = os.path.join(d, n)
            if os.path.exists(p): return ImageFont.truetype(p, int(px))
    for n in ("Roboto-Regular.ttf", "Roboto[wdth,wght].ttf", "RobotoStatic-Regular.ttf"):     # the system's variable Roboto
        for d in DIRS:
            p = os.path.join(d, n)
            if os.path.exists(p):
                f = ImageFont.truetype(p, int(px))
                try: f.set_variation_by_axes([weight])
                except Exception:
                    try: f.set_variation_by_axes([100, weight])
                    except Exception: pass
                return f
    p = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    return ImageFont.truetype(p, int(px)) if os.path.exists(p) else ImageFont.load_default(int(px))
ASC = 0.928   # Roboto ascent: where the baseline sits below the top of a text line

def mask(size, box, r):
    m = Image.new("L", (size[0]*SS, size[1]*SS), 0)
    ImageDraw.Draw(m).rounded_rectangle([round(v*SS) for v in box], round(r*SS), fill=255)
    return m
def solid(size, rgb, alpha, m):
    layer = Image.new("RGBA", (size[0]*SS, size[1]*SS), rgb + (255,))
    layer.putalpha(m.point(lambda v: v * alpha // 255))
    return layer

def tile(path, title, tagline, lines, focused):
    size = (CW, CH)
    img = Image.new("RGBA", (CW*SS, CH*SS), (0, 0, 0, 0))
    img = Image.alpha_composite(img, solid(size, (0, 0, 0), round(255 * (0.30 if focused else 0.45)), mask(size, (14, 34, 14+W, 34+H), 22)))   # cast shadow
    img = Image.alpha_composite(img, solid(size, DK if focused else DK2, 255, mask(size, (0, 16, W, 16+H), 22)))                              # the slab's edge
    face = mask(size, (0, 0, W, H), 22)
    img = Image.alpha_composite(img, solid(size, BG, 255, face))                                                                             # the face
    over = Image.new("RGBA", img.size, (0, 0, 0, 0)); o = ImageDraw.Draw(over)
    bw = 8 if focused else 4
    o.rounded_rectangle([0, 0, W*SS-1, H*SS-1], 22*SS, outline=(255, 255, 255, 255) if focused else GOLD + (255,), width=bw*SS)               # border, inside the shape
    o.rounded_rectangle([14*SS, 14*SS, (W-14)*SS, (H-14)*SS], 14*SS, outline=GOLD + (77,), width=2*SS)                                          # inner bevel
    img = Image.alpha_composite(img, over)
    gloss = Image.new("L", img.size, 0); g = ImageDraw.Draw(gloss)                                                                           # glossy top: white 9% fading out over 170 px
    for y in range(170*SS): g.line([(0, y), (W*SS, y)], fill=round(255 * 0.09 * (1 - y/(170*SS))))
    gl = Image.new("RGBA", img.size, (255, 255, 255, 255)); gl.putalpha(ImageChops.multiply(gloss, face))
    img = Image.alpha_composite(img, gl)
    d = ImageDraw.Draw(img)
    def text(t, top, px, weight, fill, spacing=0):
        f = font(px*SS, weight); widths = [d.textlength(c, font=f) for c in t]
        total = sum(widths) + spacing*SS*len(t)
        x = W/2*SS - total/2; y = (top + ASC*px)*SS
        for c, cw in zip(t, widths):
            d.text((x, y), c, font=f, fill=fill + (255,), anchor="ls"); x += cw + spacing*SS
    text(title, 253, 64, 900, DK2, 4); text(title, 250, 64, 900, GOLD, 4)
    text(tagline, 336, 26, 700, CREAM, 3)
    for i, l in enumerate(lines): text(l, 398 + i*44, 27, 500, CREAM)
    save(img.resize((CW, CH), Image.LANCZOS), path)

def sprite(path, face_png):
    size = (120, 168)
    img = Image.new("RGBA", (120*SS, 168*SS), (0, 0, 0, 0))
    img = Image.alpha_composite(img, solid(size, (0, 0, 0), round(255 * 0.35), mask(size, (6, 10, 116, 164), 12)))     # cast shadow
    img = Image.alpha_composite(img, solid(size, (0xCF, 0xC6, 0xAE), 255, mask(size, (0, 5, 110, 159), 12)))           # the card's edge
    img = Image.alpha_composite(img, solid(size, (0xFB, 0xF7, 0xEE), 255, mask(size, (0, 0, 110, 154), 9.9)))          # the card body
    card = Image.open(face_png).convert("RGBA").resize((110*SS, 154*SS), Image.LANCZOS)
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0)); layer.paste(card, (0, 0))
    img = Image.alpha_composite(img, layer)
    save(img.resize((120, 168), Image.LANCZOS), path)

def save(im, path):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    im.save(path, optimize=True); print("drew", path, os.path.getsize(path)//1024, "KB")

assets = sys.argv[1] if len(sys.argv) > 1 else "app/src/main/assets"
out = os.path.join(assets, "tiles")
TILES = [("classic", "CLASSIC", "THE TRADITIONAL GAME", ["52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"]),
         ("joker", "JOKER SAGA", "TWO JOKERS JOIN THE DECK", ["54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"])]
for name, title, tag, lines in TILES:
    tile(os.path.join(out, "tile_%s.png" % name), title, tag, lines, False)
    tile(os.path.join(out, "tile_%s_f.png" % name), title, tag, lines, True)
for c in ("ace_spades", "king_hearts", "queen_clubs", "joker_spades", "joker_hearts"):
    sprite(os.path.join(out, "card_%s.png" % c), os.path.join(assets, "cards", c + ".png"))
PY_EOF
python3 tools/make_tiles.py app/src/main/assets || { echo "PNG drawing failed"; exit 1; }
rm -f app/src/main/assets/tiles/classic.png app/src/main/assets/tiles/joker.png
sed -i 's/versionCode = 8[678]/versionCode = 89/; s/versionName = "7.1[678]"/versionName = "7.19"/' app/build.gradle.kts
rm -f app/src/main/java/com/vclwrnz/tongitstv/ui/*.orig
echo "Done: 7.19 (versionCode 89). Commit and push (git add -A && git commit -m 'tiles as png, move in low gfx 7.19' && git push)."
