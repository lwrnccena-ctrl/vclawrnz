package com.vclwrnz.server

import io.ktor.server.application.Application
import io.ktor.server.application.install
import io.ktor.server.application.call
import io.ktor.websocket.close
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.response.respondText
import io.ktor.server.routing.get
import io.ktor.server.routing.routing
import io.ktor.server.websocket.WebSockets
import io.ktor.server.websocket.pingPeriod
import io.ktor.server.websocket.timeout
import io.ktor.server.websocket.webSocket
import io.ktor.websocket.Frame
import io.ktor.websocket.readText
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.serialization.decodeFromString
import java.time.Duration
import java.util.concurrent.ConcurrentHashMap

/** All open rooms. */
object Rooms {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val byCode = ConcurrentHashMap<String, Match>()
    private val byUid = ConcurrentHashMap<String, Match>()
    private val letters = "ABCDEFGHJKLMNPQRSTUVWXYZ"

    private fun newCode(): String {
        while (true) {
            val c = (1..4).map { letters.random() }.joinToString("")
            if (!byCode.containsKey(c)) return c
        }
    }

    fun create(quick: Boolean, mode: String): Match {
        val m = Match(newCode(), quick, scope, mode) { done -> byCode.remove(done.code); byUid.values.removeIf { it === done } }
        byCode[m.code] = m
        m.launch()
        return m
    }

    fun find(code: String): Match? = byCode[code.uppercase().trim()]
    fun openQuick(mode: String): Match? = byCode.values.firstOrNull { it.isQuick && it.isOpen && it.mode == mode }
    fun current(uid: String): Match? = byUid[uid]
    fun seat(uid: String, m: Match) { byUid[uid] = m }
    fun unseat(uid: String, m: Match) { byUid.remove(uid, m) }
}

fun main() {
    val port = System.getenv("PORT")?.toIntOrNull() ?: 8080
    embeddedServer(Netty, port = port, host = "0.0.0.0", module = Application::module).start(wait = true)
}

fun Application.module() {
    install(WebSockets) {
        pingPeriod = Duration.ofSeconds(15)
        timeout = Duration.ofSeconds(30)
    }
    routing {
        get("/") { call.respondText("tongits server ok") }          // Cloud Run health check
        webSocket("/ws") {
            var conn: Conn? = null
            var room: Match? = null
            try {
                for (frame in incoming) {
                    if (frame !is Frame.Text) continue
                    val msg = try { Wire.decodeFromString<C2S>(frame.readText()) } catch (_: Exception) { continue }
                    if (conn == null) {
                        if (msg.t != "hello") continue
                        val id = Auth.verify(msg.token, msg.name, msg.pic)
                        if (id == null) { send(Frame.Text(Wire.encodeToString(S2C.serializer(), S2C("error", msg = "Sign-in failed")))); close(); return@webSocket }
                        conn = Conn(this, id)
                        conn.acct = Accounts.get(id.uid)   // your online chips and stats (from the database)
                        // Already in a match (dropped connection, phone restarted)? Put them straight back.
                        Rooms.current(id.uid)?.let { m -> room = m; m.inbox.send(Cmd.Join(conn)) }
                        if (room == null) conn.send(S2C("hello", acct = conn.acct?.dto()))
                        continue
                    }
                    val c = conn
                    when (msg.t) {
                        "create" -> if (room == null) { val m = Rooms.create(quick = false, mode = cleanMode(msg.mode)); room = m; Rooms.seat(c.identity.uid, m); m.inbox.send(Cmd.Join(c)) }
                        "quick" -> if (room == null) { val m = Rooms.openQuick(cleanMode(msg.mode)) ?: Rooms.create(quick = true, mode = cleanMode(msg.mode)); room = m; Rooms.seat(c.identity.uid, m); m.inbox.send(Cmd.Join(c)) }
                        "join" -> if (room == null) {
                            val m = msg.code?.let { Rooms.find(it) }
                            if (m == null) c.send(S2C("error", msg = "No room with that code"))
                            else { room = m; Rooms.seat(c.identity.uid, m); m.inbox.send(Cmd.Join(c)) }
                        }
                        "start" -> room?.inbox?.send(Cmd.Start(c))
                        "act" -> { val a = msg.a; if (a != null) room?.inbox?.send(Cmd.Act(c, msg.id, a)) }
                        "next" -> room?.inbox?.send(Cmd.Next(c))
                        "challenge" -> room?.inbox?.send(Cmd.Answer(c, msg.yes == true))
                        "leave" -> { room?.let { m -> m.inbox.send(Cmd.Leave(c)); Rooms.unseat(c.identity.uid, m) }; room = null }
                    }
                }
            } finally {
                // The phone went away: its seat stays reserved so it can come back; a bot plays meanwhile.
                val c = conn
                val m = room
                if (c != null && m != null) { m.inbox.trySend(Cmd.Leave(c)); if (m.isOpen) Rooms.unseat(c.identity.uid, m) }
            }
        }
    }
}

/** Only the three known modes are accepted; anything else plays Classic. */
fun cleanMode(m: String?): String = if (m == "joker" || m == "time") m else "classic"
