#!/usr/bin/env python3
"""Two things in one run (needs cheat8.py applied before, which you already did):
  1) Phone trick: tap your chip balance 10 times quickly (each tap within 2 seconds) = +100,000,000 chips.
  2) Version bump: versionCode 65, versionName 6.5.
Usage (Termux):  cd ~/vclawrnz && python phone_tap_bump.py      Safe to run twice."""
import sys, re, pathlib

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
base = root / "app/src/main/java/com/vclwrnz/tongitstv/ui"
ts, sc, gr = base / "TableState.kt", base / "TableScreen.kt", root / "app/build.gradle.kts"
for p in (ts, sc, gr):
    if not p.exists():
        sys.exit(f"Can't find {p}\nRun this inside the repo folder (the one that has the 'app' folder).")
t, s, g = (p.read_text(encoding="utf-8") for p in (ts, sc, gr))

# 1) tappable pill
if "vm.secretEight()" in s:
    print("Pill: already tappable.")
else:
    if "secretEight" not in t:
        sys.exit("Run cheat8.py first (the 8 trick must be in before the pill can use it).")
    old = ("            .border(2.dp, Gold, balShape).padding(horizontal = 16.dp),\n"
           "        verticalAlignment = Alignment.CenterVertically,\n    ) {\n        ChipIcon(38.dp)")
    if old not in s:
        sys.exit("The balance pill looks different from what I expected, so I did not touch anything.")
    s = s.replace(old, old.replace(".padding(horizontal = 16.dp)",
        ".clickable(remember { MutableInteractionSource() }, null) { vm.secretEight() }.padding(horizontal = 16.dp)", 1), 1)
    t = t.replace("private fun secretEight()", "fun secretEight()", 1)
    ts.write_text(t, encoding="utf-8"); sc.write_text(s, encoding="utf-8")
    print("Pill: tap your chip balance 10 times quickly = +100,000,000 chips.")

# 2) version bump
g2 = re.sub(r"versionCode\s*=\s*\d+", "versionCode = 65", g, count=1)
g2 = re.sub(r'versionName\s*=\s*"[^"]*"', 'versionName = "6.5"', g2, count=1)
gr.write_text(g2, encoding="utf-8")
print('Version: versionCode = 65, versionName = "6.5"')
