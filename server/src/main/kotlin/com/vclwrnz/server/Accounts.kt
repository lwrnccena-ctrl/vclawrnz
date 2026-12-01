package com.vclwrnz.server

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
