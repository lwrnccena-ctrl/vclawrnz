#!/usr/bin/env python3
"""Adds 6 VIP characters who sit ONLY at the super hardcore (1,000,000 bet) table and play with the
smartest AI in the game (smart = true: memory of the table, hand estimates, hidden Tongits plans).
Usage (Termux):  cd ~/vclawrnz && python add_vips.py Aurelio Seraphina Cassius Octavia Lucian Valeria
Pick exactly 6 names from the list below. Safe to run once per fresh copy of the repo."""
import sys, pathlib

# name: (bg, skin, hair, shirt, style 0 short/1 long/2 bun/3 cap/4 bald/5 afro, beard, glasses,
#        fightAt, challengeAt, synergy, caution)
LOOKS = {
 "Aurelio":   ("0xFF1B1B2F","0xFFE0AC69","0xFF9AA5B1","0xFF0F172A",0,True ,True ,7,13,7,6),
 "Valentino": ("0xFF3B0F1E","0xFFC68642","0xFF111111","0xFF7F1D1D",0,False,False,8,14,6,6),
 "Cassius":   ("0xFF10222B","0xFFFFDBAC","0xFF2B1B10","0xFF1E293B",0,False,True ,7,12,7,7),
 "Lucian":    ("0xFF1F1F1F","0xFFF1C27D","0xFF3A2A22","0xFF334155",0,False,False,7,13,8,6),
 "Maximus":   ("0xFF2A1A0A","0xFF8D5524","0xFF111111","0xFFB8860B",4,True ,False,8,15,6,5),
 "Leandro":   ("0xFF0F2A3B","0xFFE0AC69","0xFF4A2C17","0xFF0EA5E9",0,False,False,8,14,7,6),
 "Augusto":   ("0xFF2B2410","0xFFC68642","0xFFBDBDBD","0xFF78350F",4,True ,True ,6,12,8,7),
 "Dominic":   ("0xFF1A2A1A","0xFFFFDBAC","0xFF111111","0xFF14532D",3,False,False,8,14,6,6),
 "Seraphina": ("0xFF3A1F4B","0xFFFFDBAC","0xFF2B1B10","0xFF7C3AED",1,False,False,7,13,7,6),
 "Octavia":   ("0xFF4B1F2F","0xFFE0AC69","0xFF111111","0xFFBE123C",2,False,True ,7,12,8,7),
 "Isadora":   ("0xFF1F3B3B","0xFFF1C27D","0xFF7A3E1D","0xFF0D9488",1,False,False,8,14,7,6),
 "Celeste":   ("0xFF1E2B4B","0xFFFFDBAC","0xFF9AA5B1","0xFF60A5FA",2,False,False,7,13,7,6),
 "Valeria":   ("0xFF2B1F3B","0xFF8D5524","0xFF111111","0xFFF2C14E",5,False,False,7,12,8,7),
 "Anastasia": ("0xFF2A2A3A","0xFFFFDBAC","0xFFD6B26E","0xFFE5E7EB",1,False,True ,6,12,8,7),
 "Marisol":   ("0xFF4B2A0F","0xFFC68642","0xFF3A1F10","0xFFF97316",1,False,False,8,15,6,5),
 "Genevieve": ("0xFF10252B","0xFFF1C27D","0xFF2B2B2B","0xFF22D3EE",2,False,True ,7,13,7,7),
}

names = []
for a in sys.argv[1:]:
    if a.startswith("-") or "/" in a:
        continue
    names.append(a)
root = pathlib.Path(".")
for a in sys.argv[1:]:
    if "/" in a:
        root = pathlib.Path(a)
lookup = {k.lower(): k for k in LOOKS}
try:
    picked = list(dict.fromkeys(lookup[n.lower()] for n in names))
except KeyError as e:
    sys.exit(f"Unknown name {e}. Choose from: {', '.join(LOOKS)}")
if len(picked) != 6:
    sys.exit(f"Pick exactly 6 different names (you gave {len(picked)}). Choose from: {', '.join(LOOKS)}")

base = root / "app/src/main/java/com/vclwrnz/tongitstv"
chars, ai, ts = base/"ui/Characters.kt", base/"game/TongitsAi.kt", base/"ui/TableState.kt"
for p in (chars, ai, ts):
    if not p.exists():
        sys.exit(f"Can't find {p}\nRun this inside the repo folder (the one that has the 'app' folder).")
c, a, t = (p.read_text(encoding="utf-8") for p in (chars, ai, ts))
if "VIP_NAMES" in c:
    sys.exit("VIPs already added. Use a fresh copy of the repo to choose different names.")

# ---------- Characters.kt
rows = ""
for n in picked:
    bg, skin, hair, shirt, style, beard, glasses, *_ = LOOKS[n]
    rows += f'    Persona("{n}", {bg}, {skin}, {hair}, {shirt}, {style}, beard = {str(beard).lower()}, glasses = {str(glasses).lower()}, family = false),\n'
vip_block = f'''
/** The VIPs: they sit ONLY at the super hardcore (1,000,000 bet) table. Optional photo: assets/avatars/<name lowercase>.jpg (192x192). */
val VIP_NAMES = listOf({", ".join(f'"{n}"' for n in picked)})
val VIPS = listOf(
{rows})

/** VIP table talk (Taglish, calm and expensive). */
private val vipFlavor: Map<Say, List<String>> = mapOf(
    Say.WIN to listOf("Walang kupas, ala eh. 💎", "Klase ang panalo. 🥂", "Ganyan ang VIP. 😎"),
    Say.LOSE to listOf("Barya lang 'yan. 💰", "Nagpapalamig lang ako. 😎", "Sa susunod, doble. 🥂"),
    Say.QUIP to listOf("Taasan pa natin ang taya? 🥂", "Kalmado lang. Kalkulado ko na. 🧠", "Bilang ko lahat ng baraha. 🧐"),
    Say.FIGHT to listOf("Labanan ng matatalino. 🧠", "Tara, ipakita mo ang kamay mo. 😎"),
    Say.SAPAWED to listOf("Matalino ka rin pala. 🧐", "Hmm, interesante. 🧐"),
)
'''
marker = "/** What an opponent says out loud"
assert marker in c
c = c.replace(marker, vip_block.lstrip("\n") + "\n" + marker, 1)
old = "(flavor[name]?.get(k) ?: emptyList())"
assert old in c
c = c.replace(old, "((flavor[name] ?: vipFlavor.takeIf { name in VIP_NAMES })?.get(k) ?: emptyList())", 1)
# the VIP map above is Map<Say, List<String>>, flavor is Map<String, Map<...>>: unify with a small wrapper
c = c.replace("((flavor[name] ?: vipFlavor.takeIf { name in VIP_NAMES })?.get(k) ?: emptyList())",
              "((flavor[name]?.get(k) ?: (if (name in VIP_NAMES) vipFlavor[k] else null)) ?: emptyList())", 1)

# ---------- TongitsAi.kt (style dials per VIP; superHard() then makes them smart = true)
styles = ""
for n in picked:
    _, _, _, _, _, _, _, fa, ch, syn, cau = LOOKS[n]
    styles += f'        "{n}" to AiStyle("VIP", fightAt = {fa}, challengeAt = {ch}, takeChance = 1f, synergyWeight = {syn}, caution = {cau}, pointWeight = 2, burnFirst = true),\n'
anchor = "    )\n\n    fun of(name: String)"
assert anchor in a
a = a.replace(anchor, "        // VIPs (super hardcore table only)\n" + styles + anchor, 1)

# ---------- TableState.kt (who sits where)
anchor = "fun hardRoster(): List<Persona> = ROSTER.filter { it.name in HARD_NAMES }"
assert anchor in t
t = t.replace(anchor, anchor + '''
/** Super hardcore tables: the VIPs only. Hard tables: the casino regulars. Everything else: the whole roster. */
fun tableRoster(stake: Int): List<Persona> = when {
    isSuperHard(stake) && VIPS.size >= 3 -> VIPS
    isHardBet(stake) -> hardRoster()
    else -> ROSTER
}''', 1)
site = "if (isHardBet(state.stake)) hardRoster() else ROSTER"
assert t.count(site) == 3, t.count(site)
t = t.replace(site, "tableRoster(state.stake)")
look = "ROSTER.firstOrNull { it.name == n }"
assert look in t
t = t.replace(look, "(ROSTER + VIPS).firstOrNull { it.name == n }", 1)

for p, txt in ((chars, c), (ai, a), (ts, t)):
    p.write_text(txt, encoding="utf-8")
print("VIPs added:", ", ".join(picked))
print("They sit only at the 1,000,000 bet table (needs 50,000,000 chips) with the super hardcore AI.")
