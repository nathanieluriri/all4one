package com.nathanieluriri.all4one

import android.content.Intent
import android.graphics.Point
import android.os.Build
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private lateinit var files: Files
    private val live by lazy { Live(this) }

    /** Opened from the home screen, not by a file, a notification or after a while in the background. */
    private var plain = false
    private var called = false
    private var covered = false
    private var waits: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        files = Files(this)
        plain = savedInstanceState == null && intent.action == Intent.ACTION_MAIN && intent.hasCategory(Intent.CATEGORY_LAUNCHER) && !intent.hasExtra(Live.NOTE)
        called = savedInstanceState == null && !plain
        super.onCreate(savedInstanceState)
        if (plain && Build.VERSION.SDK_INT >= 31) {
            covered = true
            // Without this the system fades its own splash away, on top of ours.
            splashScreen.setOnExitAnimationListener {
                it.remove()
                covered = false
                waits?.success(null)
                waits = null
            }
        }
        if (savedInstanceState == null) {
            files.received(intent)
            live.tapped(intent)
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val messenger = engine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "all4one/files").let {
            files.channel = it
            it.setMethodCallHandler(files)
        }
        MethodChannel(messenger, "all4one/live").let {
            live.dart = it
            it.setMethodCallHandler(live)
        }
        MethodChannel(messenger, "all4one/start").setMethodCallHandler { call, result ->
            when (call.method) {
                "plain" -> result.success(if (plain) height() else if (called) -1 else 0)
                "dusk" -> result.success(plain && Build.VERSION.SDK_INT < 31)
                "seen" -> if (covered) waits = result else result.success(null)
                "theme" -> {
                    if (Build.VERSION.SDK_INT >= 31) {
                        splashScreen.setSplashScreenTheme(
                            when (call.arguments) {
                                "light" -> R.style.LaunchTheme_Light
                                "black" -> R.style.LaunchTheme_Black
                                "system" -> R.style.LaunchTheme_Device
                                else -> R.style.LaunchTheme
                            },
                        )
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        if (served === engine) return
        // These two go on when the activity is gone, for as long as the engine does.
        served = engine
        val speech = Speech(applicationContext)
        MethodChannel(messenger, "all4one/speech").setMethodCallHandler(speech)
        Work.listen(applicationContext, MethodChannel(messenger, "all4one/work"))
        engine.addEngineLifecycleListener(object : FlutterEngine.EngineLifecycleListener {
            override fun onPreEngineRestart() {}
            override fun onEngineWillDestroy() {
                speech.close()
                Work.gone()
                served = null
            }
        })
    }

    /** Of the whole window with the bars in it, as the system's splash is centred in that. */
    @Suppress("DEPRECATION")
    private fun height(): Int = if (Build.VERSION.SDK_INT >= 30) windowManager.currentWindowMetrics.bounds.height() else Point().also { windowManager.defaultDisplay.getRealSize(it) }.y

    /** Back on the first page leaves the app the way Home does. Finishing it would end
     * everything that is still being done. */
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        live.answered(requestCode, grantResults)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        files.received(intent)
        live.tapped(intent)
    }

    @Deprecated("The replacement needs another activity class")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        files.answered(requestCode, resultCode, data)
    }

    companion object {
        private var served: FlutterEngine? = null
    }
}
