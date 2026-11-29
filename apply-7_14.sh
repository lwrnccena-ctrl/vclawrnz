#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.14: Korea (50,000,000 table) AI gets smarter than super hardcore.
#  - keeps its combos hidden in hand (lays one meld right after the deal, e.g. keeps 7-8-9 of spades when you lay 4-5-6 of spades);
#    loose cards still sapaw as usual
#  - fights by what can really accept: only rivals with a meld on the table or a secret meld count
#  - stops hiding combos when a rival with a light hand could call a fight it could not accept
#  - sheds its heaviest cards first when the deck is nearly gone
# Works from 7.13 or from any earlier 7.14 script. Run from the project root:  sh apply-7_14.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/k0.patch" <<'PATCH_EOF'
--- a/app/build.gradle.kts	2026-11-29 06:53:01.364329936 +0000
+++ b/app/build.gradle.kts	2026-11-29 06:53:01.365733748 +0000
@@ -15,8 +15,8 @@
         applicationId = "com.vclwrnz.tongitstv"
         minSdk = 24
         targetSdk = 34
-        versionCode = 83
-        versionName = "7.13"
+        versionCode = 84
+        versionName = "7.14"
     }
 
     // 1. Differentiate Mobile vs. Lightweight Android TV
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 06:53:01.362247264 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 06:53:01.363333298 +0000
@@ -21,6 +21,7 @@
     val fightNoMeld: Boolean = false,  // hard tables and up: fight at once, however early, when no rival has a meld on the table
     val smart: Boolean = false,        // super hardcore: remembers the table, estimates hands from public information, plans a hidden Tongits
     val supreme: Boolean = false,      // supreme hardcore (on top of smart): sharper hand guesses, counts outs when it throws, breaks a combo to take a card when that leaves less deadwood
+    val holdBack: Boolean = false,     // supreme: after the opening it never has to answer a rival's meld or sapaw a combo onto it, keeps its combos hidden in hand (loose cards still sapaw)
 )
 
 /** The playstyle of each character (by name). Anyone not listed plays [BALANCED]. */
@@ -99,6 +100,12 @@
  * The 50,000,000 bet table (Korea): everything the super hardcore AI does, and more. It guesses a rival's hand more sharply (it learns from
  * what they throw), counts how many unseen cards could still complete a meld before it throws a card, and will break up a combo it holds
  * to take the top discard when that leaves it with less deadwood. It also fights a little earlier and keeps its throws the safest of all.
+ * Right after the deal it may lay down a first meld. After that it is never forced to answer a rival's meld, or to sapaw onto it with a
+ * combo: it keeps its combos hidden in its hand (a surprise Tongits) instead of dropping them (e.g. it keeps 7-8-9 of spades in hand
+ * when you lay 4-5-6 of spades). A loose card that is not part of a combo still sapaws onto the fitting meld as usual.
+ * It also reads fights better than super hardcore: it only weighs the rivals who can really accept (a meld on the table or a secret
+ * meld in hand), stops hiding combos when a rival with a light hand could call a fight it could not accept, and sheds its heaviest
+ * cards first once the deck is nearly gone.
  */
 fun AiStyles.supreme(name: String): AiStyle {
     val s = hard(name)
@@ -106,7 +113,7 @@
         "Supreme Hardcore", s.fightAt + 3, s.challengeAt + 4,
         bluff = 0f, takeChance = 1f, meldChance = 1f, sapawChance = 1f,
         burnFirst = true, pointWeight = maxOf(s.pointWeight, 2),
-        synergyWeight = maxOf(s.synergyWeight, 6), caution = maxOf(s.caution, 8), noise = 0, oneMeldEarly = true, smart = true, fightNoMeld = true, supreme = true,
+        synergyWeight = maxOf(s.synergyWeight, 6), caution = maxOf(s.caution, 8), noise = 0, oneMeldEarly = true, smart = true, fightNoMeld = true, supreme = true, holdBack = true,
     )
 }
 
@@ -148,10 +155,13 @@
             val v = me.handPoints()
             // We can't see their hands, only how many cards they hold: only fight when ours looks lighter than theirs (5 points a card).
             val rivals = engine.players.filter { it !== me }
-            // Nobody else has a meld on the table: they can't accept (barring a secret meld), so the fight wins the round.
-            if (style.fightNoMeld && rivals.all { it.melds.isEmpty() }) return Action.CallFight
-            val theirs = if (style.smart && memory != null) rivals.minOf { if (style.supreme) memory.estimateHandPointsSharp(engine, me, it) else memory.estimateHandPoints(engine, me, it) } - 1
-            else rivals.minOf { it.hand.size * 5 }
+            // Nobody else can accept (no meld on the table; supreme also counts a secret meld in hand), so the fight wins the round.
+            // Supreme only weighs the rivals who can really accept: a rival who must fold cannot beat us.
+            val threats = if (style.supreme) rivals.filter { it.canChallenge } else rivals.filter { it.melds.isNotEmpty() }
+            if (style.fightNoMeld && threats.isEmpty()) return Action.CallFight
+            val judged = if (style.supreme && threats.isNotEmpty()) threats else rivals
+            val theirs = if (style.smart && memory != null) judged.minOf { if (style.supreme) memory.estimateHandPointsSharp(engine, me, it) else memory.estimateHandPoints(engine, me, it) } - 1
+            else judged.minOf { it.hand.size * 5 }
             if (v < theirs && (v <= style.fightAt || (v <= style.fightAt + 6 && style.bluff > 0f && roll(style.bluff)))) return Action.CallFight
         }
         val top = engine.topDiscard
@@ -235,7 +245,15 @@
         // Planned surprise Tongits: with a meld already on the table the others stay hidden; without one, hold two or more
         // while the hand is close to done and the deck is not low.
         val rushFirst = style.fightNoMeld && !hasTable && engine.players.withIndex().none { (i, p) -> i != index && p.melds.isNotEmpty() }
-        val hold = layable.isNotEmpty() && !rushFirst && (hasTable || (combos.size >= 2 && loose.size <= 3 && engine.stock.size >= 8))
+        // Korea: a rival laying down a meld, or a chance to sapaw it, does not force a combo out of its hand. It keeps the combo hidden
+        // (a surprise Tongits) unless the deck is low or a rival is close to going out.
+        val rivalClose = engine.players.withIndex().any { (i, p) -> i != index && p.hand.size <= 3 }
+        // Right after the deal (deck still nearly full) it may lay down a first meld; the holding starts after that.
+        val opening = style.holdBack && !hasTable && engine.stock.size >= 13
+        // ... and not while a rival with a meld on the table and a light hand can call a fight we could not accept (no meld, no secret meld).
+        val fightThreat = engine.players.withIndex().any { (i, p) -> i != index && p.canFight && p.hand.size <= 5 }
+        val patient = style.holdBack && !hasTable && engine.stock.size >= 8 && !rivalClose && (!fightThreat || hasSecretMeld(me.hand))
+        val hold = layable.isNotEmpty() && !rushFirst && !opening && (hasTable || patient || (combos.size >= 2 && loose.size <= 3 && engine.stock.size >= 8))
         if (layable.isNotEmpty() && !hold) {
             return Action.MeldCards(layable.maxByOrNull { m -> m.sumOf { it.points } }!!)
         }
@@ -259,8 +277,10 @@
             .ifEmpty { me.hand.filter { !engine.mustSapaw(it) } }.ifEmpty { me.hand }
         // Supreme also counts the unseen cards that could still turn a card into a meld, and keeps the ones with many outs.
         val unseenNow = if (style.supreme) memory.unseen(engine, me.hand) else emptyList()
+        // Deck nearly gone: the lowest hand wins when it runs out, so supreme sheds its heaviest cards first.
+        val endgame = if (style.supreme && engine.stock.size <= 5) 3 else 1
         val card = pool.maxByOrNull { c ->
-            c.points * style.pointWeight - style.synergyWeight * synergy(c, me.hand) -
+            c.points * style.pointWeight * endgame - style.synergyWeight * synergy(c, me.hand) -
                 style.caution * (danger(c, others) + memory.dangerOf(c, engine, index)) -
                 (if (style.supreme) 2 * memory.outsFor(c, me.hand, unseenNow) else 0)
         }!!
PATCH_EOF
cat > "$T/k1.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 06:53:01.378225834 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 06:53:01.379372400 +0000
@@ -21,7 +21,7 @@
     val fightNoMeld: Boolean = false,  // hard tables and up: fight at once, however early, when no rival has a meld on the table
     val smart: Boolean = false,        // super hardcore: remembers the table, estimates hands from public information, plans a hidden Tongits
     val supreme: Boolean = false,      // supreme hardcore (on top of smart): sharper hand guesses, counts outs when it throws, breaks a combo to take a card when that leaves less deadwood
-    val holdBack: Boolean = false,     // supreme: never has to answer a rival's meld or a sapaw chance, keeps combos and spare sapaw cards in hand instead of dropping everything at once
+    val holdBack: Boolean = false,     // supreme: after the opening it never has to answer a rival's meld or sapaw a combo onto it, keeps its combos hidden in hand (loose cards still sapaw)
 )
 
 /** The playstyle of each character (by name). Anyone not listed plays [BALANCED]. */
@@ -100,8 +100,12 @@
  * The 50,000,000 bet table (Korea): everything the super hardcore AI does, and more. It guesses a rival's hand more sharply (it learns from
  * what they throw), counts how many unseen cards could still complete a meld before it throws a card, and will break up a combo it holds
  * to take the top discard when that leaves it with less deadwood. It also fights a little earlier and keeps its throws the safest of all.
- * It is never forced to answer a rival's meld with one of its own, and it keeps a card that could sapaw in its hand instead of dropping
- * it (it only sapaws to stop a rival from fighting, to finish, or when it has nothing else to throw).
+ * Right after the deal it may lay down a first meld. After that it is never forced to answer a rival's meld, or to sapaw onto it with a
+ * combo: it keeps its combos hidden in its hand (a surprise Tongits) instead of dropping them (e.g. it keeps 7-8-9 of spades in hand
+ * when you lay 4-5-6 of spades). A loose card that is not part of a combo still sapaws onto the fitting meld as usual.
+ * It also reads fights better than super hardcore: it only weighs the rivals who can really accept (a meld on the table or a secret
+ * meld in hand), stops hiding combos when a rival with a light hand could call a fight it could not accept, and sheds its heaviest
+ * cards first once the deck is nearly gone.
  */
 fun AiStyles.supreme(name: String): AiStyle {
     val s = hard(name)
@@ -151,10 +155,13 @@
             val v = me.handPoints()
             // We can't see their hands, only how many cards they hold: only fight when ours looks lighter than theirs (5 points a card).
             val rivals = engine.players.filter { it !== me }
-            // Nobody else has a meld on the table: they can't accept (barring a secret meld), so the fight wins the round.
-            if (style.fightNoMeld && rivals.all { it.melds.isEmpty() }) return Action.CallFight
-            val theirs = if (style.smart && memory != null) rivals.minOf { if (style.supreme) memory.estimateHandPointsSharp(engine, me, it) else memory.estimateHandPoints(engine, me, it) } - 1
-            else rivals.minOf { it.hand.size * 5 }
+            // Nobody else can accept (no meld on the table; supreme also counts a secret meld in hand), so the fight wins the round.
+            // Supreme only weighs the rivals who can really accept: a rival who must fold cannot beat us.
+            val threats = if (style.supreme) rivals.filter { it.canChallenge } else rivals.filter { it.melds.isNotEmpty() }
+            if (style.fightNoMeld && threats.isEmpty()) return Action.CallFight
+            val judged = if (style.supreme && threats.isNotEmpty()) threats else rivals
+            val theirs = if (style.smart && memory != null) judged.minOf { if (style.supreme) memory.estimateHandPointsSharp(engine, me, it) else memory.estimateHandPoints(engine, me, it) } - 1
+            else judged.minOf { it.hand.size * 5 }
             if (v < theirs && (v <= style.fightAt || (v <= style.fightAt + 6 && style.bluff > 0f && roll(style.bluff)))) return Action.CallFight
         }
         val top = engine.topDiscard
@@ -238,11 +245,15 @@
         // Planned surprise Tongits: with a meld already on the table the others stay hidden; without one, hold two or more
         // while the hand is close to done and the deck is not low.
         val rushFirst = style.fightNoMeld && !hasTable && engine.players.withIndex().none { (i, p) -> i != index && p.melds.isNotEmpty() }
-        // Korea: a rival laying down a meld does not force an answer. With one combo and a few loose cards left, keep the combo hidden
+        // Korea: a rival laying down a meld, or a chance to sapaw it, does not force a combo out of its hand. It keeps the combo hidden
         // (a surprise Tongits) unless the deck is low or a rival is close to going out.
         val rivalClose = engine.players.withIndex().any { (i, p) -> i != index && p.hand.size <= 3 }
-        val patient = style.holdBack && !hasTable && loose.size <= 3 && engine.stock.size >= 8 && !rivalClose
-        val hold = layable.isNotEmpty() && !rushFirst && (hasTable || patient || (combos.size >= 2 && loose.size <= 3 && engine.stock.size >= 8))
+        // Right after the deal (deck still nearly full) it may lay down a first meld; the holding starts after that.
+        val opening = style.holdBack && !hasTable && engine.stock.size >= 13
+        // ... and not while a rival with a meld on the table and a light hand can call a fight we could not accept (no meld, no secret meld).
+        val fightThreat = engine.players.withIndex().any { (i, p) -> i != index && p.canFight && p.hand.size <= 5 }
+        val patient = style.holdBack && !hasTable && engine.stock.size >= 8 && !rivalClose && (!fightThreat || hasSecretMeld(me.hand))
+        val hold = layable.isNotEmpty() && !rushFirst && !opening && (hasTable || patient || (combos.size >= 2 && loose.size <= 3 && engine.stock.size >= 8))
         if (layable.isNotEmpty() && !hold) {
             return Action.MeldCards(layable.maxByOrNull { m -> m.sumOf { it.points } }!!)
         }
@@ -255,10 +266,7 @@
             for (card in loose) {
                 for (p in order) {
                     for ((i, meld) in engine.players[p].melds.withIndex()) {
-                        if (!meld.canSapaw(card)) continue
-                        // Korea keeps the card in hand unless the sapaw stops a rival from fighting, finishes the hand, or nothing else can be thrown.
-                        if (style.holdBack && canDump.isNotEmpty() && loose.size > 1 && !(p != index && !engine.players[p].burned)) continue
-                        return Action.Sapaw(card, p, i)
+                        if (meld.canSapaw(card)) return Action.Sapaw(card, p, i)
                     }
                 }
             }
@@ -269,8 +277,10 @@
             .ifEmpty { me.hand.filter { !engine.mustSapaw(it) } }.ifEmpty { me.hand }
         // Supreme also counts the unseen cards that could still turn a card into a meld, and keeps the ones with many outs.
         val unseenNow = if (style.supreme) memory.unseen(engine, me.hand) else emptyList()
+        // Deck nearly gone: the lowest hand wins when it runs out, so supreme sheds its heaviest cards first.
+        val endgame = if (style.supreme && engine.stock.size <= 5) 3 else 1
         val card = pool.maxByOrNull { c ->
-            c.points * style.pointWeight - style.synergyWeight * synergy(c, me.hand) -
+            c.points * style.pointWeight * endgame - style.synergyWeight * synergy(c, me.hand) -
                 style.caution * (danger(c, others) + memory.dangerOf(c, engine, index)) -
                 (if (style.supreme) 2 * memory.outsFor(c, me.hand, unseenNow) else 0)
         }!!
PATCH_EOF
cat > "$T/k2.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 06:53:01.390831271 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 06:53:01.391870799 +0000
@@ -21,7 +21,7 @@
     val fightNoMeld: Boolean = false,  // hard tables and up: fight at once, however early, when no rival has a meld on the table
     val smart: Boolean = false,        // super hardcore: remembers the table, estimates hands from public information, plans a hidden Tongits
     val supreme: Boolean = false,      // supreme hardcore (on top of smart): sharper hand guesses, counts outs when it throws, breaks a combo to take a card when that leaves less deadwood
-    val holdBack: Boolean = false,     // supreme: after the opening it never has to answer a rival's meld, keeps its combos hidden in hand instead of laying them down (loose cards still sapaw)
+    val holdBack: Boolean = false,     // supreme: after the opening it never has to answer a rival's meld or sapaw a combo onto it, keeps its combos hidden in hand (loose cards still sapaw)
 )
 
 /** The playstyle of each character (by name). Anyone not listed plays [BALANCED]. */
@@ -100,9 +100,12 @@
  * The 50,000,000 bet table (Korea): everything the super hardcore AI does, and more. It guesses a rival's hand more sharply (it learns from
  * what they throw), counts how many unseen cards could still complete a meld before it throws a card, and will break up a combo it holds
  * to take the top discard when that leaves it with less deadwood. It also fights a little earlier and keeps its throws the safest of all.
- * Right after the deal it may lay down a first meld. After that it is never forced to answer a rival's meld with one of its own: it keeps
- * its combos hidden in its hand (a surprise Tongits) instead of dropping them. A loose card that is not part of a combo still sapaws
- * onto the fitting meld as usual.
+ * Right after the deal it may lay down a first meld. After that it is never forced to answer a rival's meld, or to sapaw onto it with a
+ * combo: it keeps its combos hidden in its hand (a surprise Tongits) instead of dropping them (e.g. it keeps 7-8-9 of spades in hand
+ * when you lay 4-5-6 of spades). A loose card that is not part of a combo still sapaws onto the fitting meld as usual.
+ * It also reads fights better than super hardcore: it only weighs the rivals who can really accept (a meld on the table or a secret
+ * meld in hand), stops hiding combos when a rival with a light hand could call a fight it could not accept, and sheds its heaviest
+ * cards first once the deck is nearly gone.
  */
 fun AiStyles.supreme(name: String): AiStyle {
     val s = hard(name)
@@ -152,10 +155,13 @@
             val v = me.handPoints()
             // We can't see their hands, only how many cards they hold: only fight when ours looks lighter than theirs (5 points a card).
             val rivals = engine.players.filter { it !== me }
-            // Nobody else has a meld on the table: they can't accept (barring a secret meld), so the fight wins the round.
-            if (style.fightNoMeld && rivals.all { it.melds.isEmpty() }) return Action.CallFight
-            val theirs = if (style.smart && memory != null) rivals.minOf { if (style.supreme) memory.estimateHandPointsSharp(engine, me, it) else memory.estimateHandPoints(engine, me, it) } - 1
-            else rivals.minOf { it.hand.size * 5 }
+            // Nobody else can accept (no meld on the table; supreme also counts a secret meld in hand), so the fight wins the round.
+            // Supreme only weighs the rivals who can really accept: a rival who must fold cannot beat us.
+            val threats = if (style.supreme) rivals.filter { it.canChallenge } else rivals.filter { it.melds.isNotEmpty() }
+            if (style.fightNoMeld && threats.isEmpty()) return Action.CallFight
+            val judged = if (style.supreme && threats.isNotEmpty()) threats else rivals
+            val theirs = if (style.smart && memory != null) judged.minOf { if (style.supreme) memory.estimateHandPointsSharp(engine, me, it) else memory.estimateHandPoints(engine, me, it) } - 1
+            else judged.minOf { it.hand.size * 5 }
             if (v < theirs && (v <= style.fightAt || (v <= style.fightAt + 6 && style.bluff > 0f && roll(style.bluff)))) return Action.CallFight
         }
         val top = engine.topDiscard
@@ -239,12 +245,14 @@
         // Planned surprise Tongits: with a meld already on the table the others stay hidden; without one, hold two or more
         // while the hand is close to done and the deck is not low.
         val rushFirst = style.fightNoMeld && !hasTable && engine.players.withIndex().none { (i, p) -> i != index && p.melds.isNotEmpty() }
-        // Korea: a rival laying down a meld does not force an answer. With one combo and a few loose cards left, keep the combo hidden
+        // Korea: a rival laying down a meld, or a chance to sapaw it, does not force a combo out of its hand. It keeps the combo hidden
         // (a surprise Tongits) unless the deck is low or a rival is close to going out.
         val rivalClose = engine.players.withIndex().any { (i, p) -> i != index && p.hand.size <= 3 }
         // Right after the deal (deck still nearly full) it may lay down a first meld; the holding starts after that.
         val opening = style.holdBack && !hasTable && engine.stock.size >= 13
-        val patient = style.holdBack && !hasTable && loose.size <= 3 && engine.stock.size >= 8 && !rivalClose
+        // ... and not while a rival with a meld on the table and a light hand can call a fight we could not accept (no meld, no secret meld).
+        val fightThreat = engine.players.withIndex().any { (i, p) -> i != index && p.canFight && p.hand.size <= 5 }
+        val patient = style.holdBack && !hasTable && engine.stock.size >= 8 && !rivalClose && (!fightThreat || hasSecretMeld(me.hand))
         val hold = layable.isNotEmpty() && !rushFirst && !opening && (hasTable || patient || (combos.size >= 2 && loose.size <= 3 && engine.stock.size >= 8))
         if (layable.isNotEmpty() && !hold) {
             return Action.MeldCards(layable.maxByOrNull { m -> m.sumOf { it.points } }!!)
@@ -269,8 +277,10 @@
             .ifEmpty { me.hand.filter { !engine.mustSapaw(it) } }.ifEmpty { me.hand }
         // Supreme also counts the unseen cards that could still turn a card into a meld, and keeps the ones with many outs.
         val unseenNow = if (style.supreme) memory.unseen(engine, me.hand) else emptyList()
+        // Deck nearly gone: the lowest hand wins when it runs out, so supreme sheds its heaviest cards first.
+        val endgame = if (style.supreme && engine.stock.size <= 5) 3 else 1
         val card = pool.maxByOrNull { c ->
-            c.points * style.pointWeight - style.synergyWeight * synergy(c, me.hand) -
+            c.points * style.pointWeight * endgame - style.synergyWeight * synergy(c, me.hand) -
                 style.caution * (danger(c, others) + memory.dangerOf(c, engine, index)) -
                 (if (style.supreme) 2 * memory.outsFor(c, me.hand, unseenNow) else 0)
         }!!
PATCH_EOF
cat > "$T/k3.patch" <<'PATCH_EOF'
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 06:53:01.403553341 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 06:53:01.404581570 +0000
@@ -103,6 +103,9 @@
  * Right after the deal it may lay down a first meld. After that it is never forced to answer a rival's meld, or to sapaw onto it with a
  * combo: it keeps its combos hidden in its hand (a surprise Tongits) instead of dropping them (e.g. it keeps 7-8-9 of spades in hand
  * when you lay 4-5-6 of spades). A loose card that is not part of a combo still sapaws onto the fitting meld as usual.
+ * It also reads fights better than super hardcore: it only weighs the rivals who can really accept (a meld on the table or a secret
+ * meld in hand), stops hiding combos when a rival with a light hand could call a fight it could not accept, and sheds its heaviest
+ * cards first once the deck is nearly gone.
  */
 fun AiStyles.supreme(name: String): AiStyle {
     val s = hard(name)
@@ -152,10 +155,13 @@
             val v = me.handPoints()
             // We can't see their hands, only how many cards they hold: only fight when ours looks lighter than theirs (5 points a card).
             val rivals = engine.players.filter { it !== me }
-            // Nobody else has a meld on the table: they can't accept (barring a secret meld), so the fight wins the round.
-            if (style.fightNoMeld && rivals.all { it.melds.isEmpty() }) return Action.CallFight
-            val theirs = if (style.smart && memory != null) rivals.minOf { if (style.supreme) memory.estimateHandPointsSharp(engine, me, it) else memory.estimateHandPoints(engine, me, it) } - 1
-            else rivals.minOf { it.hand.size * 5 }
+            // Nobody else can accept (no meld on the table; supreme also counts a secret meld in hand), so the fight wins the round.
+            // Supreme only weighs the rivals who can really accept: a rival who must fold cannot beat us.
+            val threats = if (style.supreme) rivals.filter { it.canChallenge } else rivals.filter { it.melds.isNotEmpty() }
+            if (style.fightNoMeld && threats.isEmpty()) return Action.CallFight
+            val judged = if (style.supreme && threats.isNotEmpty()) threats else rivals
+            val theirs = if (style.smart && memory != null) judged.minOf { if (style.supreme) memory.estimateHandPointsSharp(engine, me, it) else memory.estimateHandPoints(engine, me, it) } - 1
+            else judged.minOf { it.hand.size * 5 }
             if (v < theirs && (v <= style.fightAt || (v <= style.fightAt + 6 && style.bluff > 0f && roll(style.bluff)))) return Action.CallFight
         }
         val top = engine.topDiscard
@@ -244,7 +250,9 @@
         val rivalClose = engine.players.withIndex().any { (i, p) -> i != index && p.hand.size <= 3 }
         // Right after the deal (deck still nearly full) it may lay down a first meld; the holding starts after that.
         val opening = style.holdBack && !hasTable && engine.stock.size >= 13
-        val patient = style.holdBack && !hasTable && engine.stock.size >= 8 && !rivalClose
+        // ... and not while a rival with a meld on the table and a light hand can call a fight we could not accept (no meld, no secret meld).
+        val fightThreat = engine.players.withIndex().any { (i, p) -> i != index && p.canFight && p.hand.size <= 5 }
+        val patient = style.holdBack && !hasTable && engine.stock.size >= 8 && !rivalClose && (!fightThreat || hasSecretMeld(me.hand))
         val hold = layable.isNotEmpty() && !rushFirst && !opening && (hasTable || patient || (combos.size >= 2 && loose.size <= 3 && engine.stock.size >= 8))
         if (layable.isNotEmpty() && !hold) {
             return Action.MeldCards(layable.maxByOrNull { m -> m.sumOf { it.points } }!!)
@@ -269,8 +277,10 @@
             .ifEmpty { me.hand.filter { !engine.mustSapaw(it) } }.ifEmpty { me.hand }
         // Supreme also counts the unseen cards that could still turn a card into a meld, and keeps the ones with many outs.
         val unseenNow = if (style.supreme) memory.unseen(engine, me.hand) else emptyList()
+        // Deck nearly gone: the lowest hand wins when it runs out, so supreme sheds its heaviest cards first.
+        val endgame = if (style.supreme && engine.stock.size <= 5) 3 else 1
         val card = pool.maxByOrNull { c ->
-            c.points * style.pointWeight - style.synergyWeight * synergy(c, me.hand) -
+            c.points * style.pointWeight * endgame - style.synergyWeight * synergy(c, me.hand) -
                 style.caution * (danger(c, others) + memory.dangerOf(c, engine, index)) -
                 (if (style.supreme) 2 * memory.outsFor(c, me.hand, unseenNow) else 0)
         }!!
PATCH_EOF
P=""
for c in "$T/k0.patch" "$T/k1.patch" "$T/k2.patch" "$T/k3.patch"; do
  if patch -p1 --dry-run < "$c" >/dev/null 2>&1; then P="$c"; break; fi
done
[ -n "$P" ] || { echo "Source does not match 7.13 or an earlier 7.14. Nothing changed."; exit 1; }
patch -p1 < "$P" || exit 1
rm -f app/src/main/java/com/vclwrnz/tongitstv/game/*.orig
echo "Done: 7.14. Commit and push (git add -A && git commit -m 'korea ai smarter 7.14' && git push)."
