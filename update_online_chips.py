#!/usr/bin/env python3
"""
ONLINE CHIPS (7.36). Run from the repo root (~/vclawrnz). Needs the tile-PNG update (7.35) already applied.

What it does:
  SERVER
   - new Accounts.kt: every online player has an account in your Neon database (DATABASE_URL on Render): 1,000 starting chips,
     games, wins, streak, best streak. Separate from the offline game.
   - online tables now play for chips at the 100 bet: the bet, the Hitter's Pot, aces, kings, fours, fights and burns work like
     offline. The SERVER does the maths and saves it, so it can't be changed from a phone.
  APP
   - online play uses the online balance (shown at the table), never the offline one
   - Profile page: a button in the top bar switches between OFFLINE STATS and ONLINE STATS (online shows your online chips too)
Safe to run again: it stops without writing anything if a piece does not match.
"""
import re, sys, os

SETTLE_KT = r'''    // ---------------------------------------------------------------- chips

    /** Before a round is dealt: humans start from their online account, and anyone who can't pay the ante is refilled (like offline). */
    private fun prepareRound(first: Boolean) {
        settled = false
        for (s in seats) {
            if (s == null) continue
            if (first) s.bal = s.acct?.chips ?: Accounts.START
            if (s.bal < STAKE + STAKE / 2) s.bal = Accounts.START
        }
    }

    /**
     * Pays the round that just ended: the SAME rules as offline play at the 100 bet. Everyone pays the bet and the Hitter's Pot
     * ante; the winner takes the bet; a second win in a row also takes the pot; aces, kings and fours kept, the fight penalty
     * and burned players pay on top. Returns what each seat won or lost, and saves every human's online account.
     */
    private fun settleRound(e: TongitsEngine, r: GameResult): IntArray {
        val s = STAKE
        val pa = s / 2
        val net = IntArray(3)
        val potNow = potCarry + pa * 3
        val payout = r.winner == hitter && hits >= 1
        for (i in 0..2) net[i] -= s + pa
        net[r.winner] += s * 3
        if (payout) { net[r.winner] += potNow; hitter = -1; hits = 0; potCarry = 0 }
        else { if (r.winner == hitter) hits++ else { hitter = r.winner; hits = 1 }; potCarry = potNow }
        val ace = IntArray(3); val king = IntArray(3); val quad = IntArray(3)
        for (p in 0..2) {
            val hand = e.players[p].hand
            val all = hand + e.players[p].melds.flatMap { it.cards }
            ace[p] = all.count { it.rank == Rank.ACE }
            king[p] = all.count { it.rank == Rank.KING }
            quad[p] = hand.filter { !it.isJoker }.groupBy { it.rank }.count { it.value.size == 4 }
        }
        val aceT = ace.sum(); val kingT = king.sum(); val quadT = quad.sum()
        val fightLosers = if (r.kind == ResultKind.FIGHT) r.fighters.filter { it != r.winner } else emptyList()
        for (p in 0..2) {
            net[p] += (s / 10) * (3 * ace[p] - aceT) + (s / 20) * (3 * king[p] - kingT) + s * (3 * quad[p] - quadT)
            net[p] += if (p == r.winner) s * fightLosers.size else if (p in fightLosers) -s else 0
        }
        for (p in r.burned) {                      // burned (no meld when the deck ran out): pays the winner 5 x the bet, up to what they hold
            val pay = minOf(s * 5, maxOf(0, (seats[p]?.bal ?: 0) + net[p]))
            net[p] -= pay; net[r.winner] += pay
        }
        for (i in 0..2) {
            val seat = seats[i] ?: continue
            seat.bal = maxOf(0, seat.bal + net[i])
            val a = seat.acct ?: continue
            a.chips = seat.bal
            a.games++
            if (i == r.winner) { a.wins++; a.streak++; if (a.streak > a.best) a.best = a.streak } else a.streak = 0
            Accounts.save(a)
        }
        return net
    }

    // ---------------------------------------------------------------- what each phone may see
'''

ACCOUNTS_KT = r'''package com.vclwrnz.server

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.net.URI
import java.sql.Connection
import java.sql.DriverManager
import java.util.Properties
import java.util.concurrent.ConcurrentHashMap

/** One player's ONLINE account: chips and stats. Kept apart from the phone's offline balance and stats. */
class Acct(val uid: String, var chips: Int, var games: Int = 0, var wins: Int = 0, var streak: Int = 0, var best: Int = 0, val persist: Boolean = false) {
    fun dto() = AcctDto(chips, games, wins, streak, best)
}

/**
 * Online accounts live in a Postgres database (Neon) given by the DATABASE_URL environment variable. The server's own disk is
 * wiped on every restart, so nothing is kept there. Without DATABASE_URL (or while the database is unreachable) the game still
 * works: accounts then live in memory only and are lost when the server restarts.
 */
object Accounts {
    const val START = 1000

    private val cache = ConcurrentHashMap<String, Acct>()
    private val lock = Any()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var conn: Connection? = null
    private var warned = false
    private var user = ""
    private var pass = ""
    private val url: String? by lazy { jdbcUrl() }

    private fun jdbcUrl(): String? {
        val raw = System.getenv("DATABASE_URL")?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        return try {
            val u = URI(raw.replaceFirst("postgres://", "postgresql://"))
            val ui = (u.userInfo ?: "").split(":", limit = 2)
            user = ui.getOrElse(0) { "" }
            pass = ui.getOrElse(1) { "" }
            val port = if (u.port > 0) u.port else 5432
            "jdbc:postgresql://${u.host}:$port${u.path}?sslmode=require&connectTimeout=10&socketTimeout=20&loginTimeout=15"
        } catch (e: Exception) {
            println("DB: DATABASE_URL could not be read: ${e.message}")
            null
        }
    }

    /** A live connection (opens or re-opens it; Neon closes idle ones). Call only while holding [lock]. */
    private fun db(): Connection? {
        val u = url ?: return null
        val c = conn
        if (c != null && !c.isClosed && (try { c.isValid(3) } catch (_: Exception) { false })) return c
        try { c?.close() } catch (_: Exception) {}
        conn = null
        Class.forName("org.postgresql.Driver")
        val p = Properties().apply { setProperty("user", user); setProperty("password", pass) }
        val n = DriverManager.getConnection(u, p)
        n.createStatement().use {
            it.execute(
                "CREATE TABLE IF NOT EXISTS players (uid text PRIMARY KEY, chips integer NOT NULL, games integer NOT NULL DEFAULT 0, " +
                    "wins integer NOT NULL DEFAULT 0, streak integer NOT NULL DEFAULT 0, best integer NOT NULL DEFAULT 0, updated timestamptz NOT NULL DEFAULT now())",
            )
        }
        conn = n
        return n
    }

    /** The account for this player id (loaded from the database the first time, 1,000 chips for a new player). */
    suspend fun get(uid: String): Acct {
        cache[uid]?.let { return it }
        return withContext(Dispatchers.IO) {
            synchronized(lock) {
                cache[uid]?.let { return@synchronized it }
                try {
                    val c = db()
                    if (c == null) {
                        if (!warned) { warned = true; println("DB: DATABASE_URL is not set, so online chips are NOT saved between server restarts") }
                        return@synchronized Acct(uid, START).also { cache[uid] = it }
                    }
                    val found = c.prepareStatement("SELECT chips, games, wins, streak, best FROM players WHERE uid = ?").use { st ->
                        st.setString(1, uid)
                        st.executeQuery().use { rs ->
                            if (rs.next()) Acct(uid, rs.getInt(1), rs.getInt(2), rs.getInt(3), rs.getInt(4), rs.getInt(5), persist = true) else null
                        }
                    }
                    val a = found ?: run {
                        c.prepareStatement("INSERT INTO players (uid, chips) VALUES (?, ?) ON CONFLICT DO NOTHING").use { st ->
                            st.setString(1, uid); st.setInt(2, START); st.executeUpdate()
                        }
                        Acct(uid, START, persist = true)
                    }
                    cache[uid] = a
                    a
                } catch (e: Exception) {
                    // Not cached: the next connection tries the database again. Until then this player has a temporary account.
                    println("DB: load failed: ${e.message}")
                    conn = null
                    Acct(uid, START)
                }
            }
        }
    }

    /** Writes the account's current numbers to the database (in the background; the latest numbers always win). */
    fun save(a: Acct) {
        if (!a.persist) return
        scope.launch {
            synchronized(lock) {
                try {
                    val c = db() ?: return@synchronized
                    c.prepareStatement(
                        "INSERT INTO players (uid, chips, games, wins, streak, best, updated) VALUES (?, ?, ?, ?, ?, ?, now()) " +
                            "ON CONFLICT (uid) DO UPDATE SET chips = EXCLUDED.chips, games = EXCLUDED.games, wins = EXCLUDED.wins, " +
                            "streak = EXCLUDED.streak, best = EXCLUDED.best, updated = now()",
                    ).use { st ->
                        st.setString(1, a.uid); st.setInt(2, a.chips); st.setInt(3, a.games)
                        st.setInt(4, a.wins); st.setInt(5, a.streak); st.setInt(6, a.best)
                        st.executeUpdate()
                    }
                } catch (e: Exception) {
                    println("DB: save failed: ${e.message}")
                    conn = null
                }
            }
        }
    }
}
'''

ONLINE_ACCOUNT_KT = r'''
/**
 * Your ONLINE account: chips and stats, kept apart from the offline balance and the offline profile. The server is the one that
 * knows them (it keeps them in its database); this is the copy the phone last heard, so the profile can show it any time.
 */
object OnlineAccount {
    const val START = 1000

    private var prefs: SharedPreferences? = null

    var chips by mutableStateOf(START)
        private set
    var games by mutableStateOf(0)
        private set
    var wins by mutableStateOf(0)
        private set
    var bestStreak by mutableStateOf(0)
        private set
    var streak by mutableStateOf(0)
        private set

    val losses: Int get() = games - wins
    val winRate: Int get() = if (games == 0) 0 else (wins * 100f / games).roundToInt()
    val rank: PlayerRank get() = PlayerRank.values().last { wins >= it.minWins }
    val nextRank: PlayerRank? get() = PlayerRank.values().firstOrNull { it.minWins > wins }
    val rankProgress: Float
        get() {
            val n = nextRank ?: return 1f
            val r = rank
            return ((wins - r.minWins).toFloat() / (n.minWins - r.minWins)).coerceIn(0f, 1f)
        }

    fun load(ctx: Context) {
        val p = ctx.applicationContext.getSharedPreferences("tongits", Context.MODE_PRIVATE)
        prefs = p
        chips = p.getInt("on_chips", START)
        games = p.getInt("on_games", 0)
        wins = p.getInt("on_wins", 0)
        bestStreak = p.getInt("on_best", 0)
        streak = p.getInt("on_streak", 0)
    }

    /** The server told us the numbers (when you connect and after every round). */
    fun update(newChips: Int, newGames: Int, newWins: Int, newStreak: Int, newBest: Int) {
        chips = newChips; games = newGames; wins = newWins; streak = newStreak; bestStreak = newBest
        prefs?.edit()?.putInt("on_chips", chips)?.putInt("on_games", games)?.putInt("on_wins", wins)?.putInt("on_best", bestStreak)?.putInt("on_streak", streak)?.apply()
    }
}
'''


A = "app/src/main/java/com/vclwrnz/tongitstv"
S = "server/src/main/kotlin/com/vclwrnz/server"
changed = []

def read(path):
    if not os.path.exists(path):
        sys.exit(f"MISSING FILE: {path}  (run this from the repo root)")
    return open(path, encoding="utf-8").read()

def patch(path, marker, pairs):
    t = read(path)
    if marker in t:
        print("already done:", path, f"[{marker}]"); return
    for old, new in pairs:
        n = t.count(old)
        if n != 1:
            sys.exit(f"NO MATCH ({n} found) in {path}:\n  {old[:110]!r}\nNothing was written.")
        t = t.replace(old, new)
    open(path, "w", encoding="utf-8").write(t)
    changed.append(path); print("patched", path)

# ============================================================== SERVER
acc = f"{S}/Accounts.kt"
if os.path.exists(acc):
    print("already done:", acc)
else:
    open(acc, "w", encoding="utf-8").write(ACCOUNTS_KT)
    changed.append(acc); print("wrote", acc)

patch("server/build.gradle.kts", "org.postgresql", [
    ('    implementation("ch.qos.logback:logback-classic:1.4.14")\n',
     '    implementation("ch.qos.logback:logback-classic:1.4.14")\n    implementation("org.postgresql:postgresql:42.7.3")\n'),
])

patch(f"{S}/Protocol.kt", "AcctDto", [
    ("@Serializable\ndata class S2C(",
     "/** A player's online account, sent to that player only. */\n@Serializable\ndata class AcctDto(val chips: Int, val games: Int, val wins: Int, val streak: Int, val best: Int)\n\n@Serializable\ndata class S2C("),
    ("    val pics: List<String?>? = null,   // start: every seat's picture (null = none), in seat order\n)",
     "    val pics: List<String?>? = null,   // start: every seat's picture (null = none), in seat order\n"
     "    val acct: AcctDto? = null,         // hello / over: YOUR online chips and stats\n"
     "    val bals: List<Int>? = null,       // start: every seat's chips before the antes; over: after the round (server seat order)\n"
     "    val deltas: List<Int>? = null,     // over: what every seat won or lost this round\n)"),
])

patch(f"{S}/Main.kt", "Accounts.get", [
    ("                        conn = Conn(this, id)\n",
     "                        conn = Conn(this, id)\n                        conn.acct = Accounts.get(id.uid)   // your online chips and stats (from the database)\n"),
    ('                        if (room == null) conn.send(S2C("hello"))',
     '                        if (room == null) conn.send(S2C("hello", acct = conn.acct?.dto()))'),
])

patch(f"{S}/Match.kt", "settleRound", [
    ("class Conn(val session: WebSocketSession, val identity: Identity) {\n",
     "class Conn(val session: WebSocketSession, val identity: Identity) {\n    var acct: Acct? = null            // this player's online account\n"),
    ("    class Seat(val name: String, val uid: String?, var conn: Conn?, val bot: Boolean, val pic: String? = null) {\n",
     "    class Seat(val name: String, val uid: String?, var conn: Conn?, val bot: Boolean, val pic: String? = null, val acct: Acct? = null) {\n"
     "        var bal = Accounts.START        // this seat's chips in this match (humans start from their online account)\n"),
    ("    private var lastActive = System.currentTimeMillis()\n",
     "    private var lastActive = System.currentTimeMillis()\n"
     "    private var potCarry = 0                     // the Hitter's Pot carried over, and who is on a hit streak\n"
     "    private var hitter = -1\n"
     "    private var hits = 0\n"
     "    private var settled = false                  // this round's chips were already paid\n"
     "    private var lastNet = IntArray(3)\n"),
    ('            conn.send(S2C("hello", you = back, resume = true, code = code, mode = mode))',
     '            conn.send(S2C("hello", you = back, resume = true, code = code, mode = mode, acct = conn.acct?.dto()))'),
    ("        seats[free] = Seat(conn.identity.name, uid, conn, bot = false, pic = conn.identity.pic)\n"
     '        conn.send(S2C("hello", you = free, resume = false, code = code, mode = mode))',
     "        seats[free] = Seat(conn.identity.name, uid, conn, bot = false, pic = conn.identity.pic, acct = conn.acct)\n"
     '        conn.send(S2C("hello", you = free, resume = false, code = code, mode = mode, acct = conn.acct?.dto()))'),
    ("        e.deal(winner)\n        broadcast(\"start\")",
     "        prepareRound(first = false)\n        e.deal(winner)\n        broadcast(\"start\")"),
    ("        e.deal(0)\n        broadcast(\"start\")",
     "        prepareRound(first = true)\n        e.deal(0)\n        broadcast(\"start\")"),
    ("            val r = e.result!!\n            for (i in 0 until 3) seats[i]?.conn?.send(S2C(\"over\", result = r.toDto(hands)))\n",
     "            val r = e.result!!\n"
     "            if (!settled) { settled = true; lastNet = settleRound(e, r) }\n"
     "            val bals = seats.map { it?.bal ?: Accounts.START }\n"
     "            for (i in 0 until 3) seats[i]?.conn?.send(S2C(\"over\", result = r.toDto(hands), bals = bals, deltas = lastNet.toList(), acct = seats[i]?.acct?.dto()))\n"),
    ('mode = if (type == "start") mode else null))',
     'mode = if (type == "start") mode else null, bals = if (type == "start") seats.map { it?.bal ?: Accounts.START } else null))'),
    ("    // ---------------------------------------------------------------- what each phone may see\n",
     SETTLE_KT),
    ("    companion object {\n",
     "    companion object {\n        const val STAKE = 100              // every online table plays the 100 bet\n"),
])

# ============================================================== APP
# (Profile.kt: append the object and load it together with the profile)
pp = f"{A}/game/Profile.kt"
t = read(pp)
if "object OnlineAccount" not in t:
    old = "        prefs = p\n        dir = app.filesDir\n"
    if t.count(old) != 1: sys.exit(f"NO MATCH in {pp}: Profile.load\nNothing was written.")
    t = t.replace(old, old + "        OnlineAccount.load(app)\n")
    t = t.rstrip("\n") + "\n" + ONLINE_ACCOUNT_KT
    open(pp, "w", encoding="utf-8").write(t)
    if pp not in changed: changed.append(pp)
    print("patched", pp, "[OnlineAccount]")

patch(f"{A}/ui/OnlineLink.kt", "startBals", [
    ("import com.vclwrnz.tongitstv.game.Profile\n", "import com.vclwrnz.tongitstv.game.OnlineAccount\nimport com.vclwrnz.tongitstv.game.Profile\n"),
    ("    @Volatile var pics: List<ImageBitmap?> = emptyList()\n",
     "    @Volatile var pics: List<ImageBitmap?> = emptyList()\n    /** Every seat's chips before the antes, in the SERVER's seat order, known with the first deal. */\n    @Volatile var startBals: List<Int> = emptyList()\n"),
    ('        o.optString("mode", "").takeIf { it.isNotEmpty() }?.let { mode = it }\n',
     '        o.optString("mode", "").takeIf { it.isNotEmpty() }?.let { mode = it }\n'
     '        // Your online chips and stats (sent when you connect and after every round).\n'
     '        o.optJSONObject("acct")?.let { a -> OnlineAccount.update(a.optInt("chips", OnlineAccount.chips), a.optInt("games"), a.optInt("wins"), a.optInt("streak"), a.optInt("best")) }\n'),
    ("                started = true\n                inbox.trySend(o)\n",
     '                o.optJSONArray("bals")?.let { b -> startBals = (0 until b.length()).map { b.optInt(it) } }\n                started = true\n                inbox.trySend(o)\n'),
])

patch(f"{A}/ui/OnlineSession.kt", "\"over\" ->", [
    ('            "reconnecting" -> onProblem("Connection lost. Reconnecting...", false)\n',
     '            "over" -> {\n'
     '                // The server paid the round: its numbers are the real ones (the table\'s own sums only drive the animation).\n'
     '                val b = m.optJSONArray("bals")\n'
     '                if (b != null && b.length() == 3) {\n'
     '                    state.chips = b.optInt(srvSeat(0))\n'
     '                    for (u in 1..2) state.oppChips[u] = b.optInt(srvSeat(u))\n'
     '                }\n'
     '            }\n'
     '            "reconnecting" -> onProblem("Connection lost. Reconnecting...", false)\n'),
])

patch(f"{A}/ui/TableState.kt", "ONLINE_STAKE", [
    ("const val DEFAULT_STAKE = 100\n", "const val DEFAULT_STAKE = 100\n/** Every online table plays this bet (the server does the same maths). Your online chips are kept apart from the offline ones. */\nconst val ONLINE_STAKE = 100\n"),
    # startOnline: online chips, the 100 bet
    ("        state.online = true\n        state.chips = balance()\n        state.coverStake = 0\n        state.stake = 0\n",
     "        state.online = true\n"
     "        state.chips = link.startBals.getOrNull(link.you) ?: OnlineAccount.chips   // the online balance, never the offline one\n"
     "        state.coverStake = 0\n        state.stake = ONLINE_STAKE\n"),
    ("        state.sessionStart = listOf(state.chips, 0, 0)\n",
     "        state.sessionStart = listOf(state.chips, link.startBals.getOrNull((1 + link.you) % 3) ?: OnlineAccount.START, link.startBals.getOrNull((2 + link.you) % 3) ?: OnlineAccount.START)\n"),
    ("        for (p in 1..2) state.oppChips[p] = 0\n",
     "        for (p in 1..2) state.oppChips[p] = link.startBals.getOrNull((p + link.you) % 3) ?: OnlineAccount.START\n"),
    # a round starts: online tables keep their own opponents and never touch the offline bank
    ("        val swapped = replaceBrokeOpponents()\n", "        val swapped = if (state.online) null else replaceBrokeOpponents()   // online: the opponents are real players\n"),
    ("        prefs.edit().putInt(\"bank\", state.chips).apply()\n        startClock()\n",
     "        if (!state.online) prefs.edit().putInt(\"bank\", state.chips).apply()   // the online balance is kept by the server\n        startClock()\n"),
    # leaving the table
    ("        controller.stop()\n        state.online = false\n        clockJob?.cancel(); state.clockOn = false;",
     "        controller.stop()\n        val wasOnline = state.online\n        state.online = false\n        clockJob?.cancel(); state.clockOn = false;"),
    ("            state.chips = satAdd(state.chips, state.stake + state.potAnte)\n            prefs.edit().putInt(\"bank\", state.chips).apply()\n",
     "            state.chips = satAdd(state.chips, state.stake + state.potAnte)\n            if (!wasOnline) prefs.edit().putInt(\"bank\", state.chips).apply()\n"),
    ("            prefs.edit().putInt(key(\"pot_carry\"), 0).putInt(key(\"hitter\"), -1).putInt(key(\"hits\"), 0).apply()\n        }\n        state.challenge?.complete(false)",
     "            if (!wasOnline) prefs.edit().putInt(key(\"pot_carry\"), 0).putInt(key(\"hitter\"), -1).putInt(key(\"hits\"), 0).apply()\n        }\n        state.challenge?.complete(false)"),
    # settle
    ("        com.vclwrnz.tongitstv.game.Profile.recordGame(youWon)\n",
     "        if (!state.online) com.vclwrnz.tongitstv.game.Profile.recordGame(youWon)   // online games count in your online stats (the server keeps them)\n"),
    ("if (GameSettings.aceBonus) (hand", "if (state.online || GameSettings.aceBonus) (hand"),
    ("if (GameSettings.kingBonus) (hand", "if (state.online || GameSettings.kingBonus) (hand"),
    ("if (GameSettings.quadBonus) hand", "if (state.online || GameSettings.quadBonus) hand"),
    ("        prefs.edit().putInt(\"bank\", state.chips).putInt(key(\"pot_carry\"), state.potCarry)\n            .putInt(key(\"hitter\"), state.hitter).putInt(key(\"hits\"), state.hits).apply()\n",
     "        if (!state.online) prefs.edit().putInt(\"bank\", state.chips).putInt(key(\"pot_carry\"), state.potCarry)\n            .putInt(key(\"hitter\"), state.hitter).putInt(key(\"hits\"), state.hits).apply()\n"),
])

# Profile page: OFFLINE / ONLINE switch
pf = f"{A}/ui/ProfileScreen.kt"
t = read(pf)
if "showOnline" in t:
    print("already done:", pf, "[showOnline]")
else:
    def rep(old, new, count=None):
        global t
        n = t.count(old)
        if n == 0 or (count is not None and n != count):
            sys.exit(f"NO MATCH ({n} found) in {pf}:\n  {old[:110]!r}\nNothing was written.")
        t = t.replace(old, new)
    rep("import com.vclwrnz.tongitstv.game.Profile\n", "import com.vclwrnz.tongitstv.game.OnlineAccount\nimport com.vclwrnz.tongitstv.game.Profile\n", 1)
    rep("Profile.rank.title", "gRank.title", 1)
    rep("Profile.rankProgress", "gProgress", 1)
    rep("Profile.nextRank", "gNext", 1)
    rep("Profile.winRate", "gRate", 1)
    rep("Profile.losses", "gLosses", 1)
    rep("Profile.bestStreak", "gBest")
    rep("Profile.games", "gGames")
    rep("Profile.wins", "gWins")
    rep("    val rate = if (gGames == 0) 0f else gWins.toFloat() / gGames\n",
        "    var showOnline by remember { mutableStateOf(false) }   // which stats the page shows: offline or online\n"
        "    var modeFocus by remember { mutableStateOf(false) }\n"
        "    val gGames = if (showOnline) OnlineAccount.games else Profile.games\n"
        "    val gWins = if (showOnline) OnlineAccount.wins else Profile.wins\n"
        "    val gLosses = gGames - gWins\n"
        "    val gRate = if (gGames == 0) 0 else Math.round(gWins * 100f / gGames)\n"
        "    val gBest = if (showOnline) OnlineAccount.bestStreak else Profile.bestStreak\n"
        "    val gRank = if (showOnline) OnlineAccount.rank else Profile.rank\n"
        "    val gNext = if (showOnline) OnlineAccount.nextRank else Profile.nextRank\n"
        "    val gProgress = if (showOnline) OnlineAccount.rankProgress else Profile.rankProgress\n"
        "    val rate = if (gGames == 0) 0f else gWins.toFloat() / gGames\n", 1)
    rep('        // Two cards peek out from behind the picture frame\n',
        '        // Switch between the offline and the online stats\n'
        '        val tgShape = RoundedCornerShape(14.dp)\n'
        '        Box(\n'
        '            at(1100f, 19f, 560f, 58f).clip(tgShape)\n'
        '                .border(if (modeFocus) 5.dp else 2.dp, if (modeFocus) Color.White else Gold.copy(alpha = 0.6f), tgShape)\n'
        '                .onFocusChanged { modeFocus = it.isFocused }\n'
        '                .clickable { SoundFx.click(); showOnline = !showOnline },\n'
        '            contentAlignment = Alignment.Center,\n'
        '        ) { Txt(if (showOnline) "ONLINE STATS  ·  OK: offline" else "OFFLINE STATS  ·  OK: online", 26f, Gold, FontWeight.Black, center = true) }\n\n'
        '        // Two cards peek out from behind the picture frame\n', 1)
    rep('Txt("TIME PLAYED", 30f,', 'Txt(if (showOnline) "ONLINE CHIPS" else "TIME PLAYED", 30f,', 1)
    rep("FitTxt(Profile.formatTime(Profile.totalMs(now)), 84f,",
        'FitTxt(if (showOnline) String.format(java.util.Locale.US, "%,d", OnlineAccount.chips) else Profile.formatTime(Profile.totalMs(now)), 84f,', 1)
    open(pf, "w", encoding="utf-8").write(t)
    changed.append(pf); print("patched", pf)

# version bump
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
