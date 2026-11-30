# Tongits online server

Kotlin (Ktor) server that plays the real game: it runs the SAME `TongitsEngine`, `TongitsAi` and `TableMemory` files as the
phone app (copied in at build time from `app/src/main/java/.../game`), so online and offline never disagree about the rules.

* The deck, the shuffle and every hidden hand live only on the server. A phone only receives what it may see.
* Empty seats are filled by the same bots you play offline. A bot also covers anyone who times out or disconnects.
* Quick match: waits 10 s for people, then bots fill the seats. Private room: share the 4-letter code, host presses start.

## Try it on your computer
    cd server
    gradle run                     # needs JDK 17 and Gradle; listens on :8080
Connect any WebSocket client to `ws://localhost:8080/ws` and send, one JSON per line:
    {"t":"hello","token":"guest:0123456789abcdef0123456789abcdef","name":"Anna"}
    {"t":"create"}                 -> {"t":"hello","you":0,"code":"ABCD"} then a "lobby"
    {"t":"start"}                  -> "start" with the deal (your own cards only), then "events" as the bots play
    {"t":"act","id":"1","a":{"k":"draw"}}
    {"t":"act","id":"2","a":{"k":"discard","card":"SEVEN:SPADES"}}
Other moves: `{"k":"take","cards":[..]}`, `{"k":"meld","cards":[..]}`, `{"k":"sapaw","card":"..","target":1,"meld":0}`, `{"k":"fight"}`.
Answer a fight with `{"t":"challenge","yes":true}`.

## Put it online (Google Cloud Run, same Google project as your Firebase)
    gcloud run deploy tongits-server --source . --region asia-southeast1 --min-instances 1 --allow-unauthenticated --timeout 3600
(run it from the repo root with `--source .`, or build with `docker build -f server/Dockerfile .`). `--min-instances 1` keeps the
server warm so running games are not lost. Everyone plays as a guest (a random secret kept on the phone), so no Firebase or sign-in is needed on either the phone or the TV.

## After deploying
Put the server address in `gradle.properties` (`serverUrl=wss://YOUR-SERVICE.a.run.app/ws`) and rebuild the app.

## Not done yet
* Saving a running match so a server restart does not end it (in-memory for now), chips and stats on the server, ranking.
