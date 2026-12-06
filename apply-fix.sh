#!/data/data/com.termux/files/usr/bin/sh
# Optional cleanup after unzipping mascot-fix.zip (the version is already bumped to 7.65 inside the zip):
# removes old mascot pictures that are no longer used, so the app stays small.
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
cd app/src/main/assets
rm -f mascot/laugh_*.webp mascot/kiss_*.webp mascot/face.txt
for c in idle_a idle_b; do i=300; while [ $i -le 330 ]; do rm -f mascot/${c}_$i.webp; i=$((i+1)); done; done
for f in eyeL_base eyeL_lash eyeR_base eyeR_lash iris eyeL_happy eyeL_sleep eyeR_happy eyeR_sleep blush; do rm -f mascot_fx/$f.png; done
rm -f tiles/tile_row_214*.png tiles/tile_row_330*.png
cd ../../../..
grep -n "versionCode\|versionName" app/build.gradle.kts | head -2
echo "Now:  git add -A && git commit -m 'v7.65 low graphics 30 fps' && git push"
