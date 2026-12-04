#!/data/data/com.termux/files/usr/bin/sh
# Optional cleanup after unzipping mascot-fix.zip (the version is already bumped to 7.62 inside the zip):
# removes mascot pictures that are no longer used, so the app stays small.
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
for c in wave peace wink laugh shy kiss; do rm -f app/src/main/assets/mascot/${c}_*.webp; done
for c in idle_a idle_b; do i=90; while [ $i -le 179 ]; do rm -f app/src/main/assets/mascot/${c}_$i.webp; i=$((i+1)); done; done
for f in eyeL_base eyeL_lash eyeR_base eyeR_lash iris; do rm -f app/src/main/assets/mascot_fx/$f.png; done
rm -f app/src/main/assets/tiles/tile_row_214*.png app/src/main/assets/tiles/tile_row_330*.png
grep -n "versionCode\|versionName" app/build.gradle.kts | head -2
echo "Now:  git add -A && git commit -m 'v7.62 no eye following' && git push"
