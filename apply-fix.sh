#!/data/data/com.termux/files/usr/bin/sh
# Menu layout + mascot:
#  - the tiles of the home page, Choose Mode and the online pages stand in a column on the RIGHT; the left half is Elisabeth's
#  - she is big, with the cut part of her frame hidden behind the bottom bar (no fading), and a small calm smile like her official art
#  - she shows on low graphics too (one still frame, nothing moves); 60 fps idle; her action clips are off (their arms run off the frame)
# Unzip mascot-fix.zip INTO the project root first (say yes to overwrite), then run from the project root:  sh apply-fix.sh
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
[ -f app/src/main/assets/mascot/idle_a_179.webp ] || { echo "Unzip mascot-fix.zip into the project root first."; exit 1; }
[ -f app/src/main/assets/tiles/tile_row_330.png ] || { echo "Unzip mascot-fix.zip into the project root first."; exit 1; }
for c in wave peace wink laugh shy kiss; do rm -f app/src/main/assets/mascot/${c}_*.webp; done
for n in 55 56 57 58; do
  if grep -q "versionName = \"7.$n\"" app/build.gradle.kts; then
    m=$((n+1)); oc=$((n+70)); nc=$((n+71))
    sed -i "s/versionCode = $oc/versionCode = $nc/; s/versionName = \"7.$n\"/versionName = \"7.$m\"/" app/build.gradle.kts
    echo "Done: 7.$m. Now:  git add -A && git commit -m 'v7.$m menu layout and mascot' && git push"; exit 0
  fi
done
echo "Expected version 7.55 to 7.58. Nothing else changed."; exit 1
