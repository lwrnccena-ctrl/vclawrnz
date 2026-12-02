package com.vclwrnz.server

import com.vclwrnz.tongitstv.game.*
import io.ktor.websocket.Frame
import io.ktor.websocket.WebSocketSession
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.security.SecureRandom
import kotlin.random.asKotlinRandom

/** One phone's open connection. */
class Conn(val session: WebSocketSession, val identity: Identity) {
    var acct: Acct? = null            // this player's online account
    suspend fun send(m: S2C) {
        try { session.send(Frame.Text(Wire.encodeToString(m))) } catch (_: Exception) { /* a dead connection is handled by Leave */ }
    }
}

val Wire = Json { encodeDefaults = false; ignoreUnknownKeys = true }

sealed interface Cmd {
    class Join(val conn: Conn) : Cmd
    class Leave(val conn: Conn) : Cmd
    class Start(val conn: Conn) : Cmd
    class Act(val conn: Conn, val id: String?, val action: ActionDto) : Cmd
    class Answer(val conn: Conn, val yes: Boolean) : Cmd
    class Next(val conn: Conn) : Cmd
}

/**
 * One room and its game. EVERYTHING about the match (the engine, the timers, the seats) is touched only by the single
 * coroutine in [run], which takes one command at a time from [inbox] - so there are no races and no locks. The deck and
 * every hidden hand live only here; a phone is only ever sent what it is allowed to see.
 */
class Match(
    val code: String,
    private val quick: Boolean,
    private val scope: CoroutineScope,
    val mode: String = "classic",          // "classic", "joker" (2 wild jokers) or "time" (short turns)
    private val onEnd: (Match) -> Unit,
) {
    class Seat(val name: String, val uid: String?, var conn: Conn?, val bot: Boolean, val pic: String? = null, val acct: Acct? = null) {
        var bal = Accounts.START        // this seat's chips in this match (humans start from their online account)
        var misses = 0                  // turns in a row this human let the clock run out
        val seenIds = HashSet<String>() // action ids already handled (a resend is ignored)
        val away: Boolean get() = !bot && (conn == null || misses >= 2)
    }

    private class Pending(val caller: Int, val waiting: MutableSet<Int>, val answers: MutableMap<Int, Boolean>, val deadline: Long)

    val inbox = Channel<Cmd>(Channel.UNLIMITED)
    private val seats = arrayOfNulls<Seat>(3)
    @Volatile private var started = false
    @Volatile private var finished = false

    /** Can another human still sit down? (read from other threads, so it only looks at volatile flags and the seat array) */
    val isOpen: Boolean get() = !started && !finished && seats.any { it == null }
    val isQuick: Boolean get() = quick
    fun hasHuman(uid: String): Boolean = seats.any { it?.uid == uid }

    private var engine: TongitsEngine? = null
    private val memory = TableMemory()
    private val styles = Array(3) { AiStyles.BALANCED }
    private val captured = ArrayList<GameEvent>()
    private val roundLog = ArrayList<GameEvent>()   // every event of the current round, replayed to a player who comes back
    private var deadline = Long.MAX_VALUE
    private var pending: Pending? = null
    private var fillAt = Long.MAX_VALUE          // quick match: when empty seats turn into bots
    private var overAt = Long.MAX_VALUE
    private val readyNext = HashSet<Int>()      // seats whose player pressed "next round"
    private var lastActive = System.currentTimeMillis()
    private var potCarry = 0                     // the Hitter's Pot carried over, and who is on a hit streak
    private var hitter = -1
    private var hits = 0
    private var settled = false                  // this round's chips were already paid
    private var lastNet = IntArray(3)

    fun launch() { scope.launch { run() } }

    // ---------------------------------------------------------------- main loop

    private suspend fun run() {
        try {
            while (!finished) {
                val now = System.currentTimeMillis()
                val wake = minOf(deadline, fillAt, overAt, lastActive + IDLE_MS)
                val cmd = withTimeoutOrNull((wake - now).coerceIn(0L, 60_000L)) { inbox.receive() }
                if (cmd != null) handle(cmd) else onTimer()
            }
        } finally {
            finished = true
            onEnd(this)
        }
    }

    private suspend fun onTimer() {
        val now = System.currentTimeMillis()
        when {
            now >= overAt -> finished = true
            now >= lastActive + IDLE_MS && (!started || seats.none { it?.conn != null }) -> finished = true
            !started && now >= fillAt -> startGame()
            started && now >= deadline -> {
                val p = pending
                if (p != null) resolveFight()            // nobody answered in time: they fold
                else autoplay(timedOut = true)
            }
        }
    }

    private suspend fun handle(cmd: Cmd) {
        lastActive = System.currentTimeMillis()
        when (cmd) {
            is Cmd.Join -> join(cmd.conn)
            is Cmd.Leave -> leave(cmd.conn)
            is Cmd.Start -> if (!started && seatOf(cmd.conn) == 0) startGame()   // only the host (seat 0)
            is Cmd.Act -> act(cmd)
            is Cmd.Answer -> answer(cmd)
            is Cmd.Next -> next(cmd)
        }
    }

    // ---------------------------------------------------------------- seats

    private fun seatOf(conn: Conn): Int = seats.indexOfFirst { it?.conn === conn }

    private suspend fun join(conn: Conn) {
        val uid = conn.identity.uid
        val back = seats.indexOfFirst { it?.uid == uid }
        if (back >= 0) {                       // coming back to a seat (reconnect)
            seats[back]!!.conn = conn
            seats[back]!!.misses = 0
            conn.send(S2C("hello", you = back, resume = true, code = code, mode = mode, acct = conn.acct?.dto()))
            if (started) conn.send(S2C("start", events = roundLog.map { dto(it, viewer = back) }, view = view(back), pics = seats.map { it?.pic }, resume = true, mode = mode)) else sendLobby()
            return
        }
        val free = seats.indexOfFirst { it == null }
        if (started || free < 0) { conn.send(S2C("error", msg = "That match is full or already started")); return }
        seats[free] = Seat(conn.identity.name, uid, conn, bot = false, pic = conn.identity.pic, acct = conn.acct)
        conn.send(S2C("hello", you = free, resume = false, code = code, mode = mode, acct = conn.acct?.dto()))
        if (quick && fillAt == Long.MAX_VALUE) fillAt = System.currentTimeMillis() + QUICK_FILL_MS
        if (seats.all { it != null }) startGame() else sendLobby()
    }

    private suspend fun leave(conn: Conn) {
        val i = seatOf(conn)
        if (i < 0) return
        if (!started) { seats[i] = null; sendLobby() } else seats[i]!!.conn = null   // mid-game: a bot covers the seat until they return
    }

    private suspend fun sendLobby() {
        val list = seats.map { s -> if (s == null) SeatDto("(empty)", bot = false, here = false) else SeatDto(s.name, s.bot, s.conn != null, s.pic) }
        for (s in seats) s?.conn?.send(S2C("lobby", code = code, seats = list, you = seats.indexOf(s), mode = mode))
    }

    // ---------------------------------------------------------------- game

    /** Everyone still here wants another round: the winner deals. */
    private suspend fun next(cmd: Cmd.Next) {
        val e = engine ?: return
        if (e.phase != Phase.GAME_OVER) return
        val me = seatOf(cmd.conn)
        if (me < 0) return
        readyNext.add(me)
        val waiting = (0 until 3).filter { i -> seats[i]!!.let { !it.bot && it.conn != null } }
        if (waiting.all { it in readyNext }) newRound()
    }

    private suspend fun newRound() {
        val e = engine ?: return
        val winner = e.result?.winner ?: 0
        readyNext.clear()
        overAt = Long.MAX_VALUE
        pending = null
        captured.clear()
        roundLog.clear()
        memory.reset()
        prepareRound(first = false)
        e.deal(winner)
        broadcast("start")
        scheduleTurn()
    }

    private suspend fun startGame() {
        started = true
        fillAt = Long.MAX_VALUE
        val botNames = ArrayDeque(listOf("Mang Tonyo", "Aling Rosa", "Kuya Ben", "Ate Lyn", "Lolo Cardo").shuffled())
        for (i in 0 until 3) if (seats[i] == null) seats[i] = Seat(botNames.removeFirst(), null, null, bot = true)
        val players = seats.map { PlayerState(it!!.name, isHuman = !it.bot) }
        val e = TongitsEngine(players, SecureRandom().asKotlinRandom(), jokers = mode == "joker")   // house rules: the server's, not the phone's
        engine = e
        memory.reset()
        e.listener = { captured.add(it); roundLog.add(it); memory.observe(it) }
        e.fightResponder = { p -> fightAnswer(e.players.indexOf(p)) }
        prepareRound(first = true)
        e.deal(0)
        broadcast("start")
        scheduleTurn()
    }

    /** A human's own answer if they gave one; a bot decides by itself; a human who did not answer folds. */
    private fun fightAnswer(seat: Int): Boolean {
        val e = engine!!
        pending?.answers?.get(seat)?.let { return it }
        val s = seats[seat]!!
        if (!s.bot && !s.away) return false
        val st = styles[seat]
        return TongitsAi.wantsToChallenge(
            e.players[seat], st, caller = e.currentPlayer,
            callerEstimate = if (st.smart) memory.estimateCallerPoints(e, e.players[seat], e.currentPlayer) else null,
        )
    }

    private fun scheduleTurn() {
        val e = engine ?: return
        val s = seats[e.current]!!
        val now = System.currentTimeMillis()
        deadline = when {
            s.bot -> now + (if (mode == "time") TRIAL_THINK_MS else THINK_MS)
            s.away -> now + AWAY_MS
            else -> now + (if (mode == "time") TRIAL_TURN_MS else TURN_MS)
        }
    }

    private suspend fun act(cmd: Cmd.Act) {
        val e = engine
        val me = seatOf(cmd.conn)
        if (e == null || me < 0) return
        val seat = seats[me]!!
        if (cmd.id != null && !seat.seenIds.add(cmd.id)) return            // already handled
        if (pending != null || e.current != me || e.phase == Phase.GAME_OVER) {
            cmd.conn.send(S2C("error", msg = "Not your turn")); cmd.conn.send(S2C("events", events = emptyList(), view = view(me))); return
        }
        val action = cmd.action.toAction()
        if (action == null) { cmd.conn.send(S2C("error", msg = "Bad move")); return }
        seat.misses = 0
        if (!perform(me, action)) {
            cmd.conn.send(S2C("error", msg = "Illegal move"))
            cmd.conn.send(S2C("events", events = emptyList(), view = view(me)))
        }
    }

    /** Applies a move for [seat]. A fight first asks the human opponents; everything else is applied right away. */
    private suspend fun perform(seat: Int, action: Action): Boolean {
        val e = engine!!
        if (action is Action.CallFight) {
            if (e.phase != Phase.DRAW || !e.players[seat].canFight) return false
            val ask = e.players.indices.filter { it != seat && e.players[it].canChallenge && !seats[it]!!.bot && !seats[it]!!.away }.toMutableSet()
            if (ask.isEmpty()) { pending = null; return applyAndSend(seat, action) }
            val until = System.currentTimeMillis() + FIGHT_MS
            pending = Pending(seat, ask, HashMap(), until)
            deadline = until
            for (i in ask) seats[i]!!.conn?.send(S2C("ask", caller = seat, deadline = until))
            return true
        }
        return applyAndSend(seat, action)
    }

    private suspend fun applyAndSend(seat: Int, action: Action): Boolean {
        val e = engine!!
        val turnBefore = e.current
        if (!e.apply(action)) return false
        pending = null
        flush(turnBefore)
        return true
    }

    private suspend fun answer(cmd: Cmd.Answer) {
        val p = pending ?: return
        val me = seatOf(cmd.conn)
        if (me !in p.waiting) return
        p.waiting.remove(me)
        p.answers[me] = cmd.yes
        if (p.waiting.isEmpty()) resolveFight()
    }

    private suspend fun resolveFight() {
        if (pending == null) return
        val e = engine!!
        val turnBefore = e.current
        e.apply(Action.CallFight)          // fightResponder reads the collected answers
        pending = null
        flush(turnBefore)
    }

    /** The bots' move, or the move for a human who ran out of time or is gone. */
    private suspend fun autoplay(timedOut: Boolean) {
        val e = engine ?: return
        val i = e.current
        val s = seats[i]!!
        if (timedOut && !s.bot) s.misses++
        var action = TongitsAi.chooseAction(e, i, styles[i], memory)
        // A human who timed out never starts a fight for themselves; the bot only plays the safe moves.
        if (timedOut && !s.bot && action is Action.CallFight) action = Action.DrawStock
        if (!perform(i, action)) {
            val fallback = if (e.phase == Phase.DRAW) Action.DrawStock else Action.Discard(e.players[i].hand.first())
            perform(i, fallback)
        }
    }

    /** After the engine changed: tell every phone, then set the next timer. */
    private suspend fun flush(turnBefore: Int) {
        val e = engine!!
        if (e.phase == Phase.GAME_OVER) {
            deadline = Long.MAX_VALUE
            broadcast("events")
            val hands = e.players.map { p -> p.hand.map { it.code() } }
            val r = e.result!!
            if (!settled) { settled = true; lastNet = settleRound(e, r) }
            val bals = seats.map { it?.bal ?: Accounts.START }
            for (i in 0 until 3) seats[i]?.conn?.send(S2C("over", result = r.toDto(hands), bals = bals, deltas = lastNet.toList(), acct = seats[i]?.acct?.dto()))
            overAt = System.currentTimeMillis() + OVER_LINGER_MS
            return
        }
        scheduleTurn()
        if (e.current == turnBefore && !seats[e.current]!!.bot) deadline = maxOf(deadline, System.currentTimeMillis() + (if (mode == "time") TRIAL_SAME_MS else SAME_TURN_MS))
        broadcast("events")
    }

    // ---------------------------------------------------------------- chips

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

    private suspend fun broadcast(type: String) {
        val evs = ArrayList(captured)
        captured.clear()
        for (i in 0 until 3) {
            val c = seats[i]?.conn ?: continue
            c.send(S2C(type, events = evs.map { dto(it, viewer = i) }, view = view(i), pics = if (type == "start") seats.map { it?.pic } else null, mode = if (type == "start") mode else null, bals = if (type == "start") seats.map { it?.bal ?: Accounts.START } else null))
        }
    }

    private fun dto(ev: GameEvent, viewer: Int): EventDto = when (ev) {
        is GameEvent.Dealt -> EventDto("dealt", ev.player, card = if (ev.player == viewer) ev.card.code() else null)
        is GameEvent.Drew -> EventDto("drew", ev.player, card = if (ev.fromDiscard || ev.player == viewer) ev.card.code() else null, fromDiscard = ev.fromDiscard)
        is GameEvent.Melded -> EventDto("melded", ev.player, cards = ev.meld.cards.map { it.code() })
        is GameEvent.Sapawed -> EventDto("sapawed", ev.player, card = ev.card.code(), target = ev.target, meld = ev.meldIndex)
        is GameEvent.Discarded -> EventDto("discarded", ev.player, card = ev.card.code(), toDeck = ev.toDeck)
        is GameEvent.FightCalled -> EventDto("fight", ev.player, challengers = ev.challengers)
        is GameEvent.TurnChanged -> EventDto("turn", ev.player)
        is GameEvent.GameOver -> EventDto("gameover", result = ev.result.toDto(engine!!.players.map { p -> p.hand.map { it.code() } }))
    }

    private fun view(viewer: Int): ViewDto {
        val e = engine!!
        return ViewDto(
            you = viewer,
            names = seats.map { it!!.name },
            bots = seats.map { it!!.bot },
            hand = e.players[viewer].hand.map { it.code() },
            handSizes = e.players.map { it.hand.size },
            melds = e.players.map { p -> p.melds.map { m -> m.cards.map { it.code() } } },
            stock = e.stock.size,
            discard = e.discardPile.map { it.code() },
            current = e.current,
            phase = e.phase.name,
            burned = e.players.map { it.burned },
            deadline = if (deadline == Long.MAX_VALUE) 0L else deadline,
            leftMs = if (deadline == Long.MAX_VALUE) 0L else maxOf(0L, deadline - System.currentTimeMillis()),
        )
    }

    companion object {
        const val STAKE = 100              // every online table plays the 100 bet
        const val TRIAL_THINK_MS = 400L    // Time Trial: bots move faster
        const val TRIAL_TURN_MS = 15_000L  // Time Trial: a human's time for a whole turn
        const val TRIAL_SAME_MS = 6_000L   // Time Trial: at least this much left after each move within a turn
        const val THINK_MS = 800L          // a bot's pause before each move
        const val TURN_MS = 30_000L        // a human's time for a whole turn
        const val SAME_TURN_MS = 12_000L   // at least this much time left after each move within a turn
        const val AWAY_MS = 1_200L         // a disconnected / idle human is played by a bot after this
        const val FIGHT_MS = 10_000L       // time to answer a fight
        const val QUICK_FILL_MS = 10_000L  // quick match: wait this long for people, then bots fill the seats
        const val OVER_LINGER_MS = 5 * 60_000L // the room stays open this long after a round ends, waiting for the next one
        const val IDLE_MS = 10 * 60_000L   // an empty / abandoned room is closed after this
    }
}
