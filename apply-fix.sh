#!/data/data/com.termux/files/usr/bin/sh
# Optional cleanup after unzipping mascot-fix.zip (the version is already bumped to 7.70 inside the zip):
# removes mascot pictures from earlier versions that are no longer used, so the app stays small.
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
cd app/src/main/assets
rm -rf mascot_lo
rm -f mascot/laugh_*.webp mascot/kiss_*.webp mascot/face.txt
# the 60 fps set had more frames per clip than the 30 fps set: remove the extra ones
for pair in idle_a:150 idle_b:150 wave:86 cheer:57 shy:90 think:90 surprised:60 happy:81 wink:72 peace:75 sleepy:120 annoyed:75 petted:120; do
  c=${pair%%:*}; n=${pair##*:}; i=$n
  while [ $i -le 400 ]; do rm -f mascot/${c}_$i.webp; i=$((i+1)); done
done
for f in eyeL_base eyeL_lash eyeR_base eyeR_lash iris eyeL_happy eyeL_sleep eyeR_happy eyeR_sleep blush; do rm -f mascot_fx/$f.png; done
rm -f tiles/tile_row_214*.png tiles/tile_row_330*.png
cd ../../../..
grep -n "versionCode\|versionName" app/build.gradle.kts | head -2
echo "Now:  git add -A && git commit -m 'v7.70 speech card pngs' && git push"
