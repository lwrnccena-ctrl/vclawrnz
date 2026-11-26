#!/usr/bin/env python3
"""Two things in one run:
  1) Hard / Very Hard / Super Hardcore AI (and the VIPs) call FIGHT at once, however early, when nobody else
     has a meld on the table; they also lay their first meld right away so they are allowed to fight.
  2) Version bump: versionCode 66, versionName 6.6.
Usage (Termux):  cd ~/vclawrnz && python ai_fight_bump.py      Safe to run twice."""
import sys, re, pathlib

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
f = root / "app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt"
if not f.exists():
    sys.exit(f"Can't find {f}\nRun this inside the repo folder (the one that has the 'app' folder).")
s = f.read_text(encoding="utf-8")
already = "fightNoMeld" in s

def sub(old, new):
    if already:
        return
    global s
    if s.count(old) != 1:
        sys.exit(f"Code looks different from what I expected, so I did not touch anything.\nMissing: {old.strip()[:70]}")
    s = s.replace(old, new, 1)

# 1) new switch on the style
sub("    val smart: Boolean = false,",
    "    val fightNoMeld: Boolean = false,  // hard tables and up: fight at once, however early, when no rival has a meld on the table\n"
    "    val smart: Boolean = false,")
# 2) on for hard, very hard, super hardcore
sub("caution = maxOf(s.caution, 4), noise = 0,\n", "caution = maxOf(s.caution, 4), noise = 0, fightNoMeld = true,\n")
sub("noise = 0, oneMeldEarly = true,\n    )", "noise = 0, oneMeldEarly = true, fightNoMeld = true,\n    )")
sub("noise = 0, oneMeldEarly = true, smart = true,", "noise = 0, oneMeldEarly = true, smart = true, fightNoMeld = true,")
# 3) the fight itself
sub("            val rivals = engine.players.filter { it !== me }\n",
    "            val rivals = engine.players.filter { it !== me }\n"
    "            // Nobody else has a meld on the table: they can't accept (barring a secret meld), so the fight wins the round.\n"
    "            if (style.fightNoMeld && rivals.all { it.melds.isEmpty() }) return Action.CallFight\n")
# 4) lay the first meld at once so the fight is allowed (normal AI path)
sub("        if (best != null && !holdBack && roll(style.meldChance)) return Action.MeldCards(best)",
    "        val rushFirst = style.fightNoMeld && me.melds.isEmpty() && engine.players.withIndex().none { (i, p) -> i != index && p.melds.isNotEmpty() }\n"
    "        if (best != null && !holdBack && (rushFirst || roll(style.meldChance))) return Action.MeldCards(best)")
# 5) same for the smart (super hardcore) path: don't hide the first meld
sub("        val hold = layable.isNotEmpty() && (hasTable ||",
    "        val rushFirst = style.fightNoMeld && !hasTable && engine.players.withIndex().none { (i, p) -> i != index && p.melds.isNotEmpty() }\n"
    "        val hold = layable.isNotEmpty() && !rushFirst && (hasTable ||")
if not already:
    f.write_text(s, encoding="utf-8")
    print("AI: hard / very hard / super hardcore now fight early when nobody else has a meld.")
else:
    print("AI: already patched.")

gr = root / "app/build.gradle.kts"
if not gr.exists():
    sys.exit(f"Can't find {gr}")
g = gr.read_text(encoding="utf-8")
g = re.sub(r"versionCode\s*=\s*\d+", "versionCode = 66", g, count=1)
g = re.sub(r'versionName\s*=\s*"[^"]*"', 'versionName = "6.6"', g, count=1)
gr.write_text(g, encoding="utf-8")
print('Version: versionCode = 66, versionName = "6.6"')
