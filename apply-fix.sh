#!/data/data/com.termux/files/usr/bin/sh
# Mascot fix:
#  - no edge fading: only the top part of her frame is shown (the cut hair/dress is hidden behind the bottom bar)
#  - gentle smile instead of the jagged mouth
#  - shows on low graphics too (one still frame, nothing moves)
#  - 60 fps idle; her action clips are switched off because their arms/hair run off the render frame (they looked cut)
# Unzip mascot-fix.zip INTO the project root first (say yes to overwrite), then run from the project root:  sh apply-fix.sh
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
[ -f app/src/main/assets/mascot/idle_a_179.webp ] || { echo "Unzip mascot-fix.zip into the project root first."; exit 1; }
for c in wave peace wink laugh shy kiss; do rm -f app/src/main/assets/mascot/${c}_*.webp; done
if grep -q 'versionName = "7.55"' app/build.gradle.kts; then
  sed -i 's/versionCode = 125/versionCode = 126/; s/versionName = "7.55"/versionName = "7.56"/' app/build.gradle.kts; V=7.56
elif grep -q 'versionName = "7.56"' app/build.gradle.kts; then
  sed -i 's/versionCode = 126/versionCode = 127/; s/versionName = "7.56"/versionName = "7.57"/' app/build.gradle.kts; V=7.57
elif grep -q 'versionName = "7.57"' app/build.gradle.kts; then
  sed -i 's/versionCode = 127/versionCode = 128/; s/versionName = "7.57"/versionName = "7.58"/' app/build.gradle.kts; V=7.58
else echo "Expected version 7.55, 7.56 or 7.57. Nothing changed."; exit 1; fi
echo "Done: $V. Now:  git add -A && git commit -m 'v$V mascot fix' && git push"
