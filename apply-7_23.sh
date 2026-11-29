#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.23: the Classic and Joker Saga card fans are centred on their tiles, and the balance / coin numbers shrink to fit
# their pill instead of dropping a digit to a second line. Works from 7.22.
# Run from the project root:  sh apply-7_23.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
grep -q 'versionName = "7.23"' app/build.gradle.kts && { echo "7.23 is already applied. Nothing changed."; exit 0; }
grep -q 'versionName = "7.22"' app/build.gradle.kts || { echo "Apply 7.22 first. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/fan.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/MenuScreen.kt
@@ -190,7 +190,7 @@
             fan.forEachIndexed { i, c ->
                 FloatCard(
                     tileClock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
-                    modifier = Modifier.offset((95 + i * 70).dp, (22 + (if (i == 1) -8 else 4)).dp), card = c,
+                    modifier = Modifier.offset((225 + i * 70).dp, (22 + (if (i == 1) -8 else 4)).dp), card = c,
                 )
             }
         }
@@ -204,7 +204,7 @@
             jokers.forEachIndexed { i, c ->
                 FloatCard(
                     tileClock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
-                    modifier = Modifier.offset((135 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp), card = c,
+                    modifier = Modifier.offset((240 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp), card = c,
                 )
             }
         }
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -398,6 +398,18 @@
     )
 }
 
+/** One-line text that shrinks until it fits the room it is given (a big balance in its pill), instead of wrapping to a second line. */
+@Composable
+internal fun FitTxt(text: String, size: Float, color: Color = Cream, weight: FontWeight = FontWeight.Bold, modifier: Modifier = Modifier) {
+    var sz by remember(text, size) { mutableStateOf(size) }
+    BasicText(
+        text, modifier,
+        style = TextStyle(color = color, fontSize = sz.sp, fontWeight = weight),
+        maxLines = 1, softWrap = false,
+        onTextLayout = { if (it.didOverflowWidth && sz > 12f) sz = (sz * 0.92f).coerceAtLeast(12f) },
+    )
+}
+
 @Composable
 private fun Panel(x: Float, y: Float, w: Float, h: Float, brush: Brush, border: Color? = null, a: Float = 1f) {
     Box(
@@ -1020,7 +1032,7 @@
     ) {
         ChipIcon(38.dp)
         Spacer(Modifier.width(12.dp))
-        Txt(fmt(if (betting) vm.balance() else s.chips), 42f, Gold, FontWeight.Black)
+        FitTxt(fmt(if (betting) vm.balance() else s.chips), 42f, Gold, FontWeight.Black)
     }
     // Your coins (a rare currency: 1 coin swaps for 100,000 chips on the main page), in a pill beside the balance.
     Row(
@@ -1030,7 +1042,7 @@
     ) {
         CoinIcon(52.dp)
         Spacer(Modifier.width(12.dp))
-        Txt(fmt(vm.coins), 42f, Gold, FontWeight.Black)
+        FitTxt(fmt(vm.coins), 42f, Gold, FontWeight.Black)
     }
     // The number-key buttons come in last.
     Box(Modifier.fillMaxSize().graphicsLayer { alpha = seg(t(), 0.7f, 0.9f) }) {
PATCH_EOF
patch -p1 --dry-run < "$T/fan.patch" >/dev/null 2>&1 || { echo "Files do not match 7.22. Nothing changed."; exit 1; }
patch -p1 < "$T/fan.patch" || exit 1
sed -i 's/versionCode = 92/versionCode = 93/; s/versionName = "7.22"/versionName = "7.23"/' app/build.gradle.kts
find . -name '*.orig' -o -name '*.rej' | grep -v '/\.git/' | xargs rm -f 2>/dev/null
echo "Done: 7.23 (versionCode 93). Commit and push (git add -A && git commit -m 'centre card fans, balance shrinks to fit 7.23' && git push)."
