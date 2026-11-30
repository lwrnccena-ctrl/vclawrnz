#!/usr/bin/env python3
"""
Online mode selection that looks like the offline CHOOSE MODE screen. Run from the repo root (~/vclawrnz), AFTER update_modes.py (7.33):
  - Quick match / Create room now show the same three big cards (Classic, Joker Saga, Time Trial) instead of the small pop-up
  - Back from the cards returns to Quick match / Create room / Join room
  - Join room still takes the mode of the room you join
Every step skips itself if it is already in your files, and the script stops without writing
that file if any piece does not match. Safe to run again.
"""
import re, sys, os

A = "app/src/main/java/com/vclwrnz/tongitstv"
changed = []

def read(path):
    if not os.path.exists(path):
        sys.exit(f"MISSING FILE: {path}  (run this from the repo root)")
    return open(path, encoding="utf-8").read()

def edit(path, pairs, marker):
    t = read(path)
    if marker in t:
        print("already done:", path, f"[{marker}]"); return
    for old, new in pairs:
        if t.count(old) != 1:
            sys.exit(f"NO MATCH (or more than one) in {path}:\n  {old[:110]}")
        t = t.replace(old, new)
    open(path, "w", encoding="utf-8").write(t)
    changed.append(path); print("patched", path)

# ---------------------------------------------------------------- MenuScreen.kt: OnlinePicker shows the mode cards
MODE_CARDS = '''        } else {
        // ONLINE MODE PICK: the same three cards as the offline Choose Mode page
        ModeCard(
            x = 16f, y = 345f, mode = GameMode.CLASSIC, scale = 0.8f,
            tagline = "THE TRADITIONAL GAME",
            lines = listOf("52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"),
            clock = clock, focusRequester = modeFocus, onPick = { pickMode(it) },
        ) {
            val fan = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS), Card(Rank.QUEEN, Suit.CLUBS))
            fan.forEachIndexed { i, c ->
                FloatCard(
                    clock, cycles = 5, phase = i * 0.33f, baseRot = (i - 1) * 9f, sway = 3f, bob = 10f,
                    modifier = Modifier.offset((225 + i * 70).dp, (22 + (if (i == 1) -8 else 4)).dp), card = c,
                )
            }
        }
        ModeCard(
            x = 620f, y = 345f, mode = GameMode.JOKER_SAGA, scale = 0.8f,
            tagline = "TWO JOKERS JOIN THE DECK",
            lines = listOf("54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"),
            clock = clock, focusRequester = null, onPick = { pickMode(it) },
        ) {
            val jokers = listOf(Card(Rank.JOKER, Suit.SPADES), Card(Rank.JOKER, Suit.HEARTS))
            jokers.forEachIndexed { i, c ->
                FloatCard(
                    clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -8f else 8f, sway = if (i == 0) 3f else -3f, bob = 12f,
                    modifier = Modifier.offset((240 + i * 100).dp, (22 + (if (i == 0) 4 else -8)).dp), card = c,
                )
            }
        }
        ModeCard(
            x = 1224f, y = 345f, mode = GameMode.TIME_TRIAL, scale = 0.8f,
            tagline = "BEAT THE CLOCK",
            lines = listOf("15 sec a turn, the clock shrinks"),
            clock = clock, focusRequester = null, onPick = { pickMode(it) },
        ) {
            val duo = listOf(Card(Rank.ACE, Suit.SPADES), Card(Rank.KING, Suit.HEARTS))
            duo.forEachIndexed { i, c ->
                FloatCard(
                    clock, cycles = 4, phase = i * 0.5f, baseRot = if (i == 0) -7f else 9f, sway = if (i == 0) 3f else -3f, bob = 10f,
                    modifier = Modifier.offset((345 + i * 105).dp, (22 + (if (i == 0) 6 else -6)).dp), card = c,
                )
            }
        }
        }
      }
      Box(Modifier.fillMaxSize().graphicsLayer { alpha = enter() }) {'''

STATE = '''    val quickFocus = remember { FocusRequester() }
    val modeFocus = remember { FocusRequester() }
    // Quick match / Create room first ask which mode: [pending] holds "quick" or "create" while the three mode cards are showing.
    var pending by remember { mutableStateOf<String?>(null) }
    fun pickMode(m: GameMode) {
        val kind = pending ?: return
        pending = null
        onPick(kind, when (m) { GameMode.JOKER_SAGA -> "joker"; GameMode.TIME_TRIAL -> "time"; else -> "classic" })
    }
    BackHandler(enabled = active && pending != null) { pending = null }
    LaunchedEffect(active) { if (!active) pending = null }'''

OLD_FOCUS = '''    LaunchedEffect(active) {
        if (active) repeat(10) { try { quickFocus.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
    }'''
NEW_FOCUS = '''    LaunchedEffect(active, pending) {
        if (active) {
            val target = if (pending == null) quickFocus else modeFocus
            repeat(10) { try { target.requestFocus(); return@LaunchedEffect } catch (_: Exception) { delay(50) } }
        }
    }'''

QUICK_START = '''        PageTile(
            x = 16f, y = 345f, title = "QUICK MATCH",'''
JOIN_END = '''        }
      }
      Box(Modifier.fillMaxSize().graphicsLayer { alpha = enter() }) {'''

edit(f"{A}/ui/MenuScreen.kt", [
    ("internal fun OnlinePicker(active: Boolean, enter: () -> Float, settingsOpen: Boolean, onPick: (String) -> Unit) {",
     "internal fun OnlinePicker(active: Boolean, enter: () -> Float, settingsOpen: Boolean, onPick: (String, String) -> Unit) {"),
    ("    val quickFocus = remember { FocusRequester() }\n", STATE + "\n"),
    (OLD_FOCUS, NEW_FOCUS),
    (QUICK_START, "        if (pending == null) {\n" + QUICK_START),
    ('onPick = { onPick("quick") }', 'onPick = { pending = "quick" }'),
    ('onPick = { onPick("create") }', 'onPick = { pending = "create" }'),
    ('onPick = { onPick("join") }', 'onPick = { onPick("join", "classic") }'),
    (JOIN_END, MODE_CARDS),
    ('Txt("D-pad or swipe: choose  ·  OK: select  ·  Back: home", 24f, Cream, FontWeight.Medium)',
     'Txt(if (pending == null) "D-pad or swipe: choose  ·  OK: select  ·  Back: home" else "D-pad or swipe: choose  ·  OK: play  ·  Back: online", 24f, Cream, FontWeight.Medium)'),
], "ONLINE MODE PICK")

# ---------------------------------------------------------------- TableScreen.kt: use the picked mode, no pop-up
edit(f"{A}/ui/TableScreen.kt", [
    ("onPick = { kind ->", "onPick = { kind, mode ->"),
    ("else askOnlineMode(ctx) { mode -> Online.begin(ctx, kind, null, mode); onlineOpen = true }",
     "else { Online.begin(ctx, kind, null, mode); onlineOpen = true }"),
], "{ kind, mode ->")

# ---------------------------------------------------------------- nobody else may still call OnlinePicker the old way
for root, _, files in os.walk("app/src"):
    for f in files:
        p = os.path.join(root, f)
        if f.endswith(".kt") and not p.endswith("MenuScreen.kt"):
            for n, line in enumerate(open(p, encoding="utf-8"), 1):
                if "OnlinePicker(" in line and "fun " not in line:
                    print(f"note: {p}:{n} calls OnlinePicker (it now takes onPick = {{ kind, mode -> ... }})")

# ---------------------------------------------------------------- version bump
if changed:
    p = "app/build.gradle.kts"
    t = read(p)
    mc = re.search(r"versionCode = (\d+)", t); mn = re.search(r'versionName = "(\d+)\.(\d+)"', t)
    t = t.replace(mc.group(0), f"versionCode = {int(mc.group(1)) + 1}")
    t = t.replace(mn.group(0), f'versionName = "{mn.group(1)}.{int(mn.group(2)) + 1}"')
    open(p, "w", encoding="utf-8").write(t)
    print("version ->", re.search(r'versionName = "[^"]+"', t).group(0))
    print("DONE:", len(changed), "files changed")
else:
    print("Nothing to do: everything is already in your files.")
