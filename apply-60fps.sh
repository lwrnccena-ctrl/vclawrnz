#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV: Elisabeth at 60 fps, with no cut edges.
#  - mascot frames re-made: soft-faded left/right/top/bottom edges, 180 frames per clip at 60 fps (was 36 at 12 fps)
#  - ONE mascot stands on top of your portrait on the home page, Choose Mode and the online pages; she fades out when a mode starts
#  - removed the A of hearts scatter card that stood where she is now
# Unzip mascot-60fps.zip INTO the project root first (say yes to overwrite), then run from the project root:  sh apply-60fps.sh
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
[ -f app/src/main/assets/mascot/wave_179.webp ] || { echo "Unzip mascot-60fps.zip into the project root first."; exit 1; }
if grep -q 'versionName = "7.55"' app/build.gradle.kts; then
  sed -i 's/versionCode = 125/versionCode = 126/; s/versionName = "7.55"/versionName = "7.56"/' app/build.gradle.kts; V=7.56
elif grep -q 'versionName = "7.56"' app/build.gradle.kts; then
  sed -i 's/versionCode = 126/versionCode = 127/; s/versionName = "7.56"/versionName = "7.57"/' app/build.gradle.kts; V=7.57
else echo "Expected version 7.55 or 7.56. Nothing changed."; exit 1; fi
echo "Done: $V. Now:  git add -A && git commit -m 'v$V mascot 60 fps' && git push"
