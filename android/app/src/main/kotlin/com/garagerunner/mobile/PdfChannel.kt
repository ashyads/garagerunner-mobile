package com.garagerunner.mobile

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.concurrent.Executors

/**
 * Channel `crew/pdf`: shows, prints, saves and shares a downloaded PDF
 * (an invoice or receipt) without leaving the app.
 *
 * - `pageCount(path)` → number of pages
 * - `renderPage(path, index, width)` → the page as PNG bytes, [width] px wide
 * - `print(path, name)` → Android's print dialog
 * - `save(path, name)` → the system "save to" picker; true once written
 * - `share(path, name)` → the share sheet, through [PdfShareProvider]
 * - `openLink(url)` → opens a link in its app (a `wa.me` reminder in
 *   WhatsApp, a `mailto:` estimate in the mail app, a `tel:` number in the
 *   dialler); false when nothing on
 *   the phone can open it
 * - `openText()` → the system file picker for a CSV; `{name, text}` of the
 *   chosen file, or null when cancelled (Import on Master Inventory)
 *
 * Paths must be inside the app's cache folder, where Flutter saved them.
 */
class PdfChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingSave: Pair<File, MethodChannel.Result>? = null
    private var pendingOpen: MethodChannel.Result? = null

    init {
        MethodChannel(messenger, "crew/pdf").setMethodCallHandler { call, result ->
            if (call.method == "openLink") {
                result.success(openLink(call.argument<String>("url") ?: ""))
                return@setMethodCallHandler
            }
            if (call.method == "openText") {
                openText(result)
                return@setMethodCallHandler
            }
            val file = call.argument<String>("path")?.let { File(it) }
            if (file == null || !file.isFile || !inCache(file)) {
                result.error("missing", "The PDF is not available.", null)
                return@setMethodCallHandler
            }
            val name = call.argument<String>("name")?.ifBlank { null } ?: file.name
            when (call.method) {
                "pageCount" -> background(result) { open(file).use { it.pageCount } }
                "renderPage" -> {
                    val index = call.argument<Int>("index") ?: 0
                    val width = (call.argument<Int>("width") ?: 1080).coerceIn(200, 3000)
                    background(result) { render(file, index, width) }
                }
                "print" -> {
                    print(file, name)
                    result.success(null)
                }
                "save" -> save(file, name, result)
                "share" -> {
                    share(file, name)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun inCache(file: File) =
        file.canonicalPath.startsWith(activity.cacheDir.canonicalPath + File.separator)

    private fun <T> background(result: MethodChannel.Result, work: () -> T) {
        io.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("pdf", e.message ?: "Could not read the PDF.", null) }
            }
        }
    }

    private fun open(file: File) =
        PdfRenderer(ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY))

    private fun render(file: File, index: Int, width: Int): ByteArray = open(file).use { pdf ->
        pdf.openPage(index.coerceIn(0, pdf.pageCount - 1)).use { page ->
            val height = (width.toDouble() * page.height / page.width).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            bitmap.eraseColor(Color.WHITE)
            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
            val out = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            bitmap.recycle()
            out.toByteArray()
        }
    }

    private fun print(file: File, name: String) {
        val manager = activity.getSystemService(Context.PRINT_SERVICE) as PrintManager
        manager.print(name, object : PrintDocumentAdapter() {
            override fun onLayout(
                old: PrintAttributes?,
                new: PrintAttributes?,
                cancel: CancellationSignal?,
                callback: LayoutResultCallback,
                extras: Bundle?,
            ) {
                if (cancel?.isCanceled == true) return callback.onLayoutCancelled()
                callback.onLayoutFinished(
                    PrintDocumentInfo.Builder(name)
                        .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                        .build(),
                    true,
                )
            }

            override fun onWrite(
                pages: Array<out PageRange>?,
                destination: ParcelFileDescriptor,
                cancel: CancellationSignal?,
                callback: WriteResultCallback,
            ) {
                try {
                    FileInputStream(file).use { input ->
                        FileOutputStream(destination.fileDescriptor).use { input.copyTo(it) }
                    }
                    callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
                } catch (e: Exception) {
                    callback.onWriteFailed(e.message)
                }
            }
        },
            // Invoices and receipts are A4: start the dialog on A4 rather
            // than the device's default (often Letter). It can still be changed.
            PrintAttributes.Builder()
                .setMediaSize(PrintAttributes.MediaSize.ISO_A4)
                .build(),
        )
    }

    private fun save(file: File, name: String, result: MethodChannel.Result) {
        pendingSave?.second?.success(false)
        pendingSave = file to result
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mimeOf(name))
            .putExtra(Intent.EXTRA_TITLE, name)
        try {
            activity.startActivityForResult(intent, SAVE_REQUEST)
        } catch (_: ActivityNotFoundException) {
            pendingSave = null
            result.error("save", "No app on this phone can save files.", null)
        }
    }

    private fun openText(result: MethodChannel.Result) {
        pendingOpen?.success(null)
        pendingOpen = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
            .putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf("text/csv", "text/comma-separated-values", "text/plain", "application/vnd.ms-excel"),
            )
        try {
            activity.startActivityForResult(intent, OPEN_REQUEST)
        } catch (_: ActivityNotFoundException) {
            pendingOpen = null
            result.error("open", "No app on this phone can pick files.", null)
        }
    }

    private fun opened(resultCode: Int, data: Intent?) {
        val result = pendingOpen ?: return
        pendingOpen = null
        val source = data?.data
        if (resultCode != Activity.RESULT_OK || source == null) return result.success(null)
        io.execute {
            try {
                val resolver = activity.contentResolver
                val name = resolver.query(source, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "import.csv"
                val bytes = resolver.openInputStream(source)?.use { input ->
                    val out = ByteArrayOutputStream()
                    val buf = ByteArray(8192)
                    var total = 0
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > MAX_TEXT) throw IllegalStateException("The file is too large (over 5 MB).")
                        out.write(buf, 0, n)
                    }
                    out.toByteArray()
                } ?: throw IllegalStateException("Could not open the file.")
                val text = String(bytes, Charsets.UTF_8)
                main.post { result.success(mapOf("name" to name, "text" to text)) }
            } catch (e: Exception) {
                main.post { result.error("open", e.message ?: "Could not read the file.", null) }
            }
        }
    }

    /** Called from the activity with the "save to" or file picker's answer. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == OPEN_REQUEST) {
            opened(resultCode, data)
            return true
        }
        if (requestCode != SAVE_REQUEST) return false
        val (file, result) = pendingSave ?: return true
        pendingSave = null
        val target = data?.data
        if (resultCode != Activity.RESULT_OK || target == null) {
            result.success(false)
            return true
        }
        io.execute {
            try {
                activity.contentResolver.openOutputStream(target)?.use { out ->
                    FileInputStream(file).use { it.copyTo(out) }
                } ?: throw IllegalStateException("Could not open the destination.")
                main.post { result.success(true) }
            } catch (e: Exception) {
                main.post { result.error("save", e.message ?: "Could not save the PDF.", null) }
            }
        }
        return true
    }

    private fun share(file: File, name: String) {
        val uri = PdfShareProvider.uriFor(activity, file, name)
        val send = Intent(Intent.ACTION_SEND)
            .setType(mimeOf(name))
            .putExtra(Intent.EXTRA_STREAM, uri)
            .putExtra(Intent.EXTRA_SUBJECT, name)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = ClipData.newRawUri(name, uri)
        activity.startActivity(Intent.createChooser(send, name))
    }

    private fun openLink(url: String): Boolean {
        val mail = url.startsWith("mailto:")
        val tel = url.startsWith("tel:")
        if (!mail && !tel && !url.startsWith("https://") && !url.startsWith("upi://")) return false
        return try {
            // An email goes to a mail app only; a number opens in the dialler
            // (nothing is called until the user taps Call); other links open
            // in their own app.
            val action = when {
                mail -> Intent.ACTION_SENDTO
                tel -> Intent.ACTION_DIAL
                else -> Intent.ACTION_VIEW
            }
            activity.startActivity(Intent(action, Uri.parse(url)))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    companion object {
        private const val SAVE_REQUEST = 4712
        private const val OPEN_REQUEST = 4713
        private const val MAX_TEXT = 5 * 1024 * 1024
    }
}

/**
 * Lets the share sheet's apps read one PDF from the app's cache folder,
 * read-only. URIs look like `content://<app>.pdf/<file name>?name=<shown>`.
 */
class PdfShareProvider : ContentProvider() {
    override fun onCreate() = true

    private fun fileOf(uri: Uri): File? {
        val dir = context?.cacheDir ?: return null
        val file = File(dir, "pdf/" + (uri.lastPathSegment ?: return null))
        return if (file.canonicalPath.startsWith(dir.canonicalPath + File.separator) && file.isFile) file else null
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw SecurityException("Read only")
        val file = fileOf(uri) ?: throw java.io.FileNotFoundException(uri.toString())
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(uri: Uri) = mimeOf(uri.getQueryParameter("name") ?: uri.lastPathSegment ?: "")

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        val file = fileOf(uri)
        val name = uri.getQueryParameter("name") ?: file?.name ?: "document.pdf"
        val cursor = MatrixCursor(arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE))
        cursor.addRow(arrayOf<Any>(name, file?.length() ?: 0L))
        return cursor
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ) = 0

    companion object {
        fun uriFor(context: Context, file: File, name: String): Uri = Uri.Builder()
            .scheme("content")
            .authority(context.packageName + ".pdf")
            .appendPath(file.name)
            .appendQueryParameter("name", if (name.endsWith(".pdf")) name else "$name.pdf")
            .build()
    }
}

/** A list exported as CSV goes out as one; everything else here is a PDF. */
internal fun mimeOf(name: String) = if (name.endsWith(".csv", ignoreCase = true)) "text/csv" else "application/pdf"
