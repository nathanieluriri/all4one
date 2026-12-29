package com.nathanieluriri.all4one

import android.content.Intent
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private lateinit var files: Files
    private var speech: Speech? = null
    private val live by lazy { Live(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        files = Files(this)
        super.onCreate(savedInstanceState)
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
        Work.listen(applicationContext, MethodChannel(messenger, "all4one/work"))
        speech = Speech(applicationContext).also { MethodChannel(messenger, "all4one/speech").setMethodCallHandler(it) }
    }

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

    override fun onDestroy() {
        speech?.close()
        super.onDestroy()
    }
}
