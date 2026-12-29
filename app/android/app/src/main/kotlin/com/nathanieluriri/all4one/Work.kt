package com.nathanieluriri.all4one

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Keeps the app working on downloads, words and speech after the reader has left
 * it. Every word of the notification comes from Dart. */
class Work : Service() {
    private val main = Handler(Looper.getMainLooper())
    private var awake: PowerManager.WakeLock? = null
    private val quiet = Runnable { leave() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        here = this
        if (intent?.action == STOP) {
            leave()
            channel?.invokeMethod("stop", null)
            return START_NOT_STICKY
        }
        val now = words
        try {
            // Android insists on this, even when the work is over already.
            front(note(now ?: last))
        } catch (e: Exception) {
            Log.w(TAG, "no service: $e")
            leave()
            return START_NOT_STICKY
        }
        if (now == null) {
            leave()
            return START_NOT_STICKY
        }
        if (awake == null) {
            awake = getSystemService(PowerManager::class.java)!!.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "all4one:work").apply {
                setReferenceCounted(false)
                acquire(6 * 60 * 60 * 1000L)
            }
        }
        heard()
        return START_NOT_STICKY
    }

    private fun front(note: Notification) {
        if (Build.VERSION.SDK_INT >= 35) {
            try {
                return startForeground(ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROCESSING)
            } catch (e: IllegalStateException) {
                // Its hours for today are used up. The other kind has its own.
                Log.w(TAG, "other kind: $e")
            }
        }
        if (Build.VERSION.SDK_INT >= 29) startForeground(ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC) else startForeground(ID, note)
    }

    /** The app tells how far it is all the time. Silence means that it is gone. */
    private fun heard() {
        main.removeCallbacks(quiet)
        main.postDelayed(quiet, 90_000)
    }

    @Suppress("DEPRECATION")
    private fun note(w: Words): Notification {
        val stop = PendingIntent.getService(this, 1, Intent(this, Work::class.java).setAction(STOP), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, Live.channel(this, "work", w.channel, NotificationManager.IMPORTANCE_LOW)) else Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
        return b.setSmallIcon(R.drawable.ic_listening)
            .setContentTitle(w.title)
            .setContentText(w.text)
            .setProgress(1000, maxOf(0, w.at), w.at < 0)
            .setColor(0xFFF5A524.toInt())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setContentIntent(Live.open(this))
            .addAction(Notification.Action.Builder(Icon.createWithResource(this, R.drawable.ic_listening), w.stop, stop).build())
            .build()
    }

    private fun leave() {
        main.removeCallbacks(quiet)
        awake?.release()
        awake = null
        here = null
        words = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    /** Android 15 and later give this kind of work six hours a day. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        Log.w(TAG, "out of time")
        leave()
        channel?.invokeMethod("timeout", null)
        late(this, last)
    }

    override fun onDestroy() {
        main.removeCallbacks(quiet)
        awake?.release()
        awake = null
        if (here === this) here = null
        super.onDestroy()
    }

    class Words(
        val title: String = "",
        val text: String = "",
        val at: Int = -1,
        val stop: String = "",
        val channel: String = "all4one",
        val late: String = "",
        val lateText: String = "",
    )

    companion object {
        private const val TAG = "all4one.work"
        private const val STOP = "stop"
        const val ID = 7103
        private const val LATE = 7105
        private var here: Work? = null

        /** What to show, or null when the work is over. */
        private var words: Words? = null
        private var last = Words()
        private var channel: MethodChannel? = null

        fun listen(c: Context, to: MethodChannel) {
            channel = to
            to.setMethodCallHandler { call, result -> answer(c, call, result) }
        }

        private fun answer(c: Context, call: MethodCall, result: MethodChannel.Result) {
            when (call.method) {
                "show" -> result.success(show(c, call))
                "hide" -> {
                    words = null
                    // One that is only just starting ends itself.
                    here?.leave()
                    result.success(null)
                }
                "battery" -> {
                    val b = c.getSystemService(BatteryManager::class.java)!!
                    result.success(mapOf("percent" to b.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY), "charging" to b.isCharging))
                }
                else -> result.notImplemented()
            }
        }

        private fun show(c: Context, call: MethodCall): Boolean {
            fun text(name: String) = call.argument<String>(name) ?: ""
            val w = Words(text("title"), text("text"), call.argument<Int>("at") ?: -1, text("stop"), text("channel"), text("late"), text("lateText"))
            words = w
            last = w
            here?.let {
                it.heard()
                Live.manager(c).notify(ID, it.note(w))
                return true
            }
            return try {
                val go = Intent(c, Work::class.java)
                if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(go) else c.startService(go)
                true
            } catch (e: IllegalStateException) {
                // Not allowed while the app is in the background. It is tried again
                // when the reader comes back.
                Log.w(TAG, "not now: $e")
                words = null
                false
            }
        }

        @Suppress("DEPRECATION")
        private fun late(c: Context, w: Words) {
            val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, Live.channel(c, "work", w.channel, NotificationManager.IMPORTANCE_LOW)) else Notification.Builder(c)
            Live.manager(c).notify(LATE, b.setSmallIcon(R.drawable.ic_listening).setContentTitle(w.late).setContentText(w.lateText).setStyle(Notification.BigTextStyle().bigText(w.lateText)).setAutoCancel(true).setContentIntent(Live.open(c)).build())
        }
    }
}
