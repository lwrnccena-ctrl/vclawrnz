#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 5.3 fix: renames the settings save functions (they clashed with Kotlin's own setters and broke the build).
# Run from the project root:  sh apply-5_3fix.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/src/main/java/com/vclwrnz/tongitstv/game/GameSettings.kt ] || { echo "Run this from the project root, after apply-5_3.sh."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/fix-5_3.patch" <<'PATCH_EOF'
--- a54/app/src/main/java/com/vclwrnz/tongitstv/game/GameSettings.kt
+++ b54/app/src/main/java/com/vclwrnz/tongitstv/game/GameSettings.kt
@@ -32,8 +32,8 @@
         quadBonus = p.getBoolean("set_quad", true)
     }
 
-    fun setMandatorySapaw(v: Boolean) { mandatorySapaw = v; prefs?.edit()?.putBoolean("set_sapaw", v)?.apply() }
-    fun setAceBonus(v: Boolean) { aceBonus = v; prefs?.edit()?.putBoolean("set_ace", v)?.apply() }
-    fun setKingBonus(v: Boolean) { kingBonus = v; prefs?.edit()?.putBoolean("set_king", v)?.apply() }
-    fun setQuadBonus(v: Boolean) { quadBonus = v; prefs?.edit()?.putBoolean("set_quad", v)?.apply() }
+    fun updateMandatorySapaw(v: Boolean) { mandatorySapaw = v; prefs?.edit()?.putBoolean("set_sapaw", v)?.apply() }
+    fun updateAceBonus(v: Boolean) { aceBonus = v; prefs?.edit()?.putBoolean("set_ace", v)?.apply() }
+    fun updateKingBonus(v: Boolean) { kingBonus = v; prefs?.edit()?.putBoolean("set_king", v)?.apply() }
+    fun updateQuadBonus(v: Boolean) { quadBonus = v; prefs?.edit()?.putBoolean("set_quad", v)?.apply() }
 }
--- a54/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
+++ b54/app/src/main/java/com/vclwrnz/tongitstv/ui/SettingsScreen.kt
@@ -73,19 +73,19 @@
                 SettingRow(
                     "Mandatory sapaw", "A card that fits a meld on the table can't be discarded", GameSettings.mandatorySapaw,
                     at(60f, 220f, 1180f, 94f), null,
-                ) { GameSettings.setMandatorySapaw(!GameSettings.mandatorySapaw) }
+                ) { GameSettings.updateMandatorySapaw(!GameSettings.mandatorySapaw) }
                 SettingRow(
                     "Value of ace", "Each ace you keep is paid by every opponent (a tenth of the stake)", GameSettings.aceBonus,
                     at(60f, 328f, 1180f, 94f), null,
-                ) { GameSettings.setAceBonus(!GameSettings.aceBonus) }
+                ) { GameSettings.updateAceBonus(!GameSettings.aceBonus) }
                 SettingRow(
                     "Value of king", "Each king you keep is paid by every opponent (a twentieth of the stake)", GameSettings.kingBonus,
                     at(60f, 436f, 1180f, 94f), null,
-                ) { GameSettings.setKingBonus(!GameSettings.kingBonus) }
+                ) { GameSettings.updateKingBonus(!GameSettings.kingBonus) }
                 SettingRow(
                     "Value of 4 of a kind", "Four of a kind kept in hand is paid by every opponent (the stake)", GameSettings.quadBonus,
                     at(60f, 544f, 1180f, 94f), null,
-                ) { GameSettings.setQuadBonus(!GameSettings.quadBonus) }
+                ) { GameSettings.updateQuadBonus(!GameSettings.quadBonus) }
             }
         }
         Box(at(1000f, 1020f, 830f, 40f), contentAlignment = Alignment.CenterEnd) {
PATCH_EOF
patch -p1 < "$T/fix-5_3.patch" || { echo "Patch failed."; exit 1; }
rm -f "$T/fix-5_3.patch"
echo "Done. Commit and push to build."
