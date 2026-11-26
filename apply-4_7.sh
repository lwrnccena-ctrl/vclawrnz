#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 4.6 -> 4.7: Hitter's Pot and hit streak reset when you quit the game room.
# Run from the project root:  sh apply-4_7.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
P="${PREFIX:-/data/data/com.termux/files/usr}/tmp/pot-4_7.patch"
cat > "$P" <<'PATCH_EOF'

--- a/app/build.gradle.kts	2026-11-26 02:03:51.367424473 +0000
+++ b/app/build.gradle.kts	2026-11-26 02:03:51.418423480 +0000
@@ -12,8 +12,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 46
-        versionName = "4.6"
+        versionCode = 47
+        versionName = "4.7"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV

--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt	2026-11-26 02:03:51.372196081 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt	2026-11-26 02:03:51.418081577 +0000
@@ -630,6 +630,11 @@
             prefs.edit().putInt("bank", state.chips).apply()
         }
         state.anteHeld = false
+        // Leaving the game room: the Hitter's Pot and the hit streak start over next time.
+        if (mode != null) {
+            state.potCarry = 0; state.hitter = -1; state.hits = 0
+            prefs.edit().putInt(key("pot_carry"), 0).putInt(key("hitter"), -1).putInt(key("hits"), 0).apply()
+        }
         state.challenge?.complete(false)
         state.coverStake = 0
         pendingMode = null
PATCH_EOF
patch -p1 --dry-run < "$P" >/dev/null || { echo "Patch does not fit this code. Nothing changed."; exit 1; }
patch -p1 < "$P" && echo "Done: version 4.7 (code 47), pot resets on quit."
