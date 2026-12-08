# Tongits TV

Android TV Tongits game (you vs 2 AI). Kotlin + Jetpack Compose, no art or sound files:
cards are drawn in code and sound effects are synthesized.

## Build with GitHub (no Android Studio needed)
1. Push this folder to a GitHub repo (branch `main`, keep the `.github` folder).
2. **Actions** -> **Build APK** runs on every push (or press *Run workflow*) and builds the **release** APK.
3. Open the finished run and download the artifact **Tongits-apk** (a zip with `app-release.apk`).
4. Install it on the TV: Send Files to TV, a USB stick, or `adb install app-release.apk`.

The release APK is signed with your release keystore when the repository secrets are set (see below). Without them it falls back to the debug key.

## Release signing (one-time setup)
Store these in **Settings** -> **Secrets and variables** -> **Actions**:
- `KEYSTORE_BASE64`: the keystore file, base64-encoded (`base64 -w 0 release.jks`)
- `KEYSTORE_PASSWORD`: the keystore password
- `KEY_ALIAS`: the key alias
- `KEY_PASSWORD`: the key password

Keep the `.jks` file and its passwords backed up somewhere safe. Every update must be signed with the same key, and each new build needs a higher `versionCode` in `app/build.gradle.kts`.

## Main page: Classic or Joker Saga
- The app opens on a main page that shares the bet selection's look (casino shield reading CHOOSE MODE, crimson band, your portrait and balance at the bottom): **CLASSIC** (the normal 52-card game) or **JOKER SAGA**. D-pad left/right picks, OK plays. Picking a mode slides the tiles out to the left and the bet selection in from the right; Back on the bet selection slides back. Back on the table returns to the main page; Back on the main page exits.
- Launcher icon (adaptive, `mipmap-anydpi-v26` + legacy PNGs) and the Android TV banner (`drawable-xhdpi/banner.png`, 640x360) use the same ace-of-spades artwork.
- Pick a mode, then the bet (100, 200, 500 or 1000) and two opponents on one landscape screen. Tap a bet card, tap two opponent tiles (or RANDOM), then PLAY. Back returns to the main page.
- Each mode keeps its own chip balance and Hitter's Pot.
- **Joker Saga rules**: 2 jokers (one black, one red) are added to the deck, 54 cards. A joker never melds: it cannot be laid down, sapawed, or used to take a discard, so it always stays in your hand. A joker still in your hand at the end of a round costs 15 points. You can dump a joker, and it goes back into the deck at a random spot so it can be drawn again. While the deck holds only jokers, a dumped joker stays on the pile instead, so the round can end. Jokers never count toward a secret meld. The AI dumps its jokers first.

## Opponent playstyles
Every character plays differently (AiStyles in TongitsAi.kt; the style is not shown at the table). Each style is a row of dials: when to call FIGHT, when to accept one, how often they bluff, take discards, hide melds or sapaw, whether they sapaw your melds first (stops you fighting), and how careful their dumps are.
- Merly: Careful (fights late, careful dumps). Carlos: Balanced. Lwrnz: Rusher (fights early, burns your melds). Magda: Hoarder (hides melds, hunts a surprise Tongits). Mizche: Gambler (bluffs, unpredictable). Kaylot: Nervous (folds a lot). Bogsie: Bully (sapaws your melds first).
- Dante: Patient (hides melds, safe dumps). Jolo: Opportunist. Vic: Calculator (safest dumps). Tonyo: Builder (keeps pairs). Lea: Defender (hard to hurt).
- A new character without a row plays Balanced. To tune one, edit its row in AiStyles.

## Controls (remote)
- D-pad moves focus, OK presses. OK on a hand card selects / unselects it.
- DRAW: take from the deck (or OK on the deck). TAKE: select 2-3 cards that make a meld with the top discard, then TAKE.
- MELD: lay down the selected cards (nothing selected = lays down your best combo).
- SAPAW: select one or more cards; they all go onto the first meld that accepts them. Meld, sapaw and discard only work after you draw. DISCARD: select one card. Sapaw is mandatory for the card you dump: you cannot discard a card that fits a meld on the table (other cards in your hand do not matter).
- FIGHT: hold OK for about half a second at the start of your turn. FIGHT and BEST / SUITS / RANKS are skipped by the D-pad.
- Number keys: 0 opens/closes the dumped cards (the pile is skipped by the D-pad), 1 cycles the sort, 2 DRAW, 3 TAKE, 4 MELD, 5 SAPAW, 6 DISCARD.
- 0 shows every dumped card. Back (or 0 again) closes it.

## Rules added
- If more than one meld can take your sapaw, the fitting melds are highlighted and you pick one with the D-pad + OK (Back cancels).
- Burn: having a meld sapawed stops you fighting on your next turn only; after that turn you can fight again unless you get sapawed again.
- When the deck runs out, anyone with no meld on the table is burned and cannot win; lowest hand among the rest wins.
- Secret meld: four of a kind, or a same-suit run of 5+ (SECRET_RUN_LENGTH in Models.kt), in your hand. You still need a meld on the table to START a fight, but a secret meld lets you accept an opponent's fight (and keeps you from being burned when the deck runs out). Without a meld or a secret meld you must fold when an opponent fights. A "SECRET MELD" tag shows under FIGHT.
- Chow hint: while you can still draw, any of your cards that can combine (2-3 cards) with the top discard to take it are tinted light sky blue.
- The player whose turn it is gets a steady rectangle: blue for opponents, yellow for you.
- Bet: the stake you pick before a game (100, 200, 500 or 1000) is what every player puts in each round, so the bet is 3 times the stake. Whoever wins the round takes it, however they win. The stake also sets the Hitter's Pot ante and the ace value (a tenth of the stake per ace).
- Hitter's Pot (two hits) is a separate pot. Every round each player also adds the stake to it, so at a stake of 100 it grows 300, 600, 900... A hit is any win: Tongits, a fight, or the deck running out. Two hits in a row by the same player take the whole Hitter's Pot, and only then does it reset to 300. Someone else winning breaks the streak but does not reset the pot. The same applies to the AI players.
- Sounds: res/raw has dealingcards, draw, opponentsturn, myturns, selectingcards, dropmeld, sapaw, dump, fight (you call it), opponentfight (an opponent calls it) and fold (played when someone folds to a fight), all converted from your clips; flip, win, lose and click are still synthesized.
- Opponents: you pick two from ROSTER (Characters.kt) on the bet screen, and RANDOM picks them for you, each with a profile picture drawn in code. Add more characters to ROSTER to grow the pool.
- CHANGE TABLE (on the result screen, or in the table view after a round) seats two other opponents picked at random, with fresh balances and no hit streak. The Hitter's Pot carries on, and the next round is dealt straight away.
- Bogsie is a grandmother (lola). Her lines are all Tagalog and gentle (bogsieLines in Characters.kt). Her picture is assets/avatars/bogsie.jpg.
- After a round: VIEW hides the result so you can see the whole table with everyone's hand open. The Bet and Hitter's Pot panels are hidden, and the dumped cards (oldest to latest) and the remaining deck are fanned out in two rows in the middle of the table; the last card of each row (latest dump / next draw) is pink. Back / RESULTS returns to the result.

## Time Trial mode (third tile on the main page)
- The main page now has three tiles: CLASSIC, JOKER SAGA and TIME TRIAL (52 cards, no jokers). The TIME TRIAL tile (assets/tiles/tile_time.png, drawn by tools/make_tiles.py) shows your BEST STREAK and FASTEST WIN. It has its own Hitter's Pot; the balance is shared like the other modes.
- **Turn clock**: 15 seconds for your whole turn (draw and discard). The bar above the action buttons drains, goes red over the last 5 seconds and ticks softly. Every 3 of your turns in a round the clock loses 1 second, down to 7 (TRIAL_TURN_SECONDS / TRIAL_MIN_SECONDS in TableState.kt).
- **Timeout**: the game plays the turn for you (draws if you had not, then dumps your heaviest card that is not in a combo and does not fit a meld) and you pay a fine of 10% of the stake into the Hitter's Pot (TRIAL_FINE_PERCENT). The round is never forfeited. A timeout also resets your hot streak.
- **Freeze**: 2 per round. Key 9 (or tap the clock bar) stops your clock for 5 seconds; the bar turns blue.
- **Hot streak**: every turn you finish with at least half of its clock left adds one step; when you win a round, what you won gets +10% per step (x1.1 ... x1.5, up to 5 steps).
- **Fights**: when an opponent calls a fight you have 10 seconds to challenge or fold; no answer folds.
- **Faster opponents**: they think and move faster in this mode (same difficulty as the bet).
- **Records**: best streak and fastest win (seconds from your first clock of the round to the end) are saved between launches and shown on the tile.

## Settings
- The SETTINGS button (main page, top right) opens a page of switches, saved between launches: Speech, Mandatory sapaw, Value of ace, Value of king, Value of 4 of a kind. D-pad up/down moves, OK switches, Back closes. Switching a value off means that bonus is neither counted nor paid at the end of a round; switching Mandatory sapaw off lets you (and the AI) discard a card that fits a meld.

## Coins
- Coins are a rare second currency, shown in a pill beside your chip balance. **1 coin swaps for 100,000 chips**: on the main page press D-pad down to SWAP and OK (one coin per press). Coins are saved between launches and shared by both modes.
- How you get coins: 1 coin as a welcome gift on a brand new player's first launch; 1 coin the first time your balance climbs into each higher bet (200, 1,000, 5,000 and so on, each bet pays once, ever); and a rare chance (about 1 round in 80) that a coin turns up in the deck at the end of a round. Swapping coins into chips does not pay tier coins, those are earned by playing your way up.
- Tune it at the top of TableState.kt: COIN_CHIPS, COIN_DECK_CHANCE, COIN_WELCOME, COIN_PER_TIER.
- The coin is drawn in code (CoinIcon in TableScreen.kt): a premium gold coin with a reeded rim, a ring of beads, a small star and the letters MVC engraved on its face.

## Google account save (Firebase)
- Settings has a GOOGLE ACCOUNT row (SIGN IN / LINKED). Signed in, your chips, coins and rounds are saved to your Google account after every round (and after a swap) and loaded when you sign in on this or another device. The copy with more rounds played wins. The first time the game opens it asks the player to sign in (they can decline and use Settings later; ASK_EVERY_LAUNCH in CloudSave.kt asks on every launch).
- It switches on when `app/google-services.json` exists. Without that file the game builds and runs as before and the row says it isn't set up. No Play Console account is needed.
- Free setup at console.firebase.google.com: 1) Add project. 2) Build -> Authentication -> Sign-in method -> Google: enable it. 3) Build -> Firestore Database -> Create database, then Rules, paste: `rules_version = '2'; service cloud.firestore { match /databases/{db}/documents { match /players/{uid} { allow read, write: if request.auth != null && request.auth.uid == uid; } } }` and Publish. 4) Project settings -> Add app -> Android: package `com.vclwrnz.tongitstv` and the SHA-1 of the key that signs your APK (`keytool -list -v -keystore release.jks`; the throwaway debug key changes and won't work). 5) Download `google-services.json` AFTER steps 2 and 4 and put it in the `app/` folder.
- Google sign-in is made for phones and tablets; on Android TV it may not be available, so test it on the mobile build.

## Turn order
- Turns and the deal go counter-clockwise: you, then the right opponent, then the left opponent.

## Lean TV build
- The TV build leaves out Google sign-in and cloud save (Firebase and the Google libraries are only in the phone build), so it is smaller and starts faster on a TV box. Its progress saves on the box. The phone build keeps the Google account row.
- The real code is in `app/src/mobile/.../game/CloudSave.kt`; the TV build uses the empty stand-in in `app/src/tv/.../game/CloudSave.kt`.

## Speed and size
- Baseline profile (`app/src/main/baseline-prof.txt`): Android compiles the game's code at install, so it opens faster and has no first-run stutter on weak TV boxes. If a build ever fails at `compileReleaseArtProfile`, delete that file.
- The 7 biggest sound clips are OGG (about 4 MB smaller); the short effects stay WAV so they play instantly.

## Opening loading screen
- On every launch a black (AMOLED) loading screen prepares the bet photos, avatars, the emoji font and waits for the recorded sounds, with a thin gold line that follows the real progress and four small aces that light up as it passes them. It lasts at least 1.4 s, never more than 6 s, then fades into the game. Code: `ui/LoadingScreen.kt`; caches in `Characters.kt` (avatars) and `MenuScreen.kt` (bet photos).

## Interaction switch
- Settings, first row: Interaction on = the opponents react during play (bubble lines, and out loud if Speech is on); off = they stay quiet. Speech is the second row. Both are saved between launches.

## Graphics LOW
- Settings, Graphics: LOW also removes the weave texture from the table (opponents' bar, red lanes, green felt become plain colours and gradients), on top of lighter shadows and a still menu. HIGH is unchanged. (LOW also removes the texture.)

## Elisabeth's voice
- All six talking clips have a voice line: hello, lets_play, how_is_your_day, welcome_back, good_luck, nice_to_meet_you (`app/src/main/res/raw/voice_<clip>.ogg`, mono OGG, about 12 KB each).
- The voice starts together with the words of her speech card (first time of `TALK_TIME` in Mascot.kt) and is cut off if she is tapped into another clip or leaves the screen. It follows the master volume and the SFX slider.
- To add a voice: put `voice_<clip>.ogg` in `res/raw`, add `ids["v_<clip>"]` in `SoundFx.init`, add the clip to `VOICED` in Mascot.kt, and set its times in `TALK_TIME`.

## Mascots and downloads
- Settings > Display > Mascot switches between the mascots that are on the device. Each mascot is a `MascotSet` in Mascot.kt (folder, fps, frame counts, crops, reactions, speech times, voice clips, `pack` id and `starter` clips). The choice is saved (`set_mascot`).
- Elisabeth (`assets/mascot`, 30 fps, 19 clips): only her starter clips (`idle_a`, `hello`, about 4 MB) are inside the APK. The rest comes with her pack. Rose Oriana (20 fps, 8 clips: idle_a, idle_b, wave, happy, shy, think, hello, good_luck) is only in her pack.
- Settings > DOWNLOADS (`Packs.kt`) fetches `manifest.json` from the latest release of github.com/lwrnccena-ctrl/vclawrnz-assets, downloads the zip (it resumes), checks its sha256, unpacks only pictures into `filesDir/packs/<dir>` and writes `packs/<id>.ok`. The loaders in Mascot.kt read `filesDir/packs` first and `assets` second.
- A clip a mascot does not have on the device is replaced by its `fallback` clip (or hello), and sleepy / petted are skipped.
- To publish new or changed art: zip the folder (`zip -0 -r mascot_x.zip mascot_x`), update `manifest.json` (bytes and sha256) and upload both with `gh release upload packs-1 ... --clobber -R lwrnccena-ctrl/vclawrnz-assets`. Add the pack to `Packs.LIST` and a `MascotSet`.
- Rose's pictures use a wider camera (7 px per cm instead of 8) because of her hair; the frame is still 840 x 600.
