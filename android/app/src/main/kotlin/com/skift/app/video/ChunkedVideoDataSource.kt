package com.skift.app.video

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import java.io.IOException
import java.util.Locale

/**
 * Fetches progressive googlevideo.com streams in bounded HTTP Range chunks
 * (1 MiB by default, 512 KiB for narrow-range clients) so upstream CDNs serve
 * full line-rate throughput instead of throttling open-ended GET requests.
 *
 * Non-googlevideo URIs or URIs without a `clen` query parameter pass through
 * to the upstream [DataSource] unchanged.
 */
@UnstableApi
internal class ChunkedVideoDataSource(
    private val upstream: DataSource,
    private val chunkBytes: Long = DEFAULT_CHUNK_BYTES,
) : DataSource {

    class Factory(
        private val upstreamFactory: DataSource.Factory,
        private val chunkBytes: Long = DEFAULT_CHUNK_BYTES,
    ) : DataSource.Factory {
        override fun createDataSource(): DataSource =
            ChunkedVideoDataSource(upstreamFactory.createDataSource(), chunkBytes)
    }

    private var baseSpec: DataSpec? = null
    private var position = 0L
    private var bytesRemaining = 0L
    private var chunkRemaining = 0L
    private var chunkOpen = false
    private var rangeBytes = chunkBytes
    private var passthrough = false

    override fun addTransferListener(transferListener: TransferListener) {
        upstream.addTransferListener(transferListener)
    }

    @Throws(IOException::class)
    override fun open(dataSpec: DataSpec): Long {
        baseSpec = dataSpec
        position = dataSpec.position

        val hostCap = rangeBytesFor(dataSpec.uri)
        val total = dataSpec.uri.getQueryParameter("clen")?.toLongOrNull()
        if (hostCap == Long.MAX_VALUE || total == null || total <= 0L) {
            passthrough = true
            chunkOpen = true
            return upstream.open(dataSpec)
        }

        passthrough = false
        val end = if (dataSpec.length == C.LENGTH_UNSET.toLong()) {
            total
        } else {
            minOf(total, position + dataSpec.length)
        }
        bytesRemaining = maxOf(0L, end - position)
        rangeBytes = minOf(chunkBytes, hostCap)
        if (bytesRemaining > 0L) {
            openChunk()
        }
        return bytesRemaining
    }

    @Throws(IOException::class)
    private fun openChunk() {
        val spec = baseSpec ?: throw IOException("ChunkedVideoDataSource not opened")
        val length = minOf(rangeBytes, bytesRemaining)
        val chunkSpec = spec.buildUpon()
            .setPosition(position)
            .setLength(length)
            .build()
        upstream.open(chunkSpec)
        chunkRemaining = length
        chunkOpen = true
    }

    @Throws(IOException::class)
    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (passthrough) {
            return upstream.read(buffer, offset, length)
        }
        if (bytesRemaining == 0L) {
            return C.RESULT_END_OF_INPUT
        }
        for (attempt in 0 until MAX_EMPTY_RANGES) {
            if (chunkRemaining == 0L) {
                closeChunk()
                openChunk()
            }
            val toRead = minOf(length.toLong(), chunkRemaining).toInt()
            val read = upstream.read(buffer, offset, toRead)
            if (read != C.RESULT_END_OF_INPUT) {
                position += read
                chunkRemaining -= read
                bytesRemaining -= read
                return read
            }
            chunkRemaining = 0L
        }
        return C.RESULT_END_OF_INPUT
    }

    @Throws(IOException::class)
    private fun closeChunk() {
        if (chunkOpen) {
            chunkOpen = false
            upstream.close()
        }
    }

    override fun getUri(): Uri? = upstream.uri ?: baseSpec?.uri

    override fun getResponseHeaders(): Map<String, List<String>> = upstream.responseHeaders

    @Throws(IOException::class)
    override fun close() {
        baseSpec = null
        bytesRemaining = 0L
        chunkRemaining = 0L
        closeChunk()
    }

    companion object {
        const val DEFAULT_CHUNK_BYTES = 1024L * 1024L
        private const val NARROW_RANGE_BYTES = 512L * 1024L
        private const val MAX_EMPTY_RANGES = 3

        fun rangeBytesFor(uri: Uri): Long {
            val host = uri.host ?: return Long.MAX_VALUE
            if (!host.lowercase(Locale.ROOT).endsWith("googlevideo.com")) {
                return Long.MAX_VALUE
            }
            val client = uri.getQueryParameter("c")?.uppercase(Locale.ROOT)
            return if (client == "ANDROID_VR" || client?.startsWith("TVHTML5_SIMPLY") == true) {
                NARROW_RANGE_BYTES
            } else {
                DEFAULT_CHUNK_BYTES
            }
        }
    }
}
