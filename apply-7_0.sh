#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.0: new INTERACTION switch in Settings (first row). On: the opponents react during play (short lines in a bubble, and out
# loud if Speech is on). Off: they stay quiet. SPEECH is now the second row. The rows are spaced a little closer so all of them fit.
# Run from the project root:  sh apply-7_0.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/ui-7_0.patch" <<'PATCH_EOF'
--- a70/app/src/main/java/com/vclwrnz/tongitstv/game/GameSettings.kt
+++ b70/app/src/main/java/com/vclwrnz/tongitstv/game/GameSettings.kt
@@ -16,6 +16,9 @@
     /** On: you can't discard a card that fits a meld on the table (it has to be sapawed). Off: you can. */
     var mandatorySapaw by mutableStateOf(true)
         private set
+    /** On: the opponents react during play (short lines in a bubble, and out loud if Speech is on). Off: they stay quiet. */
+    var interaction by mutableStateOf(true)
+        private set
     /** On: every ace you keep is paid by each opponent. */
     var aceBonus by mutableStateOf(true)
         private set
@@ -34,6 +37,7 @@
     fun load(ctx: Context) {
         val p = ctx.getSharedPreferences("tongits", Context.MODE_PRIVATE)
         prefs = p
+        interaction = p.getBoolean("set_interaction", true)
         mandatorySapaw = p.getBoolean("set_sapaw", true)
         aceBonus = p.getBoolean("set_ace", true)
         kingBonus = p.getBoolean("set_king", true)
@@ -41,6 +45,7 @@
         graphics = if (p.getBoolean("set_low_gfx", false)) GraphicsLevel.LOW else GraphicsLevel.HIGH
     }
 
+    fun updateInteraction(v: Boolean) { interaction = v; prefs?.edit()?.putBoolean("set_interaction", v)?.apply() }
     fun updateMandatorySapaw(v: Boolean) { mandatorySapaw = v; prefs?.edit()?.putBoolean("set_sapaw", v)?.apply() }
     fun updateAceBonus(v: Boolean) { aceBonus = v; prefs?.edit()?.putBoolean("set_ace", v)?.apply() }
     fun updateKingBonus(v: Boolean) { kingBonus = v; prefs?.edit()?.putBoolean("set_king", v)?.apply() }
--- a70/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
+++ b70/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
@@ -57,19 +57,26 @@
     val shape = RoundedCornerShape(26.dp)
     // The TV build has no Google account row (no cloud save there), so its panel is the shorter one.
     val tv = BuildConfig.IS_TV
-    val panelH = if (tv) 778f else 886f
+    val panelH = if (tv) 834f else 934f
     Box(
         Modifier.fillMaxSize().graphicsLayer { alpha = fade }
             .background(Color(0xB0080206))
             .pointerInput(Unit) { detectTapGestures { } }   // taps don't reach the main page behind
     ) {
-        Box(at(310f, if (tv) 150f else 98f, 1300f, panelH)) {
+        Box(at(310f, if (tv) 105f else 60f, 1300f, panelH)) {
             Box(at(0f, 16f, 1300f, panelH).clip(shape).background(PanelEdge))
             Box(Modifier.size(1300.dp, panelH.dp).clip(shape).background(PanelBg).border(4.dp, Gold, shape)) {
                 Box(at(14f, 14f, 1272f, panelH - 28f).border(2.dp, Gold.copy(alpha = 0.3f), RoundedCornerShape(16.dp)))
                 Txt("SETTINGS", 54f, Gold, FontWeight.Black, spacing = 8f, center = true, modifier = at(0f, 24f, 1300f))
                 SettingRow(
-                    "Speech", "Opponents speak their lines out loud", speechOn, at(60f, 112f, 1180f, 94f), first,
+                    "Interaction", "Opponents react during play with short lines and reactions", GameSettings.interaction,
+                    at(60f, 112f, 1180f, 94f), first,
+                ) {
+                    GameSettings.updateInteraction(!GameSettings.interaction)
+                    if (!GameSettings.interaction) Speech.stop()
+                }
+                SettingRow(
+                    "Speech", "Opponents speak their lines out loud (needs Interaction on)", speechOn, at(60f, 212f, 1180f, 94f), null,
                 ) {
                     speechOn = !speechOn
                     Speech.enabled = speechOn
@@ -78,23 +85,23 @@
                 }
                 SettingRow(
                     "Mandatory sapaw", "A card that fits a meld on the table can't be discarded", GameSettings.mandatorySapaw,
-                    at(60f, 220f, 1180f, 94f), null,
+                    at(60f, 312f, 1180f, 94f), null,
                 ) { GameSettings.updateMandatorySapaw(!GameSettings.mandatorySapaw) }
                 SettingRow(
                     "Value of ace", "Each ace you keep is paid by every opponent (a tenth of the stake)", GameSettings.aceBonus,
-                    at(60f, 328f, 1180f, 94f), null,
+                    at(60f, 412f, 1180f, 94f), null,
                 ) { GameSettings.updateAceBonus(!GameSettings.aceBonus) }
                 SettingRow(
                     "Value of king", "Each king you keep is paid by every opponent (a twentieth of the stake)", GameSettings.kingBonus,
-                    at(60f, 436f, 1180f, 94f), null,
+                    at(60f, 512f, 1180f, 94f), null,
                 ) { GameSettings.updateKingBonus(!GameSettings.kingBonus) }
                 SettingRow(
                     "Value of 4 of a kind", "Four of a kind kept in hand is paid by every opponent (the stake)", GameSettings.quadBonus,
-                    at(60f, 544f, 1180f, 94f), null,
+                    at(60f, 612f, 1180f, 94f), null,
                 ) { GameSettings.updateQuadBonus(!GameSettings.quadBonus) }
                 SettingRow(
                     "Graphics", "Low: still menu and lighter shadows, smoother on a slow TV",
-                    !GameSettings.lowGraphics, at(60f, 652f, 1180f, 94f), null, pillText = if (GameSettings.lowGraphics) "LOW" else "HIGH",
+                    !GameSettings.lowGraphics, at(60f, 712f, 1180f, 94f), null, pillText = if (GameSettings.lowGraphics) "LOW" else "HIGH",
                 ) { GameSettings.updateGraphics(if (GameSettings.lowGraphics) GraphicsLevel.HIGH else GraphicsLevel.LOW) }
                 if (!tv) SettingRow(
                     "Google account",
@@ -103,7 +110,7 @@
                         CloudSave.signedIn -> "Saving to ${CloudSave.account ?: "your Google account"}: loads when you sign in"
                         else -> "Sign in to save your progress and load it on any device"
                     },
-                    CloudSave.signedIn, at(60f, 760f, 1180f, 94f), null, pillText = if (CloudSave.signedIn) "LINKED" else "SIGN IN",
+                    CloudSave.signedIn, at(60f, 812f, 1180f, 94f), null, pillText = if (CloudSave.signedIn) "LINKED" else "SIGN IN",
                 ) { CloudSave.signIn() }
             }
         }
--- a70/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
+++ b70/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt
@@ -171,7 +171,7 @@
     val chat = mutableStateMapOf<Int, Pair<String, Int>>()   // speech bubbles: seat -> (text, id)
     private var chatId = 0
     fun say(p: Int, k: Say) {
-        if (p == human) return
+        if (p == human || !GameSettings.interaction) return
         val line = cast[p].line(k)
         chat[p] = line to chatId++
         Speech.speak(cast[p].name, line)   // the same line, out loud, in Tagalog or English
PATCH_EOF
patch -p1 < "$T/ui-7_0.patch" || { echo "Patch failed. Is this the 6.8 or 6.9 project?"; rm -f "$T/ui-7_0.patch"; exit 1; }
rm -f "$T/ui-7_0.patch"
find app -name "*.orig" -delete 2>/dev/null
sed -i 's/versionCode = [0-9]*/versionCode = 70/; s/versionName = "[0-9.]*"/versionName = "7.0"/' app/build.gradle.kts
grep -q "Interaction switch" README.md 2>/dev/null || cat >> README.md <<'RM'

## Interaction switch
- Settings, first row: Interaction on = the opponents react during play (bubble lines, and out loud if Speech is on); off = they stay quiet. Speech is the second row. Both are saved between launches.
RM
echo "Done: 7.0 applied. Commit and push to build:  git add -A && git commit -m 'interaction switch' && git push"
