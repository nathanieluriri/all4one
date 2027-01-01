package com.nathanieluriri.all4one

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Keeps the app working on downloads, words and speech after the reader has left
 * it or swiped it away. Every word of the notification comes from Dart. */
class Work : Service() {
    private val main = Handler(Looper.getMainLooper())
    private var awake: PowerManager.WakeLock? = null
    private val quiet = Runnable { leave() }

    /** The player's service throws the Flutter engine away once nobody is bound to it,
     * and all work lives in that engine. */
    private val hold = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) {}
        override fun onServiceDisconnected(name: ComponentName?) {}
    }
    private var held = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP) {
            end("stop")
            return START_NOT_STICKY
        }
        val now = words
        if (now == null) {
            leave()
            return START_NOT_STICKY
        }
        here = this
        try {
            front(note(now))
        } catch (e: Exception) {
            Log.w(TAG, "no service: $e")
            refused = SystemClock.elapsedRealtime()
            leave()
            return START_NOT_STICKY
        }
        if (!held) held = bindService(Intent().setClassName(this, "com.ryanheise.audioservice.AudioService"), hold, Context.BIND_AUTO_CREATE)
        if (awake == null) {
            awake = getSystemService(PowerManager::class.java)!!.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "one4all:work").apply {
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
        return b.setSmallIcon(R.drawable.ic_logo)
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

    /** The notification goes at once. The app may go only after Dart has answered, so that
     * a download that was stopped doesn't begin again at the next start. */
    private fun end(why: String) {
        here = null
        words = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        val to = channel ?: return leave()
        main.removeCallbacks(quiet)
        main.postDelayed(quiet, 5_000)
        to.invokeMethod(why, null, object : MethodChannel.Result {
            override fun success(result: Any?) = over()
            override fun error(code: String, message: String?, details: Any?) = over()
            override fun notImplemented() = over()
        })
    }

    private fun over() {
        // Something new may have begun by now.
        if (here !== this) leave()
    }

    private fun leave() {
        main.removeCallbacks(quiet)
        awake?.release()
        awake = null
        here = null
        words = null
        if (held) unbindService(hold)
        held = false
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    /** Android 15 and later give this kind of work six hours a day. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        Log.w(TAG, "out of time")
        end("timeout")
        late(this, last)
    }

    override fun onDestroy() {
        main.removeCallbacks(quiet)
        awake?.release()
        awake = null
        if (held) unbindService(hold)
        held = false
        if (here === this) here = null
        super.onDestroy()
    }

    class Words(
        val title: String = "",
        val text: String = "",
        val at: Int = -1,
        val stop: String = "",
        val channel: String = "one4all",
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

        /** When Android last said no, on the clock since the start of the phone. */
        private var refused = 0L

        fun listen(c: Context, to: MethodChannel) {
            channel = to
            to.setMethodCallHandler { call, result -> answer(c, call, result) }
        }

        /** The engine is about to end, and all work with it. */
        fun gone() {
            channel = null
            words = null
            here?.leave()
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
                "hot" -> result.success(Build.VERSION.SDK_INT >= 29 && c.getSystemService(PowerManager::class.java)!!.currentThermalStatus >= PowerManager.THERMAL_STATUS_SEVERE)
                "batterySettings" -> {
                    for (to in listOf(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS), Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", c.packageName, null)))) {
                        try {
                            c.startActivity(to.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            break
                        } catch (e: ActivityNotFoundException) {
                            Log.w(TAG, "no page: $e")
                        }
                    }
                    result.success(null)
                }
                "network" -> {
                    if (call.argument<Boolean>("on") == true) {
                        if (ears == null) ears = c.getSystemService(WifiManager::class.java)?.createMulticastLock("one4all")?.apply { setReferenceCounted(false) }
                        ears?.acquire()
                    } else if (ears?.isHeld == true) ears?.release()
                    result.success(null)
                }
                "later" -> {
                    kept(c).edit().putString("title", call.argument("title")).putString("text", call.argument("text")).putString("channel", call.argument("channel")).apply()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        private var ears: WifiManager.MulticastLock? = null

        private fun kept(c: Context) = c.getSharedPreferences("work", Context.MODE_PRIVATE)!!

        /** The phone was restarted or the app updated in the middle of something long. Android
         * lets no such work begin by itself then, so the person is asked to open the app. */
        fun waiting(c: Context) {
            val kept = kept(c)
            val title = kept.getString("title", null) ?: return
            late(c, Words(channel = kept.getString("channel", null) ?: "one4all", late = title, lateText = kept.getString("text", null) ?: ""))
        }

        private fun show(c: Context, call: MethodCall): Boolean {
            fun text(name: String) = call.argument<String>(name) ?: ""
            val w = Words(text("title"), text("text"), call.argument<Int>("at") ?: -1, text("stop"), text("channel"), text("late"), text("lateText"))
            last = w
            if (call.argument<Boolean>("back") == true) refused = 0
            if (refused > 0 && SystemClock.elapsedRealtime() - refused < 600_000) return false
            words = w
            here?.let {
                it.heard()
                Live.manager(c).notify(ID, it.note(w))
                return true
            }
            return try {
                // startForegroundService would be a promise, and Android ends an app that
                // can't keep it because every kind was refused.
                c.startService(Intent(c, Work::class.java))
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
            Live.manager(c).notify(LATE, b.setSmallIcon(R.drawable.ic_logo).setContentTitle(w.late).setContentText(w.lateText).setStyle(Notification.BigTextStyle().bigText(w.lateText)).setAutoCancel(true).setContentIntent(Live.open(c)).build())
        }
    }
}
