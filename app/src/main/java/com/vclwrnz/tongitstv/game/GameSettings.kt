package com.vclwrnz.tongitstv.game

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/** House rules you can switch on or off in the settings page (saved between launches). Everything is on by default. */
object GameSettings {
    private var prefs: SharedPreferences? = null

    /** On: you can't discard a card that fits a meld on the table (it has to be sapawed). Off: you can. */
    var mandatorySapaw by mutableStateOf(true)
        private set
    /** On: every ace you keep is paid by each opponent. */
    var aceBonus by mutableStateOf(true)
        private set
    /** On: every king you keep is paid by each opponent. */
    var kingBonus by mutableStateOf(true)
        private set
    /** On: every four of a kind kept in hand is paid by each opponent. */
    var quadBonus by mutableStateOf(true)
        private set
    /** Off = High graphics (every shadow and glow). On = Low graphics: lighter shadows and fewer particles, smoother on a weak TV. */
    var lowGraphics by mutableStateOf(false)
        private set

    fun load(ctx: Context) {
        val p = ctx.getSharedPreferences("tongits", Context.MODE_PRIVATE)
        prefs = p
        mandatorySapaw = p.getBoolean("set_sapaw", true)
        aceBonus = p.getBoolean("set_ace", true)
        kingBonus = p.getBoolean("set_king", true)
        quadBonus = p.getBoolean("set_quad", true)
        lowGraphics = p.getBoolean("set_low_gfx", false)
    }

    fun updateMandatorySapaw(v: Boolean) { mandatorySapaw = v; prefs?.edit()?.putBoolean("set_sapaw", v)?.apply() }
    fun updateAceBonus(v: Boolean) { aceBonus = v; prefs?.edit()?.putBoolean("set_ace", v)?.apply() }
    fun updateKingBonus(v: Boolean) { kingBonus = v; prefs?.edit()?.putBoolean("set_king", v)?.apply() }
    fun updateQuadBonus(v: Boolean) { quadBonus = v; prefs?.edit()?.putBoolean("set_quad", v)?.apply() }
    fun updateLowGraphics(v: Boolean) { lowGraphics = v; prefs?.edit()?.putBoolean("set_low_gfx", v)?.apply() }
}
