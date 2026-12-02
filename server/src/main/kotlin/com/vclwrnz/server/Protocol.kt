package com.vclwrnz.server

import com.vclwrnz.tongitstv.game.*
import kotlinx.serialization.Serializable

/**
 * The messages between the phone and the server (JSON over a WebSocket). Cards travel as "RANK:SUIT" (e.g. "SEVEN:SPADES", "JOKER:HEARTS").
 *
 * Phone -> server  (C2S), field "t":
 *   hello     token, name        first message; token is "guest:<long random secret>" (everyone plays as a guest)
 *   create                       new private room, you are the host
 *   join      code               join a private room
 *   quick                        quick match (empty seats fill with bots after a few seconds)
 *   start                        host only: start now, empty seats become bots
 *   act       id, a              play a move. id = any unique string (a repeated id is ignored)
 *   challenge yes                answer "fight?" when someone calls a fight
 *   next                         after a round: ready for the next one (the winner deals)
 *   leave                        leave the room
 *
 * Server -> phone  (S2C), field "t":
 *   hello     you                your seat number (0..2) once seated; "resume" = true if you were already in a match
 *   lobby     code, seats        who is in the room
 *   start     events, view       the deal
 *   events    events, view       what just happened (play them through the table animations), then the new full view
 *   ask       caller, deadline   someone called a fight: answer with "challenge"
 *   over      result             round finished (result carries every hand)
 *   error     msg
 */
@Serializable
data class C2S(
    val t: String,
    val token: String? = null,
    val name: String? = null,
    val pic: String? = null,          // hello: small profile picture, base64 JPEG
    val code: String? = null,
    val mode: String? = null,         // create / quick: "classic", "joker" or "time"
    val id: String? = null,
    val a: ActionDto? = null,
    val yes: Boolean? = null,
)

@Serializable
data class ActionDto(val k: String, val cards: List<String> = emptyList(), val card: String? = null, val target: Int = 0, val meld: Int = 0)

@Serializable
data class SeatDto(val name: String, val bot: Boolean, val here: Boolean, val pic: String? = null)   // pic: small profile picture, base64 JPEG (null = none)

@Serializable
data class EventDto(
    val k: String,
    val p: Int = -1,
    val card: String? = null,              // null when this phone is not allowed to see it
    val cards: List<String>? = null,
    val fromDiscard: Boolean = false,
    val toDeck: Boolean = false,
    val target: Int = 0,
    val meld: Int = 0,
    val challengers: List<Int>? = null,
    val result: ResultDto? = null,
)

@Serializable
data class ResultDto(
    val winner: Int, val kind: String, val points: List<Int>, val fighters: List<Int>, val burned: List<Int>,
    val hands: List<List<String>>,
)

/** Everything this player is allowed to know right now. */
@Serializable
data class ViewDto(
    val you: Int,
    val names: List<String>,
    val bots: List<Boolean>,
    val hand: List<String>,
    val handSizes: List<Int>,
    val melds: List<List<List<String>>>,
    val stock: Int,
    val discard: List<String>,
    val current: Int,
    val phase: String,
    val burned: List<Boolean>,
    val deadline: Long,                   // epoch ms by which the current player must act
    val leftMs: Long = 0,                 // the same, as time left from now (clocks on phones differ)
)

/** A player's online account, sent to that player only. */
@Serializable
data class AcctDto(val chips: Int, val games: Int, val wins: Int, val streak: Int, val best: Int)

@Serializable
data class S2C(
    val t: String,
    val you: Int? = null,
    val resume: Boolean? = null,
    val code: String? = null,
    val seats: List<SeatDto>? = null,
    val events: List<EventDto>? = null,
    val view: ViewDto? = null,
    val caller: Int? = null,
    val deadline: Long? = null,
    val result: ResultDto? = null,
    val msg: String? = null,
    val mode: String? = null,          // the room's mode: "classic", "joker" or "time"
    val pics: List<String?>? = null,   // start: every seat's picture (null = none), in seat order
    val acct: AcctDto? = null,         // hello / over: YOUR online chips and stats
    val bals: List<Int>? = null,       // start: every seat's chips before the antes; over: after the round (server seat order)
    val deltas: List<Int>? = null,     // over: what every seat won or lost this round
)

fun Card.code(): String = "${rank.name}:${suit.name}"

fun parseCard(s: String): Card? = try {
    val (r, su) = s.split(":")
    Card(Rank.valueOf(r), Suit.valueOf(su))
} catch (_: Exception) { null }

fun ActionDto.toAction(): Action? { return when (k) {
    "draw" -> Action.DrawStock
    "take" -> cards.map { parseCard(it) ?: return null }.let { Action.TakeDiscard(it) }
    "meld" -> cards.map { parseCard(it) ?: return null }.let { Action.MeldCards(it) }
    "sapaw" -> parseCard(card ?: return null)?.let { Action.Sapaw(it, target, meld) }
    "discard" -> parseCard(card ?: return null)?.let { Action.Discard(it) }
    "fight" -> Action.CallFight
    else -> null
} }

fun GameResult.toDto(hands: List<List<String>>) = ResultDto(winner, kind.name, points, fighters, burned, hands)
