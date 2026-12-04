#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.55: Elisabeth is now animated from her real 3D rig (body + face), not a picture that hops around.
# Clips: idle (breathing, blinking, head drift), wave, peace signs, wink, laugh, shy, blow a kiss.
# Replaces the old m00..m16 / s00..s17 turntable pictures and ui/Mascot.kt.
# Unzip mascot-7_55.zip INTO the project root first, then run from the project root:  sh apply-7_55.sh
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
[ -f app/src/main/assets/mascot/wave_00.webp ] || { echo "Unzip mascot-7_55.zip into the project root first."; exit 1; }
grep -q 'versionName = "7.54"' app/build.gradle.kts || { echo "This patch is for 7.54. Nothing changed."; exit 1; }
rm -f app/src/main/assets/mascot/m[0-9][0-9].webp app/src/main/assets/mascot/s[0-9][0-9].webp
sed -i 's/versionCode = 124/versionCode = 125/; s/versionName = "7.54"/versionName = "7.55"/' app/build.gradle.kts
echo "Done: 7.55. Now:  git add -A && git commit -m 'v7.55 animated Elisabeth' && git push"
