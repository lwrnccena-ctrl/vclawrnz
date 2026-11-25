package com.vclwrnz.tongitstv

import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.vclwrnz.tongitstv.audio.SoundFx
import com.vclwrnz.tongitstv.audio.Speech
import com.vclwrnz.tongitstv.ui.BetScreen
import com.vclwrnz.tongitstv.ui.MenuScreen
import com.vclwrnz.tongitstv.ui.TableScreen
import com.vclwrnz.tongitstv.ui.TableViewModel

class MainActivity : ComponentActivity() {
    private val vm: TableViewModel by viewModels()
    private val handler = Handler(Looper.getMainLooper())
    private var longFired = false
    private val longPress = Runnable { if (vm.fightIfPossible()) longFired = true }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        SoundFx.init(this)
        Speech.enabled = getSharedPreferences("tongits", MODE_PRIVATE).getBoolean("voice", true)
        Speech.init(this)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        WindowInsetsControllerCompat(window, window.decorView).apply {
            hide(WindowInsetsCompat.Type.systemBars())
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
        setContent {
            // Main page, then the bet, then the table. Back on the table or on the bet returns to the main page;
            // Back on the main page leaves the app.
            val pending = vm.pendingMode
            when {
                vm.mode != null -> TableScreen(vm, onQuit = { vm.exitToMenu() })
                pending != null -> BetScreen(
                    mode = pending, balance = vm.balance(), stake = vm.currentStake(), lastCast = vm.lastCast,
                    onPick = { opponents, bet -> vm.startMode(pending, opponents, bet) }, onBack = { vm.cancelPending() },
                )
                else -> MenuScreen(balance = vm.balance(), onPick = { vm.choosePending(it) })
            }
        }
    }

    /** Holding OK for ~0.6s calls FIGHT; the release is swallowed so it doesn't also click. */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val k = event.keyCode
        if (k == KeyEvent.KEYCODE_DPAD_CENTER || k == KeyEvent.KEYCODE_ENTER || k == KeyEvent.KEYCODE_NUMPAD_ENTER) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                if (event.repeatCount == 0) { longFired = false; handler.postDelayed(longPress, 600) }
                else if (longFired) return true
            } else if (event.action == KeyEvent.ACTION_UP) {
                handler.removeCallbacks(longPress)
                if (longFired) { longFired = false; return true }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onDestroy() { handler.removeCallbacks(longPress); if (isFinishing) Speech.shutdown(); super.onDestroy() }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean =
        if (event.repeatCount == 0 && vm.hotkey(keyCode)) true else super.onKeyDown(keyCode, event)
}
