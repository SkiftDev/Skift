#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uProgress;
uniform float uSeed;
uniform float uBlurStart;
uniform float uBlurEnd;
uniform vec3 uInkColor;
uniform float uInkTintStrength;
uniform sampler2D uTexture;

out vec4 fragColor;

vec3 mod289(vec3 x) {
  return x - floor(x * (1.0 / 289.0)) * 289.0;
}

vec2 mod289(vec2 x) {
  return x - floor(x * (1.0 / 289.0)) * 289.0;
}

vec3 permute(vec3 x) {
  return mod289(((x * 34.0) + 1.0) * x);
}

// 2D Simplex noise (Ashima / Gustavson).
float snoise(vec2 v) {
  const vec4 C = vec4(
    0.211324865405187,
    0.366025403784439,
   -0.577350269189626,
    0.024390243902439
  );
  vec2 i = floor(v + dot(v, C.yy));
  vec2 x0 = v - i + dot(i, C.xx);

  vec2 i1 = (x0.x > x0.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
  vec4 x12 = x0.xyxy + C.xxzz;
  x12.xy -= i1;

  i = mod289(i);
  vec3 p = permute(
    permute(i.y + vec3(0.0, i1.y, 1.0)) + i.x + vec3(0.0, i1.x, 1.0)
  );

  vec3 m = max(
    0.5 - vec3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)),
    0.0
  );
  m = m * m;
  m = m * m;

  vec3 x = 2.0 * fract(p * C.www) - 1.0;
  vec3 h = abs(x) - 0.5;
  vec3 ox = floor(x + 0.5);
  vec3 a0 = x - ox;

  m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);

  vec3 g;
  g.x = a0.x * x0.x + h.x * x0.y;
  g.yz = a0.yz * x12.xz + h.yz * x12.yw;
  return 130.0 * dot(m, g);
}

float fbm2(vec2 p) {
  mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
  float sum = 0.64 * snoise(p);
  p = rot * p * 2.02 + vec2(13.4, 27.1);
  sum += 0.36 * snoise(p);
  return clamp(sum * 0.5 + 0.5, 0.0, 1.0);
}

float fbm3(vec2 p, float fineDetail) {
  mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
  float sum = 0.56 * snoise(p);
  p = rot * p * 2.02 + vec2(17.1, 31.7);
  sum += 0.30 * snoise(p);
  p = rot * p * 2.01 + vec2(11.3, 23.9);
  sum += (0.14 * fineDetail) * snoise(p);
  return clamp(sum * 0.54 + 0.5, 0.0, 1.0);
}

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 uv = FlutterFragCoord().xy / safeSize;
  float t = clamp(uProgress, 0.0, 1.0);

  float aspect = safeSize.x / safeSize.y;
  float isBackdrop = step(uBlurStart, 1.5);
  float blurZone = smoothstep(uBlurStart, max(uBlurEnd, uBlurStart + 0.001), uv.y);

  // Anchor the organic ink bloom inside the album cover zone, with subtle
  // deterministic variation per track so each morph blooms uniquely.
  vec2 baseCenter = vec2(0.5, mix(0.5, 0.30, isBackdrop));
  vec2 seedShift = vec2(
    sin(uSeed * 6.2831853),
    cos(uSeed * 4.7123890)
  ) * vec2(0.08, 0.055);
  vec2 origin = baseCenter + seedShift;

  vec2 delta = vec2((uv.x - origin.x) * aspect, uv.y - origin.y);
  float maxX = max(origin.x, 1.0 - origin.x) * aspect;
  float maxY = max(origin.y, 1.0 - origin.y);
  float dist = clamp(length(delta) / max(length(vec2(maxX, maxY)), 0.001), 0.0, 1.0);

  // Domain-warped Simplex fBM produces vivid marbled ink-in-water tendrils on
  // the cover that soften continuously into the progressive bottom blur.
  vec2 seedOffset = vec2(uSeed * 19.37, uSeed * 11.73);
  vec2 nCoord = delta * 2.40 + seedOffset;
  vec2 warp = vec2(
    fbm2(nCoord + vec2(1.7, 9.2)),
    fbm2(nCoord + vec2(8.3, 2.8))
  );
  float warpStrength = mix(1.28, 0.22, blurZone);
  float inkNoise = fbm3(
    nCoord * 1.08 + (warp - 0.5) * warpStrength,
    1.0 - blurZone * 0.90
  );

  // Organic radial-plus-tendril field normalized strictly to [0, 1].
  float field = clamp(dist * 0.38 + inkNoise * 0.62, 0.0, 1.0);

  // Sculpted, softly feathered ink frontier on the artwork (0.068) widening
  // seamlessly to ultra-soft 0.34 in the bottom blur/gradient zone.
  float artFeather = mix(0.068, 0.34, blurZone);
  float artThreshold = mix(-artFeather, 1.0 + artFeather, t);
  float artAlpha = smoothstep(
    artThreshold - artFeather,
    artThreshold + artFeather,
    field
  );

  // Real-time bottom blur & gradient blend locked to morph progress with zero seam.
  float smoothCross = 1.0 - t;
  float blurAlpha = mix(smoothCross, artAlpha, 0.26);
  float rawAlpha = mix(artAlpha, blurAlpha, blurZone);
  float keepAlpha = (t <= 0.0) ? 1.0 : ((t >= 1.0) ? 0.0 : rawAlpha);

  // Noticeable liquid ripple refraction localized strictly to the dissolving ink rim.
  float edgeBand = 4.0 * keepAlpha * (1.0 - keepAlpha);
  float envelope = sin(t * 3.14159265);
  vec2 flow = (warp - 0.5) + normalize(delta + vec2(1e-4)) * 0.30;
  float rippleAmp = mix(0.034, 0.004, blurZone) * edgeBand * envelope;
  vec2 sampleUv = clamp(uv + flow * rippleAmp, vec2(0.0), vec2(1.0));

  vec4 outColor = texture(uTexture, sampleUv);

  // Cover-adapted liquid ink crest: dyes the curling ink frontier in the
  // incoming track's calibrated calm color while staying strictly 0 at t=0/1.
  float inkCrest =
      edgeBand * envelope * clamp(uInkTintStrength, 0.0, 1.0) * mix(0.86, 0.34, blurZone);
  vec3 tintedRgb = mix(outColor.rgb, uInkColor * outColor.a, inkCrest * 0.90);
  float veilAlpha = clamp(keepAlpha + inkCrest * 0.52 * (1.0 - keepAlpha), 0.0, 1.0);
  float finalAlpha = veilAlpha * outColor.a;
  vec3 inkVeilRgb = uInkColor * max(0.0, finalAlpha - keepAlpha * outColor.a);

  fragColor = vec4(tintedRgb * keepAlpha + inkVeilRgb, finalAlpha);
}
