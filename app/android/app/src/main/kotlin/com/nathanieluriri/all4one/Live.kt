package com.nathanieluriri.all4one

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.drawable.Icon
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

/** The notifications that aren't the player: the buddy walking through the book,
 * and the daily nudge to read. */
class Live(private val activity: MainActivity) : MethodChannel.MethodCallHandler {
    var dart: MethodChannel? = null
    private var asked: MethodChannel.Result? = null
    private val kept = HashMap<String, Bitmap?>()

    private fun kept(path: String?, most: Int): Bitmap? {
        if (path == null) return null
        if (kept.size > 6) kept.clear()
        return kept.getOrPut(path) { picture(path, most) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ask" -> ask(result)
            "able" -> result.success(Build.VERSION.SDK_INT >= 36)
            "show" -> {
                show(activity.applicationContext, call)
                result.success(null)
            }
            "opened" -> {
                result.success(book)
                book = null
            }
            "ready" -> {
                ready(activity.applicationContext, call)
                result.success(null)
            }
            "hide" -> {
                manager(activity).cancel(WALK)
                result.success(null)
            }
            "nudge" -> {
                Nudge.save(activity, call.argument("minute"), call.argument<Boolean>("done") == true, call.argument("title") ?: "", call.argument("text") ?: "", call.argument("channel") ?: "", call.argument("picture"), call.argument("icon"))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun ask(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 || activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
            return result.success(manager(activity).areNotificationsEnabled())
        }
        asked?.success(false)
        asked = result
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), ASK)
    }

    fun answered(code: Int, grants: IntArray) {
        if (code != ASK) return
        asked?.success(grants.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        asked = null
    }

    /** A tap on the notification of a book that is ready. */
    fun tapped(intent: Intent?) {
        val id = intent?.getStringExtra(BOOK) ?: return
        intent.removeExtra(BOOK)
        // An app that is still starting asks for it by itself.
        book = id
        dart?.invokeMethod("tapped", null)
    }

    @Suppress("DEPRECATION")
    private fun ready(c: Context, call: MethodCall) {
        val go = start(c)
        call.argument<String>("id")?.let { go.putExtra(BOOK, it) }
        val tap = PendingIntent.getActivity(c, 2, go, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val note = (if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, channel(c, "ready", call.argument<String>("channel")!!, NotificationManager.IMPORTANCE_DEFAULT)) else Notification.Builder(c))
            .setSmallIcon(R.drawable.ic_logo)
            .setContentTitle(call.argument<String>("title"))
            .setContentText(call.argument<String>("text"))
            .setColor(call.argument<Number>("colour")!!.toInt())
            .setAutoCancel(true)
            .setContentIntent(tap)
        kept(call.argument("picture"), 256)?.let { note.setLargeIcon(it) }
        manager(c).notify(READY, note.build())
    }

    private fun show(context: Context, call: MethodCall) {
        if (Build.VERSION.SDK_INT < 36) return
        val parts = call.argument<List<Int>>("parts") ?: listOf(100)
        val colour = call.argument<Number>("colour")!!.toInt()
        val style = Notification.ProgressStyle()
            .setStyledByProgress(true)
            .setProgressSegments(parts.map { Notification.ProgressStyle.Segment(maxOf(1, it)).setColor(colour) })
            .setProgress(call.argument<Int>("at") ?: 0)
        kept(call.argument("buddy"), 144)?.let { style.setProgressTrackerIcon(Icon.createWithBitmap(it)) }
        val note = Notification.Builder(context, channel(context, "walk", call.argument<String>("channel")!!, NotificationManager.IMPORTANCE_LOW))
            .setSmallIcon(R.drawable.ic_logo)
            .setContentTitle(call.argument<String>("title"))
            .setContentText(call.argument<String>("text"))
            .setShortCriticalText(call.argument<String>("short"))
            .setStyle(style)
            .setColor(colour)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            // Nobody takes it away when the app is killed.
            .setTimeoutAfter(150_000)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open(context))
        kept(call.argument("cover"), 256)?.let { note.setLargeIcon(it) }
        // Lets it sit in the status bar and on the lock screen as a live update.
        note.extras.putBoolean("android.requestPromotedOngoing", true)
        manager(context).notify(WALK, note.build())
    }

    companion object {
        private const val ASK = 71
        private const val WALK = 7101
        private const val READY = 7104
        private const val BOOK = "book"
        private var book: String? = null

        fun manager(c: Context) = c.getSystemService(NotificationManager::class.java)!!

        fun channel(c: Context, id: String, name: String, importance: Int): String {
            if (Build.VERSION.SDK_INT >= 26) manager(c).createNotificationChannel(NotificationChannel(id, name, importance).apply { setShowBadge(false) })
            return id
        }

        /** Tells the start from a notification apart from one on the home screen. */
        const val NOTE = "note"
        private fun start(c: Context) = c.packageManager.getLaunchIntentForPackage(c.packageName)!!.putExtra(NOTE, true)

        fun open(c: Context): PendingIntent = PendingIntent.getActivity(c, 0, start(c), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

        fun picture(path: String?, most: Int): Bitmap? {
            val whole = BitmapFactory.decodeFile(path ?: return null) ?: return null
            val k = minOf(1f, most.toFloat() / maxOf(whole.width, whole.height))
            return if (k == 1f) whole else Bitmap.createScaledBitmap(whole, (whole.width * k).toInt(), (whole.height * k).toInt(), true)
        }
    }
}

/** Once a day, at the time picked in Settings, unless the person has read already. */
class Nudge : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) Work.waiting(c)
        val kept = kept(c)
        if (!kept.contains("minute")) return
        if (intent.action != Intent.ACTION_BOOT_COMPLETED && intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) {
            val today = Calendar.getInstance().run { get(Calendar.YEAR) * 1000 + get(Calendar.DAY_OF_YEAR) }
            // Any other ongoing notification means a book is playing right now.
            val busy = Live.manager(c).activeNotifications.any { it.isOngoing && it.id != Work.ID }
            if (kept.getInt("read", 0) != today && !busy) post(c)
        }
        plan(c)
    }

    @Suppress("DEPRECATION")
    private fun post(c: Context) {
        val kept = kept(c)
        val text = kept.getString("text", "")
        val note = (if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, Live.channel(c, "nudge", kept.getString("channel", null) ?: "one4all", NotificationManager.IMPORTANCE_DEFAULT)) else Notification.Builder(c))
            .setSmallIcon(R.drawable.ic_logo)
            .setContentTitle(kept.getString("title", ""))
            .setContentText(text)
            .setColor(0xFFF5A524.toInt())
            .setAutoCancel(true)
            .setContentIntent(Live.open(c))
        Live.picture(kept.getString("icon", null), 256)?.let { note.setLargeIcon(it) }
        val wide = Live.picture(kept.getString("picture", null), 1200)
        note.style = if (wide != null) Notification.BigPictureStyle().bigPicture(wide).setSummaryText(text) else Notification.BigTextStyle().bigText(text)
        Live.manager(c).notify(7102, note.build())
    }

    companion object {
        fun kept(c: Context) = c.getSharedPreferences("nudge", Context.MODE_PRIVATE)!!

        /** Called when the app is left, so the words stay true and a day that already
         * had some reading stays quiet. */
        fun save(c: Context, minute: Int?, done: Boolean, title: String, text: String, channel: String, picture: String?, icon: String?) {
            val today = Calendar.getInstance().run { get(Calendar.YEAR) * 1000 + get(Calendar.DAY_OF_YEAR) }
            kept(c).edit().apply {
                if (minute == null) remove("minute") else putInt("minute", minute)
                putString("title", title)
                putString("text", text)
                putString("channel", channel)
                putString("picture", picture)
                putString("icon", icon)
                if (done) putInt("read", today)
            }.apply()
            plan(c)
        }

        private fun plan(c: Context) {
            val alarm = c.getSystemService(AlarmManager::class.java)!!
            val go = PendingIntent.getBroadcast(c, 0, Intent(c, Nudge::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            alarm.cancel(go)
            val minute = kept(c).getInt("minute", -1)
            if (minute < 0) return
            val at = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, minute / 60)
                set(Calendar.MINUTE, minute % 60)
                set(Calendar.SECOND, 0)
                if (timeInMillis <= System.currentTimeMillis() + 30_000) add(Calendar.DAY_OF_YEAR, 1)
            }
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at.timeInMillis, go)
        }
    }
}
