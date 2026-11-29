#!/data/data/com.termux/files/usr/bin/sh
# TongitsTV 7.14: Korea (50,000,000 table) AI no longer has to answer your meld or a sapaw chance. It keeps combos hidden in
# its hand (a surprise Tongits) and keeps spare sapaw cards instead of dropping everything at once.
# Run from the project root (needs 7.13):  sh apply-7_14.sh
command -v patch >/dev/null 2>&1 || { echo "Install patch first: pkg install patch"; exit 1; }
[ -f app/build.gradle.kts ] || { echo "Run this from the project root."; exit 1; }
grep -q 'versionName = "7.13"' app/build.gradle.kts || { echo "Needs 7.13. Nothing changed."; exit 1; }
T="${PREFIX:-/data/data/com.termux/files/usr}/tmp"; mkdir -p "$T"
cat > "$T/korea.patch" <<'PATCH_EOF'
--- a/app/build.gradle.kts	2026-11-29 03:54:32.271577676 +0000
+++ b/app/build.gradle.kts	2026-11-29 03:54:32.272577938 +0000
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
--- a/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 03:54:32.269136098 +0000
+++ b/app/src/main/java/com/vclwrnz/tongitstv/game/TongitsAi.kt	2026-11-29 03:54:32.270517318 +0000
@@ -21,6 +21,7 @@
     val fightNoMeld: Boolean = false,  // hard tables and up: fight at once, however early, when no rival has a meld on the table
     val smart: Boolean = false,        // super hardcore: remembers the table, estimates hands from public information, plans a hidden Tongits
     val supreme: Boolean = false,      // supreme hardcore (on top of smart): sharper hand guesses, counts outs when it throws, breaks a combo to take a card when that leaves less deadwood
+    val holdBack: Boolean = false,     // supreme: never has to answer a rival's meld or a sapaw chance, keeps combos and spare sapaw cards in hand instead of dropping everything at once
 )
 
 /** The playstyle of each character (by name). Anyone not listed plays [BALANCED]. */
@@ -99,6 +100,8 @@
  * The 50,000,000 bet table (Korea): everything the super hardcore AI does, and more. It guesses a rival's hand more sharply (it learns from
  * what they throw), counts how many unseen cards could still complete a meld before it throws a card, and will break up a combo it holds
  * to take the top discard when that leaves it with less deadwood. It also fights a little earlier and keeps its throws the safest of all.
+ * It is never forced to answer a rival's meld with one of its own, and it keeps a card that could sapaw in its hand instead of dropping
+ * it (it only sapaws to stop a rival from fighting, to finish, or when it has nothing else to throw).
  */
 fun AiStyles.supreme(name: String): AiStyle {
     val s = hard(name)
@@ -106,7 +109,7 @@
         "Supreme Hardcore", s.fightAt + 3, s.challengeAt + 4,
         bluff = 0f, takeChance = 1f, meldChance = 1f, sapawChance = 1f,
         burnFirst = true, pointWeight = maxOf(s.pointWeight, 2),
-        synergyWeight = maxOf(s.synergyWeight, 6), caution = maxOf(s.caution, 8), noise = 0, oneMeldEarly = true, smart = true, fightNoMeld = true, supreme = true,
+        synergyWeight = maxOf(s.synergyWeight, 6), caution = maxOf(s.caution, 8), noise = 0, oneMeldEarly = true, smart = true, fightNoMeld = true, supreme = true, holdBack = true,
     )
 }
 
@@ -235,7 +238,11 @@
         // Planned surprise Tongits: with a meld already on the table the others stay hidden; without one, hold two or more
         // while the hand is close to done and the deck is not low.
         val rushFirst = style.fightNoMeld && !hasTable && engine.players.withIndex().none { (i, p) -> i != index && p.melds.isNotEmpty() }
-        val hold = layable.isNotEmpty() && !rushFirst && (hasTable || (combos.size >= 2 && loose.size <= 3 && engine.stock.size >= 8))
+        // Korea: a rival laying down a meld does not force an answer. With one combo and a few loose cards left, keep the combo hidden
+        // (a surprise Tongits) unless the deck is low or a rival is close to going out.
+        val rivalClose = engine.players.withIndex().any { (i, p) -> i != index && p.hand.size <= 3 }
+        val patient = style.holdBack && !hasTable && loose.size <= 3 && engine.stock.size >= 8 && !rivalClose
+        val hold = layable.isNotEmpty() && !rushFirst && (hasTable || patient || (combos.size >= 2 && loose.size <= 3 && engine.stock.size >= 8))
         if (layable.isNotEmpty() && !hold) {
             return Action.MeldCards(layable.maxByOrNull { m -> m.sumOf { it.points } }!!)
         }
@@ -248,7 +255,10 @@
             for (card in loose) {
                 for (p in order) {
                     for ((i, meld) in engine.players[p].melds.withIndex()) {
-                        if (meld.canSapaw(card)) return Action.Sapaw(card, p, i)
+                        if (!meld.canSapaw(card)) continue
+                        // Korea keeps the card in hand unless the sapaw stops a rival from fighting, finishes the hand, or nothing else can be thrown.
+                        if (style.holdBack && canDump.isNotEmpty() && loose.size > 1 && !(p != index && !engine.players[p].burned)) continue
+                        return Action.Sapaw(card, p, i)
                     }
                 }
             }
PATCH_EOF
patch -p1 --dry-run < "$T/korea.patch" >/dev/null || { echo "Source does not match 7.13. Nothing changed."; exit 1; }
patch -p1 < "$T/korea.patch" || exit 1
rm -f app/src/main/java/com/vclwrnz/tongitstv/game/*.orig
echo "Done: 7.14. Commit and push (git add -A && git commit -m 'korea ai holds back 7.14' && git push)."
