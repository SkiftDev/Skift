package com.skift.app

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

internal object WaveformBridge {
    // Never make Automix wait for a full-song scan.
    private val worker = Executors.newSingleThreadExecutor { task ->
        Thread(task, "Waveform overview").apply { priority = Thread.MIN_PRIORITY }
    }

    fun attach(app: Context, messenger: BinaryMessenger) {
        val current = AtomicLong()
        MethodChannel(messenger, "com.skift.app/waveform").setMethodCallHandler { call, result ->
            val job = call.argument<Number>("job")?.toLong() ?: 0L
            when (call.method) {
                "cancel" -> {
                    current.compareAndSet(job, 0)
                    result.success(null)
                }
                "revision" -> worker.execute {
                    val revision = try {
                        val uri = Uri.parse(call.argument<String>("path"))
                        require(uri.scheme == "content")
                        val columns = arrayOf(Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED)
                        app.contentResolver.query(uri, columns, null, null, null)?.use { rows ->
                            if (rows.moveToFirst() && rows.getLong(1) > 0) {
                                "${rows.getLong(0)}-${rows.getLong(1)}"
                            } else null
                        }
                    } catch (_: Exception) { null }
                    result.success(revision)
                }
                "analyze" -> {
                    current.set(job)
                    worker.execute {
                        val data = try {
                            if (current.get() != job) null else AutomixDecoder.waveform(
                                app, requireNotNull(call.argument<String>("path")),
                                requireNotNull(call.argument<Int>("startMs")),
                                requireNotNull(call.argument<Int>("lengthMs")),
                                requireNotNull(call.argument<Int>("bins"))
                            ) { current.get() != job }
                        } catch (_: Exception) { null }
                        result.success(data)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
