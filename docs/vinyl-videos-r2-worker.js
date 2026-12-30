/**
 * Cloudflare Worker: larrbi-vinyl-videos
 * Custom Domain: https://vinyl-videos.larrbi.app
 * R2 Bucket Binding: VINYL_VIDEOS -> vinyl-videos
 *
 * Automatically serves:
 *   - GET /manifest.json   Lists every .mp4/.mov/.m4v/.webm/.mkv video in R2
 *   - GET/HEAD /<key>      Streams videos with HTTP Range (206) & CORS
 */

const VIDEO_EXT_MIME = {
  mp4: 'video/mp4',
  mov: 'video/quicktime',
  m4v: 'video/x-m4v',
  webm: 'video/webm',
  mkv: 'video/x-matroska',
  jpg: 'image/jpeg',
  jpeg: 'image/jpeg',
  png: 'image/png',
  webp: 'image/webp',
};

const VIDEO_EXTS = new Set(['mp4', 'mov', 'm4v', 'webm', 'mkv']);

function corsHeaders() {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
    'Access-Control-Allow-Headers': 'Range, Content-Type',
    'Access-Control-Expose-Headers': 'Content-Length, Content-Range, Accept-Ranges, ETag, Content-Type',
    'Access-Control-Max-Age': '86400',
  };
}

function getExt(key) {
  const m = key.toLowerCase().match(/\.([a-z0-9]+)$/);
  return m ? m[1] : '';
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const method = request.method.toUpperCase();

    if (method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders() });
    }

    if (url.pathname === '/' || url.pathname === '/manifest.json' || url.pathname === '/catalog.json') {
      const videos = [];
      let cursor = undefined;
      let truncated = true;
      let guard = 0;

      while (truncated && guard < 20) {
        guard++;
        const listed = await env.VINYL_VIDEOS.list({ cursor, limit: 1000 });
        for (const obj of listed.objects || []) {
          if (!obj.key || obj.key.endsWith('/')) continue;
          const ext = getExt(obj.key);
          if (!VIDEO_EXTS.has(ext)) continue;
          videos.push({
            id: obj.key,
            key: obj.key,
            sizeBytes: obj.size,
            uploaded: obj.uploaded ? obj.uploaded.toISOString() : undefined,
          });
        }
        truncated = Boolean(listed.truncated);
        cursor = listed.truncated ? listed.cursor : undefined;
      }

      return new Response(JSON.stringify({ bucket: 'vinyl-videos', videos }), {
        status: 200,
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Cache-Control': 'public, max-age=120',
          ...corsHeaders(),
        },
      });
    }

    const key = decodeURIComponent(url.pathname.replace(/^\/+/, ''));
    if (!key || key.includes('..')) {
      return new Response('Invalid key', { status: 400, headers: corsHeaders() });
    }

    const rangeHeader = request.headers.get('Range');
    const obj = await env.VINYL_VIDEOS.get(key, rangeHeader ? { range: request.headers } : undefined);
    if (!obj) {
      return new Response('Not found', { status: 404, headers: corsHeaders() });
    }

    const headers = new Headers(corsHeaders());
    obj.writeHttpMetadata(headers);
    if (!headers.has('Content-Type')) {
      headers.set('Content-Type', VIDEO_EXT_MIME[getExt(key)] || 'application/octet-stream');
    }
    headers.set('Accept-Ranges', 'bytes');
    headers.set('ETag', obj.httpEtag);
    headers.set('Cache-Control', 'public, max-age=31536000, immutable');

    if (rangeHeader && obj.range) {
      const start = obj.range.offset ?? 0;
      const length = obj.range.length ?? obj.size - start;
      const end = start + length - 1;
      headers.set('Content-Range', `bytes ${start}-${end}/${obj.size}`);
      headers.set('Content-Length', String(length));
      return new Response(method === 'HEAD' ? null : obj.body, { status: 206, headers });
    }

    headers.set('Content-Length', String(obj.size));
    return new Response(method === 'HEAD' ? null : obj.body, { status: 200, headers });
  },
};
