#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.56: Elisabeth smoother and no more cut edges.
#  - mascot frames re-made: soft-faded left/right/top/bottom edges (no hard cut), 72 frames per clip at 24 fps (was 36 at 12 fps)
#  - ONE mascot stands on top of your portrait and stays put on the home page, Choose Mode and the online pages
#    (Quick match / Create room / Join room / online mode pick); the pages slide under her; she fades out when a mode starts
#  - removed the A of hearts scatter card that stood where she is now
# Unzip mascot-7_56.zip INTO the project root first (say yes to overwrite), then run from the project root:  sh apply-7_56.sh
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
[ -f app/src/main/assets/mascot/wave_71.webp ] || { echo "Unzip mascot-7_56.zip into the project root first."; exit 1; }
grep -q 'versionName = "7.55"' app/build.gradle.kts || { echo "This patch is for 7.55. Nothing changed."; exit 1; }
sed -i 's/versionCode = 125/versionCode = 126/; s/versionName = "7.55"/versionName = "7.56"/' app/build.gradle.kts
echo "Done: 7.56. Now:  git add -A && git commit -m 'v7.56 smoother Elisabeth' && git push"
