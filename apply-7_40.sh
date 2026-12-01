#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.40: the CONNECTING TO SERVER overlay now stays on screen for at least about a second after PLAY ONLINE is pressed,
# so it can be seen even when the server answers instantly. Works from 7.39.
# Run from the project root:  sh apply-7_40.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
grep -q 'versionName = "7.40"' app/build.gradle.kts && { echo "7.40 is already applied. Nothing changed."; exit 0; }
grep -q 'versionName = "7.39"' app/build.gradle.kts || { echo "Apply 7.39 first. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/overlay.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
+++ b/app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt
@@ -158,7 +158,7 @@
         var waited = 0
         while (connecting) {
             val l = Online.link
-            if (l != null && l.ready) { connecting = false; homeFocus = 1; menuSub = 2; menuPage = 2; return@LaunchedEffect }
+            if (l != null && l.ready && waited >= 1200) { connecting = false; homeFocus = 1; menuSub = 2; menuPage = 2; return@LaunchedEffect }
             if (l == null || l.error != null || waited >= 15000) {
                 val why = l?.error ?: "Can't reach the server"
                 Online.cancel(); connecting = false
PATCH_EOF
patch -p1 --dry-run < "$T/overlay.patch" >/dev/null 2>&1 || { echo "Files do not match 7.39. Nothing changed."; exit 1; }
patch -p1 < "$T/overlay.patch" || exit 1
sed -i 's/versionCode = 109/versionCode = 110/; s/versionName = "7.39"/versionName = "7.40"/' app/build.gradle.kts
find . -name '*.orig' -o -name '*.rej' | grep -v '/\.git/' | xargs rm -f 2>/dev/null
echo "Done: 7.40 (versionCode 110). Commit and push (git add -A && git commit -m 'connecting overlay stays visible 7.40' && git push)."
