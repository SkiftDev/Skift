/*
 * Port of ChunkedDataSource from ReChord v1.32.0 (GNU GPL version 3).
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.ryanheise.just_audio;

import android.net.Uri;
import androidx.annotation.Nullable;
import androidx.media3.common.C;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.datasource.DataSource;
import androidx.media3.datasource.DataSpec;
import androidx.media3.datasource.TransferListener;
import java.io.IOException;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Java port of ReChord’s {@code ChunkedDataSource}: fetches progressive
 * {@code googlevideo.com} streams in bounded 1 MiB (or 512 KiB for ANDROID_VR /
 * TVHTML5_SIMPLY) HTTP Range chunks instead of one open-ended GET.
 *
 * <p>Unbounded reads on googlevideo are throttled to ~15 kB/s or refused with
 * HTTP 403; bounded range chunks are served at full line rate. All non-googlevideo
 * URIs (or URIs without {@code clen}) pass straight through unchanged.
 */
@UnstableApi
public final class ChunkedGooglevideoDataSource implements DataSource {
    private static final long RANGE_BYTES = 1024L * 1024L;
    private static final long NARROW_RANGE_BYTES = 512L * 1024L;
    private static final int MAX_EMPTY_RANGES = 3;

    private final DataSource upstream;
    private final long chunkBytes;

    @Nullable
    private DataSpec baseSpec;
    private long position = 0L;
    private long bytesRemaining = 0L;
    private long chunkRemaining = 0L;
    private boolean chunkOpen = false;
    private long rangeBytes;
    private boolean passthrough = false;

    public ChunkedGooglevideoDataSource(DataSource upstream, long chunkBytes) {
        this.upstream = upstream;
        this.chunkBytes = chunkBytes;
        this.rangeBytes = chunkBytes;
    }

    public static long rangeBytesFor(Uri uri) {
        String host = uri.getHost();
        if (host == null || !host.toLowerCase(Locale.ROOT).endsWith("googlevideo.com")) {
            return Long.MAX_VALUE;
        }
        String client = uri.getQueryParameter("c");
        if (client != null) {
            String upper = client.toUpperCase(Locale.ROOT);
            if ("ANDROID_VR".equals(upper) || upper.startsWith("TVHTML5_SIMPLY")) {
                return NARROW_RANGE_BYTES;
            }
        }
        return RANGE_BYTES;
    }

    @Override
    public void addTransferListener(TransferListener transferListener) {
        upstream.addTransferListener(transferListener);
    }

    @Override
    public long open(DataSpec dataSpec) throws IOException {
        baseSpec = dataSpec;
        position = dataSpec.position;

        long hostCap = rangeBytesFor(dataSpec.uri);
        Long total = parseLongOrNull(dataSpec.uri.getQueryParameter("clen"));
        if (hostCap == Long.MAX_VALUE || total == null || total <= 0L) {
            passthrough = true;
            chunkOpen = true;
            return upstream.open(dataSpec);
        }

        passthrough = false;
        long end = (dataSpec.length == C.LENGTH_UNSET)
                ? total
                : Math.min(total, position + dataSpec.length);
        bytesRemaining = Math.max(0L, end - position);
        rangeBytes = Math.min(chunkBytes, hostCap);
        if (bytesRemaining > 0L) {
            openChunk();
        }
        return bytesRemaining;
    }

    private void openChunk() throws IOException {
        long length = Math.min(rangeBytes, bytesRemaining);
        DataSpec spec = baseSpec.buildUpon()
                .setPosition(position)
                .setLength(length)
                .build();
        upstream.open(spec);
        chunkRemaining = length;
        chunkOpen = true;
    }

    @Override
    public int read(byte[] buffer, int offset, int length) throws IOException {
        if (passthrough) {
            return upstream.read(buffer, offset, length);
        }
        if (bytesRemaining == 0L) {
            return C.RESULT_END_OF_INPUT;
        }
        for (int attempt = 0; attempt < MAX_EMPTY_RANGES; attempt++) {
            if (chunkRemaining == 0L) {
                closeChunk();
                openChunk();
            }
            int toRead = (int) Math.min((long) length, chunkRemaining);
            int read = upstream.read(buffer, offset, toRead);
            if (read != C.RESULT_END_OF_INPUT) {
                position += read;
                chunkRemaining -= read;
                bytesRemaining -= read;
                return read;
            }
            chunkRemaining = 0L;
        }
        return C.RESULT_END_OF_INPUT;
    }

    private void closeChunk() throws IOException {
        if (chunkOpen) {
            chunkOpen = false;
            upstream.close();
        }
    }

    @Nullable
    @Override
    public Uri getUri() {
        Uri u = upstream.getUri();
        return u != null ? u : (baseSpec != null ? baseSpec.uri : null);
    }

    @Override
    public Map<String, List<String>> getResponseHeaders() {
        return upstream.getResponseHeaders();
    }

    @Override
    public void close() throws IOException {
        try {
            closeChunk();
        } finally {
            baseSpec = null;
            bytesRemaining = 0L;
            chunkRemaining = 0L;
        }
    }

    @Nullable
    private static Long parseLongOrNull(@Nullable String raw) {
        if (raw == null || raw.isEmpty()) return null;
        try {
            return Long.parseLong(raw);
        } catch (NumberFormatException ignored) {
            return null;
        }
    }

    public static final class Factory implements DataSource.Factory {
        private final DataSource.Factory upstreamFactory;
        private final long chunkBytes;

        public Factory(DataSource.Factory upstreamFactory, long chunkBytes) {
            this.upstreamFactory = upstreamFactory;
            this.chunkBytes = chunkBytes;
        }

        @Override
        public DataSource createDataSource() {
            return new ChunkedGooglevideoDataSource(
                    upstreamFactory.createDataSource(),
                    chunkBytes
            );
        }
    }
}
