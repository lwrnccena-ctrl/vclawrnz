#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.1: the LOW graphics setting now also turns off the table's weave texture (the red lanes, the opponents' bar and the green
# felt become plain colours and gradients), the part of the table that costs the most on a weak TV. HIGH looks exactly as before.
# Run from the project root:  sh apply-7_1.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-7_1.patch" <<'PATCH_EOF'
--- a71/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b71/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -560,6 +560,7 @@
     val mid by animateColorAsState(target.mid, tween(if (GameSettings.lowGraphics) 0 else 550), label = "bandMid")
     val bright by animateColorAsState(target.bright, tween(if (GameSettings.lowGraphics) 0 else 550), label = "bandBright")
     val density = LocalDensity.current.density
+    val weave = !GameSettings.lowGraphics   // LOW graphics: no weave texture anywhere on the table (plain flat colours and gradients)
     // On a screen wider than 16:9 the design is letterboxed. These panels continue each band past both sides of the
     // 1920-wide design, so the bars take the same colours: nothing is stretched or cropped, and on 16:9 they sit off-screen.
     // Popups hide them, so the bars go black behind a popup, as before.
@@ -588,7 +589,7 @@
     }
     @Composable
     fun bandLowerWeave(x: Float, w: Float) {   // the weave over the part of the band the felt will cover
-        Box(at(x, 590f, w, 385f).graphicsLayer { alpha = 1f - ease(seg(t(), 0f, 0.5f)) }.background(WeaveTexture))
+        if (weave) Box(at(x, 590f, w, 385f).graphicsLayer { alpha = 1f - ease(seg(t(), 0f, 0.5f)) }.background(WeaveTexture))
     }
     val live = s.result == null
     val g1 by animateFloatAsState(if (live && s.turn == 1) 1f else 0f, label = "g1")
@@ -601,21 +602,27 @@
     // Opponents' bar.
     sides(0f, 230f, SolidColor(Color(0xFF14080D)))
     Panel(0f, 0f, 1920f, 230f, SolidColor(Color(0xFF14080D)))
-    sides(0f, 230f, WeaveTexture, 0.6f)
-    Panel(0f, 0f, 1920f, 230f, WeaveTexture, a = 0.6f)
+    if (weave) {
+        sides(0f, 230f, WeaveTexture, 0.6f)
+        Panel(0f, 0f, 1920f, 230f, WeaveTexture, a = 0.6f)
+    }
     // The whole middle area (meld lanes + deck lane) is one vertical gradient: dark red -> bright red -> dark red.
     if (!overlay) { band(-side, side); band(1920f, side) }
     band(0f, 1920f)
-    sides(230f, 360f, WeaveTexture, 0.8f)
-    Panel(0f, 230f, 1920f, 360f, WeaveTexture, a = 0.8f)
+    if (weave) {
+        sides(230f, 360f, WeaveTexture, 0.8f)
+        Panel(0f, 230f, 1920f, 360f, WeaveTexture, a = 0.8f)
+    }
     if (!overlay) { bandLowerWeave(-side, side); bandLowerWeave(1920f, side) }
     bandLowerWeave(0f, 1920f)
     // The green table: it rises from behind your bar when PLAY is pressed.
     Box(Modifier.fillMaxSize().graphicsLayer { translationY = (1f - ease(seg(t(), 0f, 0.5f))) * 400f * density }) {
         sides(590f, 385f, feltBrush)
         Panel(0f, 590f, 1920f, 385f, feltBrush)
-        sides(590f, 385f, WeaveTexture)
-        Panel(0f, 590f, 1920f, 385f, WeaveTexture)
+        if (weave) {
+            sides(590f, 385f, WeaveTexture)
+            Panel(0f, 590f, 1920f, 385f, WeaveTexture)
+        }
         StitchEdge()
         sides(588f, 4f, SolidColor(edge))
         Panel(0f, 588f, 1920f, 4f, SolidColor(edge))
PATCH_EOF
patch -p1 < "$T/ui-7_1.patch" || { echo "Patch failed. Is this the 6.8 / 6.9 / 7.0 project?"; rm -f "$T/ui-7_1.patch"; exit 1; }
rm -f "$T/ui-7_1.patch"
find app -name "*.orig" -delete 2>/dev/null
S=app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
sed -i 's|"Low: still menu and lighter shadows, smoother on a slow TV"|"Low: plain table, still menu, lighter shadows. Smoother on a slow TV"|' "$S"
sed -i 's/versionCode = [0-9]*/versionCode = 71/; s/versionName = "[0-9.]*"/versionName = "7.1"/' app/build.gradle.kts
grep -q "LOW also removes" README.md 2>/dev/null || cat >> README.md <<'RM'

## Graphics LOW
- Settings, Graphics: LOW also removes the weave texture from the table (opponents' bar, red lanes, green felt become plain colours and gradients), on top of lighter shadows and a still menu. HIGH is unchanged. (LOW also removes the texture.)
RM
echo "Done: 7.1 applied. Commit and push to build:  git add -A && git commit -m 'low graphics: no table texture' && git push"
