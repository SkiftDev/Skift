/* ==========================================================================
   Skift Studio — Authentic Official NCS Trapcode Form 3D Sphere Visualizer
   ==========================================================================
   Pixel- and motion-calibrated to official NCS Trapcode Form releases:

   - Layer 1 — Thick, Solid, Perfectly Circular Base Border (behind particles):
     * Razor-smooth ~7.8% radius continuous circular base ring that remains
       100% complete & perfectly circular even when GLOW = 0
     * Strictly circular multi-octave outer optical glow follows the solid
       circular base border (zero wavy outer halo distortion!)
   - Layer 2 — Unified ~18,650-Particle 3D Sphere Lattice (inside/over border):
     * Continuous, cliff-free low-to-high sound adaptation (zero sudden pop,
       zero flashing, zero instant disappearance on low sound!)
     * Slow, curved, continuous cross-sphere movement gliding smoothly from
       one side to another at low sound -> lush overlapping translucent silk
       ribbons + crisp curved 3D dotted dome on high sound & drops
   ========================================================================== */
import * as THREE from './three.module.min.js';

(function initAetherNcsVisualizer() {
  const studio = window.__AETHER_STUDIO__;
  const stageMonitor = document.getElementById('stageMonitor');
  const ncsLayer = document.getElementById('ncsStageLayer');
  const webglMount = document.getElementById('ncsWebglMount');
  if (!studio || !stageMonitor || !ncsLayer || !webglMount) return;

  const engine = studio.engine;
  const audioEl = studio.audioEl;
  const $ = (id) => document.getElementById(id);

  // =========================================================================
  // 1. CONSTANTS, HARDWARE TIER & LINEAR-CALIBRATED NCS GENRE PALETTES
  // =========================================================================
  const isMobileDevice =
    /Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent || '') ||
    (window.innerWidth <= 860);
  const hwCores = typeof navigator.hardwareConcurrency === 'number' ? navigator.hardwareConcurrency : 8;
  const isLowSpecCpu = isMobileDevice || hwCores <= 2;

  // 2048-sample FFT window (~42.7ms at 48kHz) keeps beat/transient response 2x tighter than 4096 (85.3ms)
  const FFT_SIZE = 2048;
  const FFT_BINS = FFT_SIZE >> 1;
  const LOG_BINS = 128;        // 24 Hz .. 16 kHz
  const ANG_RES = 256;        // Smooth 360-degree live FFT audio map

  const RIM_U = 360;
  const RIM_V = 34;
  const DOME_COLS = 56;
  const DOME_ROWS = 148;
  let TOTAL_PARTICLES = 0;
  let HALF_PARTICLES = 0;
  const BLOOM_MIPS = 3; // Crisp 3-octave half-res official NCS Karis optical corona

  function srgbToLinearVec(r, g, b) {
    return new THREE.Vector3(Math.pow(r, 2.2), Math.pow(g, 2.2), Math.pow(b, 2.2));
  }

  function smoothstepJs(e0, e1, x) {
    const t = Math.max(0, Math.min(1, (x - e0) / (e1 - e0)));
    return t * t * (3 - 2 * t);
  }

  const GENRE_COLORS = {
    electro: { hex: '#faff00', rgb: '250, 255, 0', vec: srgbToLinearVec(0.98, 1.00, 0.00) },
    glitchhop: { hex: '#1fff0a', rgb: '31, 255, 10', vec: srgbToLinearVec(0.12, 1.00, 0.04) },
    dubstep: { hex: '#00e1ff', rgb: '0, 225, 255', vec: srgbToLinearVec(0.00, 0.88, 1.00) },
    cloud9: { hex: '#ff8500', rgb: '255, 133, 0', vec: srgbToLinearVec(1.00, 0.52, 0.00) },
    drumstep: { hex: '#ff0d1f', rgb: '255, 13, 31', vec: srgbToLinearVec(1.00, 0.05, 0.12) },
    futurebass: { hex: '#ff14d1', rgb: '255, 20, 209', vec: srgbToLinearVec(1.00, 0.08, 0.82) },
    house: { hex: '#ffffff', rgb: '255, 255, 255', vec: srgbToLinearVec(1.00, 1.00, 1.00) },
    aether: { hex: '#ae52ff', rgb: '174, 82, 255', vec: srgbToLinearVec(0.68, 0.32, 1.00) },
    colors: { hex: '#4cfcf0', rgb: '76, 252, 240', vec: srgbToLinearVec(0.92, 0.96, 1.00), prismatic: true }
  };

  // =========================================================================
  // 2. PRE-ALLOCATED AUDIO DSP BUFFERS (zero GC in render loop)
  // =========================================================================
  const fftBytes = new Uint8Array(FFT_BINS);
  const timeBytes = new Uint8Array(FFT_SIZE);
  const logLowBin = new Float32Array(LOG_BINS);
  const logHighBin = new Float32Array(LOG_BINS);
  const logCenterBin = new Float32Array(LOG_BINS);
  const logTilt = new Float32Array(LOG_BINS);
  const envBins = new Float32Array(LOG_BINS);
  const prevEnvBins = new Float32Array(LOG_BINS);

  const angSpecRaw = new Float32Array(ANG_RES);
  const angSpecTemp = new Float32Array(ANG_RES);
  const angSpecSmooth = new Float32Array(ANG_RES);
  const angSpecBroad = new Float32Array(ANG_RES);
  const angBinPos = new Float32Array(ANG_RES);
  const audioTexBytes = new Uint8Array(ANG_RES * 4);

  for (let a = 0; a < ANG_RES; a++) {
    const theta = (a / ANG_RES) * Math.PI * 2;
    const half = theta <= Math.PI ? theta / Math.PI : (Math.PI * 2 - theta) / Math.PI;
    angBinPos[a] = 2 + half * 98;
  }

  let calibratedSampleRate = 0;
  let subBinStart = 2, subBinEnd = 8;
  let bassBinStart = 3, bassBinEnd = 22;
  let midBinStart = 23, midBinEnd = 180;
  let highBinStart = 181, highBinEnd = 850;

  function buildLogBinLookup(sampleRate) {
    calibratedSampleRate = sampleRate;
    const fMin = 24, fMax = 16000, ratio = fMax / fMin, hz = sampleRate / FFT_SIZE;
    for (let i = 0; i < LOG_BINS; i++) {
      const t0 = i / LOG_BINS, t1 = (i + 1) / LOG_BINS, tc = (i + 0.5) / LOG_BINS;
      logLowBin[i] = Math.max(1, (fMin * Math.pow(ratio, t0)) / hz);
      logHighBin[i] = Math.min(FFT_BINS - 1, (fMin * Math.pow(ratio, t1)) / hz);
      logCenterBin[i] = Math.min(FFT_BINS - 2, Math.max(1, (fMin * Math.pow(ratio, tc)) / hz));
      logTilt[i] = 0.88 + 0.68 * Math.pow(tc, 0.70);
    }
    subBinStart = Math.max(1, Math.floor(25 / hz));
    subBinEnd = Math.max(subBinStart + 1, Math.ceil(85 / hz));
    bassBinStart = Math.max(1, Math.floor(40 / hz));
    bassBinEnd = Math.max(bassBinStart + 1, Math.ceil(220 / hz));
    midBinStart = Math.max(bassBinEnd + 1, Math.floor(250 / hz));
    midBinEnd = Math.min(FFT_BINS - 1, Math.ceil(2600 / hz));
    highBinStart = Math.max(midBinEnd + 1, Math.floor(3200 / hz));
    highBinEnd = Math.min(FFT_BINS - 1, Math.ceil(14000 / hz));
  }
  buildLogBinLookup(48000);

  // =========================================================================
  // 3. PARALLEL MASTERGAIN ANALYSER TAP (captures main audio, stems & FX tails)
  // =========================================================================
  let ncsAnalyser = null;
  let ncsAnalyserCtx = null;
  let ncsAnalyserSource = null;
  let ncsAnalyserConnected = false;
  let lastCtxResumeAttemptMs = 0;

  function ensureParallelAnalyser() {
    if (document.hidden || document.body.classList.contains('mode-normal')) return false;
    const curEngine = studio.engine || engine;
    const playing = !audioEl.paused && !audioEl.ended;
    const allowAttach = typeof studio.shouldAttachEngineForVisualizer === 'function'
      ? studio.shouldAttachEngineForVisualizer()
      : !document.body.classList.contains('mode-normal');
    if (playing && allowAttach && (!curEngine || !curEngine.audioCtx)) {
      if (typeof studio.ensureVisualizerSourceReady === 'function') {
        studio.ensureVisualizerSourceReady();
      } else if (typeof studio.ensureEngineReady === 'function') {
        studio.ensureEngineReady();
      }
    }
    const activeEngine = studio.engine || curEngine;
    if (!activeEngine) return false;
    const sig = typeof activeEngine.getVisualizerSignalSource === 'function'
      ? activeEngine.getVisualizerSignalSource()
      : (activeEngine.audioCtx && activeEngine.nodes && activeEngine.nodes.masterGain
        ? { ctx: activeEngine.audioCtx, source: activeEngine.nodes.masterGain, isTap: false }
        : null);
    if (!sig || !sig.ctx || !sig.source) return false;
    const ctx = sig.ctx;
    if (ctx.state !== 'running') {
      if (playing && ctx.state !== 'closed') {
        const nowMs = performance.now();
        if (nowMs - lastCtxResumeAttemptMs > 1200) {
          lastCtxResumeAttemptMs = nowMs;
          if (!sig.isTap && typeof activeEngine.ensureRunning === 'function') {
            activeEngine.ensureRunning();
          } else {
            ctx.resume().catch(() => { });
          }
        }
      }
      return false;
    }
    if (calibratedSampleRate !== ctx.sampleRate) buildLogBinLookup(ctx.sampleRate);

    if (!ncsAnalyser || ncsAnalyserCtx !== ctx) {
      if (ncsAnalyser && ncsAnalyserConnected && ncsAnalyserSource) {
        try { ncsAnalyserSource.disconnect(ncsAnalyser); } catch (_) { }
      }
      ncsAnalyser = ctx.createAnalyser();
      ncsAnalyser.fftSize = FFT_SIZE;
      ncsAnalyser.smoothingTimeConstant = 0.0;
      ncsAnalyser.minDecibels = -88;
      ncsAnalyser.maxDecibels = -16;
      ncsAnalyserCtx = ctx;
      ncsAnalyserSource = null;
      ncsAnalyserConnected = false;
    }
    if (ncsAnalyserConnected && ncsAnalyserSource !== sig.source) {
      try { if (ncsAnalyserSource) ncsAnalyserSource.disconnect(ncsAnalyser); } catch (_) { }
      ncsAnalyserConnected = false;
      ncsAnalyserSource = null;
    }
    if (!ncsAnalyserConnected) {
      try {
        sig.source.connect(ncsAnalyser);
        ncsAnalyserSource = sig.source;
        ncsAnalyserConnected = true;
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  function detachParallelAnalyser() {
    if (ncsAnalyser && ncsAnalyserConnected && ncsAnalyserSource) {
      try { ncsAnalyserSource.disconnect(ncsAnalyser); } catch (_) { }
      ncsAnalyserConnected = false;
      ncsAnalyserSource = null;
    }
  }

  // =========================================================================
  // 4. ULTRA-FAST C-INFINITY 3D HARMONIC WAVE FIELD & UNIFIED NCS SHADERS
  // =========================================================================
  const GLSL_NOISE = /* glsl */ `
    const float PI = 3.14159265359;

    float softTanh(float x) {
      float ex = exp(clamp(2.0 * x, -18.0, 18.0));
      return (ex - 1.0) / (ex + 1.0);
    }

    // 4-wave non-orthogonal 3D harmonic silk field:
    // C-infinity smooth (zero faceted kinks, zero simplex ALU bottleneck -> 20x faster on Intel UHD!)
    void evalWave3D(
      vec3 p, vec3 flow, float freq,
      out float wRad, out vec3 wVec, out vec3 wGrad
    ) {
      float ph1 = dot(p, vec3( 2.35,  1.65, 1.85)) * freq + flow.x;
      float ph2 = dot(p, vec3(-1.75,  2.60, 1.45)) * freq + flow.y;
      float ph3 = dot(p, vec3( 1.55, -2.05, 4.20)) * freq - flow.z;
      float ph4 = dot(p, vec3(-3.10, -2.25, 2.65)) * freq + flow.x * 0.72 - flow.y * 0.65;

      float s1 = sin(ph1), c1 = cos(ph1);
      float s2 = sin(ph2), c2 = cos(ph2);
      float s3 = sin(ph3), c3 = cos(ph3);
      float s4 = sin(ph4), c4 = cos(ph4);

      wRad = s1 * 0.36 + s2 * 0.30 + s3 * 0.24 + s4 * 0.14;
      wVec = vec3(
         c2 * 0.46 - s4 * 0.28 + c3 * 0.30,
        -c1 * 0.46 + c4 * 0.28 + s3 * 0.30,
         s1 * 0.30 - s2 * 0.30 + c3 * 0.40
      );
      wGrad = (
          vec3( 2.35,  1.65, 1.85) * (c1 * 0.36)
        + vec3(-1.75,  2.60, 1.45) * (c2 * 0.30)
        + vec3( 1.55, -2.05, 4.20) * (c3 * 0.24)
        + vec3(-3.10, -2.25, 2.65) * (c4 * 0.14)
      ) * freq;
    }
  `;

  // Shared cyclic prismatic spectrum engine calibrated to official NCS "Colors" releases:
  // Iridescent Periwinkle -> Electric Azure Blue -> Glacier Ice -> Blazing Yellow ->
  // Electric Mint -> Neon Aqua Cyan -> Electric Orchid -> Blazing Hot Magenta (seamless cyclic wrap)
  const GLSL_PRISMATIC = /* glsl */ `
    vec3 evalPrismaticSrgb(float u) {
      float t = fract(u);

      vec3 c0 = vec3(0.68, 0.58, 0.90); // 0.00 Silky Iridescent Periwinkle / Lilac (left rim)
      vec3 c1 = vec3(0.14, 0.51, 1.00); // 0.14 Electric Azure Blue (10:30 & 7:30)
      vec3 c2 = vec3(0.46, 0.80, 0.84); // 0.27 Glacier Ice-Cyan bridge (keeps Blue->Yellow neon-pure)
      vec3 c3 = vec3(1.00, 0.97, 0.05); // 0.41 Blazing NCS Neon Yellow (11:30 & 6:30)
      vec3 c4 = vec3(0.54, 1.00, 0.68); // 0.56 Electric Mint-Lime bridge (12:30 & 5:30)
      vec3 c5 = vec3(0.16, 0.99, 0.95); // 0.69 Pure Neon Aqua / Cyan (1:00 & 5:00)
      vec3 c6 = vec3(0.90, 0.42, 1.00); // 0.79 Electric Orchid (1:40 & 4:20)
      vec3 c7 = vec3(1.00, 0.14, 0.78); // 0.88..0.94 Blazing Hot Magenta / Neon Pink (2:00 - 4:00)

      vec3 col = c0;
      col = mix(col, c1, smoothstep(0.00, 0.14, t));
      col = mix(col, c2, smoothstep(0.16, 0.27, t));
      col = mix(col, c3, smoothstep(0.27, 0.40, t));
      col = mix(col, c4, smoothstep(0.43, 0.56, t));
      col = mix(col, c5, smoothstep(0.56, 0.69, t));
      col = mix(col, c6, smoothstep(0.71, 0.79, t));
      col = mix(col, c7, smoothstep(0.79, 0.88, t));
      col = mix(col, c0, smoothstep(0.94, 1.00, t));
      return col;
    }

    vec3 evalPrismaticLinear(vec2 localPos, float phase, float iridShift) {
      float coord = localPos.x * 0.455 - localPos.y * 0.014 + 0.465 + phase + iridShift;
      vec3 srgb = evalPrismaticSrgb(coord);
      return pow(max(srgb, vec3(0.0)), vec3(2.2));
    }
  `;

  // --- Layer 1: Thick, Razor-Smooth, Perfectly Circular Solid NCS Base Border ---
  // Rendered BEHIND the 3D particles; stays 100% complete & circular even at GLOW = 0!
  // Outer edge stays strictly circular (outerR = 1.000), while the inner edge moves
  // smoothly inward in exact sync with the peeling 3D particle waves!
  const BORDER_VERTEX_SHADER = /* glsl */ `
    precision highp float;
    uniform float uScale;
    varying vec2 vLocal;

    void main() {
      vLocal = position.xy;
      vec3 scaled = vec3(position.xy * uScale, 0.0);
      gl_Position = projectionMatrix * modelViewMatrix * vec4(scaled, 1.0);
    }
  `;

  const BORDER_FRAGMENT_SHADER = /* glsl */ `
    precision highp float;

    uniform vec3 uColor;
    uniform float uPrismatic;
    uniform float uColorPhase;
    uniform sampler2D uAudioTex;
    uniform float uAudioPhase;
    uniform vec3  uFlowVec;
    uniform float uWaveFreq;
    uniform vec3  uRoll;
    uniform float uBaseWave;
    uniform float uActivity;
    uniform float uParticleEnv;
    uniform float uHardPull;
    uniform float uHighIntensity;
    uniform float uKick;
    uniform float uBass;
    uniform float uHigh;
    uniform float uParticleReact;
    uniform float uPumpReact;
    uniform float uHdrScale;

    varying vec2 vLocal;

    ${GLSL_NOISE}
    ${GLSL_PRISMATIC}

    void main() {
      float r = length(vLocal);
      if (r < 0.805 || r > 1.010) discard;

      // Exact screen-plane angle matching the 3D particle lattice (including rollAng) -> 1:1 synced wave motion!
      vec2 baseDir = vLocal / r;
      vec3 pRing = vec3(
        baseDir.x * uRoll.x - baseDir.y * uRoll.y,
        baseDir.x * uRoll.y + baseDir.y * uRoll.x,
        0.0
      );
      float ang = atan(pRing.y, pRing.x);

      float env    = clamp(uParticleEnv, 0.0, 1.0);
      float pReact = clamp(uParticleReact * 1.50, 0.0, 2.25);

      float uSpec    = fract((ang - uAudioPhase) / (2.0 * PI) + 1.0);
      float specWide = texture2D(uAudioTex, vec2(uSpec, 0.5)).g;

      float beatSurge = (uHardPull * 0.408 + uBass * 0.312 * uHighIntensity + specWide * 0.18 * env);
      float waveAmp   = (uBaseWave + beatSurge) * pReact;

      float wRad;
      vec3  wVec;
      vec3  wGrad;
      evalWave3D(pRing, uFlowVec, uWaveFreq, wRad, wVec, wGrad);

      // 1:1 synced inward solar-plasma undulation tied to the peeling 3D rim ribbon particles (outerR stays 100% circular!)
      float splitPhase = sin(ang * 3.0 + uFlowVec.x * 1.10) * 0.55
                       + cos(ang * 5.0 - uFlowVec.y * 0.90) * 0.35;
      float rimSpec    = (specWide - 0.25) * env * 0.022 * pReact;
      float waveVal    = (wRad * 0.62 + splitPhase * 0.48) * (0.145 * waveAmp) + rimSpec;

      // Sleek circular core (~9.4% at rest) + wavy inward plasma tongues pulled by the inner rim particles
      float calmScale  = mix(0.45, 1.0, smoothstep(0.08, 0.55, env));
      float inwardWave = max(0.0, -waveVal * (1.85 + uKick * 0.55 * uPumpReact));
      float foldCap    = 0.044 * calmScale + 0.028 * uHardPull + 0.016 * uKick * uPumpReact;
      float innerFold  = foldCap * softTanh(inwardWave / max(0.008, foldCap));
      float outerR     = 1.000;
      float innerR     = outerR - (0.094 + innerFold);

      // Crisp outer edge + plasma-feathered inner edge where waves pull inward into the ribbon particles
      float plasmaSoft = mix(0.0044, 0.024, clamp(innerFold / 0.068, 0.0, 1.0));
      float outerMask  = smoothstep(outerR + 0.0036, outerR - 0.0024, r);
      float innerMask  = smoothstep(innerR - plasmaSoft, innerR + 0.0045, r);
      float body = outerMask * innerMask;
      if (body <= 0.001) discard;

      vec3 borderCol = uColor;
      if (uPrismatic > 0.001) {
        float waveShift = wRad * 0.018 * env;
        vec3 prismCol = evalPrismaticLinear(vLocal, uColorPhase, waveShift);
        borderCol = mix(uColor, prismCol, uPrismatic);
      }

      float beatPulse = 1.0 + uActivity * (uKick * 0.34 + uBass * 0.12 + uHigh * 0.05) * uPumpReact;
      float coreRad = body * 2.35 * beatPulse;
      gl_FragColor = vec4(borderCol * (coreRad * uHdrScale), 1.0);
    }
  `;

  // --- Layer 2: Unified Trapcode Form 3D Sphere Shader (Silky Horizon Ribbons + Pole-Free Dome) ---
  const NCS_VERTEX_SHADER = /* glsl */ `
    precision highp float;

    // x = isRim (1.0 rim ribbon, 0.0 dome sheet)
    // y = s (-1..+1 rim front/back depth) OR rr (0..1 dome radius)
    // z = absS (0 outer edge..1 inner edge) OR 0.0
    // w = prebaked base polar angle atan2(y, x)
    attribute vec4 aSphereInfo;
    // Rim:  (maxIn, activeProfBase, edgeFeather, inwardScale)
    // Dome: (edgeWeight, horizonBoost, ptMult, 0.0)
    attribute vec4 aPrecalc;

    uniform sampler2D uAudioTex;
    uniform float uAudioPhase;
    uniform vec3  uFlowVec;
    uniform float uWaveFreq;
    uniform vec3  uRoll;
    uniform vec4  uEnvPrecalc;
    uniform float uActivity;
    uniform float uParticleEnv;
    uniform float uHardPull;
    uniform float uHighIntensity;
    uniform float uKick;
    uniform float uBass;
    uniform float uMid;
    uniform float uHigh;
    uniform float uFlux;
    uniform float uParticleReact;
    uniform float uPumpReact;
    uniform float uPointScale;
    uniform float uPixelRatio;
    uniform float uScale;
    uniform float uCamDist;
    uniform float uLodBoost;
    uniform vec3  uColor;
    uniform float uPrismatic;
    uniform float uColorPhase;

    varying float vRadiance;
    varying float vSharpness;
    varying vec3  vColor;

    ${GLSL_NOISE}
    ${GLSL_PRISMATIC}

    void main() {
      bool isRim = aSphereInfo.x > 0.5;

      float pReact    = clamp(uParticleReact * 1.50, 0.0, 2.25);
      float pumpReact = clamp(uPumpReact, 0.0, 1.80);

      // Continuous, cliff-free low-to-high adaptation (ZERO instant disappear, ZERO sudden pop!)
      float env = clamp(uParticleEnv, 0.0, 1.0);
      if (env <= 0.0015 || pReact <= 0.001) {
        vRadiance = 0.0;
        vSharpness = -16.0;
        vColor = uColor;
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        gl_PointSize = 0.0;
        return;
      }

      // Gentle graceful roll around Z using CPU-hoisted (cos, sin, rollAng)
      vec3 p0 = vec3(
        position.x * uRoll.x - position.y * uRoll.y,
        position.x * uRoll.y + position.y * uRoll.x,
        position.z
      );
      float ang = aSphereInfo.w + uRoll.z;

      // 360-degree live smoothed FFT spectrum (angle-sorted vertices maximize L1 texture cache hits)
      float uSpec    = fract((ang - uAudioPhase) / (2.0 * PI) + 1.0);
      vec2  specTex  = texture2D(uAudioTex, vec2(uSpec, 0.5)).rg;
      float specFine = specTex.r;
      float specWide = specTex.g;

      // Smooth bass-locked wave amplitude: calm tight rim in vocal breakdowns -> dramatic ribbons on drops
      float beatSurge = (uHardPull * 0.46 + uKick * 0.24 * pumpReact + uBass * 0.30 * uHighIntensity + specWide * 0.16 * env);
      float waveAmp   = (uEnvPrecalc.x + beatSurge) * pReact;

      // Shared C-infinity 3D harmonic silk wave field (glides smoothly from one side to another)
      float wRad;
      vec3  wVec;
      vec3  wGrad;
      evalWave3D(p0, uFlowVec, uWaveFreq, wRad, wVec, wGrad);

      vec3  displaced;
      float radOut;
      float sharpOut;
      float ptMult;

      if (isRim) {
        // === PART A: 3D GRAZING-HORIZON SILKY RIBBONS (PEELING INWARD FROM SOLID BASE BORDER) ===
        float s     = aSphereInfo.y; // -1 (back ribbon) .. 0 (outer horizon) .. +1 (front ribbon)
        float edgeT = aSphereInfo.z; //  0 (outer edge) .. 1 (inner edge)

        // Opposing-phase 3D wave peels silky translucent ribbons smoothly INWARD off the circular border
        float splitPhase = sin(ang * 3.0 + s * 2.4 + uFlowVec.x * 1.10) * 0.55
                         + cos(ang * 5.0 - s * 2.8 - uFlowVec.y * 0.90) * 0.35;
        float rimSpec = (specWide - 0.25) * env * 0.022 * pReact;
        float waveVal = (wRad * 0.62 + splitPhase * 0.48) * (0.145 * waveAmp) + rimSpec;

        // Strictly inward ribbon curling using prebaked maxIn (aPrecalc.x) & inwardScale (aPrecalc.w)
        float maxIn = aPrecalc.x;
        float inwardRaw = max(0.0, -waveVal * aPrecalc.w);
        float radDisp = -maxIn * softTanh(inwardRaw / max(0.001, maxIn));

        // Geodesic silk-ribbon tangential flow along the 3D horizon
        vec3 tanVec = wVec - p0 * dot(wVec, p0);
        float tanAmp = (0.020 + 0.082 * edgeT) * waveAmp;
        vec3 pFlow = normalize(p0 + tanVec * tanAmp);

        displaced = pFlow * (0.988 + radDisp);

        // Luminous silky overlapping translucent ribbon shading using prebaked profile & feather
        vec3 gTanVec = wGrad - p0 * dot(wGrad, p0);
        float silkCrest = 1.0 + clamp(length(gTanVec) * waveAmp * 0.20, 0.0, 0.75);
        float activeProfile = aPrecalc.y * silkCrest;
        float beatBright = 1.0 + (uKick * 0.36 + uBass * 0.14 + uHigh * 0.08 + specFine * 0.14 * env + uFlux * 0.08)
                               * (0.48 * pumpReact + 0.52 * clamp(pReact, 0.2, 1.35));

        radOut   = 0.48 * uEnvPrecalc.y * activeProfile * aPrecalc.z * beatBright * uLodBoost;
        sharpOut = -9.8;
        ptMult   = 0.84 * (1.0 + uKick * 0.08 * pumpReact);
      } else {
        // === PART B: POLE-FREE CURVED 3D SPHERICAL DOME DOTTED SHEET ===
        float rr = aSphereInfo.y; // 0 (center) .. 0.992 (horizon)
        float edgeWeight = aPrecalc.x;

        float splitFront = sin(ang * 3.0 + 2.4 + uFlowVec.x * 1.10) * 0.55
                         + cos(ang * 5.0 - 2.8 - uFlowVec.y * 0.90) * 0.35;
        float domeWave = (wRad * 0.72 + splitFront * 0.36 * rr) * (0.205 * waveAmp * edgeWeight);
        float maxInDome = 0.26;
        float radDisp = domeWave >= 0.0
          ? 0.012 * softTanh(domeWave / 0.012)
          : -maxInDome * softTanh((-domeWave * 1.42) / maxInDome);

        // Smooth geodesic elastic bending gliding slowly from one side to the other
        vec3 tanVec = wVec - p0 * dot(wVec, p0);
        float tanAmp = (0.095 + 0.145 * edgeWeight) * waveAmp;
        vec3 pFlow = normalize(p0 + tanVec * tanAmp);

        displaced = pFlow * (0.968 + radDisp);

        // Crisp jewel-like pinpoint dotted lines using prebaked horizonBoost (aPrecalc.y) & ptMult (aPrecalc.z)
        vec3 gTanVec = wGrad - p0 * dot(wGrad, p0);
        float waveHighlight = 1.0 + smoothstep(0.14, 1.30, length(gTanVec) * waveAmp) * 1.10;
        float beatBright = 1.0 + (uKick * 0.34 + uBass * 0.14 + uHigh * 0.09 + specFine * 0.15 * env)
                               * clamp(pReact, 0.2, 1.35);

        radOut   = 0.29 * uEnvPrecalc.z * aPrecalc.y * waveHighlight * beatBright * uLodBoost;
        sharpOut = -17.5;
        ptMult   = aPrecalc.z;
      }

      // Apply rig rotation in 3D, then keep projected screen radius strictly inside the solid circular base border!
      vec3 worldPos = displaced * uScale;
      vec4 mvPos = modelViewMatrix * vec4(worldPos, 1.0);

      // Exact perspective containment inside outerR = 0.992 of the solid circular base border
      // -> guarantees ZERO wavy particles poke past the solid circular base ring even at GLOW = 0!
      float zCam = max(0.8, -mvPos.z);
      float projScale = uCamDist / zCam;
      float projR = (length(mvPos.xy) * projScale) / max(0.01, uScale);
      if (projR > 0.990) {
        mvPos.xy *= (0.990 / projR);
      }

      if (uPrismatic > 0.001) {
        vec2 screenLocal = (mvPos.xy * projScale) / max(0.01, uScale);
        // Subtle 3D holographic thin-film depth shift across foreground/background silk folds & dome crests
        float depthShift = displaced.z * 0.028 + wRad * 0.032 * env + (isRim ? aSphereInfo.y * 0.014 : 0.0);
        vec3 prismCol = evalPrismaticLinear(screenLocal, uColorPhase, depthShift);
        float jewelBoost = isRim ? 1.06 : 1.14;
        vColor = mix(uColor, prismCol * jewelBoost, uPrismatic);
      } else {
        vColor = uColor;
      }

      vRadiance  = radOut;
      vSharpness = sharpOut;

      gl_Position = projectionMatrix * mvPos;

      float persp = 4.5 / zCam;
      gl_PointSize = clamp(uPointScale * ptMult * persp, 1.40 * uPixelRatio, 7.0 * uPixelRatio);
    }
  `;

  const NCS_FRAGMENT_SHADER = /* glsl */ `
    precision highp float;

    uniform float uHdrScale;

    varying float vRadiance;
    varying float vSharpness;
    varying vec3  vColor;

    void main() {
      vec2 uv = gl_PointCoord - vec2(0.5);
      float d2 = dot(uv, uv);
      if (d2 > 0.25) discard;

      float edgeMask = smoothstep(0.25, 0.04, d2);
      float dotProfile = exp(d2 * vSharpness) * edgeMask;

      gl_FragColor = vec4(vColor * (vRadiance * dotProfile * uHdrScale), 1.0);
    }
  `;

  // --- Post-Processing: Tight Concentrated Official NCS Optical Glow (5-tap bilinear Karis) ---
  const POST_VERT = /* glsl */ `
    varying vec2 vUv;
    void main() {
      vUv = uv;
      gl_Position = vec4(position.xy, 0.0, 1.0);
    }
  `;

  const PREFILTER_FRAG = /* glsl */ `
    precision highp float;
    uniform sampler2D uSrc;
    uniform vec2 uTexelSize;
    uniform float uThreshold;
    uniform float uKnee;
    varying vec2 vUv;

    vec3 softThreshold(vec3 col) {
      float br = max(col.r, max(col.g, col.b));
      float rq = clamp(br - uThreshold + uKnee, 0.0, 2.0 * uKnee);
      rq = (rq * rq) / max(4.0 * uKnee, 1e-5);
      float weight = max(rq, br - uThreshold) / max(br, 1e-5);
      return col * weight;
    }

    float karisWeight(vec3 c) {
      float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
      return 1.0 / (1.0 + luma);
    }

    void main() {
      vec2 t = uTexelSize;
      vec3 g0 = softThreshold(texture2D(uSrc, vUv + vec2(-1.0,  1.0) * t).rgb);
      vec3 g1 = softThreshold(texture2D(uSrc, vUv + vec2( 1.0,  1.0) * t).rgb);
      vec3 g2 = softThreshold(texture2D(uSrc, vUv + vec2(-1.0, -1.0) * t).rgb);
      vec3 g3 = softThreshold(texture2D(uSrc, vUv + vec2( 1.0, -1.0) * t).rgb);
      vec3 g4 = softThreshold(texture2D(uSrc, vUv).rgb);

      float w0 = karisWeight(g0) * 0.125;
      float w1 = karisWeight(g1) * 0.125;
      float w2 = karisWeight(g2) * 0.125;
      float w3 = karisWeight(g3) * 0.125;
      float w4 = karisWeight(g4) * 0.500;

      vec3 res = (g0 * w0 + g1 * w1 + g2 * w2 + g3 * w3 + g4 * w4) / max(w0 + w1 + w2 + w3 + w4, 1e-5);
      gl_FragColor = vec4(res, 1.0);
    }
  `;

  const DOWNSAMPLE_FRAG = /* glsl */ `
    precision highp float;
    uniform sampler2D uSrc;
    uniform vec2 uTexelSize;
    varying vec2 vUv;

    void main() {
      vec2 t = uTexelSize;
      vec3 e = texture2D(uSrc, vUv).rgb;
      vec3 a = texture2D(uSrc, vUv + vec2(-1.0,  1.0) * t).rgb;
      vec3 b = texture2D(uSrc, vUv + vec2( 1.0,  1.0) * t).rgb;
      vec3 c = texture2D(uSrc, vUv + vec2(-1.0, -1.0) * t).rgb;
      vec3 d = texture2D(uSrc, vUv + vec2( 1.0, -1.0) * t).rgb;
      gl_FragColor = vec4(e * 0.5 + (a + b + c + d) * 0.125, 1.0);
    }
  `;

  const UPSAMPLE_FRAG = /* glsl */ `
    precision highp float;
    uniform sampler2D uSrc;
    uniform sampler2D uPrev;
    uniform vec2 uTexelSize;
    uniform float uRadius;
    uniform float uWeight;
    varying vec2 vUv;

    void main() {
      vec2 t = uTexelSize * uRadius;
      vec3 s = vec3(0.0);
      s += texture2D(uSrc, vUv + vec2(-1.0,  1.0) * t).rgb * 1.0;
      s += texture2D(uSrc, vUv + vec2( 0.0,  1.0) * t).rgb * 2.0;
      s += texture2D(uSrc, vUv + vec2( 1.0,  1.0) * t).rgb * 1.0;
      s += texture2D(uSrc, vUv + vec2(-1.0,  0.0) * t).rgb * 2.0;
      s += texture2D(uSrc, vUv).rgb                         * 4.0;
      s += texture2D(uSrc, vUv + vec2( 1.0,  0.0) * t).rgb * 2.0;
      s += texture2D(uSrc, vUv + vec2(-1.0, -1.0) * t).rgb * 1.0;
      s += texture2D(uSrc, vUv + vec2( 0.0, -1.0) * t).rgb * 2.0;
      s += texture2D(uSrc, vUv + vec2( 1.0, -1.0) * t).rgb * 1.0;
      s /= 16.0;

      vec3 prev = texture2D(uPrev, vUv).rgb;
      gl_FragColor = vec4(prev + s * uWeight, 1.0);
    }
  `;

  const COMPOSITE_FRAG = /* glsl */ `
    precision highp float;
    uniform sampler2D uScene;
    uniform sampler2D uBloom;
    uniform vec3 uColor;
    uniform float uPrismatic;
    uniform float uColorPhase;
    uniform vec2 uCircleCenter;
    uniform float uCircleRadiusUv;
    uniform float uAspect;
    uniform float uBloomStrength;
    uniform float uExposure;
    uniform float uTime;
    uniform float uLdrBoost;
    varying vec2 vUv;

    ${GLSL_PRISMATIC}

    float hash12(vec2 p) {
      vec3 p3 = fract(vec3(p.xyx) * 0.1031);
      p3 += dot(p3, p3.yzx + 33.33);
      return fract((p3.x + p3.y) * p3.z);
    }

    void main() {
      // Exact screen-space radial distance from the solid circular base border (1.0 = exact outer edge)
      vec2 dUv = (vUv - uCircleCenter) * vec2(uAspect, 1.0);
      float invRad = 1.0 / max(0.001, uCircleRadiusUv);
      float distR = length(dUv) * invRad;

      // Fast early-out for pure black background (~72% of stage pixels outside outer optical corona)
      if (distR > 1.12) {
        gl_FragColor = vec4(0.0, 0.0, 0.0, 1.0);
        return;
      }

      vec3 sceneCol = distR < 1.045 ? (texture2D(uScene, vUv).rgb * uLdrBoost) : vec3(0.0);
      vec3 innerBloom = vec3(0.0);
      vec3 circularGlow = vec3(0.0);

      if (uBloomStrength > 0.0005) {
        // Keep wavy particle bloom strictly INSIDE the solid circular base border so outer glow is NEVER wavy!
        if (distR < 1.008) {
          vec3 bloomCol = texture2D(uBloom, vUv).rgb * uLdrBoost;
          float bPeak = max(bloomCol.r, max(bloomCol.g, bloomCol.b));
          bloomCol *= smoothstep(0.008, 0.065, bPeak);
          float innerBloomMask = smoothstep(1.008, 0.942, distR);
          innerBloom = bloomCol * (innerBloomMask * 0.62);
        }

        // 100% mathematically circular outer & inner optical glow strictly following the solid circular base border!
        float dOut = max(distR - 1.000, 0.0);
        float dIn  = max(0.898 - distR, 0.0);
        float outerHalo = exp(-dOut * 46.0) * 0.50 + exp(-dOut * 112.0) * 0.85 + exp(-dOut * 288.0) * 0.72;
        float innerHalo = exp(-dIn * 96.0) * 0.34 + exp(-dIn * 248.0) * 0.36;
        float haloRaw = distR >= 1.000 ? outerHalo : (distR <= 0.898 ? innerHalo : 0.25);
        haloRaw *= smoothstep(0.006, 0.038, haloRaw);

        if (haloRaw > 0.0) {
          vec3 haloColor = uColor;
          if (uPrismatic > 0.001) {
            vec2 localPos = dUv * invRad;
            vec2 haloPos = distR > 1.0 ? (localPos / distR) : localPos;
            haloColor = mix(uColor, evalPrismaticLinear(haloPos, uColorPhase, 0.0), uPrismatic);
          }
          circularGlow = haloColor * (haloRaw * mix(1.15, 1.32, uPrismatic));
        }
      }

      vec3 hdr = (sceneCol + (innerBloom + circularGlow) * uBloomStrength) * uExposure;

      // Physically-motivated NCS highlight roll-off:
      // - Solid base border stays bold & complete even at GLOW = 0
      // - Interior dots, silk ribbons & circular outer glow stay rich saturated genre neon
      // - Dense additive crests warm subtly into a luminous incandescent core
      float peak = max(hdr.r, max(hdr.g, hdr.b));
      if (peak <= 0.00008) {
        gl_FragColor = vec4(0.0, 0.0, 0.0, 1.0);
        return;
      }
      float coreLift = smoothstep(2.10, 7.80, peak) * 0.34;
      vec3 lifted = hdr + vec3(coreLift * peak * 0.30);
      float liftedPeak = max(lifted.r, max(lifted.g, lifted.b));
      vec3 mapped = lifted / (1.0 + liftedPeak * 0.58);
      vec3 srgb = pow(max(mapped, vec3(0.0)), vec3(1.0 / 2.2));

      float haloMask = smoothstep(0.02, 0.25, max(srgb.r, max(srgb.g, srgb.b)));
      if (haloMask > 0.0) {
        float g = hash12(gl_FragCoord.xy + fract(uTime * 19.7) * 100.0) - 0.5;
        srgb += vec3(g * 0.006 * haloMask);
      }

      gl_FragColor = vec4(clamp(srgb, 0.0, 1.0), 1.0);
    }
  `;

  // =========================================================================
  // 5. WEBGL ENGINE & UNIFIED RIG (SOLID CIRCULAR BASE BORDER + 3D SPHERE)
  // =========================================================================
  let renderer = null;
  let scene = null;
  let camera = null;
  let rigGroup = null;
  let borderMesh = null;
  let borderMat = null;
  let ncsPoints = null;
  let ncsGeo = null;
  let ncsMat = null;
  let audioDataTex = null;

  let postScene = null;
  let postCamera = null;
  let postQuad = null;
  let rtScene = null;
  let rtDown = [];
  let rtUp = [];
  let matPrefilter = null;
  let matDownsample = null;
  let matUpsample = null;
  let matComposite = null;
  let useHalfFloat = true;

  const activeColor = GENRE_COLORS.house.vec.clone();
  const targetColor = GENRE_COLORS.house.vec.clone();
  let activePrismatic = 0;
  let targetPrismatic = 0;
  let prismaticPhase = 0;

  // Default levels: Glow 20, Particles 70, Pump 100
  let userGlow = (20 / 100) * 0.85;
  let userParticleReact = (70 / 100) * 1.50;
  let userPumpReact = (100 / 100) * 1.55;

  const LOGO_PRESETS = {
    aether: '../brand/skift_logo_mark.svg',
    ncs_new: 'assets/img/visualizer/NCS_NEW.svg?v=2',
    ncs_old: 'assets/img/visualizer/NCS_OLD.svg?v=2'
  };
  let activeLogoKey = 'ncs_new';
  let customLogoDataUrl = '';
  let stageCircleCenterX = 0.65; // Exact UV X center of the solid circular base border
  let stageCircleBaseRadiusUv = 0.36; // Exact UV Y radius of outerR=1.0 at scale=1.0
  let stageAspect = 1.88;
  let stageCamDist = 4.55;

  // Interactive 3D pointer tilt & drag orbit with spring-back inertia
  let pointerHover = false;
  let isDragging = false;
  let dragStartX = 0, dragStartY = 0;
  let targetTiltX = 0, targetTiltY = 0;
  let currentTiltX = 0, currentTiltY = 0;
  let dragOrbitX = 0, dragOrbitY = 0;

  function detectGpuProfileAndHalfFloat(glRenderer) {
    let isSoftwareGpu = false;
    try {
      const gl = glRenderer.getContext();
      const dbg = gl.getExtension('WEBGL_debug_renderer_info');
      const rendererStr = dbg
        ? String(gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) || '')
        : String(gl.getParameter(gl.RENDERER) || '');
      if (/SwiftShader|Basic Render Driver|llvmpipe|Software|Microsoft Basic/i.test(rendererStr)) {
        isSoftwareGpu = true;
        return { halfFloat: false, isSoftwareGpu };
      }
      // Enable true 16-bit HalfFloat HDR across all hardware GPUs (eliminates 8-bit clipping & gradient banding!)
      if (glRenderer.capabilities.isWebGL2) {
        const ext = gl.getExtension('EXT_color_buffer_half_float') || gl.getExtension('EXT_color_buffer_float');
        return { halfFloat: Boolean(ext), isSoftwareGpu };
      }
      const extHF = gl.getExtension('OES_texture_half_float');
      const extHFLin = gl.getExtension('OES_texture_half_float_linear');
      const extCB = gl.getExtension('EXT_color_buffer_half_float');
      return { halfFloat: Boolean(extHF && extHFLin && extCB), isSoftwareGpu };
    } catch (_) {
      return { halfFloat: false, isSoftwareGpu };
    }
  }

  function createRT(w, h, type) {
    const rt = new THREE.WebGLRenderTarget(Math.max(2, w), Math.max(2, h), {
      type,
      format: THREE.RGBAFormat,
      minFilter: THREE.LinearFilter,
      magFilter: THREE.LinearFilter,
      depthBuffer: false,
      stencilBuffer: false,
      generateMipmaps: false
    });
    rt.texture.wrapS = THREE.ClampToEdgeWrapping;
    rt.texture.wrapT = THREE.ClampToEdgeWrapping;
    return rt;
  }

  function buildRenderTargets(pxW, pxH) {
    disposeRenderTargets();
    const texType = useHalfFloat ? THREE.HalfFloatType : THREE.UnsignedByteType;
    rtScene = createRT(pxW, pxH, texType);

    let mw = Math.max(2, pxW >> 1);
    let mh = Math.max(2, pxH >> 1);
    for (let i = 0; i < BLOOM_MIPS; i++) {
      rtDown.push(createRT(mw, mh, texType));
      if (i < BLOOM_MIPS - 1) rtUp.push(createRT(mw, mh, texType));
      mw = Math.max(2, mw >> 1);
      mh = Math.max(2, mh >> 1);
    }
  }

  function disposeRenderTargets() {
    if (rtScene) { rtScene.dispose(); rtScene = null; }
    for (let i = 0; i < rtDown.length; i++) rtDown[i].dispose();
    for (let i = 0; i < rtUp.length; i++) rtUp[i].dispose();
    rtDown = [];
    rtUp = [];
  }

  let webglDisposeTimer = 0;

  function cancelWebGLDispose() {
    if (webglDisposeTimer) {
      clearTimeout(webglDisposeTimer);
      webglDisposeTimer = 0;
    }
  }

  // Release Three.js WebGL context, HDR render targets & buffers while in Player mode or minimized (~50-150MB VRAM/RAM freed!)
  function disposeWebGL() {
    cancelWebGLDispose();
    if (!renderer) return;
    cancelNextNcsFrame();
    try { disposeRenderTargets(); } catch (_) { }
    try { if (audioDataTex) audioDataTex.dispose(); } catch (_) { }
    try { if (borderMesh && borderMesh.geometry) borderMesh.geometry.dispose(); } catch (_) { }
    try { if (borderMat) borderMat.dispose(); } catch (_) { }
    try { if (ncsGeo) ncsGeo.dispose(); } catch (_) { }
    try { if (ncsMat) ncsMat.dispose(); } catch (_) { }
    try { if (postQuad && postQuad.geometry) postQuad.geometry.dispose(); } catch (_) { }
    try { if (matPrefilter) matPrefilter.dispose(); } catch (_) { }
    try { if (matDownsample) matDownsample.dispose(); } catch (_) { }
    try { if (matUpsample) matUpsample.dispose(); } catch (_) { }
    try { if (matComposite) matComposite.dispose(); } catch (_) { }
    try { renderer.dispose(); } catch (_) { }
    try {
      if (renderer.domElement && renderer.domElement.parentElement === webglMount) {
        webglMount.removeChild(renderer.domElement);
      }
    } catch (_) { }
    renderer = null;
    scene = null;
    camera = null;
    rigGroup = null;
    borderMesh = null;
    borderMat = null;
    ncsPoints = null;
    ncsGeo = null;
    ncsMat = null;
    audioDataTex = null;
    postScene = null;
    postCamera = null;
    postQuad = null;
    matPrefilter = null;
    matDownsample = null;
    matUpsample = null;
    matComposite = null;
    lastW = 0;
    lastH = 0;
    contextLost = false;
  }

  function scheduleWebGLDispose(delayMs) {
    cancelWebGLDispose();
    if (!renderer) return;
    webglDisposeTimer = setTimeout(() => {
      webglDisposeTimer = 0;
      if (!isNcsActive()) {
        disposeWebGL();
      }
    }, delayMs);
  }

  function buildTrapcodeFormSphere() {
    // 1. Collect Grazing-Horizon 3D Rim Band (360 x 34 = 12,240) + Pole-Free Dome (~6,450)
    // Prebake all static transcendental curves (pow, atan2, smoothstep) once at startup!
    const rimEven = [];
    const rimOdd = [];
    const BAND_THICK = 0.102; // Matches 30%-thicker ~10.2% solid circular base border!
    for (let v = 0; v < RIM_V; v++) {
      const vt = v / (RIM_V - 1);
      const s = vt * 2.0 - 1.0; // -1 (back ribbon) .. 0 (outer horizon) .. +1 (front ribbon)
      const absS = Math.abs(s);
      const r2d = 1.0 - BAND_THICK * Math.pow(absS, 1.05);
      const z = (s >= 0 ? 1 : -1) * Math.sqrt(Math.max(0, 1.0 - r2d * r2d));
      const maxIn = 0.010 + (0.165 - 0.010) * Math.pow(absS, 0.74);
      const activeProf = 0.76 + (0.38 - 0.76) * Math.pow(absS, 0.80);
      const edgeFeather = smoothstepJs(1.0, 0.82, absS) * smoothstepJs(0.0, 0.14, absS);
      const inwardScale = 0.65 + (2.25 - 0.65) * absS;
      // Golden-ratio helical stagger eliminates radial spoke/gear-tooth moire across the ring band!
      const phiOff = ((v * 0.61803398875) % 1.0) * ((Math.PI * 2.0) / RIM_U);
      for (let u = 0; u < RIM_U; u++) {
        const phi = (u / RIM_U) * Math.PI * 2.0 + phiOff;
        const px = r2d * Math.cos(phi);
        const py = r2d * Math.sin(phi);
        const baseAng = Math.atan2(py, px);
        const item = [px, py, z, 1.0, s, absS, baseAng, maxIn, activeProf, edgeFeather, inwardScale];
        if (((u + v) & 1) === 0) rimEven.push(item);
        else rimOdd.push(item);
      }
    }

    const domeEven = [];
    const domeOdd = [];
    for (let c = 0; c < DOME_COLS; c++) {
      const gx = ((c + 0.5) / DOME_COLS) * 2.0 - 1.0;
      for (let r = 0; r < DOME_ROWS; r++) {
        const gy = ((r + 0.5) / DOME_ROWS) * 2.0 - 1.0;
        const rr = Math.hypot(gx, gy);
        if (rr > 0.992) continue;
        const alpha = rr * (Math.PI * 0.5);
        const sinA = Math.sin(alpha);
        const cosA = Math.cos(alpha);
        const ux = rr > 1e-5 ? gx / rr : 1.0;
        const uy = rr > 1e-5 ? gy / rr : 0.0;
        const px = sinA * ux;
        const py = sinA * uy;
        const baseAng = rr > 0.0005 ? Math.atan2(py, px) : 0.0;
        const edgeWeight = 0.34 + 0.66 * Math.pow(rr, 1.12);
        const horizonBoost = 1.0 + (2.70 - 1.0) * Math.pow(rr, 2.15);
        const ptMult = 0.60 + (0.90 - 0.60) * Math.pow(rr, 1.7);
        const item = [px, py, cosA, 0.0, rr, 0.0, baseAng, edgeWeight, horizonBoost, ptMult, 0.0];
        if (((c + r) & 1) === 0) domeEven.push(item);
        else domeOdd.push(item);
      }
    }

    // Additive blending without depth test is 100% order-independent:
    // sorting each LOD half by polar angle maximizes GPU L1 vertex-texture cache hits on uAudioTex!
    const evenList = rimEven.concat(domeEven).sort((a, b) => a[6] - b[6]);
    const oddList = rimOdd.concat(domeOdd).sort((a, b) => a[6] - b[6]);
    HALF_PARTICLES = evenList.length;
    TOTAL_PARTICLES = evenList.length + oddList.length;

    const positions = new Float32Array(TOTAL_PARTICLES * 3);
    const info = new Float32Array(TOTAL_PARTICLES * 4);
    const precalc = new Float32Array(TOTAL_PARTICLES * 4);
    let idx = 0;
    const writeList = (list) => {
      for (let i = 0; i < list.length; i++) {
        const it = list[i];
        const i3 = idx * 3;
        positions[i3] = it[0];
        positions[i3 + 1] = it[1];
        positions[i3 + 2] = it[2];
        const i4 = idx * 4;
        info[i4] = it[3];
        info[i4 + 1] = it[4];
        info[i4 + 2] = it[5];
        info[i4 + 3] = it[6];
        precalc[i4] = it[7];
        precalc[i4 + 1] = it[8];
        precalc[i4 + 2] = it[9];
        precalc[i4 + 3] = it[10];
        idx++;
      }
    };
    writeList(evenList);
    writeList(oddList);

    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    geo.setAttribute('aSphereInfo', new THREE.BufferAttribute(info, 4));
    geo.setAttribute('aPrecalc', new THREE.BufferAttribute(precalc, 4));
    geo.boundingSphere = new THREE.Sphere(new THREE.Vector3(0, 0, 0), 2.5);
    return geo;
  }

  let customCirclePosition = 'right';

  function updateCameraFraming(cssW, cssH) {
    if (!camera) return;
    const w = Math.max(2, cssW || 640);
    const h = Math.max(2, cssH || 340);
    const aspect = Math.max(0.25, w / h);
    camera.aspect = aspect;

    // Exact 1:1 original NCS 16:9 framing:
    // - Circle center X = 70.86% (right) / 29.14% (left) / 50% (center)
    // - Circle outer diameter = 63.55% of stage height (radius UV = 0.3178)
    const isShifted = customCirclePosition === 'left' || customCirclePosition === 'right';
    if (isShifted) {
      const dir = customCirclePosition === 'left' ? -1 : 1;
      const shiftFactor = aspect >= 1.3 ? 0.2086 : 0.16;
      const shiftPx = Math.round(w * shiftFactor * dir);
      camera.setViewOffset(w, h, -shiftPx, 0, w, h);
      stageCircleCenterX = 0.5 + (shiftPx / w);
    } else {
      camera.clearViewOffset();
      stageCircleCenterX = 0.50;
    }
    camera.updateProjectionMatrix();

    const halfFovRad = THREE.MathUtils.degToRad(camera.fov * 0.5);
    const tanHalfFov = Math.tan(halfFovRad);
    // Exact 1:1 original NCS 16:9 screenshot circle diameter: 63.55% of stage height (radius UV = 0.3178)
    const targetRadiusUv = 0.3178 * Math.min(1.0, aspect / 1.55);
    const dist = 0.5 / Math.max(0.05, targetRadiusUv * tanHalfFov);
    camera.position.set(0, 0, dist);
    camera.lookAt(0, 0, 0);

    stageAspect = aspect;
    stageCamDist = dist;
    stageCircleBaseRadiusUv = 0.5 / Math.max(0.01, dist * tanHalfFov);
    if (ncsMat && ncsMat.uniforms && ncsMat.uniforms.uCamDist) {
      ncsMat.uniforms.uCamDist.value = dist;
    }
  }

  // High-Definition Adaptive Quality Tiers (Never drops below 1.0 native CSS DPR!):
  //   0 = Ultra HD (Native HiDPI pr <= 2.0 desktop / 1.5 mobile, full ~18,650 particles, 16-bit HDR)
  //   1 = High HD  (pr <= 1.35, full ~18,650 particles, 16-bit HDR)
  //   2 = Balanced (pr = 1.00, ~9,325 checkerboard particles — only used for software WebGL / severe overload)
  let baseQualityTier = 0;
  let qualityTier = 0;
  let activePr = 1;
  let isInViewport = !studio.isPublicPreview;
  let scrollYieldUntilMs = 0;
  let contextLost = false;
  let cachedLayerRect = null;

  function invalidateLayerRect() {
    cachedLayerRect = null;
  }

  function getLayerRect() {
    if (!cachedLayerRect) {
      cachedLayerRect = ncsLayer.getBoundingClientRect();
    }
    return cachedLayerRect;
  }

  // User-selectable FPS Standards (Default = 30 FPS):
  //   30 FPS  = Standard (Default low-load studio pacing)
  //   60 FPS  = High Smooth (Fluid 60Hz VSync pacing)
  //   120 FPS = Ultra Refresh (High-refresh 120Hz+ pacing)
  const FPS_STANDARDS = {
    30: { fps: 30, tierName: 'Standard', ambIntervalMs: 60, highPerfWarn: false },
    60: { fps: 60, tierName: 'High Smooth', ambIntervalMs: 42, highPerfWarn: false },
    120: { fps: 120, tierName: 'Ultra Refresh', ambIntervalMs: 32, highPerfWarn: true }
  };
  let activeTargetFps = 30;
  let activeAmbIntervalMs = FPS_STANDARDS[30].ambIntervalMs;

  function getTargetPixelRatio(cssW, cssH) {
    const dpr = window.devicePixelRatio || 1;
    const isBudgetMobile = isMobileDevice && (
      (typeof navigator.deviceMemory === 'number' && navigator.deviceMemory <= 4) ||
      (typeof navigator.hardwareConcurrency === 'number' && navigator.hardwareConcurrency <= 4)
    );
    let cap = isBudgetMobile ? 1.2 : (isMobileDevice ? 1.4 : 2.0);
    if (qualityTier >= 2) cap = 1.0;
    else if (qualityTier === 1) cap = isMobileDevice ? 1.15 : 1.35;
    let pr = Math.min(dpr, cap);
    const w = cssW || lastW || webglMount.clientWidth || 640;
    const h = cssH || lastH || webglMount.clientHeight || 340;
    const maxPixels = isBudgetMobile ? 720000 : (isMobileDevice ? 1050000 : (qualityTier >= 2 ? 2100000 : 3800000));
    const area = w * h * pr * pr;
    if (area > maxPixels && w > 0 && h > 0) {
      pr = Math.max(1.0, Math.sqrt(maxPixels / (w * h)));
    }
    return pr;
  }

  function computePointScale(pxW, pxH, pr) {
    const minDim = Math.min(pxW, pxH);
    const lodSizeBoost = qualityTier >= 2 ? 1.22 : 1.0;
    return Math.max(2.2 * pr, Math.min(4.8 * pr, minDim * 0.0052)) * lodSizeBoost;
  }

  function applyQualityTier(nextTier) {
    const clamped = Math.max(0, Math.min(2, nextTier));
    if (clamped === qualityTier && renderer) return;
    qualityTier = clamped;
    if (!renderer) return;

    if (ncsGeo) {
      ncsGeo.setDrawRange(0, qualityTier >= 2 ? HALF_PARTICLES : TOTAL_PARTICLES);
    }

    const w = lastW || webglMount.clientWidth || 640;
    const h = lastH || webglMount.clientHeight || 340;
    const pr = getTargetPixelRatio(w, h);
    const pxW = Math.max(2, Math.round(w * pr));
    const pxH = Math.max(2, Math.round(h * pr));
    if (Math.abs(pr - activePr) > 0.01) {
      activePr = pr;
      renderer.setPixelRatio(pr);
      renderer.setSize(w, h);
      buildRenderTargets(pxW, pxH);
    }
    if (ncsMat) {
      ncsMat.uniforms.uPointScale.value = computePointScale(pxW, pxH, activePr);
      ncsMat.uniforms.uPixelRatio.value = Math.max(1.0, activePr);
      ncsMat.uniforms.uLodBoost.value = qualityTier >= 2 ? 1.56 : 1.0;
    }
  }

  function initWebGL() {
    if (renderer) return;
    const width = Math.max(2, webglMount.clientWidth || 640);
    const height = Math.max(2, webglMount.clientHeight || 340);
    const pr = getTargetPixelRatio(width, height);
    activePr = pr;

    renderer = new THREE.WebGLRenderer({
      antialias: false,
      powerPreference: 'high-performance',
      stencil: false,
      depth: false,
      alpha: false
    });
    renderer.setPixelRatio(pr);
    renderer.setSize(width, height);
    renderer.setClearColor(0x000000, 1);
    renderer.autoClear = false;
    renderer.toneMapping = THREE.NoToneMapping;
    webglMount.innerHTML = '';
    webglMount.appendChild(renderer.domElement);

    if (!renderer.domElement.dataset.ctxLossBound) {
      renderer.domElement.dataset.ctxLossBound = '1';
      renderer.domElement.addEventListener('webglcontextlost', (e) => {
        e.preventDefault();
        contextLost = true;
        cancelNextNcsFrame();
        resumeReadyAtMs = 0;
        lastW = 0;
        lastH = 0;
      }, false);
      renderer.domElement.addEventListener('webglcontextrestored', () => {
        contextLost = false;
        const gpuProf = detectGpuProfileAndHalfFloat(renderer);
        useHalfFloat = gpuProf.halfFloat;
        const restoredHdrScale = useHalfFloat ? 0.65 : 0.16;
        if (borderMat && borderMat.uniforms && borderMat.uniforms.uHdrScale) {
          borderMat.uniforms.uHdrScale.value = restoredHdrScale;
        }
        if (ncsMat && ncsMat.uniforms && ncsMat.uniforms.uHdrScale) {
          ncsMat.uniforms.uHdrScale.value = restoredHdrScale;
        }
        if (matPrefilter && matPrefilter.uniforms) {
          matPrefilter.uniforms.uThreshold.value = useHalfFloat ? 0.72 : 0.18;
          matPrefilter.uniforms.uKnee.value = useHalfFloat ? 0.42 : 0.11;
        }
        if (matComposite && matComposite.uniforms && matComposite.uniforms.uLdrBoost) {
          matComposite.uniforms.uLdrBoost.value = useHalfFloat ? 1.0 : 4.1;
        }
        if (audioDataTex) audioDataTex.needsUpdate = true;
        lastW = 0;
        lastH = 0;
        prevTime = performance.now() * 0.001;
        prevRawMs = performance.now();
        lastRenderMs = 0;
        lastAmbPaintMs = 0;
        slowFrameStreak = 0;
        handleResize(true);
        wakeNcsLoop();
      }, false);
    }

    const gpuProf = detectGpuProfileAndHalfFloat(renderer);
    useHalfFloat = gpuProf.halfFloat;
    if (gpuProf.isSoftwareGpu) {
      baseQualityTier = 2;
      qualityTier = 2;
      activePr = getTargetPixelRatio(width, height);
      renderer.setPixelRatio(activePr);
      renderer.setSize(width, height);
    }

    scene = new THREE.Scene();
    camera = new THREE.PerspectiveCamera(38, width / height, 0.1, 30);
    updateCameraFraming(width, height);

    for (let a = 0; a < ANG_RES; a++) {
      const a4 = a * 4;
      audioTexBytes[a4] = 0;
      audioTexBytes[a4 + 1] = 0;
      audioTexBytes[a4 + 2] = 0;
      audioTexBytes[a4 + 3] = 255;
    }
    audioDataTex = new THREE.DataTexture(audioTexBytes, ANG_RES, 1, THREE.RGBAFormat);
    audioDataTex.minFilter = THREE.LinearFilter;
    audioDataTex.magFilter = THREE.LinearFilter;
    audioDataTex.wrapS = THREE.RepeatWrapping;
    audioDataTex.wrapT = THREE.ClampToEdgeWrapping;
    audioDataTex.needsUpdate = true;

    rigGroup = new THREE.Group();
    scene.add(rigGroup);

    const pxW = Math.max(2, Math.round(width * activePr));
    const pxH = Math.max(2, Math.round(height * activePr));
    const hdrScale = useHalfFloat ? 0.65 : 0.16;

    // Layer 1: Thick (~10.2%), solid, perfectly circular NCS base border (behind particles, camera-facing!)
    // Outer silhouette stays 100% circular while the inner curve moves in exact sync with the 3D particles!
    borderMat = new THREE.ShaderMaterial({
      vertexShader: BORDER_VERTEX_SHADER,
      fragmentShader: BORDER_FRAGMENT_SHADER,
      transparent: true,
      depthTest: false,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
      uniforms: {
        uColor: { value: activeColor },
        uPrismatic: { value: activePrismatic },
        uColorPhase: { value: prismaticPhase },
        uAudioTex: { value: audioDataTex },
        uAudioPhase: { value: 0 },
        uFlowVec: { value: new THREE.Vector3(0, 0, 0) },
        uWaveFreq: { value: 1.16 },
        uRoll: { value: new THREE.Vector3(Math.cos(-0.22), Math.sin(-0.22), -0.22) },
        uBaseWave: { value: 0 },
        uActivity: { value: 0 },
        uParticleEnv: { value: 0 },
        uHardPull: { value: 0 },
        uHighIntensity: { value: 0 },
        uKick: { value: 0 },
        uBass: { value: 0 },
        uHigh: { value: 0 },
        uParticleReact: { value: userParticleReact },
        uPumpReact: { value: userPumpReact },
        uScale: { value: 1.0 },
        uHdrScale: { value: hdrScale }
      }
    });
    borderMesh = new THREE.Mesh(new THREE.RingGeometry(0.805, 1.010, 192, 1), borderMat);
    borderMesh.frustumCulled = false;
    borderMesh.renderOrder = 0;
    scene.add(borderMesh);

    // Layer 2: Unified Trapcode Form 3D Sphere Lattice (~18,650 particles, 1 draw call, zero-alloc LOD)
    ncsGeo = buildTrapcodeFormSphere();
    ncsGeo.setDrawRange(0, qualityTier >= 2 ? HALF_PARTICLES : TOTAL_PARTICLES);
    ncsMat = new THREE.ShaderMaterial({
      vertexShader: NCS_VERTEX_SHADER,
      fragmentShader: NCS_FRAGMENT_SHADER,
      transparent: true,
      depthTest: false,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
      uniforms: {
        uAudioTex: { value: audioDataTex },
        uAudioPhase: { value: 0 },
        uFlowVec: { value: new THREE.Vector3(0, 0, 0) },
        uWaveFreq: { value: 1.16 },
        uRoll: { value: new THREE.Vector3(Math.cos(-0.22), Math.sin(-0.22), -0.22) },
        uEnvPrecalc: { value: new THREE.Vector4(0, 0, 0, 0) },
        uActivity: { value: 0 },
        uParticleEnv: { value: 0 },
        uHardPull: { value: 0 },
        uHighIntensity: { value: 0 },
        uKick: { value: 0 },
        uBass: { value: 0 },
        uMid: { value: 0 },
        uHigh: { value: 0 },
        uFlux: { value: 0 },
        uParticleReact: { value: userParticleReact },
        uPumpReact: { value: userPumpReact },
        uPointScale: { value: computePointScale(pxW, pxH, activePr) },
        uPixelRatio: { value: Math.max(1.0, activePr) },
        uScale: { value: 1.0 },
        uCamDist: { value: stageCamDist },
        uLodBoost: { value: qualityTier >= 2 ? 1.56 : 1.0 },
        uColor: { value: activeColor },
        uPrismatic: { value: activePrismatic },
        uColorPhase: { value: prismaticPhase },
        uHdrScale: { value: hdrScale }
      }
    });
    ncsPoints = new THREE.Points(ncsGeo, ncsMat);
    ncsPoints.frustumCulled = false;
    ncsPoints.renderOrder = 1;
    rigGroup.add(ncsPoints);

    // 3-octave Tight Concentrated Optical Glow pipeline (single fullscreen triangle + zero-clear opaque passes)
    postScene = new THREE.Scene();
    postCamera = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);

    matPrefilter = new THREE.ShaderMaterial({
      vertexShader: POST_VERT,
      fragmentShader: PREFILTER_FRAG,
      depthTest: false,
      depthWrite: false,
      blending: THREE.NoBlending,
      uniforms: {
        uSrc: { value: null },
        uTexelSize: { value: new THREE.Vector2(1 / pxW, 1 / pxH) },
        uThreshold: { value: useHalfFloat ? 0.72 : 0.18 },
        uKnee: { value: useHalfFloat ? 0.42 : 0.11 }
      }
    });

    matDownsample = new THREE.ShaderMaterial({
      vertexShader: POST_VERT,
      fragmentShader: DOWNSAMPLE_FRAG,
      depthTest: false,
      depthWrite: false,
      blending: THREE.NoBlending,
      uniforms: {
        uSrc: { value: null },
        uTexelSize: { value: new THREE.Vector2(1, 1) }
      }
    });

    matUpsample = new THREE.ShaderMaterial({
      vertexShader: POST_VERT,
      fragmentShader: UPSAMPLE_FRAG,
      depthTest: false,
      depthWrite: false,
      blending: THREE.NoBlending,
      uniforms: {
        uSrc: { value: null },
        uPrev: { value: null },
        uTexelSize: { value: new THREE.Vector2(1, 1) },
        uRadius: { value: 1.25 },
        uWeight: { value: 0.76 }
      }
    });

    matComposite = new THREE.ShaderMaterial({
      vertexShader: POST_VERT,
      fragmentShader: COMPOSITE_FRAG,
      depthTest: false,
      depthWrite: false,
      blending: THREE.NoBlending,
      uniforms: {
        uScene: { value: null },
        uBloom: { value: null },
        uColor: { value: activeColor },
        uPrismatic: { value: activePrismatic },
        uColorPhase: { value: prismaticPhase },
        uCircleCenter: { value: new THREE.Vector2(stageCircleCenterX, 0.5) },
        uCircleRadiusUv: { value: stageCircleBaseRadiusUv },
        uAspect: { value: stageAspect },
        uBloomStrength: { value: userGlow },
        uExposure: { value: 1.48 },
        uTime: { value: 0 },
        uLdrBoost: { value: useHalfFloat ? 1.0 : 4.1 }
      }
    });

    const fsTriGeo = new THREE.BufferGeometry();
    fsTriGeo.setAttribute('position', new THREE.BufferAttribute(new Float32Array([-1, -1, 0, 3, -1, 0, -1, 3, 0]), 3));
    fsTriGeo.setAttribute('uv', new THREE.BufferAttribute(new Float32Array([0, 0, 2, 0, 0, 2]), 2));
    postQuad = new THREE.Mesh(fsTriGeo, matComposite);
    postQuad.frustumCulled = false;
    postScene.add(postQuad);

    buildRenderTargets(pxW, pxH);
    lastW = width;
    lastH = height;
  }

  // =========================================================================
  // 6. HIGH-CONTRAST BEAT-LOCKED AUDIO DSP
  // =========================================================================
  let rafId = 0;
  let prevTime = performance.now() * 0.001;
  let runningPeak = 0.48;
  let lowBandPeak = 0.34;
  let prevSub = 0;
  let prevBass = 0;

  let soundActivity = 0;
  let softPullEnv = 0;  // Bass-locked Trapcode Form particle field envelope
  let hardPullEnv = 0;  // Instant-attack kick/drop silk-ribbon surge envelope
  let kickPumpEnv = 0;  // Official NCS Trapcode Sound Keys kick pump (instant attack, exponential falloff)
  let subSwellEnv = 0;  // Elastic sub-bass cushion (26..78 Hz)
  let bassDominanceEnv = 0; // Low-to-mid dominance tracker (rejects vocal/chord false triggers)
  const nativeNcsMetrics = {
    subEnergy: 0,
    kickTransient: 0,
    kickImpact: 0,
    bassBody: 0,
    midHighEnergy: 0,
    lowDominance: 0,
    subTransient: 0,
    clockSynced: false
  };
  let highIntensity = 0;  // Smoothly separates low-sound glide (0) from loud-drop impact (1)
  let diagAngle = 0;  // Smooth continuous diagonal 3D rotation angle
  let kickEnv = 0;
  let bassEnv = 0;
  let midEnv = 0;
  let highEnv = 0;
  let fluxEnv = 0;

  let waveFreqSmooth = 1.16;

  const flowPos = new THREE.Vector3(0, 0, 0);
  const flowVel = new THREE.Vector3(0, 0, 0);
  let audioPhase = 0.0;
  let audioPhaseVel = 0.0;

  let lastW = 0;
  let lastH = 0;
  let hasActiveTexData = false;
  let minVsyncMs = 16.67;
  let slowFrameStreak = 0;
  let lastRenderMs = 0;
  let lastAmbPaintMs = 0;
  let resumeReadyAtMs = 0;
  let videoCoverYieldUntilMs = 0;
  let isCoverSheetModalOpen = false;
  let cachedHeroVidEl = null;
  let wasHidden = Boolean(document.hidden);
  const btnVizFreezeEl = $('btnVizFreeze');

  function isNcsActive() {
    if (contextLost) return false;
    if (!studio.isPublicPreview) {
      const auth = window.__AETHER_AUTH__;
      if (!auth || !auth.loggedIn || !auth.user || !auth.user.isBeta) return false;
    }
    const st = studio.getState();
    return Boolean(st && st.vizMode === 'ncs' && !document.hidden && isInViewport && !document.body.classList.contains('mode-normal'));
  }

  // Cooperative macrotask -> rAF scheduler so Blink's HTMLMediaElement events (loadedmetadata,
  // durationchange, timeupdate) & .player-bar DOM text repaints NEVER starve behind BeginMainFrame!
  let yieldChannel = null;
  let yieldPending = false;
  if (typeof MessageChannel === 'function') {
    yieldChannel = new MessageChannel();
    yieldChannel.port1.onmessage = () => {
      if (!yieldPending) return;
      yieldPending = false;
      if (!rafId && isNcsActive()) {
        rafId = requestAnimationFrame(renderLoop);
      }
    };
  }

  function scheduleNextNcsFrame(yieldToTasks) {
    if (rafId || yieldPending) return;
    if (yieldToTasks && yieldChannel) {
      yieldPending = true;
      yieldChannel.port2.postMessage(0);
    } else {
      rafId = requestAnimationFrame(renderLoop);
    }
  }

  function cancelNextNcsFrame() {
    yieldPending = false;
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
    }
  }

  function wakeNcsLoop() {
    if (!isNcsActive()) return;
    if (!rafId && !yieldPending) {
      prevTime = performance.now() * 0.001;
      prevRawMs = performance.now();
      lastRenderMs = 0;
      rafId = requestAnimationFrame(renderLoop);
    }
  }

  function isFrozen() {
    return Boolean(btnVizFreezeEl && (btnVizFreezeEl.getAttribute('aria-pressed') === 'true' || btnVizFreezeEl.classList.contains('is-active')));
  }

  function handleResize(force = false) {
    invalidateLayerRect();
    if (!renderer || !isNcsActive()) return;
    const w = webglMount.clientWidth;
    const h = webglMount.clientHeight;
    if (!w || !h) return;
    const pr = getTargetPixelRatio(w, h);
    const targetsReady = Boolean(rtScene && rtDown.length === BLOOM_MIPS && rtUp.length === BLOOM_MIPS - 1);
    if (!force && targetsReady && w === lastW && h === lastH && Math.abs(pr - activePr) <= 0.01) return;
    lastW = w;
    lastH = h;
    activePr = pr;

    renderer.setPixelRatio(pr);
    renderer.setSize(w, h);
    updateCameraFraming(w, h);

    const pxW = Math.max(2, Math.round(w * pr));
    const pxH = Math.max(2, Math.round(h * pr));
    ncsMat.uniforms.uPointScale.value = computePointScale(pxW, pxH, pr);
    ncsMat.uniforms.uPixelRatio.value = Math.max(1.0, pr);

    buildRenderTargets(pxW, pxH);
    wakeNcsLoop();
  }

  function sampleBin(i) {
    const low = logLowBin[i], high = logHighBin[i];
    if (high - low < 1.75) {
      const c = logCenterBin[i], b0 = Math.floor(c), f = c - b0;
      const s0 = fftBytes[Math.max(0, b0 - 1)], s1 = fftBytes[b0];
      const s2 = fftBytes[b0 + 1], s3 = fftBytes[Math.min(FFT_BINS - 1, b0 + 2)];
      const v = 0.5 * ((2 * s1) + (-s0 + s2) * f + (2 * s0 - 5 * s1 + 4 * s2 - s3) * f * f + (-s0 + 3 * s1 - 3 * s2 + s3) * f * f * f);
      return Math.max(0, v) / 255;
    }
    const a = Math.floor(low), b = Math.ceil(high);
    let sq = 0, pk = 0;
    for (let k = a; k <= b; k++) {
      const n = fftBytes[k] / 255;
      sq += n * n;
      if (n > pk) pk = n;
    }
    return Math.sqrt(sq / (b - a + 1)) * 0.62 + pk * 0.38;
  }

  function bandAvg(start, end) {
    let sum = 0;
    const count = Math.max(1, end - start + 1);
    for (let b = start; b <= end; b++) sum += fftBytes[b];
    return sum / (count * 255);
  }

  function stepSignal(dt) {
    const fs = Math.min(dt * 60, 3);
    const atkSnap = 1 - Math.pow(1 - 0.985, fs);
    const atkFast = 1 - Math.pow(1 - 0.88, fs);
    const relSnap = 1 - Math.pow(1 - 0.30, fs);

    const audioActive = Boolean(audioEl && !audioEl.paused && !audioEl.ended);
    const tapReady = audioActive && ensureParallelAnalyser();

    let rms = 0;
    let kickTarget = 0;
    let subTarget = 0;
    let subOnset = 0;
    let bassOnset = 0;
    let bassTarget = 0;
    let midTarget = 0;
    let highTarget = 0;
    let energySum = 0;
    let softSpecSum = 0;
    let totalFlux = 0;
    let centroidNum = 0;
    let centroidDen = 0;
    let rawSub = 0;
    let rawBass = 0;
    let rawMid = 0;
    let nLowDom = 0;
    let ncsDomGate = 0;
    let kickTransCal = 0;
    let bassCal = 0;
    let soundDetected = false;

    if (tapReady) {
      ncsAnalyser.getByteTimeDomainData(timeBytes);
      // Sample only the latest 512 speaker-aligned samples (~10.6ms) for crisp RMS
      const rmsStart = Math.max(0, FFT_SIZE - 512);
      let sumSq = 0;
      let rmsCount = 0;
      for (let i = rmsStart; i < FFT_SIZE; i += 2) {
        const s = (timeBytes[i] - 128) * (1 / 128);
        sumSq += s * s;
        rmsCount++;
      }
      rms = Math.sqrt(sumSq / Math.max(1, rmsCount));

      ncsAnalyser.getByteFrequencyData(fftBytes);
      const hasNative =
        typeof ncsAnalyser.getNativeNcsMetrics === 'function' &&
        ncsAnalyser.getNativeNcsMetrics(nativeNcsMetrics);

      let fMax = 0;
      const scanLimit = Math.min(700, FFT_BINS);
      for (let b = 2; b < scanLimit; b += 2) {
        const v = fftBytes[b] / 255;
        if (v > fMax) fMax = v;
      }

      soundDetected =
        (rms > 0.0018) ||
        (fMax > 0.032) ||
        (hasNative && (
          nativeNcsMetrics.subEnergy > 0.02 ||
          nativeNcsMetrics.kickImpact > 0.02 ||
          nativeNcsMetrics.midHighEnergy > 0.02
        ));

      if (soundDetected) {
        const fluxScale = 1 / Math.max(0.45, Math.min(2.2, fs));

        let nSub = 0;
        let nKickTrans = 0;
        let nKickImp = 0;
        let nBass = 0;
        let nMidHigh = 0;
        let nSubTrans = 0;

        if (hasNative) {
          // Sample-accurate 4-band Butterworth biquad DSP evaluated right at the speaker playhead
          nSub = nativeNcsMetrics.subEnergy;
          nKickTrans = nativeNcsMetrics.kickTransient;
          nKickImp = nativeNcsMetrics.kickImpact;
          nBass = nativeNcsMetrics.bassBody;
          nMidHigh = nativeNcsMetrics.midHighEnergy;
          nLowDom = nativeNcsMetrics.lowDominance;
          nSubTrans = nativeNcsMetrics.subTransient;
        } else {
          // Web Audio FFT fallback (desktop browser / preview): emulate exact sub/kick/mid dominance
          nSub = bandAvg(subBinStart, subBinEnd);
          nBass = bandAvg(bassBinStart, bassBinEnd);
          nKickImp = Math.max(nSub * 0.92, nBass * 0.95);
          nMidHigh = bandAvg(midBinStart, Math.min(FFT_BINS - 1, highBinStart));
          const lowE = nSub * 1.15 + nKickImp * 1.0 + nBass * 0.45;
          nLowDom = lowE / (lowE + nMidHigh * 0.85 + 0.04);
          const subFollow = 1 - Math.pow(0.60, fs);
          const bassFollow = 1 - Math.pow(0.66, fs);
          nSubTrans = Math.max(0, (nSub - prevSub) * 2.4 * Math.min(1.35, 0.72 + 0.28 * fluxScale));
          nKickTrans = Math.max(0, (nKickImp - prevBass) * 2.6 * Math.min(1.35, 0.72 + 0.28 * fluxScale));
          prevSub += (nSub - prevSub) * subFollow;
          prevBass += (nKickImp - prevBass) * bassFollow;
        }

        // Low-band-only adaptive leveler: loud vocals/cymbals NEVER crush bass gain,
        // and quiet non-bass breakdowns NEVER over-boost background rumble into fake kicks!
        const rawLowMeasure = Math.max(nSub, nKickImp * 1.05, nBass * 0.85);
        if (nLowDom > 0.24 && rawLowMeasure > 0.08) {
          if (rawLowMeasure > lowBandPeak) {
            lowBandPeak += (rawLowMeasure - lowBandPeak) * Math.min(1, dt * 5.2);
          } else {
            lowBandPeak = Math.max(0.34, lowBandPeak - dt * 0.055);
          }
        } else {
          lowBandPeak = Math.max(0.34, lowBandPeak - dt * 0.025);
        }
        const lowGain = Math.min(2.15, 0.86 / Math.max(0.34, lowBandPeak));

        if (fMax > runningPeak) runningPeak += (fMax - runningPeak) * Math.min(1, dt * 4.2);
        else runningPeak = Math.max(0.34, runningPeak - dt * 0.045);
        const specGain = Math.min(1.95, 0.90 / runningPeak);

        // Strict NCS low-frequency dominance gate:
        // Loud acapella vocals, supersaw risers, piano & guitars (nLowDom < 0.16) -> 0.0!
        // Kick drums, 808s, EDM/DnB/House drops (even underneath loud vocals!) -> 1.0!
        ncsDomGate = smoothstepJs(0.16, 0.48, nLowDom);

        const subCal = Math.min(1.25, nSub * lowGain);
        const kickImpCal = Math.min(1.25, nKickImp * lowGain);
        kickTransCal = Math.min(1.45, nKickTrans * Math.min(1.85, 0.68 + lowGain * 0.55));
        const subTransCal = Math.min(1.35, nSubTrans * Math.min(1.85, 0.68 + lowGain * 0.55));
        bassCal = Math.min(1.20, nBass * lowGain);

        rawSub = subCal;
        rawBass = bassCal;
        rawMid = Math.min(1.0, nMidHigh);

        subOnset = subTransCal * ncsDomGate;
        bassOnset = kickTransCal * ncsDomGate;

        // Trapcode Sound Keys kick impact target (sub-bass + 46..118 Hz kick transient)
        const impShaped = Math.pow(Math.max(0, kickImpCal - 0.14) / 0.86, 1.32);
        kickTarget = Math.min(
          1.0,
          (impShaped * 0.68 + kickTransCal * 0.95 + subTransCal * 0.34) * ncsDomGate
        );

        // Deep sub-bass & bassline pressure cushion (26..165 Hz)
        const subShaped = Math.pow(Math.max(0, subCal - 0.11) / 0.89, 1.22);
        const bodyShaped = Math.pow(Math.max(0, bassCal - 0.16) / 0.84, 1.35);
        subTarget = Math.min(1.0, (subShaped * 0.78 + bodyShaped * 0.34) * ncsDomGate);
        bassTarget = subTarget;

        midTarget = Math.min(1.0, Math.pow(Math.max(0, rawMid - 0.06) / 0.94, 1.35) * 0.85);
        highTarget = Math.min(1.0, Math.pow(Math.max(0, bandAvg(highBinStart, highBinEnd) * specGain - 0.06) / 0.94, 1.40) * 1.15);

        // Bass-prioritized 360-degree angular spectrum
        const bassCutoffIdx = Math.floor(LOG_BINS * 0.34);
        const midAtten = 0.28 + 0.50 * ncsDomGate;
        for (let i = 0; i < LOG_BINS; i++) {
          prevEnvBins[i] = envBins[i];
          const rawV = sampleBin(i);
          softSpecSum += rawV;
          const isLowBin = i <= bassCutoffIdx;
          const binGain = isLowBin ? lowGain : (specGain * midAtten);
          const v = Math.min(1.22, rawV * binGain);
          const clean = v > 0.055 ? (v - 0.055) / 0.945 : 0;
          const shaped = Math.min(1.25, Math.pow(clean, 1.42) * logTilt[i]);
          const p = envBins[i];
          envBins[i] = p + (shaped - p) * (shaped > p ? atkSnap : relSnap);

          const e = envBins[i];
          energySum += e;
          totalFlux += Math.max(0, e - prevEnvBins[i]) * fluxScale * (isLowBin ? 1.25 : 0.45);

          const w = e * e;
          centroidNum += (i / (LOG_BINS - 1)) * w;
          centroidDen += w;
        }
      }
    } else if (studio.isPublicPreview) {
      // Landing-page public preview: synthesize a lively 128 BPM electronic spectrum
      const t = performance.now() * 0.001;
      const beatPhase = (t * (128 / 60)) % 1;
      const kickPulse = Math.exp(-beatPhase * 8.5);
      const subPulse = Math.exp(-beatPhase * 5.2);
      const synthWave = 0.5 + 0.5 * Math.sin(t * 2.1);

      soundDetected = true;
      rms = 0.14 + kickPulse * 0.16 + synthWave * 0.04;
      rawSub = 0.28 + subPulse * 0.62;
      rawBass = 0.30 + kickPulse * 0.56 + 0.10 * Math.sin(t * 3.4);
      rawMid = 0.24 + 0.22 * (0.5 + 0.5 * Math.sin(t * 4.2 + 0.8)) + kickPulse * 0.18;
      nLowDom = 0.82;
      ncsDomGate = 1.0;

      subOnset = beatPhase < 0.09 ? (1 - beatPhase / 0.09) * 0.55 : 0;
      bassOnset = beatPhase < 0.11 ? (1 - beatPhase / 0.11) * 0.62 : 0;
      kickTransCal = bassOnset;
      bassCal = rawBass;
      kickTarget = Math.min(1.0, kickPulse * 0.96 + subOnset * 0.45);
      subTarget = Math.min(1.0, subPulse * 0.85);
      bassTarget = subTarget;
      midTarget = Math.min(1.0, rawMid * 0.72);
      highTarget = Math.min(1.0, 0.20 + 0.30 * Math.abs(Math.sin(t * 6.8)) + kickPulse * 0.22);

      for (let i = 0; i < LOG_BINS; i++) {
        prevEnvBins[i] = envBins[i];
        const nx = i / (LOG_BINS - 1);
        const lowBump = Math.exp(-nx * 5.5) * (0.35 + kickPulse * 0.72);
        const midSwell = Math.exp(-Math.pow((nx - (0.32 + 0.18 * Math.sin(t * 1.3))) * 4.2, 2)) * (0.32 + 0.22 * synthWave);
        const hiSpark = Math.pow(nx, 1.6) * (0.14 + 0.24 * Math.abs(Math.sin(nx * 14.0 - t * 5.2)));
        const shaped = Math.min(1.15, (lowBump + midSwell + hiSpark) * logTilt[i] * 0.85);
        softSpecSum += shaped * 0.55;
        const p = envBins[i];
        envBins[i] = p + (shaped - p) * (shaped > p ? atkSnap : relSnap);

        const e = envBins[i];
        energySum += e;
        totalFlux += Math.max(0, e - prevEnvBins[i]);
        const w = e * e;
        centroidNum += nx * w;
        centroidDen += w;
      }
    }

    if (!soundDetected) {
      prevSub *= (1 - relSnap);
      prevBass *= (1 - relSnap);
      for (let i = 0; i < LOG_BINS; i++) {
        prevEnvBins[i] = envBins[i];
        envBins[i] *= (1 - relSnap);
      }
    }

    // === TRAPCODE SOUND KEYS INSTANT-ATTACK / EXPONENTIAL-FALLOFF PUMP ENGINE ===
    const atkKickPump = 1 - Math.pow(1 - 0.992, fs);
    const kickDecay = Math.exp(-dt / 0.112); // Crisp 112ms exponential falloff (razor-sharp at 128..174 BPM!)
    if (kickTarget > kickPumpEnv) {
      kickPumpEnv += (kickTarget - kickPumpEnv) * atkKickPump;
    } else {
      kickPumpEnv = Math.max(kickTarget, kickPumpEnv * kickDecay);
    }
    if (kickPumpEnv < 0.0012 && kickTarget === 0) kickPumpEnv = 0.0;

    const atkSubSwell = 1 - Math.pow(1 - 0.68, fs);
    const subDecay = Math.exp(-dt / 0.195); // Elastic 195ms deep sub-bass air-pressure cushion
    if (subTarget > subSwellEnv) {
      subSwellEnv += (subTarget - subSwellEnv) * atkSubSwell;
    } else {
      subSwellEnv = Math.max(subTarget, subSwellEnv * subDecay);
    }
    if (subSwellEnv < 0.0012 && subTarget === 0) subSwellEnv = 0.0;

    const domAtk = 1 - Math.pow(1 - 0.80, fs);
    const domRel = 1 - Math.pow(1 - 0.22, fs);
    bassDominanceEnv += (ncsDomGate - bassDominanceEnv) * (ncsDomGate > bassDominanceEnv ? domAtk : domRel);
    if (!soundDetected && bassDominanceEnv < 0.002) bassDominanceEnv = 0.0;

    kickEnv = kickPumpEnv;
    bassEnv = subSwellEnv;
    midEnv += (midTarget - midEnv) * (midTarget > midEnv ? atkFast : relSnap);
    highEnv += (highTarget - highEnv) * (highTarget > highEnv ? atkFast : relSnap);

    const fluxTarget = soundDetected ? Math.min(1.0, totalFlux * 0.26 * (0.20 + 0.80 * ncsDomGate)) : 0.0;
    fluxEnv += (fluxTarget - fluxEnv) * (fluxTarget > fluxEnv ? atkSnap : relSnap);

    const softSpecAvg = soundDetected ? Math.min(1.0, softSpecSum / (LOG_BINS * 0.22)) : 0.0;

    // Master sound presence gate (100% still on silence/pause, gentle ring life on soft sound)
    const actTarget = soundDetected
      ? Math.min(1.0, Math.pow(Math.min(1.0, rms * 14.0 + softSpecAvg * 0.90 + kickPumpEnv * 0.85), 0.55))
      : 0.0;
    const actRate = actTarget > soundActivity
      ? (1 - Math.pow(1 - 0.72, fs))
      : (1 - Math.pow(1 - 0.12, fs));
    soundActivity += (actTarget - soundActivity) * actRate;
    if (!soundDetected && soundActivity < 0.002) soundActivity = 0.0;

    // === BASS-LOCKED TRAPCODE FORM PARTICLE ENVELOPE (VOCALS/CHORDS DO NOT EXPLODE!) ===
    // Loud vocal-only or synth breakdown (no bass): calm composed halo capped <= 0.18!
    // Sub-bass & kick drops: fast ~45ms bloom into lush dramatic 3D Trapcode Form silk waves!
    const vocalCalmFloor = soundDetected
      ? Math.min(0.18, Math.pow(Math.min(1.0, rms * 1.45), 0.75) * 0.17)
      : 0.0;
    const bassParticleDrive = soundDetected
      ? Math.min(1.0, subSwellEnv * 0.70 + kickPumpEnv * 0.58 + bassCal * 0.26 * ncsDomGate)
      : 0.0;
    const adaptTarget = soundDetected
      ? Math.min(1.0, vocalCalmFloor * (1.0 - 0.65 * ncsDomGate) + bassParticleDrive * 0.96)
      : 0.0;

    const atkAdapt = 1 - Math.pow(1 - 0.54, fs); // Fast ~45ms response on drops
    const relAdapt = 1 - Math.pow(1 - 0.14, fs); // Clean ~240ms settle on breakdowns
    softPullEnv += (adaptTarget - softPullEnv) * (adaptTarget > softPullEnv ? atkAdapt : relAdapt);
    if (!soundDetected && softPullEnv < 0.0012) softPullEnv = 0.0;

    // Fast bass-locked intensity envelope (zero vocal/chord false trigger!)
    const hiTarget = soundDetected
      ? Math.min(1.0, (kickPumpEnv * 0.78 + subSwellEnv * 0.62) * (0.20 + 0.80 * bassDominanceEnv))
      : 0.0;
    highIntensity += (hiTarget - highIntensity) * (hiTarget > highIntensity ? (1 - Math.pow(1 - 0.82, fs)) : (1 - Math.pow(1 - 0.19, fs)));
    if (highIntensity < 0.0015 && hiTarget === 0) highIntensity = 0.0;

    // Instant-snap Trapcode Form silk-ribbon surge locked 1:1 to kicks & sub drops
    const hardTarget = soundDetected
      ? Math.min(1.0, kickPumpEnv * 0.86 + subSwellEnv * 0.42 + kickTransCal * 0.48 * ncsDomGate)
      : 0.0;
    hardPullEnv += (hardTarget - hardPullEnv) * (hardTarget > hardPullEnv ? (1 - Math.pow(1 - 0.92, fs)) : (1 - Math.pow(1 - 0.22, fs)));

    // Continuous curved spherical movement: calm subtle drift in breakdowns, energetic whip on bass drops
    if ((softPullEnv > 0.0015 || soundActivity > 0.002) && userParticleReact > 0.001) {
      const pMotion = Math.min(1.35, 0.45 + userParticleReact * 0.62);
      diagAngle += dt * (0.24 + 0.34 * softPullEnv + 0.28 * kickPumpEnv + 0.18 * subSwellEnv) * pMotion;
    }

    // Silky harmonic spatial frequency
    const centroid = centroidDen > 0.0005 ? (centroidNum / centroidDen) : 0.24;
    const targetFreq = 1.02 + Math.max(0, Math.min(1, centroid * 0.72 + highEnv * 0.16)) * (0.10 + 0.18 * softPullEnv);
    waveFreqSmooth += (targetFreq - waveFreqSmooth) * (1 - Math.pow(1 - 0.09, fs));

    // Smooth bi-directional curved spherical sweep + punchy kick momentum on drops
    const friction = Math.pow(0.11, dt);
    if ((softPullEnv > 0.0015 || soundActivity > 0.002) && userParticleReact > 0.001) {
      const pFlow = Math.min(1.4, userParticleReact);
      const glideSpeed = (0.42 + 0.64 * softPullEnv + 0.56 * kickPumpEnv + 0.34 * subSwellEnv) * Math.min(1.25, 0.48 + pFlow * 0.54);
      flowPos.x += dt * glideSpeed * (Math.cos(diagAngle * 0.65) * 1.35 + 0.32);
      flowPos.y += dt * glideSpeed * (Math.sin(diagAngle * 0.50 + 1.05) * 1.15);
      flowPos.z += dt * glideSpeed * (Math.cos(diagAngle * 0.38 - 0.70) * 0.90);
      audioPhase += dt * (0.24 + glideSpeed * 0.32);

      // Bass-locked kick shockwave momentum across the 3D sphere
      const kickPush = (kickTransCal * 2.4 * ncsDomGate + kickPumpEnv * 1.35 + subOnset * 1.8) * pFlow;
      const bassSweep = subSwellEnv * (0.65 + fluxEnv * 0.95) * pFlow;

      flowVel.x += (kickPush * 0.78 + bassSweep * Math.cos(audioPhase * 0.8 + centroid * 3.4)) * dt * 4.2;
      flowVel.y += kickPush * 0.62 * dt * 3.8;
      flowVel.z += (kickPush * 0.38 + highEnv * 0.25 * bassDominanceEnv) * Math.sin(audioPhase * 0.7 - centroid * 3.0) * dt * 3.2;
      audioPhaseVel += (kickPumpEnv * 0.95 + subSwellEnv * 0.45 + fluxEnv * 0.45) * pFlow * dt * 3.2;
    }

    flowVel.multiplyScalar(friction);
    if (flowVel.length() > 2.4) flowVel.setLength(2.4);
    flowPos.addScaledVector(flowVel, dt);

    audioPhaseVel *= friction;
    audioPhase += audioPhaseVel * dt;

    // Publish live energy telemetry so audio-engine & mood-engine reuse this FFT with 0 duplicate AnalyserNode!
    if (!window.__AETHER_ENERGY__) window.__AETHER_ENERGY__ = { level: 0, bass: 0, mid: 0, treble: 0 };
    window.__AETHER_ENERGY__.level = soundDetected ? Math.min(1, rms * 2.6) : Math.min(1, soundActivity * 0.45);
    window.__AETHER_ENERGY__.bass = Math.min(1, Math.max(kickPumpEnv, subSwellEnv));
    window.__AETHER_ENERGY__.mid = Math.min(1, midEnv * 0.95);
    window.__AETHER_ENERGY__.treble = Math.min(1, highEnv * 0.95);

    if (soundDetected || soundActivity > 0.002 || hasActiveTexData) {
      for (let a = 0; a < ANG_RES; a++) {
        if (soundDetected) {
          const pos = angBinPos[a];
          const i0 = Math.floor(pos), f = pos - i0;
          const i1 = Math.min(LOG_BINS - 1, i0 + 1);
          angSpecRaw[a] = Math.min(1.0, envBins[i0] * (1 - f) + envBins[i1] * f);
        } else {
          angSpecRaw[a] = 0.0;
        }
      }

      for (let pass = 0; pass < 4; pass++) {
        const src = (pass & 1) === 0 ? angSpecRaw : angSpecTemp;
        const dst = (pass & 1) === 0 ? angSpecTemp : angSpecRaw;
        for (let a = 0; a < ANG_RES; a++) {
          const m3 = src[(a - 3 + ANG_RES) & 255];
          const m2 = src[(a - 2 + ANG_RES) & 255];
          const m1 = src[(a - 1 + ANG_RES) & 255];
          const p1 = src[(a + 1) & 255];
          const p2 = src[(a + 2) & 255];
          const p3 = src[(a + 3) & 255];
          dst[a] = (m3 + p3) * 0.055 + (m2 + p2) * 0.12 + (m1 + p1) * 0.20 + src[a] * 0.25;
        }
      }

      let anyTex = false;

      for (let a = 0; a < ANG_RES; a++) {
        const target = Math.max(0, Math.min(1, angSpecRaw[a]));
        const nextSpec = angSpecSmooth[a] + (target - angSpecSmooth[a]) * (target > angSpecSmooth[a] ? atkSnap : relSnap);
        angSpecSmooth[a] = nextSpec < 0.0015 && !soundDetected ? 0 : nextSpec;
        if (angSpecSmooth[a] > 0) anyTex = true;
      }

      // Compute silky broad-lobed spectral envelope (stored in G channel for sweeping 3D sphere waves)
      for (let a = 0; a < ANG_RES; a++) {
        const wSum =
          angSpecSmooth[(a - 12 + ANG_RES) & 255] * 0.08 +
          angSpecSmooth[(a - 8 + ANG_RES) & 255] * 0.14 +
          angSpecSmooth[(a - 4 + ANG_RES) & 255] * 0.18 +
          angSpecSmooth[a] * 0.20 +
          angSpecSmooth[(a + 4) & 255] * 0.18 +
          angSpecSmooth[(a + 8) & 255] * 0.14 +
          angSpecSmooth[(a + 12) & 255] * 0.08;
        angSpecBroad[a] = wSum;
        const a4 = a << 2;
        audioTexBytes[a4] = (angSpecSmooth[a] * 255 + 0.5) | 0;
        audioTexBytes[a4 + 1] = (wSum * 255 + 0.5) | 0;
      }
      hasActiveTexData = anyTex;
      audioDataTex.needsUpdate = true;
    }
  }

  // =========================================================================
  // 7. TIGHT CONCENTRATED OFFICIAL NCS OPTICAL GLOW PIPELINE
  // =========================================================================
  // Crisp 3-octave half-res concentrated optical glow (rich neon halo around folded rim!)
  const UPSAMPLE_WEIGHTS = [0.76, 0.44];

  function renderPipeline(now) {
    if (!renderer || contextLost || !rtScene || rtDown.length < BLOOM_MIPS || rtUp.length < BLOOM_MIPS - 1) {
      return false;
    }
    try {
      const bloomStrength = userGlow * (1.0 + (kickPumpEnv * 0.55 + subSwellEnv * 0.22 + fluxEnv * 0.10) * userPumpReact);
      const sw = rtScene.width;
      const sh = rtScene.height;

      // Full-target clear preserves GPU tile hardware fast-clear metadata (0.01ms)
      renderer.setRenderTarget(rtScene);
      renderer.setClearColor(0x000000, 1);
      renderer.clear(true, false, false);
      renderer.render(scene, camera);

      // Only run the 5-pass Karis optical bloom pyramid when GLOW > 0 (opaque NoBlending overwrites 100% -> no clear needed!)
      if (bloomStrength > 0.0005) {
        postQuad.material = matPrefilter;
        matPrefilter.uniforms.uSrc.value = rtScene.texture;
        matPrefilter.uniforms.uTexelSize.value.set(1 / sw, 1 / sh);
        renderer.setRenderTarget(rtDown[0]);
        renderer.render(postScene, postCamera);

        postQuad.material = matDownsample;
        for (let i = 1; i < BLOOM_MIPS; i++) {
          const prev = rtDown[i - 1];
          matDownsample.uniforms.uSrc.value = prev.texture;
          matDownsample.uniforms.uTexelSize.value.set(1 / prev.width, 1 / prev.height);
          renderer.setRenderTarget(rtDown[i]);
          renderer.render(postScene, postCamera);
        }

        postQuad.material = matUpsample;
        let srcTex = rtDown[BLOOM_MIPS - 1].texture;
        let srcW = rtDown[BLOOM_MIPS - 1].width;
        let srcH = rtDown[BLOOM_MIPS - 1].height;

        for (let i = BLOOM_MIPS - 2; i >= 0; i--) {
          matUpsample.uniforms.uSrc.value = srcTex;
          matUpsample.uniforms.uPrev.value = rtDown[i].texture;
          matUpsample.uniforms.uTexelSize.value.set(1 / srcW, 1 / srcH);
          matUpsample.uniforms.uRadius.value = 0.65 + i * 0.16;
          matUpsample.uniforms.uWeight.value = UPSAMPLE_WEIGHTS[i];
          renderer.setRenderTarget(rtUp[i]);
          renderer.render(postScene, postCamera);
          srcTex = rtUp[i].texture;
          srcW = rtUp[i].width;
          srcH = rtUp[i].height;
        }
      }

      postQuad.material = matComposite;
      matComposite.uniforms.uScene.value = rtScene.texture;
      matComposite.uniforms.uBloom.value = rtUp[0].texture;
      matComposite.uniforms.uPrismatic.value = activePrismatic;
      matComposite.uniforms.uColorPhase.value = prismaticPhase;
      matComposite.uniforms.uCircleCenter.value.set(stageCircleCenterX, 0.5);
      matComposite.uniforms.uCircleRadiusUv.value = stageCircleBaseRadiusUv * currentKickScale;
      matComposite.uniforms.uAspect.value = stageAspect;
      matComposite.uniforms.uBloomStrength.value = bloomStrength;
      matComposite.uniforms.uTime.value = now;
      renderer.setRenderTarget(null);
      renderer.render(postScene, postCamera);
      return true;
    } catch (_) {
      return false;
    }
  }

  // =========================================================================
  // 8. ADAPTIVE UNDER-GLASS STAGE AMBIENT REFLECTION & STUDIO DECK CONTROLLER
  // =========================================================================
  const heroStageCard = $('heroStageCard');
  const stageAmbCanvas = $('stageAmbientCanvas');
  const ncsDeckController = $('ncsDeckController');
  const ncsCustomBgEl = $('ncsCustomBg');
  const ncsLogoOverlay = $('ncsLogoOverlay');
  const ncsStageLogoImg = $('ncsStageLogoImg');
  const ncsSwatches = $('ncsGenreSwatches');
  const ncsBloomIn = $('ncsBloomSlider');
  const ncsBloomVal = $('ncsBloomVal');
  const ncsParticleIn = $('ncsParticleReactSlider');
  const ncsParticleVal = $('ncsParticleReactVal');
  const ncsPumpIn = $('ncsPumpReactSlider');
  const ncsPumpVal = $('ncsPumpReactVal');
  const ncsFpsPicker = $('ncsFpsPicker');
  const ncsFpsTierLabel = $('ncsFpsTierLabel');
  const ncsFpsConfirmModal = $('ncsFpsConfirmModal');
  const ncsFpsKeepVal = $('ncsFpsKeepVal');
  const btnNcsFpsCancel = $('btnNcsFpsCancel');
  const btnNcsFpsConfirm = $('btnNcsFpsConfirm');
  const ncsLogoPicker = $('ncsLogoPicker');
  const btnNcsLogoUpload = $('btnNcsLogoUpload');
  const ncsLogoFileInput = $('ncsLogoFileInput');
  const btnNcsBgUpload = $('btnNcsBgUpload');
  const ncsBgStatusLabel = $('ncsBgStatusLabel');
  const btnNcsBgReset = $('btnNcsBgReset');
  const ncsBgFileInput = $('ncsBgFileInput');

  // Under-glass 24x14 hardware-bilinear diffused light field (< 2 KB RAM, zero GPU readback,
  // zero CSS blur overhead, velvet temporal damping + ordered sub-LSB dithering for zero banding)
  const AMB_W = 24;
  const AMB_H = 14;
  const AMB_CELLS = AMB_W * AMB_H;
  const ambCtx = stageAmbCanvas
    ? stageAmbCanvas.getContext('2d', { alpha: false, willReadFrequently: false })
    : null;
  const ambImgData = ambCtx ? ambCtx.createImageData(AMB_W, AMB_H) : null;
  const ambCurRgb = new Float32Array(AMB_CELLS * 3);
  const ambOutRgb = new Float32Array(3);
  const prefersReducedMotion = Boolean(
    window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches
  );
  const BAYER_4X4 = new Float32Array([
    -0.44, 0.06, -0.31, 0.19,
    0.31, -0.19, 0.44, -0.06,
    -0.25, 0.25, -0.38, 0.12,
    0.38, -0.12, 0.25, -0.25
  ]);

  let ambReady = false;
  let ambCenterX = stageCircleCenterX;
  let ambGlowEnv = userGlow;
  let ambPulseEnv = 0;
  let ambEnergyEnv = 0;
  let ambLastMaxDiff = 0;
  const ambSpatialCache = new Float32Array(AMB_CELLS);
  let ambSpatialCacheCenterX = -1;

  // Exact JS twin of GLSL evalPrismaticSrgb() — writes perceptual sRGB (0..1) into out[0..2]
  function evalPrismaticSrgbJs(u, out) {
    const t = u - Math.floor(u);
    let r = 0.68, g = 0.58, b = 0.90;
    let m;
    m = smoothstepJs(0.00, 0.14, t); r += (0.14 - r) * m; g += (0.51 - g) * m; b += (1.00 - b) * m;
    m = smoothstepJs(0.16, 0.27, t); r += (0.46 - r) * m; g += (0.80 - g) * m; b += (0.84 - b) * m;
    m = smoothstepJs(0.27, 0.40, t); r += (1.00 - r) * m; g += (0.97 - g) * m; b += (0.05 - b) * m;
    m = smoothstepJs(0.43, 0.56, t); r += (0.54 - r) * m; g += (1.00 - g) * m; b += (0.68 - b) * m;
    m = smoothstepJs(0.56, 0.69, t); r += (0.16 - r) * m; g += (0.99 - g) * m; b += (0.95 - b) * m;
    m = smoothstepJs(0.71, 0.79, t); r += (0.90 - r) * m; g += (0.42 - g) * m; b += (1.00 - b) * m;
    m = smoothstepJs(0.79, 0.88, t); r += (1.00 - r) * m; g += (0.14 - g) * m; b += (0.78 - b) * m;
    m = smoothstepJs(0.94, 1.00, t); r += (0.68 - r) * m; g += (0.58 - g) * m; b += (0.90 - b) * m;
    out[0] = r; out[1] = g; out[2] = b;
  }

  function stepStageAmbient(dt, immediate) {
    if (!ambCtx || !ambImgData || !stageAmbCanvas) return;
    const curSt = studio.getState ? studio.getState() : null;
    if (!curSt || curSt.vizMode !== 'ncs') return;
    const isStageFs =
      document.fullscreenElement === stageMonitor ||
      document.webkitFullscreenElement === stageMonitor ||
      stageMonitor.classList.contains('is-viz-fullscreen') ||
      stageMonitor.classList.contains('is-ncs-mobile-fs');
    if (!immediate && isStageFs) return;

    const safeDt = Math.min(0.05, Math.max(0.001, dt || 0.016));
    const motionOk = !prefersReducedMotion;

    if (immediate || !ambReady) {
      ambCenterX = stageCircleCenterX;
      ambGlowEnv = userGlow;
      ambPulseEnv = 0;
      ambEnergyEnv = 0;
    } else {
      ambCenterX += (stageCircleCenterX - ambCenterX) * (1 - Math.pow(0.016, safeDt));
      ambGlowEnv += (userGlow - ambGlowEnv) * (1 - Math.pow(0.008, safeDt));

      const rawPulse = motionOk
        ? Math.min(1.0, (kickEnv * 0.72 + bassEnv * 0.42) * highIntensity * Math.min(1.25, userPumpReact))
        : 0;
      const rawEnergy = motionOk
        ? Math.min(1.0, soundActivity * 0.85 + softPullEnv * 0.25)
        : 0;

      // Velvet cinema attack & slow silk release so ambient light breathes smoothly with zero strobe
      const pRate = rawPulse > ambPulseEnv ? (1 - Math.pow(0.005, safeDt)) : (1 - Math.pow(0.16, safeDt));
      ambPulseEnv += (rawPulse - ambPulseEnv) * pRate;
      const eRate = rawEnergy > ambEnergyEnv ? (1 - Math.pow(0.03, safeDt)) : (1 - Math.pow(0.24, safeDt));
      ambEnergyEnv += (rawEnergy - ambEnergyEnv) * eRate;
    }

    const invGamma = 1 / 2.2;
    const monoR = Math.pow(Math.max(0, Math.min(1, activeColor.x)), invGamma);
    const monoG = Math.pow(Math.max(0, Math.min(1, activeColor.y)), invGamma);
    const monoB = Math.pow(Math.max(0, Math.min(1, activeColor.z)), invGamma);

    const glowNorm = Math.max(0, Math.min(1, ambGlowEnv / 0.85));
    const intensity = (0.76 + glowNorm * 0.26) * (1.0 + ambPulseEnv * 0.20 + ambEnergyEnv * 0.12);
    const prismMix = activePrismatic;
    const phase = prismaticPhase;
    // Ultra-smooth temporal field damping guarantees butter-smooth color & motion glide at 60 FPS
    const fieldAlpha = (immediate || !ambReady) ? 1.0 : (1 - Math.pow(0.0025, safeDt));

    if (Math.abs(ambCenterX - ambSpatialCacheCenterX) > 0.0005) {
      ambSpatialCacheCenterX = ambCenterX;
      for (let y = 0; y < AMB_H; y++) {
        const v = (y + 0.5) / AMB_H;
        const dy = (v - 0.48) * 1.18;
        const dy2 = dy * dy;
        const rowOff = y * AMB_W;
        for (let x = 0; x < AMB_W; x++) {
          const u = (x + 0.5) / AMB_W;
          const dx = (u - ambCenterX) * 1.32;
          ambSpatialCache[rowOff + x] = 0.42 + 0.64 * Math.exp(-(dx * dx + dy2) * 1.35);
        }
      }
    }

    const leftSpan = Math.max(0.25, ambCenterX * 0.92);
    const rightSpan = Math.max(0.22, (1.0 - ambCenterX) * 0.92);
    const data = ambImgData.data;
    let maxDiff = 0;
    let pixelsChanged = Boolean(immediate || !ambReady);

    for (let y = 0; y < AMB_H; y++) {
      const v = (y + 0.5) / AMB_H;
      const yTilt = (0.48 - v) * 0.035;
      const bayerRow = (y & 3) << 2;
      const rowOff = y * AMB_W;

      for (let x = 0; x < AMB_W; x++) {
        const cellIdx = rowOff + x;
        // Soft diffused radial light field anchored to the visualizer sphere's true stage center
        const spatial = ambSpatialCache[cellIdx] * intensity;

        let cr = monoR;
        let cg = monoG;
        let cb = monoB;

        if (prismMix > 0.001) {
          const u = (x + 0.5) / AMB_W;
          const lx = u < ambCenterX
            ? Math.max(-1.0, (u - ambCenterX) / leftSpan)
            : Math.min(1.0, (u - ambCenterX) / rightSpan);
          const coord = lx * 0.455 + yTilt + 0.465 + phase;
          evalPrismaticSrgbJs(coord, ambOutRgb);
          cr += (ambOutRgb[0] - cr) * prismMix;
          cg += (ambOutRgb[1] - cg) * prismMix;
          cb += (ambOutRgb[2] - cb) * prismMix;
        }

        const tr = Math.min(255, cr * spatial * 255);
        const tg = Math.min(255, cg * spatial * 255);
        const tb = Math.min(255, cb * spatial * 255);

        const idx3 = cellIdx * 3;
        const nr = ambCurRgb[idx3] + (tr - ambCurRgb[idx3]) * fieldAlpha;
        const ng = ambCurRgb[idx3 + 1] + (tg - ambCurRgb[idx3 + 1]) * fieldAlpha;
        const nb = ambCurRgb[idx3 + 2] + (tb - ambCurRgb[idx3 + 2]) * fieldAlpha;

        const dr = Math.abs(tr - nr);
        const dg = Math.abs(tg - ng);
        const db = Math.abs(tb - nb);
        if (dr > maxDiff) maxDiff = dr;
        if (dg > maxDiff) maxDiff = dg;
        if (db > maxDiff) maxDiff = db;

        ambCurRgb[idx3] = nr;
        ambCurRgb[idx3 + 1] = ng;
        ambCurRgb[idx3 + 2] = nb;

        // Ordered 4x4 sub-LSB dithering eliminates dark-glass 8-bit contour banding
        const dither = BAYER_4X4[bayerRow | (x & 3)];
        const idx4 = cellIdx << 2;
        const r8 = Math.max(0, Math.min(255, Math.round(nr + dither)));
        const g8 = Math.max(0, Math.min(255, Math.round(ng + dither)));
        const b8 = Math.max(0, Math.min(255, Math.round(nb + dither)));
        if (data[idx4] !== r8 || data[idx4 + 1] !== g8 || data[idx4 + 2] !== b8) {
          data[idx4] = r8;
          data[idx4 + 1] = g8;
          data[idx4 + 2] = b8;
          data[idx4 + 3] = 255;
          pixelsChanged = true;
        } else if (!ambReady) {
          data[idx4 + 3] = 255;
        }
      }
    }

    ambLastMaxDiff = maxDiff;
    // Only upload 2D texture & trigger #heroStageCard compositor repaint when bytes actually changed!
    if (pixelsChanged) {
      ambCtx.putImageData(ambImgData, 0, 0);
    }

    if (!ambReady) {
      ambReady = true;
      stageAmbCanvas.classList.add('is-ready');
    }
  }

  let prevRawMs = performance.now();
  let currentKickScale = 1.0;

  function renderLoop(ts) {
    rafId = 0;
    if (!isNcsActive()) return;
    const nowMs = typeof ts === 'number' && ts > 0 ? ts : performance.now();
    // Brief non-blocking RAF settle after minimize/restore or track switch so AudioContext & media demuxer lock cleanly first
    if (resumeReadyAtMs && nowMs < resumeReadyAtMs) {
      prevTime = nowMs * 0.001;
      prevRawMs = nowMs;
      rafId = requestAnimationFrame(renderLoop);
      return;
    }
    resumeReadyAtMs = 0;

    // Drift-compensated VSync frame pacing for 30 FPS (Standard), 60 FPS (High Smooth), and 120 FPS (Ultra Refresh)
    // While Music Cover Visuals modal is open over the blurred backdrop, pace gently at ~20 FPS so preview videos decode instantly!
    if (lastRenderMs > 0) {
      const elapsed = nowMs - lastRenderMs;
      if (isCoverSheetModalOpen) {
        if (elapsed < 47.0) {
          rafId = requestAnimationFrame(renderLoop);
          return;
        }
        lastRenderMs = nowMs;
      } else if (activeTargetFps < 120) {
        const targetInterval = 1000 / activeTargetFps; // 33.33ms (30 FPS) or 16.67ms (60 FPS)
        if (elapsed < targetInterval - 2.8) {
          rafId = requestAnimationFrame(renderLoop);
          return;
        }
        lastRenderMs = (elapsed >= targetInterval && elapsed < targetInterval * 2.2)
          ? (nowMs - (elapsed % targetInterval))
          : nowMs;
      } else {
        // 120 FPS mode: runs full native VSync up to 120 FPS (caps 240Hz/360Hz displays cleanly to 120 FPS)
        if (elapsed < 6.2) {
          rafId = requestAnimationFrame(renderLoop);
          return;
        }
        lastRenderMs = (elapsed >= 8.333 && elapsed < 20.0)
          ? (nowMs - (elapsed % 8.333))
          : nowMs;
      }
    } else {
      lastRenderMs = nowMs;
    }

    initWebGL();
    if (!lastW || !lastH || !rtScene) handleResize(true);
    if (!rtScene || contextLost) {
      if (isNcsActive()) rafId = requestAnimationFrame(renderLoop);
      return;
    }

    const frameStartMs = performance.now();
    const rawMs = nowMs;
    const rawDtMs = Math.max(0.5, rawMs - prevRawMs);
    prevRawMs = rawMs;

    const now = rawMs * 0.001;
    const dt = Math.min(0.05, Math.max(0.0005, now - prevTime));
    prevTime = now;

    if (rawDtMs >= 3.5 && rawDtMs <= 36) {
      minVsyncMs = Math.min(minVsyncMs, rawDtMs) * 0.995 + rawDtMs * 0.005;
    }

    const colorLerp = 1 - Math.pow(0.012, dt);
    activeColor.lerp(targetColor, colorLerp);
    activePrismatic += (targetPrismatic - activePrismatic) * colorLerp;

    const frozen = isFrozen();
    if (!frozen) {
      stepSignal(dt);
      if (activePrismatic > 0.001 && soundActivity > 0.0005) {
        // Silky cinematic prismatic flow synchronized to audio intensity, kicks & drops
        const driftSpeed = soundActivity * (0.018 + highIntensity * 0.024 + kickEnv * 0.032 + fluxEnv * 0.018);
        prismaticPhase = (prismaticPhase + dt * driftSpeed) % 1.0;
      }
    }

    const spring = 1 - Math.pow(0.004, dt);
    if (!isDragging && !pointerHover) {
      targetTiltX = 0;
      targetTiltY = 0;
    }
    if (!isDragging) {
      dragOrbitX *= Math.pow(0.16, dt);
      dragOrbitY *= Math.pow(0.16, dt);
    }
    currentTiltX += (targetTiltX - currentTiltX) * spring;
    currentTiltY += (targetTiltY - currentTiltY) * spring;

    const tiltGate = 0.45 + 0.55 * soundActivity;
    rigGroup.rotation.x = currentTiltX * tiltGate + dragOrbitX;
    rigGroup.rotation.y = currentTiltY * tiltGate + dragOrbitY;
    rigGroup.rotation.z = 0.0;

    // Authentic official NCS Trapcode Sound Keys kick pump:
    // - Still & composed during loud vocal/chord parts without sub-bass
    // - Instant 1-frame outward punch (up to +24..26% radius at pump=100) + crisp exponential rebound!
    const rawPump = (kickPumpEnv * 0.165 + subSwellEnv * 0.055) * userPumpReact;
    const kickScale = 1.0 + 0.30 * Math.tanh(rawPump / 0.30);
    currentKickScale = kickScale;

    // Hoist uniform-only trig & power curves to CPU (runs once per frame instead of 18,650x on GPU!)
    const rollAng = -0.22 + Math.sin(diagAngle * 0.42) * 0.22;
    const cRoll = Math.cos(rollAng);
    const sRoll = Math.sin(rollAng);
    const envClamped = Math.max(0, Math.min(1, softPullEnv));
    const pReactClamped = Math.max(0, Math.min(2.25, userParticleReact * 1.50));
    const reactScale = Math.min(1.45, pReactClamped);
    const baseWave = envClamped > 0 ? Math.pow(envClamped, 0.92) * 0.80 : 0;
    const rimAppear = smoothstepJs(0.0, 0.20, envClamped * reactScale);
    const energyLift = 0.18 + 0.82 * (envClamped > 0 ? Math.pow(envClamped, 0.88) : 0);
    const domeAppear = envClamped > 0 ? Math.pow(Math.max(0, Math.min(1, envClamped * reactScale)), 0.90) : 0;

    // Skip submitting the 18,650-vertex point draw call altogether when particles are fully retracted!
    ncsPoints.visible = envClamped > 0.0015 && pReactClamped > 0.001;

    const bu = borderMat.uniforms;
    bu.uPrismatic.value = activePrismatic;
    bu.uColorPhase.value = prismaticPhase;
    bu.uAudioPhase.value = audioPhase;
    bu.uFlowVec.value.copy(flowPos);
    bu.uWaveFreq.value = waveFreqSmooth;
    bu.uRoll.value.set(cRoll, sRoll, rollAng);
    bu.uBaseWave.value = baseWave;
    bu.uActivity.value = soundActivity;
    bu.uParticleEnv.value = softPullEnv;
    bu.uHardPull.value = hardPullEnv;
    bu.uHighIntensity.value = highIntensity;
    bu.uKick.value = kickPumpEnv;
    bu.uBass.value = subSwellEnv;
    bu.uHigh.value = highEnv;
    bu.uParticleReact.value = userParticleReact;
    bu.uPumpReact.value = userPumpReact;
    bu.uScale.value = kickScale;

    const u = ncsMat.uniforms;
    u.uPrismatic.value = activePrismatic;
    u.uColorPhase.value = prismaticPhase;
    u.uAudioPhase.value = audioPhase;
    u.uFlowVec.value.copy(flowPos);
    u.uWaveFreq.value = waveFreqSmooth;
    u.uRoll.value.set(cRoll, sRoll, rollAng);
    u.uEnvPrecalc.value.set(baseWave, rimAppear * energyLift, domeAppear, 0);
    u.uActivity.value = soundActivity;
    u.uParticleEnv.value = softPullEnv;
    u.uHardPull.value = hardPullEnv;
    u.uHighIntensity.value = highIntensity;
    u.uKick.value = kickPumpEnv;
    u.uBass.value = subSwellEnv;
    u.uMid.value = midEnv;
    u.uHigh.value = highEnv;
    u.uFlux.value = fluxEnv;
    u.uParticleReact.value = userParticleReact;
    u.uPumpReact.value = userPumpReact;
    u.uScale.value = kickScale;
    u.uCamDist.value = stageCamDist;

    const renderedOk = renderPipeline(now);
    if (!lastAmbPaintMs || (nowMs - lastAmbPaintMs) >= activeAmbIntervalMs) {
      const ambDt = lastAmbPaintMs ? Math.min(0.05, (nowMs - lastAmbPaintMs) * 0.001) : dt;
      lastAmbPaintMs = nowMs;
      stepStageAmbient(ambDt, false);
    }

    const isPlaying = !audioEl.paused && !audioEl.ended;
    const workMs = performance.now() - frameStartMs;
    const slowThresholdMs = Math.max(48.0, (1000 / activeTargetFps) * 2.1);
    if (renderedOk && isPlaying && !frozen && qualityTier < 2) {
      if (workMs > 12.0 || (rawDtMs > slowThresholdMs && rawDtMs < 2000)) {
        slowFrameStreak++;
        if (slowFrameStreak >= 28) {
          slowFrameStreak = 0;
          applyQualityTier(qualityTier + 1);
        }
      } else if (slowFrameStreak > 0) {
        slowFrameStreak = Math.max(0, slowFrameStreak - 0.5);
      }
    }

    if (contextLost) return;

    const colorSettled =
      activeColor.distanceToSquared(targetColor) < 1e-5 &&
      Math.abs(activePrismatic - targetPrismatic) < 1e-4;
    const ambSettled =
      !ambCtx ||
      (Math.abs(ambCenterX - stageCircleCenterX) < 0.001 &&
        Math.abs(ambGlowEnv - userGlow) < 0.002 &&
        ambPulseEnv < 0.002 &&
        ambEnergyEnv < 0.002 &&
        ambLastMaxDiff < 0.35);
    const motionSettled =
      !isDragging && !pointerHover &&
      Math.abs(currentTiltX) < 0.0004 && Math.abs(currentTiltY) < 0.0004 &&
      Math.abs(dragOrbitX) < 0.0004 && Math.abs(dragOrbitY) < 0.0004;
    const audioSettled =
      !isPlaying && soundActivity === 0 && kickEnv < 0.001 &&
      softPullEnv < 0.001 && hardPullEnv < 0.001 && !hasActiveTexData;

    if ((frozen && colorSettled && ambSettled && motionSettled) || (audioSettled && colorSettled && ambSettled && motionSettled)) {
      return;
    }
    // Keep BeginMainFrame hot via direct rAF for true locked 30/60/120 FPS; yield via MessageChannel during track/cover transitions or heavy spike
    const stNow = studio.getState();
    const hv = (cachedHeroVidEl && cachedHeroVidEl.isConnected)
      ? cachedHeroVidEl
      : (cachedHeroVidEl = $('heroVideoCover'));
    const heroVidTransitioning = Boolean(
      hv &&
      hv.classList.contains('has-video') &&
      !isCoverSheetModalOpen &&
      (hv.seeking || (hv.readyState > 0 && hv.readyState < 3 && !hv.paused))
    );
    const shouldYieldTask = Boolean(
      (stNow && stNow.isTrackLoading) ||
      isCoverSheetModalOpen ||
      nowMs < videoCoverYieldUntilMs ||
      heroVidTransitioning ||
      workMs > 14.0
    );
    scheduleNextNcsFrame(shouldYieldTask);
  }

  function clearPointerDrag() {
    if (isDragging) {
      isDragging = false;
      ncsLayer.classList.remove('is-dragging');
    }
    pointerHover = false;
    targetTiltX = 0;
    targetTiltY = 0;
  }

  function syncModeActivation() {
    const st = studio.getState();
    const mode = st ? st.vizMode : 'magic';
    stageMonitor.dataset.vizMode = mode;
    ncsLayer.classList.toggle('hidden', mode !== 'ncs');
    if (ncsDeckController) ncsDeckController.classList.toggle('hidden', mode !== 'ncs');
    if (heroStageCard) heroStageCard.classList.toggle('has-ncs-ambient', mode === 'ncs');

    if (mode === 'ncs') {
      stepStageAmbient(0, true);
    }

    if (isNcsActive()) {
      cancelWebGLDispose();
      const returningFromHidden = wasHidden;
      wasHidden = false;
      const nowMs = performance.now();
      prevTime = nowMs * 0.001;
      prevRawMs = nowMs;
      lastRenderMs = 0;
      lastAmbPaintMs = 0;
      slowFrameStreak = 0;
      resumeReadyAtMs = returningFromHidden ? (nowMs + 140) : 0;
      if (renderer) handleResize(false);
      if (!rafId && !yieldPending) rafId = requestAnimationFrame(renderLoop);
    } else {
      if (document.hidden) wasHidden = true;
      resumeReadyAtMs = 0;
      cancelNextNcsFrame();
      clearPointerDrag();
      lastRenderMs = 0;
      lastAmbPaintMs = 0;
      slowFrameStreak = 0;
      // Detach analyser whenever hidden or inactive so background audio & resume stay glitch-free
      detachParallelAnalyser();
      // Free WebGL VRAM & GPU backing stores when in Player mode, another viz tab, or minimized
      if (renderer) {
        const disposeDelay = (mode !== 'ncs' || document.body.classList.contains('mode-normal')) ? 650 : 3500;
        scheduleWebGLDispose(disposeDelay);
      }
    }
  }

  let pointerDragMoved = false;

  ncsLayer.addEventListener('pointermove', (e) => {
    const rect = getLayerRect();
    if (rect.width <= 0 || rect.height <= 0) return;
    const isRotated = stageMonitor.classList.contains('is-ncs-fs-rotated');

    if (isDragging) {
      const rawDx = e.clientX - dragStartX;
      const rawDy = e.clientY - dragStartY;
      if (e.pointerType === 'touch' && !pointerDragMoved && Math.hypot(rawDx, rawDy) < 10) {
        return;
      }
      pointerDragMoved = true;
      const localDx = isRotated ? rawDy : rawDx;
      const localDy = isRotated ? -rawDx : rawDy;
      const denom = Math.max(120, isRotated ? rect.width : rect.height);
      const dx = localDx / denom;
      const dy = localDy / denom;
      dragOrbitY = Math.max(-1.5, Math.min(1.5, dx * 2.3));
      dragOrbitX = Math.max(-1.1, Math.min(1.1, dy * 1.9));
    } else if (e.pointerType !== 'touch') {
      pointerHover = true;
      const logicalW = isRotated ? rect.height : rect.width;
      const logicalH = isRotated ? rect.width : rect.height;
      const localX = isRotated ? (e.clientY - rect.top) : (e.clientX - rect.left);
      const localY = isRotated ? (rect.right - e.clientX) : (e.clientY - rect.top);
      const centerPx = logicalW * stageCircleCenterX;
      const nx = Math.max(-1, Math.min(1, (localX - centerPx) / Math.max(80, logicalW * 0.45)));
      const ny = (localY / logicalH) * 2 - 1;
      targetTiltY = nx * 0.22;
      targetTiltX = ny * 0.16;
    } else {
      return;
    }
    wakeNcsLoop();
  }, { passive: true });

  ncsLayer.addEventListener('pointerdown', (e) => {
    isDragging = true;
    pointerDragMoved = false;
    dragStartX = e.clientX;
    dragStartY = e.clientY;
    if (e.pointerType !== 'touch') {
      ncsLayer.classList.add('is-dragging');
    }
    wakeNcsLoop();
  });

  const endLayerDrag = () => {
    if (!isDragging) return;
    isDragging = false;
    pointerDragMoved = false;
    ncsLayer.classList.remove('is-dragging');
    wakeNcsLoop();
  };
  window.addEventListener('pointerup', endLayerDrag, { passive: true });
  window.addEventListener('pointercancel', endLayerDrag, { passive: true });

  ncsLayer.addEventListener('pointerleave', () => {
    pointerHover = false;
    targetTiltX = 0;
    targetTiltY = 0;
    wakeNcsLoop();
  }, { passive: true });

  function applyGenre(genreKey) {
    const theme = GENRE_COLORS[genreKey];
    if (!theme) return;
    const isPrismatic = Boolean(theme.prismatic);
    if (ncsSwatches) {
      ncsSwatches.querySelectorAll('.ncs-swatch').forEach((el) => {
        el.classList.toggle('is-active', el.dataset.ncsGenre === genreKey);
      });
    }
    targetColor.copy(theme.vec);
    targetPrismatic = isPrismatic ? 1 : 0;
    if (isPrismatic && (audioEl.paused || audioEl.ended)) {
      prismaticPhase = 0;
    }
    document.documentElement.style.setProperty('--ncs-accent', theme.hex);
    document.documentElement.style.setProperty('--ncs-accent-rgb', theme.rgb);
    if (ncsDeckController) {
      ncsDeckController.dataset.ncsGenre = genreKey;
      ncsDeckController.classList.toggle('is-ncs-prismatic', isPrismatic);
    }
    if (heroStageCard) {
      heroStageCard.dataset.ncsGenre = genreKey;
      heroStageCard.classList.toggle('is-ncs-prismatic', isPrismatic);
    }
    if (!studio.isPublicPreview) {
      try { localStorage.setItem('aetherfx_ncs_genre', genreKey); } catch (_) { }
    }
    if (!isNcsActive() && ambReady) {
      activeColor.copy(theme.vec);
      activePrismatic = targetPrismatic;
      stepStageAmbient(0, true);
    }
    wakeNcsLoop();
  }

  ncsSwatches?.addEventListener('click', (e) => {
    const btn = e.target.closest('.ncs-swatch');
    if (!btn) return;
    applyGenre(btn.dataset.ncsGenre);
  });

  // --- Sliders with Live Numeric Indicators (Defaults: Glow 20, Particles 70, Pump 100) ---
  function syncGlowFromSlider(persist) {
    if (!ncsBloomIn) return;
    const v = Math.round(Math.max(0, Math.min(100, Number(ncsBloomIn.value) || 0)));
    userGlow = (v / 100) * 0.85;
    if (ncsBloomVal) ncsBloomVal.textContent = String(v);
    if (persist) {
      try { localStorage.setItem('aetherfx_ncs_glow_v2', String(v)); } catch (_) { }
    }
  }
  ncsBloomIn?.addEventListener('input', () => { syncGlowFromSlider(true); wakeNcsLoop(); });

  function syncParticleReactFromSlider(persist) {
    if (!ncsParticleIn) return;
    const v = Math.round(Math.max(0, Math.min(100, Number(ncsParticleIn.value) || 0)));
    userParticleReact = (v / 100) * 1.50;
    if (ncsParticleVal) ncsParticleVal.textContent = String(v);
    if (persist) {
      try { localStorage.setItem('aetherfx_ncs_particles_v2', String(v)); } catch (_) { }
    }
  }
  ncsParticleIn?.addEventListener('input', () => { syncParticleReactFromSlider(true); wakeNcsLoop(); });

  function syncPumpReactFromSlider(persist) {
    if (!ncsPumpIn) return;
    const v = Math.round(Math.max(0, Math.min(100, Number(ncsPumpIn.value) || 0)));
    userPumpReact = (v / 100) * 1.55;
    if (ncsPumpVal) ncsPumpVal.textContent = String(v);
    if (persist) {
      try { localStorage.setItem('aetherfx_ncs_pump_v2', String(v)); } catch (_) { }
    }
  }
  ncsPumpIn?.addEventListener('input', () => { syncPumpReactFromSlider(true); wakeNcsLoop(); });

  // --- Frame Rate (FPS) Selector: 30 FPS (Standard Default), 60 FPS (High Smooth), 120 FPS (Ultra Refresh) ---
  function applyTargetFps(fpsInput, persist) {
    const parsed = Number(fpsInput);
    const key = FPS_STANDARDS[parsed] ? parsed : 30;
    const spec = FPS_STANDARDS[key];
    const changed = activeTargetFps !== key;

    activeTargetFps = key;
    activeAmbIntervalMs = spec.ambIntervalMs;
    lastRenderMs = 0;
    slowFrameStreak = 0;
    if (changed && renderer && qualityTier > baseQualityTier) {
      applyQualityTier(baseQualityTier);
    }

    if (ncsFpsPicker) {
      ncsFpsPicker.querySelectorAll('.ncs-fps-opt').forEach((btn) => {
        const isMatch = Number(btn.dataset.ncsFps) === key;
        btn.classList.toggle('is-active', isMatch);
        btn.setAttribute('aria-checked', isMatch ? 'true' : 'false');
      });
    }
    if (ncsFpsTierLabel) {
      ncsFpsTierLabel.textContent = spec.tierName;
      ncsFpsTierLabel.classList.toggle('is-high-fps', spec.highPerfWarn);
    }
    if (ncsDeckController) {
      ncsDeckController.dataset.ncsFps = String(key);
    }

    if (persist) {
      try { localStorage.setItem('aetherfx_ncs_fps_v2', String(key)); } catch (_) { }
    }

    // Cancel any pending yield so switching 30 <-> 60 <-> 120 FPS locks onto the new VSync cadence immediately!
    if (changed && isNcsActive()) {
      cancelNextNcsFrame();
      prevTime = performance.now() * 0.001;
      prevRawMs = performance.now();
      rafId = requestAnimationFrame(renderLoop);
    } else {
      wakeNcsLoop();
    }
  }

  let pendingFpsTriggerEl = null;

  function closeFpsConfirmModal(restoreFocus) {
    if (!ncsFpsConfirmModal || ncsFpsConfirmModal.classList.contains('hidden')) return;
    ncsFpsConfirmModal.classList.add('hidden');
    if (restoreFocus && pendingFpsTriggerEl && typeof pendingFpsTriggerEl.focus === 'function') {
      pendingFpsTriggerEl.focus();
    }
    pendingFpsTriggerEl = null;
  }

  function openFpsConfirmModal(triggerEl) {
    if (!ncsFpsConfirmModal) {
      applyTargetFps(120, true);
      return;
    }
    pendingFpsTriggerEl = triggerEl || null;
    if (ncsFpsKeepVal) {
      ncsFpsKeepVal.textContent = `${activeTargetFps} FPS`;
    }
    ncsFpsConfirmModal.classList.remove('hidden');
    btnNcsFpsConfirm?.focus();
  }

  function requestTargetFps(nextFps, triggerEl) {
    const parsed = Number(nextFps);
    const key = FPS_STANDARDS[parsed] ? parsed : 30;
    if (key === activeTargetFps) return;
    if (FPS_STANDARDS[key].highPerfWarn) {
      openFpsConfirmModal(triggerEl);
      return;
    }
    closeFpsConfirmModal(false);
    applyTargetFps(key, true);
  }

  btnNcsFpsCancel?.addEventListener('click', () => closeFpsConfirmModal(true));
  btnNcsFpsConfirm?.addEventListener('click', () => {
    closeFpsConfirmModal(false);
    applyTargetFps(120, true);
    ncsFpsPicker?.querySelector('.ncs-fps-opt[data-ncs-fps="120"]')?.focus();
  });
  ncsFpsConfirmModal?.addEventListener('click', (e) => {
    if (e.target && e.target.dataset && e.target.dataset.ncsFpsDismiss) {
      closeFpsConfirmModal(true);
    }
  });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && ncsFpsConfirmModal && !ncsFpsConfirmModal.classList.contains('hidden')) {
      e.stopPropagation();
      closeFpsConfirmModal(true);
    }
  });

  ncsFpsPicker?.addEventListener('click', (e) => {
    const btn = e.target.closest('.ncs-fps-opt');
    if (!btn || !btn.dataset.ncsFps) return;
    requestTargetFps(Number(btn.dataset.ncsFps), btn);
  });

  ncsFpsPicker?.addEventListener('keydown', (e) => {
    if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft' && e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
    const levels = [30, 60, 120];
    const curIdx = Math.max(0, levels.indexOf(activeTargetFps));
    const step = (e.key === 'ArrowRight' || e.key === 'ArrowDown') ? 1 : -1;
    const nextFps = levels[(curIdx + step + levels.length) % levels.length];
    e.preventDefault();
    const nextBtn = ncsFpsPicker.querySelector(`.ncs-fps-opt[data-ncs-fps="${nextFps}"]`);
    if (FPS_STANDARDS[nextFps].highPerfWarn) {
      openFpsConfirmModal(ncsFpsPicker.querySelector(`.ncs-fps-opt[data-ncs-fps="${activeTargetFps}"]`));
    } else {
      applyTargetFps(nextFps, true);
      nextBtn?.focus();
    }
  });

  // --- Stage Logo Selector (NCS New Default, Skift, NCS Old, Off, or Custom Transparent Upload) ---
  function applyLogo(logoKey, persist) {
    const key = (logoKey === 'custom' && customLogoDataUrl) || LOGO_PRESETS[logoKey] || logoKey === 'none'
      ? logoKey
      : 'ncs_new';
    activeLogoKey = key;

    if (ncsLogoPicker) {
      ncsLogoPicker.querySelectorAll('.ncs-logo-opt').forEach((el) => {
        const isMatch = el.dataset.ncsLogo === key || (key === 'custom' && el.id === 'btnNcsLogoUpload');
        el.classList.toggle('is-active', isMatch);
      });
    }

    if (ncsLogoOverlay && ncsStageLogoImg) {
      ncsLogoOverlay.classList.toggle('ncs-logo-overlay--ncs', key === 'ncs_new' || key === 'ncs_old');
      if (key === 'none') {
        ncsLogoOverlay.classList.add('hidden');
      } else {
        const src = key === 'custom' ? customLogoDataUrl : LOGO_PRESETS[key];
        ncsStageLogoImg.src = src;
        ncsLogoOverlay.classList.remove('hidden');
      }
    }

    if (camera) {
      updateCameraFraming(webglMount.clientWidth || 640, webglMount.clientHeight || 340);
    } else {
      stageCircleCenterX = key === 'none' ? 0.50 : 0.65;
    }

    if (persist) {
      try { localStorage.setItem('aetherfx_ncs_logo_key', key); } catch (_) { }
    }
    wakeNcsLoop();
  }

  ncsLogoPicker?.addEventListener('click', (e) => {
    const btn = e.target.closest('.ncs-logo-opt');
    if (!btn) return;
    if (btn.id === 'btnNcsLogoUpload') {
      ncsLogoFileInput?.click();
      return;
    }
    if (btn.dataset.ncsLogo) applyLogo(btn.dataset.ncsLogo, true);
  });

  // Helper: downscale large user images cleanly for crisp fast display & safe localStorage persistence
  function loadImageFileAsDataUrl(file, maxDim, mime, quality, onDone) {
    const reader = new FileReader();
    reader.onload = () => {
      const rawUrl = String(reader.result || '');
      if (file.type === 'image/svg+xml') {
        onDone(rawUrl);
        return;
      }
      const img = new Image();
      img.onload = () => {
        const w = img.naturalWidth || img.width;
        const h = img.naturalHeight || img.height;
        if (!w || !h) { onDone(rawUrl); return; }
        const scale = Math.min(1, maxDim / Math.max(w, h));
        if (scale >= 1 && rawUrl.length < 1800000) {
          onDone(rawUrl);
          return;
        }
        const canvas = document.createElement('canvas');
        canvas.width = Math.max(2, Math.round(w * scale));
        canvas.height = Math.max(2, Math.round(h * scale));
        const ctx2d = canvas.getContext('2d');
        if (!ctx2d) { onDone(rawUrl); return; }
        ctx2d.drawImage(img, 0, 0, canvas.width, canvas.height);
        try {
          onDone(canvas.toDataURL(mime, quality));
        } catch (_) {
          onDone(rawUrl);
        }
      };
      img.onerror = () => onDone(rawUrl);
      img.src = rawUrl;
    };
    reader.readAsDataURL(file);
  }

  ncsLogoFileInput?.addEventListener('change', () => {
    const file = ncsLogoFileInput.files && ncsLogoFileInput.files[0];
    if (!file) return;
    // Keep PNG alpha channel intact for transparent logos!
    loadImageFileAsDataUrl(file, 640, 'image/png', 0.92, (dataUrl) => {
      customLogoDataUrl = dataUrl;
      try { localStorage.setItem('aetherfx_ncs_custom_logo', dataUrl); } catch (_) { }
      applyLogo('custom', true);
    });
    ncsLogoFileInput.value = '';
  });

  // --- Custom Stage Background Image Upload & Reset ---
  function applyCustomBackground(dataUrl, labelName, persist) {
    const hasBg = Boolean(dataUrl);
    if (ncsCustomBgEl) {
      ncsCustomBgEl.style.backgroundImage = hasBg ? `url("${dataUrl.replace(/"/g, '\\"')}")` : 'none';
    }
    ncsLayer.classList.toggle('has-custom-bg', hasBg);
    if (btnNcsBgUpload) btnNcsBgUpload.classList.toggle('has-bg', hasBg);
    if (btnNcsBgReset) btnNcsBgReset.classList.toggle('hidden', !hasBg);
    if (ncsBgStatusLabel) {
      ncsBgStatusLabel.textContent = hasBg ? (labelName || 'Custom BG') : 'Custom Image';
    }
    if (persist) {
      try {
        if (hasBg) {
          localStorage.setItem('aetherfx_ncs_custom_bg', dataUrl);
          localStorage.setItem('aetherfx_ncs_custom_bg_name', labelName || 'Custom BG');
        } else {
          localStorage.removeItem('aetherfx_ncs_custom_bg');
          localStorage.removeItem('aetherfx_ncs_custom_bg_name');
        }
      } catch (_) { }
    }
    wakeNcsLoop();
  }

  btnNcsBgUpload?.addEventListener('click', () => ncsBgFileInput?.click());
  btnNcsBgReset?.addEventListener('click', () => applyCustomBackground('', '', true));

  ncsBgFileInput?.addEventListener('change', () => {
    const file = ncsBgFileInput.files && ncsBgFileInput.files[0];
    if (!file) return;
    const cleanName = String(file.name || 'Custom BG').replace(/\.[^.]+$/, '').slice(0, 18) || 'Custom BG';
    loadImageFileAsDataUrl(file, 1440, 'image/jpeg', 0.84, (dataUrl) => {
      applyCustomBackground(dataUrl, cleanName, true);
    });
    ncsBgFileInput.value = '';
  });

  // Restore saved preferences before syncing UI readouts & stage
  if (studio.isPublicPreview) {
    applyGenre('house');
    activeColor.copy(GENRE_COLORS.house.vec);
    activePrismatic = 0;
    targetPrismatic = 0;
    userGlow = (36 / 100) * 0.85;
    userParticleReact = (78 / 100) * 1.50;
    userPumpReact = (92 / 100) * 1.55;
    applyTargetFps(60, false);
    applyLogo('none', false);
  } else {
    try {
      const savedGenre = localStorage.getItem('aetherfx_ncs_genre');
      if (savedGenre && GENRE_COLORS[savedGenre]) {
        applyGenre(savedGenre);
        activeColor.copy(GENRE_COLORS[savedGenre].vec);
        activePrismatic = GENRE_COLORS[savedGenre].prismatic ? 1 : 0;
        targetPrismatic = activePrismatic;
      } else {
        applyGenre('house');
        activeColor.copy(GENRE_COLORS.house.vec);
        activePrismatic = 0;
        targetPrismatic = 0;
      }
      const savedGlow = localStorage.getItem('aetherfx_ncs_glow_v2');
      if (savedGlow !== null && ncsBloomIn) ncsBloomIn.value = savedGlow;
      const savedParticles = localStorage.getItem('aetherfx_ncs_particles_v2');
      if (savedParticles !== null && ncsParticleIn) ncsParticleIn.value = savedParticles;
      const savedPump = localStorage.getItem('aetherfx_ncs_pump_v2');
      if (savedPump !== null && ncsPumpIn) ncsPumpIn.value = savedPump;

      const savedFps = localStorage.getItem('aetherfx_ncs_fps_v2');
      applyTargetFps(savedFps ? Number(savedFps) : 30, false);

      const savedCustomLogo = localStorage.getItem('aetherfx_ncs_custom_logo');
      if (savedCustomLogo) customLogoDataUrl = savedCustomLogo;
      const savedLogoKey = localStorage.getItem('aetherfx_ncs_logo_key');
      applyLogo(savedLogoKey || 'ncs_new', false);

      const savedBg = localStorage.getItem('aetherfx_ncs_custom_bg');
      const savedBgName = localStorage.getItem('aetherfx_ncs_custom_bg_name') || 'Custom BG';
      if (savedBg) applyCustomBackground(savedBg, savedBgName, false);
    } catch (_) {
      applyLogo('ncs_new', false);
    }
  }

  syncGlowFromSlider(false);
  syncParticleReactFromSlider(false);
  syncPumpReactFromSlider(false);
  stepStageAmbient(0, true);

  if (typeof IntersectionObserver === 'function') {
    new IntersectionObserver((entries) => {
      if (!entries.length) return;
      isInViewport = entries[0].isIntersecting;
      syncModeActivation();
    }, studio.isPublicPreview ? { rootMargin: '520px 0px', threshold: 0 } : { threshold: 0.01 }).observe(stageMonitor);
  }
  if (typeof ResizeObserver === 'function') new ResizeObserver(() => handleResize(false)).observe(webglMount);
  audioEl?.addEventListener('play', wakeNcsLoop, { passive: true });
  $('btnVizFreeze')?.addEventListener('click', wakeNcsLoop, { passive: true });
  window.addEventListener('resize', () => handleResize(false), { passive: true });
  window.addEventListener('scroll', () => {
    invalidateLayerRect();
    if (studio.isPublicPreview && isInViewport) {
      const nowMs = performance.now();
      scrollYieldUntilMs = nowMs + 110;
      resumeReadyAtMs = Math.max(resumeReadyAtMs, scrollYieldUntilMs);
    }
  }, { passive: true });
  window.addEventListener('blur', clearPointerDrag, { passive: true });
  window.addEventListener('pointercancel', clearPointerDrag, { passive: true });
  window.addEventListener('pageshow', syncModeActivation);
  window.addEventListener('aether:viz-mode-changed', syncModeActivation);
  window.addEventListener('aether:view-mode-changed', syncModeActivation);
  window.addEventListener('aether:macro-changed', wakeNcsLoop);
  // Yield WebGL briefly (~55ms) on track switch so HTMLMediaElement demuxer & AudioContext lock with 0ms main-thread/GPU contention
  window.addEventListener('aether:track-changed', () => {
    if (!isNcsActive()) return;
    const nowMs = performance.now();
    resumeReadyAtMs = Math.max(resumeReadyAtMs, nowMs + 55);
    wakeNcsLoop();
  });
  window.addEventListener('aether:video-cover-loading', () => {
    videoCoverYieldUntilMs = performance.now() + 90;
  });
  window.addEventListener('aether:cover-sheet-visibility', (e) => {
    isCoverSheetModalOpen = Boolean(e && e.detail && e.detail.open);
    if (!isCoverSheetModalOpen) {
      lastRenderMs = 0;
      wakeNcsLoop();
    }
  });
  function scheduleFullscreenResize() {
    requestAnimationFrame(() => handleResize(true));
    setTimeout(() => handleResize(true), 120);
    setTimeout(() => handleResize(true), 320);
  }
  document.addEventListener('visibilitychange', syncModeActivation);
  document.addEventListener('fullscreenchange', scheduleFullscreenResize);
  document.addEventListener('webkitfullscreenchange', scheduleFullscreenResize);
  window.addEventListener('aether:viz-fullscreen-changed', scheduleFullscreenResize);
  window.addEventListener('orientationchange', scheduleFullscreenResize, { passive: true });
  if (window.screen && window.screen.orientation && typeof window.screen.orientation.addEventListener === 'function') {
    window.screen.orientation.addEventListener('change', scheduleFullscreenResize);
  }
  if (window.visualViewport && typeof window.visualViewport.addEventListener === 'function') {
    window.visualViewport.addEventListener('resize', () => {
      if (stageMonitor.classList.contains('is-ncs-mobile-fs')) {
        handleResize(true);
      }
    }, { passive: true });
  }

  function dispose() {
    resumeReadyAtMs = 0;
    cancelNextNcsFrame();
    detachParallelAnalyser();
    disposeRenderTargets();
    if (audioDataTex) { audioDataTex.dispose(); audioDataTex = null; }
    if (borderMesh) { borderMesh.geometry.dispose(); borderMesh = null; }
    if (borderMat) { borderMat.dispose(); borderMat = null; }
    if (ncsGeo) { ncsGeo.dispose(); ncsGeo = null; }
    if (ncsMat) { ncsMat.dispose(); ncsMat = null; }
    if (postQuad) { postQuad.geometry.dispose(); postQuad = null; }
    if (matPrefilter) { matPrefilter.dispose(); matPrefilter = null; }
    if (matDownsample) { matDownsample.dispose(); matDownsample = null; }
    if (matUpsample) { matUpsample.dispose(); matUpsample = null; }
    if (matComposite) { matComposite.dispose(); matComposite = null; }
    if (renderer) { renderer.dispose(); renderer = null; }
  }

  window.addEventListener('beforeunload', dispose);
  window.AetherNCSVisualizer = {
    dispose,
    syncModeActivation,
    setGenre: applyGenre,
    setPosition: (pos) => {
      customCirclePosition = (pos === 'left' || pos === 'right') ? pos : 'center';
      if (camera) {
        updateCameraFraming(webglMount.clientWidth || 640, webglMount.clientHeight || 340);
      } else {
        stageCircleCenterX = customCirclePosition === 'left' ? 0.30 : (customCirclePosition === 'right' ? 0.70 : 0.50);
      }
      wakeNcsLoop();
    },
    setLogo: (k) => applyLogo(k, !studio.isPublicPreview),
    setFps: (fps) => applyTargetFps(fps, !studio.isPublicPreview),
    getFps: () => activeTargetFps,
    setParams: ({ glow, particles, pump } = {}) => {
      if (typeof glow === 'number') {
        userGlow = (Math.max(0, Math.min(100, glow)) / 100) * 0.85;
      }
      if (typeof particles === 'number') {
        userParticleReact = (Math.max(0, Math.min(100, particles)) / 100) * 1.50;
      }
      if (typeof pump === 'number') {
        userPumpReact = (Math.max(0, Math.min(100, pump)) / 100) * 1.55;
      }
      wakeNcsLoop();
    }
  };
  syncModeActivation();
})();
