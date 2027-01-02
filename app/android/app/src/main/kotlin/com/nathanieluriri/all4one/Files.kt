package com.nathanieluriri.all4one

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

private const val PICK = 4101
private const val FOLDER = 4102
private const val SAVE = 4103
private const val SYNC = 4104

/** Picks, receives and saves files through Android's own screens. */
class Files(private val activity: Activity) : MethodChannel.MethodCallHandler {
    var channel: MethodChannel? = null
    private val work = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var waiting: MethodChannel.Result? = null
    private var bytes: ByteArray? = null
    private var source: File? = null
    private var early = listOf<Uri>()
    private var asked = false
    private var count = 0

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initial" -> {
                asked = true
                val uris = early
                early = listOf()
                inBackground(result) { uris.mapNotNull { copy(it) } }
            }
            "pick" -> ask(result, PICK, Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = call.argument<String>("type") ?: "*/*"
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, call.argument<Boolean>("one") != true)
                val seen = activity.getPreferences(Context.MODE_PRIVATE)
                if (type == "*/*" && !seen.getBoolean("picked", false)) {
                    putExtra(DocumentsContract.EXTRA_INITIAL_URI, DocumentsContract.buildDocumentUri("com.android.externalstorage.documents", "primary:Download"))
                    seen.edit().putBoolean("picked", true).apply()
                }
            })
            "folder" -> ask(result, FOLDER, Intent(Intent.ACTION_OPEN_DOCUMENT_TREE))
            "save" -> {
                bytes = call.argument("bytes")
                source = null
                ask(result, SAVE, Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = call.argument("mime")
                    putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                })
            }
            "keep" -> {
                val from = File(call.argument<String>("path")!!)
                val name = call.argument<String>("name")!!
                val audio = call.argument<Boolean>("audio") == true
                val type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(from.extension.lowercase()) ?: "application/octet-stream"
                if (Build.VERSION.SDK_INT >= 29) inBackground(result) { keep(from, name, type, audio && type.startsWith("audio/")) }
                else {
                    bytes = null
                    source = from
                    ask(result, SAVE, Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        this.type = type
                        putExtra(Intent.EXTRA_TITLE, name)
                    })
                }
            }
            "syncFolder" -> ask(result, SYNC, Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            })
            "readSync" -> inBackground(result) {
                val tree = Uri.parse(call.argument("folder"))
                children(tree, DocumentsContract.getTreeDocumentId(tree))
                    .filter { it.name.endsWith(".all4one.json") }
                    .associate { it.name to activity.contentResolver.openInputStream(it.uri)!!.use { s -> s.readBytes().decodeToString() } }
            }
            "writeSync" -> inBackground(result) {
                val tree = Uri.parse(call.argument("folder"))
                val name = call.argument<String>("name")!!
                val root = DocumentsContract.getTreeDocumentId(tree)
                val old = children(tree, root).firstOrNull { it.name == name }?.uri
                val to = old ?: DocumentsContract.createDocument(
                    activity.contentResolver, DocumentsContract.buildDocumentUriUsingTree(tree, root), "application/json", name,
                )!!
                activity.contentResolver.openOutputStream(to, "wt")!!.use { it.write(call.argument<String>("text")!!.encodeToByteArray()) }
                null
            }
            else -> result.notImplemented()
        }
    }

    private fun ask(result: MethodChannel.Result, code: Int, intent: Intent) {
        waiting?.success(null)
        waiting = result
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, code)
        } catch (e: ActivityNotFoundException) {
            waiting = null
            result.error("none", "This phone has no file picker", null)
        }
    }

    fun answered(code: Int, status: Int, data: Intent?) {
        if (code !in PICK..SYNC) return
        val result = waiting ?: return
        waiting = null
        if (status != Activity.RESULT_OK || data == null) return result.success(null)
        val uri = data.data
        when (code) {
            PICK -> {
                val clip = data.clipData
                val uris = if (clip != null) List(clip.itemCount) { clip.getItemAt(it).uri } else listOfNotNull(uri)
                inBackground(result) { uris.mapNotNull { copy(it) } }
            }
            FOLDER -> inBackground(result) {
                val root = DocumentsContract.getTreeDocumentId(uri!!)
                val to = File(room(), safe(name(DocumentsContract.buildDocumentUriUsingTree(uri, root)) ?: "Folder"))
                copyTree(uri, root, to)
                to.path
            }
            SAVE -> inBackground(result) {
                val from = source
                activity.contentResolver.openOutputStream(uri!!, "wt")!!.use { to ->
                    if (from == null) to.write(bytes!!) else from.inputStream().use { it.copyTo(to, 1 shl 16) }
                }
                bytes = null
                source = null
                if (from == null) true else ""
            }
            SYNC -> {
                activity.contentResolver.takePersistableUriPermission(uri!!, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                result.success(uri.toString())
            }
        }
    }

    /** Files that another app opened with this one or shared to it. */
    fun received(intent: Intent?) {
        val uris = when (intent?.action) {
            Intent.ACTION_VIEW -> listOfNotNull(intent.data)
            Intent.ACTION_SEND -> listOfNotNull(stream(intent))
            Intent.ACTION_SEND_MULTIPLE -> streams(intent)
            else -> return
        }
        if (uris.isEmpty()) return
        if (!asked) {
            early = early + uris
            return
        }
        work.execute {
            val paths = uris.mapNotNull { copy(it) }
            main.post { channel?.invokeMethod("incoming", paths) }
        }
    }

    @Suppress("DEPRECATION")
    private fun stream(i: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) i.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java) else i.getParcelableExtra(Intent.EXTRA_STREAM)

    @Suppress("DEPRECATION")
    private fun streams(i: Intent): List<Uri> =
        (if (Build.VERSION.SDK_INT >= 33) i.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java) else i.getParcelableArrayListExtra(Intent.EXTRA_STREAM)) ?: listOf()

    private fun inBackground(result: MethodChannel.Result, job: () -> Any?) = work.execute {
        try {
            val out = job()
            main.post { result.success(out) }
        } catch (e: Exception) {
            main.post { result.error("failed", e.message, null) }
        }
    }

    /** Files written this way need no permission and stay when the app is removed. */
    @RequiresApi(29)
    private fun keep(from: File, name: String, type: String, audio: Boolean): String {
        val folder = (if (audio) Environment.DIRECTORY_AUDIOBOOKS else Environment.DIRECTORY_DOCUMENTS) + "/one4all"
        val all = if (audio) MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY) else MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val at = activity.contentResolver
        val uri = at.insert(all, ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, type)
            put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        })!!
        try {
            at.openOutputStream(uri, "w")!!.use { to -> from.inputStream().use { it.copyTo(to, 1 shl 16) } }
            at.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
        } catch (e: Exception) {
            at.delete(uri, null, null)
            throw e
        }
        return folder
    }

    private fun room() = File(activity.cacheDir, "incoming/${System.currentTimeMillis()}-${count++}").apply { mkdirs() }

    private fun safe(name: String) = name.replace(Regex("[/\\\\:*?\"<>|\\u0000]"), "_").trim('.', ' ').ifEmpty { "file" }

    private fun name(uri: Uri): String? = try {
        activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
    } catch (e: Exception) {
        null
    }

    private fun copy(uri: Uri): String? = try {
        val to = File(room(), safe(name(uri) ?: uri.lastPathSegment ?: "file"))
        activity.contentResolver.openInputStream(uri)!!.use { from -> to.outputStream().use { from.copyTo(it, 1 shl 16) } }
        to.path
    } catch (e: Exception) {
        null
    }

    private class Entry(val id: String, val name: String, val folder: Boolean, val uri: Uri)

    private fun children(tree: Uri, id: String): List<Entry> {
        val out = mutableListOf<Entry>()
        val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE)
        activity.contentResolver.query(DocumentsContract.buildChildDocumentsUriUsingTree(tree, id), columns, null, null, null)?.use {
            while (it.moveToNext()) {
                val child = it.getString(0)
                out += Entry(child, it.getString(1) ?: child, it.getString(2) == Document.MIME_TYPE_DIR, DocumentsContract.buildDocumentUriUsingTree(tree, child))
            }
        }
        return out
    }

    private fun copyTree(tree: Uri, id: String, to: File) {
        to.mkdirs()
        for (c in children(tree, id)) {
            val at = File(to, safe(c.name))
            if (c.folder) copyTree(tree, c.id, at) else activity.contentResolver.openInputStream(c.uri)?.use { from -> at.outputStream().use { from.copyTo(it, 1 shl 16) } }
        }
    }
}
