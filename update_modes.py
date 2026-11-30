#!/usr/bin/env python3
"""
Online game modes. Run from the repo root (~/vclawrnz), AFTER update_all.py (7.32):
  - Classic, Joker Saga (2 wild jokers, 54 cards) and Time Trial (short turns + a clock) in online rooms
  - Quick match / Create room ask which mode; Join room takes the mode of the room you join
  - Quick match only pairs you with players who picked the SAME mode
  - the waiting room shows the mode
Every step skips itself if it is already in your files, and the script stops without writing
that file if any piece does not match. Safe to run again.
"""
import re, sys, os

A = "app/src/main/java/com/vclwrnz/tongitstv"
S = "server/src/main/kotlin/com/vclwrnz/server"
changed = []

def read(path):
    if not os.path.exists(path):
        sys.exit(f"MISSING FILE: {path}  (run this from the repo root)")
    return open(path, encoding="utf-8").read()

def edit(path, pairs, marker, append=None):
    t = read(path)
    if marker in t:
        print("already done:", path, f"[{marker}]"); return
    for old, new in pairs:
        if t.count(old) != 1:
            sys.exit(f"NO MATCH (or more than one) in {path}:\n  {old[:110]}")
        t = t.replace(old, new)
    if append:
        t = t.rstrip("\n") + "\n" + append
    open(path, "w", encoding="utf-8").write(t)
    changed.append(path); print("patched", path)

# =============================================================== server
edit(f"{S}/Protocol.kt", [
    ("    val code: String? = null,\n    val id: String? = null,",
     "    val code: String? = null,\n    val mode: String? = null,         // create / quick: \"classic\", \"joker\" or \"time\"\n    val id: String? = null,"),
    ("    val pics: List<String?>? = null,",
     "    val mode: String? = null,          // the room's mode: \"classic\", \"joker\" or \"time\"\n    val pics: List<String?>? = null,"),
    ("    val deadline: Long,                   // epoch ms by which the current player must act\n)",
     "    val deadline: Long,                   // epoch ms by which the current player must act\n    val leftMs: Long = 0,                 // the same, as time left from now (clocks on phones differ)\n)"),
], "val mode: String?")

edit(f"{S}/Main.kt", [
    ("    fun create(quick: Boolean): Match {", "    fun create(quick: Boolean, mode: String): Match {"),
    ("Match(newCode(), quick, scope) {", "Match(newCode(), quick, scope, mode) {"),
    ("    fun openQuick(): Match? = byCode.values.firstOrNull { it.isQuick && it.isOpen }",
     "    fun openQuick(mode: String): Match? = byCode.values.firstOrNull { it.isQuick && it.isOpen && it.mode == mode }"),
    ("Rooms.create(quick = false)", "Rooms.create(quick = false, mode = cleanMode(msg.mode))"),
    ("Rooms.openQuick() ?: Rooms.create(quick = true)",
     "Rooms.openQuick(cleanMode(msg.mode)) ?: Rooms.create(quick = true, mode = cleanMode(msg.mode))"),
], "cleanMode", append=
 '\n/** Only the three known modes are accepted; anything else plays Classic. */\n'
 'fun cleanMode(m: String?): String = if (m == "joker" || m == "time") m else "classic"\n')

edit(f"{S}/Match.kt", [
    ("    private val scope: CoroutineScope,\n",
     "    private val scope: CoroutineScope,\n    val mode: String = \"classic\",          // \"classic\", \"joker\" (2 wild jokers) or \"time\" (short turns)\n"),
    ("conn.send(S2C(\"hello\", you = back, resume = true, code = code))",
     "conn.send(S2C(\"hello\", you = back, resume = true, code = code, mode = mode))"),
    ("pics = seats.map { it?.pic }, resume = true)",
     "pics = seats.map { it?.pic }, resume = true, mode = mode)"),
    ("conn.send(S2C(\"hello\", you = free, resume = false, code = code))",
     "conn.send(S2C(\"hello\", you = free, resume = false, code = code, mode = mode))"),
    ("S2C(\"lobby\", code = code, seats = list, you = seats.indexOf(s))",
     "S2C(\"lobby\", code = code, seats = list, you = seats.indexOf(s), mode = mode)"),
    ("jokers = false)   // house rules", "jokers = mode == \"joker\")   // house rules"),
    ("            s.bot -> now + THINK_MS\n", "            s.bot -> now + (if (mode == \"time\") TRIAL_THINK_MS else THINK_MS)\n"),
    ("            else -> now + TURN_MS\n", "            else -> now + (if (mode == \"time\") TRIAL_TURN_MS else TURN_MS)\n"),
    ("deadline = maxOf(deadline, System.currentTimeMillis() + SAME_TURN_MS)",
     "deadline = maxOf(deadline, System.currentTimeMillis() + (if (mode == \"time\") TRIAL_SAME_MS else SAME_TURN_MS))"),
    ("pics = if (type == \"start\") seats.map { it?.pic } else null))",
     "pics = if (type == \"start\") seats.map { it?.pic } else null, mode = if (type == \"start\") mode else null))"),
    ("            deadline = if (deadline == Long.MAX_VALUE) 0L else deadline,\n        )",
     "            deadline = if (deadline == Long.MAX_VALUE) 0L else deadline,\n"
     "            leftMs = if (deadline == Long.MAX_VALUE) 0L else maxOf(0L, deadline - System.currentTimeMillis()),\n        )"),
    ("        const val THINK_MS = 800L ",
     "        const val TRIAL_THINK_MS = 400L    // Time Trial: bots move faster\n"
     "        const val TRIAL_TURN_MS = 15_000L  // Time Trial: a human's time for a whole turn\n"
     "        const val TRIAL_SAME_MS = 6_000L   // Time Trial: at least this much left after each move within a turn\n"
     "        const val THINK_MS = 800L "),
], "TRIAL_TURN_MS")

# =============================================================== phone
edit(f"{A}/ui/OnlineLink.kt", [
    ("    fun begin(ctx: Context, kind: String, code: String?) {\n        link?.close()\n        link = OnlineLink(ctx.applicationContext).also { it.open(kind, code) }",
     "    fun begin(ctx: Context, kind: String, code: String?, mode: String = \"classic\") {\n        link?.close()\n        link = OnlineLink(ctx.applicationContext).also { it.open(kind, code, mode) }"),
    ("    @Volatile var names: List<String> = emptyList()\n",
     "    @Volatile var names: List<String> = emptyList()\n"
     "    /** \"classic\", \"joker\" or \"time\": what you asked for when creating; for a joined room the server tells us. */\n"
     "    @Volatile var mode: String = \"classic\"\n"),
    ("    fun open(kind: String, roomCode: String?) {",
     "    fun open(kind: String, roomCode: String?, wantMode: String = \"classic\") {\n        mode = wantMode"),
    ("first = JSONObject().put(\"t\", kind).also {",
     "first = JSONObject().put(\"t\", kind).put(\"mode\", wantMode).also {"),
    ("        val o = try { JSONObject(text) } catch (e: Exception) { return }\n",
     "        val o = try { JSONObject(text) } catch (e: Exception) { return }\n"
     "        o.optString(\"mode\", \"\").takeIf { it.isNotEmpty() }?.let { mode = it }\n"),
], "wantMode")

edit(f"{A}/ui/OnlineScreen.kt", [
    ("        Txt(\"ONLINE\", 72f, Gold, FontWeight.Black, serif = true, spacing = 10f, center = true, modifier = at(0f, 90f, 1920f))\n",
     "        Txt(\"ONLINE\", 72f, Gold, FontWeight.Black, serif = true, spacing = 10f, center = true, modifier = at(0f, 90f, 1920f))\n"
     "        Txt(onlineModeTitle(link?.mode), 34f, OnlineSoft, FontWeight.Bold, spacing = 6f, center = true, modifier = at(0f, 178f, 1920f))\n"),
], "askOnlineMode", append=
 '\ninternal fun onlineModeTitle(m: String?): String = when (m) { "joker" -> "JOKER SAGA"; "time" -> "TIME TRIAL"; else -> "CLASSIC" }\n\n'
 '/** Asks which mode to play online (Quick match and Create room). */\n'
 'internal fun askOnlineMode(ctx: Context, onMode: (String) -> Unit) {\n'
 '    val modes = listOf("classic", "joker", "time")\n'
 '    val labels = arrayOf("Classic", "Joker Saga  (2 wild jokers)", "Time Trial  (15 second turns)")\n'
 '    val dialog = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)\n'
 '        .setTitle("Online mode")\n'
 '        .setItems(labels) { _, which -> onMode(modes[which]) }\n'
 '        .setNegativeButton("Cancel", null)\n'
 '        .create()\n'
 '    dialog.show()\n'
 '}\n')

edit(f"{A}/ui/TableScreen.kt", [
    ("else { Online.begin(ctx, kind, null); onlineOpen = true }",
     "else askOnlineMode(ctx) { mode -> Online.begin(ctx, kind, null, mode); onlineOpen = true }"),
    ("    val info = (if (level > 0) \"HOT STREAK ${s.streak}  x1.$level\" else \"STREAK 0\") + \"     FREEZE x${s.freezes}\" + (if (s.hintsVisible) \"  (key 9)\" else \"\")",
     "    val info = if (s.online) \"ONLINE TIME TRIAL  ·  at 0 the game plays for you\"\n"
     "        else (if (level > 0) \"HOT STREAK ${s.streak}  x1.$level\" else \"STREAK 0\") + \"     FREEZE x${s.freezes}\" + (if (s.hintsVisible) \"  (key 9)\" else \"\")"),
], "askOnlineMode")

edit(f"{A}/ui/TableState.kt", [
    ("        mode = GameMode.CLASSIC\n        controller = OnlineSession(",
     "        mode = when (link.mode) { \"joker\" -> GameMode.JOKER_SAGA; \"time\" -> GameMode.TIME_TRIAL; else -> GameMode.CLASSIC }\n        controller = OnlineSession("),
    ("        state.streak = 0\n        state.deckSize = 52\n",
     "        state.streak = 0\n        state.deckSize = if (mode == GameMode.JOKER_SAGA) 54 else 52\n"),
    ("        if (mode == GameMode.TIME_TRIAL) trialSettle(youWon)",
     "        if (mode == GameMode.TIME_TRIAL && !state.online) trialSettle(youWon)"),
    ("        if (mode != GameMode.TIME_TRIAL || !s.clockOn || s.result != null) return\n        if (s.clockFrozen > 0f) return",
     "        if (mode != GameMode.TIME_TRIAL || state.online || !s.clockOn || s.result != null) return\n        if (s.clockFrozen > 0f) return"),
], "link.mode")

edit(f"{A}/ui/OnlineSession.kt", [
    ("import kotlinx.coroutines.launch\n", "import kotlinx.coroutines.delay\nimport kotlinx.coroutines.launch\n"),
    ("    private var actId = 0\n",
     "    private var actId = 0\n"
     "    private var clockJob: Job? = null\n"
     "    private var clockMine = false        // the server says it is your turn\n"
     "    private var clockEnd = 0L            // when your turn runs out, on THIS phone's clock\n"),
    ("        pump = scope.launch { for (m in link.inbox) handle(m) }\n    }\n",
     "        pump = scope.launch { for (m in link.inbox) handle(m) }\n"
     "        clockJob?.cancel()\n"
     "        if (link.mode == \"time\") clockJob = scope.launch { while (true) { delay(100); tickClock() } }\n"
     "    }\n\n"
     "    /** Time Trial: the server's turn clock, shown as the table's clock (it plays for you at 0). */\n"
     "    private fun syncClock(m: JSONObject) {\n"
     "        if (link.mode != \"time\") return\n"
     "        val v = m.optJSONObject(\"view\") ?: return\n"
     "        val left = v.optLong(\"leftMs\", 0L)\n"
     "        val mine = left > 0 && v.optInt(\"current\", -1) == you\n"
     "        if (mine && !clockMine) { state.clockTotal = left / 1000f; state.clockFrozen = 0f }\n"
     "        clockMine = mine\n"
     "        clockEnd = System.currentTimeMillis() + left\n"
     "        if (mine) state.clockTotal = maxOf(state.clockTotal, left / 1000f)\n"
     "    }\n\n"
     "    private fun tickClock() {\n"
     "        val s = state\n"
     "        val show = clockMine && s.turn == s.human && s.revealed && !s.dealingNow && s.result == null && s.challenge == null\n"
     "        if (show) { s.clockLeft = maxOf(0f, (clockEnd - System.currentTimeMillis()) / 1000f); s.clockOn = true } else s.clockOn = false\n"
     "    }\n"),
    ("    override fun stop() {\n        pump?.cancel()\n",
     "    override fun stop() {\n        pump?.cancel()\n        clockJob?.cancel(); state.clockOn = false\n"),
    ("                    if (resume) { state.fastForward = false; SoundFx.enabled = sound }\n                }\n",
     "                    if (resume) { state.fastForward = false; SoundFx.enabled = sound }\n                }\n                syncClock(m)\n"),
], "syncClock")

# =============================================================== version bump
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
