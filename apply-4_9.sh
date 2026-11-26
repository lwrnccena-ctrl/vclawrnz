#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 4.8 -> 4.9: smarter super hardcore AI (table memory, fair fight estimates, hidden-meld Tongits plan).
# Run from the project root:  sh apply-4_9.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/smart-4_9.patch" <<'PATCH_EOF'
--- a/app/build.gradle.kts	2026-11-26 03:30:54.091651204 +0000
+++ b/app/build.gradle.kts	2026-11-26 03:31:06.988100489 +0000
@@ -12,8 +12,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 48
-        versionName = "4.8"
+        versionCode = 49
+        versionName = "4.9"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/GameController.kt	2026-11-26 03:30:54.186598816 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/GameController.kt	2026-11-26 03:30:54.321145602 +0000
@@ -40,6 +40,8 @@
     /** Playstyle of each seat (the table sets this from the opponent characters). */
     private val styleOf: (Int) -> AiStyle = { AiStyles.BALANCED },
 ) {
+    /** What the table has shown so far this round (public information only), for the smart AI. */
+    private val memory = TableMemory()
     private var events = Channel<GameEvent>(Channel.UNLIMITED)
     private var pending = AtomicInteger(0)
     private var humanChallenge = false
@@ -50,12 +52,17 @@
         // fightResponder cannot suspend, so the human's answer is collected
         // before an AI's CallFight is applied (see runAiTurn).
         engine.fightResponder = { p ->
-            if (engine.players.indexOf(p) == humanIndex) humanChallenge
-            else TongitsAi.wantsToChallenge(
-                p, styleOf(engine.players.indexOf(p)),
-                // Only a fight called by YOU uses the card-count guess; when an AI fights, the old fixed limit (max 20) applies.
-                caller = if (engine.current == humanIndex) engine.currentPlayer else null,
-            )
+            val seat = engine.players.indexOf(p)
+            if (seat == humanIndex) humanChallenge
+            else {
+                val st = styleOf(seat)
+                TongitsAi.wantsToChallenge(
+                    p, st,
+                    // Only a fight called by YOU uses the card-count guess (the smart AI uses it for any caller); otherwise the old fixed limit applies.
+                    caller = if (engine.current == humanIndex || st.smart) engine.currentPlayer else null,
+                    callerEstimate = if (st.smart) memory.estimateCallerPoints(engine, p, engine.currentPlayer) else null,
+                )
+            }
         }
     }
 
@@ -65,7 +72,8 @@
         val ch = Channel<GameEvent>(Channel.UNLIMITED)
         val pend = AtomicInteger(0)
         events = ch; pending = pend
-        engine.listener = { pend.incrementAndGet(); ch.trySend(it) }
+        memory.reset()
+        engine.listener = { memory.observe(it); pend.incrementAndGet(); ch.trySend(it) }
         pump = scope.launch {
             for (e in ch) {
                 try { dispatch(e) } finally { pend.decrementAndGet() }
@@ -95,7 +103,7 @@
     private suspend fun runAiTurn(i: Int) {
         delay(thinkMs)
         while (engine.phase != Phase.GAME_OVER && engine.current == i) {
-            val action = TongitsAi.chooseAction(engine, i, styleOf(i))
+            val action = TongitsAi.chooseAction(engine, i, styleOf(i), memory)
             if (action is Action.CallFight) {
                 // No meld and no secret meld: nothing to challenge with, so you fold without being asked.
                 humanChallenge = engine.players[humanIndex].canChallenge && ui.askChallenge(i)
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/TableMemory.kt	1970-01-01 00:00:00.000000000 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/TableMemory.kt	2026-11-26 03:30:54.275232010 +0000
@@ -0,0 +1,84 @@
+package com.vclwrnz.tongitstv.game
+
+import kotlin.math.abs
+import kotlin.math.roundToInt
+
+/**
+ * What a sharp human could remember by watching the table: every discard, who threw it, and which cards each player picked up
+ * from the discard pile. It never looks at anyone's hand. Used by the super hardcore AI only.
+ */
+class TableMemory {
+    private val discarded = ArrayList<Card>()
+    private val discardedBy = Array(3) { ArrayList<Card>() }
+    private val pickedUp = Array(3) { ArrayList<Card>() }
+
+    fun reset() {
+        discarded.clear()
+        for (l in discardedBy) l.clear()
+        for (l in pickedUp) l.clear()
+    }
+
+    /** Fed with every game event as it happens. */
+    fun observe(e: GameEvent) {
+        when (e) {
+            is GameEvent.Drew -> if (e.fromDiscard && e.player in 0..2) pickedUp[e.player].add(e.card)
+            is GameEvent.Discarded -> if (!e.toDeck && e.player in 0..2) {
+                discarded.add(e.card)
+                discardedBy[e.player].add(e.card)
+            }
+            else -> {}
+        }
+    }
+
+    /** Every card nobody has shown yet (not discarded, not in a meld on the table, not in my own hand): the stock plus the rivals' hands. */
+    fun unseen(engine: TongitsEngine, myHand: List<Card>): List<Card> {
+        val known = HashSet<Card>(discarded)
+        for (p in engine.players) for (m in p.melds) known.addAll(m.cards)
+        known.addAll(myHand)
+        return fullDeck(engine.jokers).filter { it !in known }
+    }
+
+    private fun averagePoints(pool: List<Card>): Double =
+        if (pool.isEmpty()) 5.0 else pool.sumOf { it.points }.toDouble() / pool.size
+
+    /**
+     * A fair guess at a rival's hand value, from public information only: how many cards they hold, what is still unseen,
+     * and how often they picked up from the pile (someone building melds is left with lighter cards).
+     */
+    fun estimateHandPoints(engine: TongitsEngine, me: PlayerState, rival: PlayerState): Int {
+        val avg = averagePoints(unseen(engine, me.hand))
+        val seat = engine.players.indexOf(rival)
+        val pickups = if (seat in 0..2) pickedUp[seat].size else 0
+        return (rival.hand.size * avg * 0.8 - 2.0 * pickups).coerceAtLeast(0.0).roundToInt()
+    }
+
+    /** A rival who calls a fight has chosen to, so their hand is probably on the light side: a lower guess, capped. */
+    fun estimateCallerPoints(engine: TongitsEngine, me: PlayerState, caller: PlayerState): Int {
+        val avg = averagePoints(unseen(engine, me.hand))
+        return minOf(caller.hand.size * avg * 0.5, 11.0).roundToInt()
+    }
+
+    private fun related(a: Card, b: Card): Boolean =
+        a.rank == b.rank || (a.suit == b.suit && abs(a.rank.order - b.rank.order) in 1..2)
+
+    /**
+     * How risky it is to throw [c]: low when the cards that could join it are all accounted for, high when plenty are
+     * still out there and a rival picked up or kept cards like it (and lower when a rival threw cards like it away).
+     */
+    fun dangerOf(c: Card, engine: TongitsEngine, myIndex: Int): Int {
+        val pool = unseen(engine, engine.players[myIndex].hand)
+        val sameRank = pool.count { it.rank == c.rank }
+        val nearSuit = pool.count { it.suit == c.suit && abs(it.rank.order - c.rank.order) in 1..2 }
+        val wild = pool.count { it.isJoker }
+        val matching = sameRank + nearSuit + wild
+        if (matching < 2) return 0   // nobody can build a meld with this card any more
+        var total = 0
+        for (p in engine.players.indices) {
+            if (p == myIndex || p !in 0..2) continue
+            val wanted = pickedUp[p].count { related(it, c) }
+            val dropped = discardedBy[p].count { related(it, c) }
+            total += (minOf(matching, 4) + 2 * wanted - minOf(dropped, 2)).coerceAtLeast(0)
+        }
+        return (total + 1) / 2
+    }
+}
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-26 03:30:54.186632465 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-26 03:30:54.320934069 +0000
@@ -18,6 +18,7 @@
     val caution: Int = 0,              // discard: how much cards close to the opponents' melds are kept back (safer dumps)
     val noise: Int = 0,                // discard: random wobble, makes a player unpredictable
     val oneMeldEarly: Boolean = false, // early in the round (deck still has 10+ cards) they lay down at most one meld
+    val smart: Boolean = false,        // super hardcore: remembers the table, estimates hands from public information, plans a hidden Tongits
 )
 
 /** The playstyle of each character (by name). Anyone not listed plays [BALANCED]. */
@@ -81,7 +82,7 @@
         "Super Hardcore", s.fightAt + 2, s.challengeAt + 3,
         bluff = 0f, takeChance = 1f, meldChance = 1f, sapawChance = 1f,
         burnFirst = true, pointWeight = maxOf(s.pointWeight, 2),
-        synergyWeight = maxOf(s.synergyWeight, 6), caution = maxOf(s.caution, 6), noise = 0, oneMeldEarly = true,
+        synergyWeight = maxOf(s.synergyWeight, 6), caution = maxOf(s.caution, 6), noise = 0, oneMeldEarly = true, smart = true,
     )
 }
 
@@ -91,11 +92,11 @@
  */
 object TongitsAi {
 
-    fun chooseAction(engine: TongitsEngine, index: Int, style: AiStyle = AiStyles.BALANCED): Action {
+    fun chooseAction(engine: TongitsEngine, index: Int, style: AiStyle = AiStyles.BALANCED, memory: TableMemory? = null): Action {
         val me = engine.players[index]
         return when (engine.phase) {
-            Phase.DRAW -> chooseDraw(engine, me, style)
-            Phase.ACT -> chooseAct(engine, me, index, style)
+            Phase.DRAW -> chooseDraw(engine, me, style, memory)
+            Phase.ACT -> if (style.smart && memory != null) chooseActSmart(engine, me, index, style, memory) else chooseAct(engine, me, index, style)
             Phase.GAME_OVER -> error("Game is over")
         }
     }
@@ -105,8 +106,10 @@
      * cards left probably has a heavy hand, so a heavy hand of our own can still win. Challenge when our points are at or
      * below the fixed nerve limit OR below what we guess the caller holds (guess scaled by this player's nerve).
      */
-    fun wantsToChallenge(me: PlayerState, style: AiStyle = AiStyles.BALANCED, caller: PlayerState? = null): Boolean {
+    fun wantsToChallenge(me: PlayerState, style: AiStyle = AiStyles.BALANCED, caller: PlayerState? = null, callerEstimate: Int? = null): Boolean {
         val mine = me.handPoints()
+        // Super hardcore: accept only when our hand beats a fair guess at theirs (public information only), or is just very light.
+        if (style.smart && callerEstimate != null) return mine <= maxOf(callerEstimate, 3)
         if (mine <= style.challengeAt) return true
         if (caller == null) return false
         val nerve = (style.challengeAt / 14f).coerceIn(0.6f, 1.4f)
@@ -116,17 +119,22 @@
 
     private fun roll(chance: Float) = chance >= 1f || Random.nextFloat() < chance
 
-    private fun chooseDraw(engine: TongitsEngine, me: PlayerState, style: AiStyle): Action {
+    private fun chooseDraw(engine: TongitsEngine, me: PlayerState, style: AiStyle, memory: TableMemory?): Action {
         if (me.canFight) {   // needs a meld on the table and not sapawed
             val v = me.handPoints()
             // We can't see their hands, only how many cards they hold: only fight when ours looks lighter than theirs (5 points a card).
-            val theirs = engine.players.filter { it !== me }.minOf { it.hand.size * 5 }
+            val rivals = engine.players.filter { it !== me }
+            val theirs = if (style.smart && memory != null) rivals.minOf { memory.estimateHandPoints(engine, me, it) } - 1
+            else rivals.minOf { it.hand.size * 5 }
             if (v < theirs && (v <= style.fightAt || (v <= style.fightAt + 6 && style.bluff > 0f && roll(style.bluff)))) return Action.CallFight
         }
         val top = engine.topDiscard
         if (top != null && roll(style.takeChance)) {
+            // Super hardcore never breaks a combo it already holds to take a card.
+            val locked: Set<Card> = if (style.smart) bestMelds(me.hand).flatten().toHashSet() else emptySet()
+            val source = me.hand.filter { it !in locked }
             for (k in 2..3) {
-                val using = me.hand.combinations(k).firstOrNull { Meld.isValid(it + top) }
+                val using = source.combinations(k).firstOrNull { Meld.isValid(it + top) }
                 if (using != null) return Action.TakeDiscard(using)
             }
         }
@@ -165,6 +173,56 @@
         }!!
         return Action.Discard(card)
     }
+
+    /**
+     * Super hardcore turn. It keeps combos hidden in its hand (a hand made only of combos is Tongits, laid down or not), lays
+     * down just one meld to be allowed to fight, and only drops that meld early if the deck is running low. Cards are thrown
+     * by what the table has shown: the safest card first, never one a rival is probably waiting for.
+     */
+    private fun chooseActSmart(engine: TongitsEngine, me: PlayerState, index: Int, style: AiStyle, memory: TableMemory): Action {
+        val combos = bestMelds(me.hand)
+        val inCombos = combos.flatten().toHashSet()
+        val loose = me.hand.filter { it !in inCombos }
+        val layable = combos.filter { Meld.isValid(it) }
+        val hasTable = me.melds.isNotEmpty()
+
+        // Everything left is a combo: laying one down (or throwing a spare card) finishes with Tongits.
+        if (loose.isEmpty()) {
+            if (layable.isNotEmpty()) return Action.MeldCards(layable.first())
+            val finisher = me.hand.firstOrNull { c -> !engine.mustSapaw(c) && deadwoodPoints(me.hand - c) == 0 }
+            if (finisher != null) return Action.Discard(finisher)
+        }
+
+        // Planned surprise Tongits: with a meld already on the table the others stay hidden; without one, hold two or more
+        // while the hand is close to done and the deck is not low.
+        val hold = layable.isNotEmpty() && (hasTable || (combos.size >= 2 && loose.size <= 3 && engine.stock.size >= 8))
+        if (layable.isNotEmpty() && !hold) {
+            return Action.MeldCards(layable.maxByOrNull { m -> m.sumOf { it.points } }!!)
+        }
+
+        // Sapaw only with loose cards, so a hidden combo is never broken up.
+        val canDump = loose.filter { !engine.mustSapaw(it) }
+        if (canDump.isEmpty() || roll(style.sapawChance)) {
+            val seats = engine.players.indices.toList()
+            val order = if (style.burnFirst) seats.filter { it != index } + index else listOf(index) + seats.filter { it != index }
+            for (card in loose) {
+                for (p in order) {
+                    for ((i, meld) in engine.players[p].melds.withIndex()) {
+                        if (meld.canSapaw(card)) return Action.Sapaw(card, p, i)
+                    }
+                }
+            }
+        }
+
+        val others = engine.players.withIndex().filter { it.index != index }.flatMap { (_, pl) -> pl.melds.flatMap { it.cards } }
+        val pool = canDump.filter { !it.isJoker }.ifEmpty { canDump }
+            .ifEmpty { me.hand.filter { !engine.mustSapaw(it) } }.ifEmpty { me.hand }
+        val card = pool.maxByOrNull { c ->
+            c.points * style.pointWeight - style.synergyWeight * synergy(c, me.hand) -
+                style.caution * (danger(c, others) + memory.dangerOf(c, engine, index))
+        }!!
+        return Action.Discard(card)
+    }
 
     private fun synergy(c: Card, hand: List<Card>): Int {
         val others = hand.filter { it != c }
PATCH_EOF
patch -p1 --dry-run < "$T/smart-4_9.patch" >/dev/null || { echo "Patch does not fit this code. Nothing changed."; exit 1; }
patch -p1 < "$T/smart-4_9.patch" && echo "Done: version 4.9 (code 49), smarter super hardcore AI."
