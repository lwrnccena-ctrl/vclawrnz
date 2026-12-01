#!/usr/bin/env python3
"""
Shows your ONLINE chips (not the offline balance) in the bottom bar while the online page (Quick match / Create room / Join room)
is open. Run from the repo root (~/vclawrnz), after update_online_chips.py. Safe to run again.
"""
import re, sys, os

path = "app/src/main/java/com/vclwrnz/tongitstv/ui/TableScreen.kt"
if not os.path.exists(path): sys.exit(f"MISSING FILE: {path}  (run this from the repo root)")
t = open(path, encoding="utf-8").read()
if "onlineHub" in t:
    print("already done:", path); sys.exit(0)
pairs = [
    ("Hud(vm, onQuit, betting || atMenu, t)",
     "Hud(vm, onQuit, betting || atMenu, t, onlineHub = atMenu && menuPage == 2 && menuSub == 2)"),
    ("private fun Hud(vm: TableViewModel, onQuit: () -> Unit, betting: Boolean, t: () -> Float) {",
     "private fun Hud(vm: TableViewModel, onQuit: () -> Unit, betting: Boolean, t: () -> Float, onlineHub: Boolean = false) {"),
    ("FitTxt(fmt(if (betting) vm.balance() else s.chips), 42f, Gold, FontWeight.Black)",
     "FitTxt(fmt(if (onlineHub) com.vclwrnz.tongitstv.game.OnlineAccount.chips else if (betting) vm.balance() else s.chips), 42f, Gold, FontWeight.Black)   // the online page shows your ONLINE chips"),
]
for old, new in pairs:
    n = t.count(old)
    if n != 1: sys.exit(f"NO MATCH ({n} found) in {path}:\n  {old[:100]!r}\nNothing was written.")
    t = t.replace(old, new)
open(path, "w", encoding="utf-8").write(t)
print("patched", path)
p = "app/build.gradle.kts"
g = open(p, encoding="utf-8").read()
mc = re.search(r"versionCode = (\d+)", g); mn = re.search(r'versionName = "(\d+)\.(\d+)"', g)
g = g.replace(mc.group(0), f"versionCode = {int(mc.group(1)) + 1}").replace(mn.group(0), f'versionName = "{mn.group(1)}.{int(mn.group(2)) + 1}"')
open(p, "w", encoding="utf-8").write(g)
print("version ->", re.search(r'versionName = "[^"]+"', g).group(0))
print("DONE")
