#!/usr/bin/env python3
"""Secret trick: press 8 on the remote 10 times in a row (each press within 2 seconds of the last)
and you get +100,000,000 chips. Works on the main page, bet screen and at the table.
Usage (Termux):  cd ~/vclawrnz && python cheat8.py        (or: python cheat8.py /path/to/repo)
Safe to run twice."""
import sys, pathlib

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
f = root / "app/src/main/java/com/vclwrnz/tongitstv/ui/TableState.kt"
if not f.exists():
    sys.exit(f"Can't find {f}\nRun this inside the repo folder (the one that has the 'app' folder).")
s = f.read_text(encoding="utf-8")
if "secretEight" in s:
    sys.exit("Already applied, nothing to do.")

doc = "    /** Remote number keys: 0 = open/close dumped cards, 1 = cycle sort, 2 draw, 3 take, 4 meld, 5 sapaw, 6 discard. Returns true if handled. */\n"
old = doc + "    fun hotkey(keyCode: Int): Boolean {\n        if (mode == null) return false"
if old not in s:
    sys.exit("hotkey() looks different from what I expected, so I did not touch anything.")

new = '''    // ---- secret trick: press 8 ten times in a row (each press within 2 seconds of the last) = +100,000,000 chips
    private var eightCount = 0
    private var lastEightAt = 0L

    private fun secretEight() {
        val now = System.currentTimeMillis()
        eightCount = if (now - lastEightAt > 2000L) 1 else eightCount + 1
        lastEightAt = now
        if (eightCount < 10) return
        eightCount = 0
        val base = if (mode != null) state.chips else balance()
        val next = (base.toLong() + 100_000_000L).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
        if (mode != null) state.chips = next
        prefs.edit().putInt("bank", next).putInt("coin_tier", maxOf(prefs.getInt("coin_tier", 0), tierOf(next))).apply()
        bankTick++
        CloudSave.sync()
        if (mode != null) flash("+100,000,000 chips") else toast("+100,000,000 chips")
    }

    /** Remote number keys: 0 = open/close dumped cards, 1 = cycle sort, 2 draw, 3 take, 4 meld, 5 sapaw, 6 discard. Returns true if handled. */
    fun hotkey(keyCode: Int): Boolean {
        if (keyCode == KeyEvent.KEYCODE_8 || keyCode == KeyEvent.KEYCODE_NUMPAD_8) { secretEight(); return true }
        eightCount = 0   // any other number key breaks the streak
        if (mode == null) return false'''
f.write_text(s.replace(old, new, 1), encoding="utf-8")
print("Done: press 8 ten times quickly on the remote = +100,000,000 chips.")
