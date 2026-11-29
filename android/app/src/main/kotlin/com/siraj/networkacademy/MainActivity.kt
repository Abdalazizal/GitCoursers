package com.siraj.networkacademy

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * Android's built-in PdfRenderer powers the offline PDF reader without an
 * additional Flutter plugin or a network request. Only short-lived PDF files
 * in the application's private cache are used. No content is logged.
 *
 * All renderer operations run on one worker thread. PdfRenderer is not
 * thread-safe; serializing open/render/close also handles rapid page taps.
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "smart_horizons/native_pdf_v1"
    private val pdfWorker = Executors.newSingleThreadExecutor()

    private data class PdfSession(
        val file: File,
        val descriptor: ParcelFileDescriptor,
        val renderer: PdfRenderer,
    ) {
        fun close() {
            try { renderer.close() } finally {
                try { descriptor.close() } finally { file.delete() }
            }
        }
    }

    private val sessions = mutableMapOf<String, PdfSession>()

    // Launcher shortcuts: only the action name travels; Dart validates it again.
    private val shortcutChannelName = "smart_horizons/shortcuts_v1"
    private var shortcutChannel: MethodChannel? = null
    private var pendingShortcut: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shortcutChannelName)
        shortcutChannel = channel
        pendingShortcut = shortcutFrom(intent)
        // Consume the link so a configuration change cannot reopen the same action.
        intent?.data = null
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "takePending" -> {
                    val id = pendingShortcut
                    pendingShortcut = null
                    result.success(id)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "open" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("MISSING_PDF", "بيانات PDF غير متاحة", null)
                        } else {
                            dispatch(result) { openPdf(bytes) }
                        }
                    }
                    "render" -> {
                        val id = call.argument<String>("sessionId")
                        val page = call.argument<Int>("page")
                        val width = call.argument<Int>("width") ?: 1200
                        if (id == null || page == null) {
                            result.error("INVALID_PAGE", "معرّف القارئ أو الصفحة مفقود", null)
                        } else {
                            dispatch(result) { renderPage(id, page, width) }
                        }
                    }
                    "close" -> {
                        val id = call.argument<String>("sessionId")
                        dispatch(result) {
                            if (id != null) sessions.remove(id)?.close()
                            true
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val id = shortcutFrom(intent) ?: return
        intent.data = null
        shortcutChannel?.invokeMethod("opened", id)
    }

    private fun shortcutFrom(intent: Intent?): String? {
        val uri = intent?.data ?: return null
        if (uri.scheme != "smarthorizons" || uri.host != "shortcut") return null
        return uri.lastPathSegment?.take(40)
    }

    private fun dispatch(result: MethodChannel.Result, action: () -> Any) {
        try {
            pdfWorker.execute {
                try {
                    val value = action()
                    runOnUiThread { result.success(value) }
                } catch (e: Exception) {
                    // Do not expose file bytes or private paths in the message.
                    runOnUiThread {
                        result.error("PDF_READER_ERROR", "تعذر فتح صفحة PDF أو عرضها", null)
                    }
                } catch (e: OutOfMemoryError) {
                    runOnUiThread {
                        result.error("PDF_MEMORY", "الصفحة كبيرة جدًا لعرضها على هذا الجهاز", null)
                    }
                }
            }
        } catch (e: java.util.concurrent.RejectedExecutionException) {
            result.error("READER_CLOSED", "تم إغلاق قارئ PDF", null)
        }
    }

    private fun openPdf(bytes: ByteArray): Map<String, Any> {
        require(bytes.size in 5..(15 * 1024 * 1024)) { "invalid size" }
        require(bytes[0] == '%'.code.toByte() && bytes[1] == 'P'.code.toByte() &&
            bytes[2] == 'D'.code.toByte() && bytes[3] == 'F'.code.toByte() &&
            bytes[4] == '-'.code.toByte()) { "invalid signature" }

        val file = File.createTempFile("sh_pdf_", ".pdf", cacheDir)
        var descriptor: ParcelFileDescriptor? = null
        try {
            file.writeBytes(bytes)
            val opened = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
            descriptor = opened
            val renderer = PdfRenderer(opened)
            val id = UUID.randomUUID().toString()
            sessions[id] = PdfSession(file, opened, renderer)
            return mapOf("sessionId" to id, "pageCount" to renderer.pageCount)
        } catch (e: Exception) {
            descriptor?.close()
            file.delete()
            throw e
        }
    }

    private fun renderPage(sessionId: String, index: Int, targetWidth: Int): ByteArray {
        val renderer = sessions[sessionId]?.renderer
            ?: throw IllegalStateException("closed session")
        require(index >= 0 && index < renderer.pageCount) { "invalid page" }
        val page = renderer.openPage(index)
        try {
            val pw = page.width.toDouble()
            val ph = page.height.toDouble()
            require(pw > 0 && ph > 0) { "invalid dimensions" }
            // Bound bitmap memory even for very tall/scanned pages.
            val maxScaleForPixels = sqrt(6_000_000.0 / (pw * ph))
            val scale = minOf(targetWidth.coerceIn(400, 1800) / pw,
                2400.0 / ph, maxScaleForPixels)
            val width = (pw * scale).roundToInt().coerceAtLeast(1)
            val height = (ph * scale).roundToInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            try {
                bitmap.eraseColor(Color.WHITE)
                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                return ByteArrayOutputStream().use { stream ->
                    if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)) {
                        throw IllegalStateException("image encoding failed")
                    }
                    stream.toByteArray()
                }
            } finally {
                bitmap.recycle()
            }
        } finally {
            page.close()
        }
    }

    override fun onDestroy() {
        try {
            pdfWorker.execute {
                sessions.values.forEach { session ->
                    try { session.close() } catch (_: Exception) { }
                }
                sessions.clear()
            }
        } catch (_: java.util.concurrent.RejectedExecutionException) { }
        pdfWorker.shutdown()
        super.onDestroy()
    }
}
