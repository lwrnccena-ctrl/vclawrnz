#!/data/data/com.termux/files/usr/bin/bash
# Bet selection on the table screen. Run from your project root (the folder that contains app/),
# with betselect.patch in the same folder as this script:
#   bash apply_betselect.sh
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
PATCH="$HERE/betselect.patch"
[ -f "$PATCH" ] || { echo "betselect.patch not found next to this script"; exit 1; }
[ -d app/src/main/java/com/vclwrnz/tongitstv ] || { echo "Run this from the project root (the folder with app/)"; exit 1; }
command -v patch >/dev/null || pkg install -y patch
echo "Checking..."
patch -p1 --dry-run < "$PATCH"
BK=".betselect_backup"
mkdir -p "$BK"
for f in MainActivity.kt ui/MenuScreen.kt ui/TableScreen.kt ui/TableState.kt; do
  mkdir -p "$BK/$(dirname $f)"
  cp "app/src/main/java/com/vclwrnz/tongitstv/$f" "$BK/$f"
done
patch -p1 < "$PATCH"
echo "Done. Originals saved in $BK. To undo: patch -R -p1 < $PATCH"
