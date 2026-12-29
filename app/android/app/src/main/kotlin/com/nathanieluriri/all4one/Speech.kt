package com.nathanieluriri.all4one

import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

/** The phone's own voices, written to sound files so the page can follow them. */
class Speech(private val context: Context) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())
    private var engine: TextToSpeech? = null
    private var ready: Boolean? = null
    private val before = mutableListOf<() -> Unit>()
    private val jobs = mutableMapOf<String, Pair<MethodChannel.Result, File>>()
    private var count = 0

    private fun whenReady(job: () -> Unit) {
        if (ready != null) return job()
        before += job
        if (engine != null) return
        engine = TextToSpeech(context) { status ->
            main.post {
                ready = status == TextToSpeech.SUCCESS
                engine?.setOnUtteranceProgressListener(listener)
                before.toList().also { before.clear() }.forEach { it() }
            }
        }
    }

    private val listener = object : UtteranceProgressListener() {
        override fun onStart(id: String) {}
        override fun onDone(id: String) = end(id, null)
        @Deprecated("Older phones still call it")
        override fun onError(id: String) = end(id, "The voice failed")
        override fun onError(id: String, code: Int) = end(id, "The voice failed ($code)")
    }

    private fun end(id: String, error: String?) {
        main.post {
            val (result, part) = jobs.remove(id) ?: return@post
            val to = File(part.path.removeSuffix(".part"))
            if (error == null && part.renameTo(to)) result.success(null) else result.error("speech", error ?: "The sound file is missing", null)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) = when (call.method) {
        "voices" -> whenReady { result.success(voices(Locale.forLanguageTag(call.argument<String>("lang") ?: "en"))) }
        "say" -> whenReady {
            val tts = engine!!
            if (ready != true) {
                result.error("speech", "No voice is installed", null)
            } else {
                val wanted = call.argument<String>("voice")
                tts.voices?.firstOrNull { it.name == wanted }?.let { tts.voice = it }
                val id = "a4-${count++}"
                val part = File(call.argument<String>("path")!! + ".part")
                jobs[id] = result to part
                if (tts.synthesizeToFile(call.argument<String>("text"), Bundle(), part, id) != TextToSpeech.SUCCESS) end(id, "The voice didn't start")
            }
        }
        else -> result.notImplemented()
    }

    private fun voices(said: Locale): List<Map<String, Any>> {
        val tts = engine ?: return listOf()
        if (ready != true) return listOf()
        val home = Locale.getDefault().language
        val usable = try {
            tts.voices.orEmpty().filter { !it.isNetworkConnectionRequired && TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty() }
        } catch (e: Exception) {
            listOf()
        }
        val best = tts.defaultVoice?.name
        val seen = mutableMapOf<String, Int>()
        return usable
            .sortedWith(compareBy({ it.name != best }, { it.locale.language != home }, { it.locale.language != "en" }, { it.locale.displayName }, { it.name }))
            .map {
                val n = (seen[it.locale.displayName] ?: 0) + 1
                seen[it.locale.displayName] = n
                mapOf("id" to it.name, "n" to n, "lang" to it.locale.getDisplayName(said), "tag" to it.locale.toLanguageTag())
            }
    }

    fun close() {
        engine?.shutdown()
        engine = null
        ready = null
    }
}
