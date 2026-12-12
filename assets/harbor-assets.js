(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) {
    module.exports = api;
  }
  root.HarborAssets = api;
})(typeof globalThis !== 'undefined' ? globalThis : window, function () {
  'use strict';

  /* ==========================================================================
   * 1. Palette, PRNG, Color & Seamless Periodic Noise Primitives
   * ========================================================================== */

  const PALETTE = {
    ink: '#1e2d34',
    inkSoft: '#2e414b',
    sunHighlight: '#fff3d6',
    coolShadow: '#1a3542',
    seaSurface: '#46afc2',
    seaDeep: '#1b6d85',
    seaNightSurface: '#133d4f',
    seaNightDeep: '#071d27',
    timberWarm: '#b78958',
    timberDark: '#694a2e',
    quayStone: '#a8a193',
    creamPaint: '#f4efe2',
    buoyOrange: '#ef652a',
    crimson: '#c8463d',
    mustard: '#efb42d',
    harborTeal: '#2d5c6a',
    frostIce: '#d7ecef',
    steel: '#9bb0b6',
    copper: '#a84735'
  };

  function mulberry32(seed) {
    let a = (seed >>> 0) || 1;
    return function () {
      a |= 0;
      a = (a + 0x6d2b79f5) | 0;
      let t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  function hash2(ix, iy, seed) {
    let h = Math.imul(ix | 0, 374761393) + Math.imul(iy | 0, 668265263) + Math.imul(seed | 0, 1442695041);
    h = Math.imul(h ^ (h >>> 13), 1274126177);
    return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
  }

  function clamp(v, a, b) {
    return v < a ? a : v > b ? b : v;
  }

  function lerp(a, b, t) {
    return a + (b - a) * t;
  }

  function smoothstep(t) {
    return t * t * (3 - 2 * t);
  }

  function hexToRgb(hex) {
    const clean = String(hex || '#888888').replace('#', '');
    const full = clean.length === 3
      ? clean[0] + clean[0] + clean[1] + clean[1] + clean[2] + clean[2]
      : clean.padEnd(6, '0').slice(0, 6);
    const n = parseInt(full, 16);
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
  }

  function rgbToHex(r, g, b) {
    return '#' + (
      (1 << 24) +
      (clamp(Math.round(r), 0, 255) << 16) +
      (clamp(Math.round(g), 0, 255) << 8) +
      clamp(Math.round(b), 0, 255)
    ).toString(16).slice(1);
  }

  function shadeHex(hex, amount) {
    const [r, g, b] = hexToRgb(hex);
    const f = clamp(amount, -0.95, 0.95);
    const adj = (v) => (f < 0 ? v * (1 + f) : v + (255 - v) * f);
    return rgbToHex(adj(r), adj(g), adj(b));
  }

  function mixHex(hexA, hexB, t) {
    const a = hexToRgb(hexA);
    const b = hexToRgb(hexB);
    const k = clamp(t, 0, 1);
    return rgbToHex(lerp(a[0], b[0], k), lerp(a[1], b[1], k), lerp(a[2], b[2], k));
  }

  function rgba(hex, alpha) {
    const [r, g, b] = hexToRgb(hex);
    return `rgba(${r},${g},${b},${clamp(alpha, 0, 1).toFixed(3)})`;
  }

  function periodicNoise(u, v, px, py, seed) {
    const x = (((u % 1) + 1) % 1) * px;
    const y = (((v % 1) + 1) % 1) * py;
    const x0 = Math.floor(x) % px;
    const y0 = Math.floor(y) % py;
    const x1 = (x0 + 1) % px;
    const y1 = (y0 + 1) % py;
    const tx = smoothstep(x - Math.floor(x));
    const ty = smoothstep(y - Math.floor(y));
    const n00 = hash2(x0, y0, seed);
    const n10 = hash2(x1, y0, seed);
    const n01 = hash2(x0, y1, seed);
    const n11 = hash2(x1, y1, seed);
    return lerp(lerp(n00, n10, tx), lerp(n01, n11, tx), ty);
  }

  function periodicFbm(u, v, px, py, octaves, seed) {
    let sum = 0;
    let amp = 0.5;
    let norm = 0;
    let fx = Math.max(1, Math.round(px));
    let fy = Math.max(1, Math.round(py));
    for (let i = 0; i < octaves; i++) {
      sum += amp * periodicNoise(u, v, fx, fy, seed + i * 97);
      norm += amp;
      amp *= 0.5;
      fx *= 2;
      fy *= 2;
    }
    return sum / (norm || 1);
  }

  function periodicWorley(u, v, px, py, seed) {
    const x = (((u % 1) + 1) % 1) * px;
    const y = (((v % 1) + 1) % 1) * py;
    const cx = Math.floor(x);
    const cy = Math.floor(y);
    let d1 = 99;
    let d2 = 99;
    for (let oy = -1; oy <= 1; oy++) {
      for (let ox = -1; ox <= 1; ox++) {
        const gx = ((cx + ox) % px + px) % px;
        const gy = ((cy + oy) % py + py) % py;
        const jx = 0.14 + 0.72 * hash2(gx, gy, seed + 13);
        const jy = 0.14 + 0.72 * hash2(gx, gy, seed + 59);
        const pxPos = cx + ox + jx;
        const pyPos = cy + oy + jy;
        const dx = x - pxPos;
        const dy = y - pyPos;
        const d = Math.hypot(dx, dy);
        if (d < d1) {
          d2 = d1;
          d1 = d;
        } else if (d < d2) {
          d2 = d;
        }
      }
    }
    return { f1: d1, f2: d2, edge: d2 - d1 };
  }

  function makeCanvas(w, h) {
    const c = document.createElement('canvas');
    c.width = Math.max(1, Math.round(w));
    c.height = Math.max(1, Math.round(h));
    return c;
  }

  function applyGrain(ctx, w, h, amount, seed) {
    if (!amount || amount <= 0) return;
    const img = ctx.getImageData(0, 0, w, h);
    const d = img.data;
    const rng = mulberry32(seed || 901);
    const amp = amount * 28;
    for (let i = 0; i < d.length; i += 4) {
      if (d[i + 3] < 8) continue;
      const g = (rng() - 0.5) * amp;
      d[i] = clamp(d[i] + g, 0, 255);
      d[i + 1] = clamp(d[i + 1] + g, 0, 255);
      d[i + 2] = clamp(d[i + 2] + g * 0.9, 0, 255);
    }
    ctx.putImageData(img, 0, 0);
  }

  /* ==========================================================================
   * 2. Seamless Tileable Surface Textures (256x256 default)
   * ========================================================================== */

  const TEXTURE_SPECS = [
    { id: 'water_day', label: 'Coastal sea (day)', tileable: true },
    { id: 'water_night', label: 'Harbor sea (night)', tileable: true },
    { id: 'water_caustics', label: 'Caustic shimmer', tileable: true },
    { id: 'pier_planks', label: 'Weathered pier planks', tileable: true },
    { id: 'office_oak', label: 'Varnished office oak', tileable: true },
    { id: 'cold_tile', label: 'Frost-store tile', tileable: true },
    { id: 'proc_stone', label: 'Damp processing stone', tileable: true },
    { id: 'loft_timber', label: 'Net loft pine decking', tileable: true },
    { id: 'concrete_quay', label: 'Quay concrete slab', tileable: true },
    { id: 'wall_clapboard', label: 'Painted clapboard wall', tileable: true },
    { id: 'wall_cold_metal', label: 'Corrugated cold panel', tileable: true },
    { id: 'brick_smoker', label: 'Kiln brick masonry', tileable: true }
  ];

  function renderTexture(id, opts) {
    const o = Object.assign({ size: 256, seed: 101, weathering: 0.55 }, opts || {});
    const size = clamp(Math.round(o.size), 64, 512);
    const seed = o.seed | 0;
    const wth = clamp(o.weathering, 0, 1);
    const canvas = makeCanvas(size, size);
    const ctx = canvas.getContext('2d');
    const img = ctx.createImageData(size, size);
    const data = img.data;

    for (let y = 0; y < size; y++) {
      const v = y / size;
      for (let x = 0; x < size; x++) {
        const u = x / size;
        const idx = (y * size + x) * 4;
        let r = 128, g = 128, b = 128, a = 255;

        if (id === 'water_day' || id === 'water_night') {
          const night = id === 'water_night';
          // Smooth domain-warped swells + soft curved ripples (no hard Voronoi edges)
          const wu = (periodicFbm(u, v, 2, 2, 3, seed + 11) - 0.5) * 0.18;
          const wv = (periodicFbm(u + 0.41, v + 0.27, 2, 2, 3, seed + 37) - 0.5) * 0.16;
          const su = u + wu;
          const sv = v + wv;
          const swell = periodicFbm(su, sv, 2, 3, 4, seed + 7);
          const depth = periodicFbm(u - wu * 0.6, v + wv * 0.6, 3, 2, 3, seed + 73);
          const wave1 = Math.sin((sv * 4 + Math.sin(su * Math.PI * 2) * 0.35 + (swell - 0.5) * 0.9) * Math.PI * 2) * 0.5 + 0.5;
          const wave2 = Math.sin((sv * 6 - su * 2 + (depth - 0.5) * 1.1) * Math.PI * 2) * 0.5 + 0.5;
          const ripple = smoothstep(wave1 * 0.62 + wave2 * 0.38);
          const crest = Math.pow(clamp(ripple * 0.72 + swell * 0.28, 0, 1), 2.8);
          const sheen = Math.pow(clamp(wave1 * wave2 * (0.55 + swell * 0.45), 0, 1), 4.2);

          if (!night) {
            r = 38 + swell * 24 + depth * 12 + crest * 42 + sheen * 68;
            g = 136 + swell * 30 + depth * 14 + crest * 40 + sheen * 54;
            b = 160 + swell * 26 + depth * 12 + crest * 32 + sheen * 44;
          } else {
            r = 12 + swell * 12 + depth * 8 + crest * 22 + sheen * 46;
            g = 46 + swell * 22 + depth * 12 + crest * 34 + sheen * 58;
            b = 68 + swell * 26 + depth * 14 + crest * 40 + sheen * 64;
          }
        } else if (id === 'water_caustics') {
          // Soft undulating light ribbons instead of angular Voronoi cracks
          const wu = (periodicFbm(u, v, 2, 2, 3, seed + 19) - 0.5) * 0.22;
          const wv = (periodicFbm(u + 0.33, v + 0.61, 2, 2, 3, seed + 53) - 0.5) * 0.22;
          const b1 = Math.sin(((v + wv) * 3 + Math.sin((u + wu) * Math.PI * 2) * 0.45) * Math.PI * 2) * 0.5 + 0.5;
          const b2 = Math.sin(((u + wu) * 2 - (v + wv) * 4) * Math.PI * 2) * 0.5 + 0.5;
          const softBand = Math.pow(clamp(b1 * 0.65 + b2 * 0.35, 0, 1), 3.0);
          const val = clamp(softBand * (0.55 + 0.45 * periodicFbm(u + wu, v + wv, 3, 3, 2, seed + 89)), 0, 1);
          r = 224 + val * 31;
          g = 248 + val * 7;
          b = 255;
          a = Math.round(val * 115);
        } else if (id === 'pier_planks' || id === 'office_oak' || id === 'loft_timber') {
          const isOffice = id === 'office_oak';
          const isLoft = id === 'loft_timber';
          const plankCount = isOffice ? 8 : isLoft ? 5 : 6;
          const pv = v * plankCount;
          const pIdx = Math.floor(pv) % plankCount;
          const localV = pv - Math.floor(pv);
          const boardTone = hash2(pIdx, 3, seed) * 2 - 1;
          const offsetU = hash2(pIdx, 9, seed + 17);
          const jointU = (((u + offsetU) % 1) + 1) % 1;
          const warp = (periodicFbm(u * 1.5, v, 3, 12, 3, seed + pIdx * 19) - 0.5) * 0.14;
          const ring = Math.sin((localV * 7 + warp * 5 + periodicNoise(u, v, 16, 4, seed) * 0.55) * Math.PI * 2) * 0.5 + 0.5;
          const fiber = periodicFbm(u, v, 24, 6, 2, seed + 88);

          // Knot placement per plank
          const ku = 0.25 + 0.5 * hash2(pIdx, 41, seed);
          const kv = 0.3 + 0.4 * hash2(pIdx, 47, seed);
          const kDist = Math.hypot((jointU - ku) * 3.2, (localV - kv) * 1.1);
          const knot = Math.exp(-kDist * kDist * 45) * (isOffice ? 0.3 : 0.75);

          // Seam & bevel
          const edgeDist = Math.min(localV, 1 - localV);
          const seam = edgeDist < 0.055 ? 1 - edgeDist / 0.055 : 0;
          const topBevel = localV > 0.055 && localV < 0.14 ? (1 - (localV - 0.055) / 0.085) * 0.18 : 0;
          const endSeam = !isLoft && (jointU < 0.012 || jointU > 0.988) ? 0.75 : 0;

          let baseR = 178, baseG = 136, baseB = 90;
          if (isOffice) {
            baseR = 205; baseG = 152; baseB = 92;
          } else if (isLoft) {
            baseR = 188; baseG = 148; baseB = 100;
          } else {
            // Salt bleach along exposed pier boards
            const bleach = periodicFbm(u, v, 6, 6, 3, seed + 303) * wth * 26;
            baseR = 166 + bleach;
            baseG = 132 + bleach * 0.95;
            baseB = 95 + bleach * 0.85;
          }

          const grainShift = (ring - 0.5) * (isOffice ? 16 : 22) + (fiber - 0.5) * 18 + boardTone * 14 - knot * 48;
          const darkFactor = 1 - seam * 0.58 - endSeam * 0.45;
          r = (baseR + grainShift + topBevel * 50) * darkFactor;
          g = (baseG + grainShift * 0.84 + topBevel * 44) * darkFactor;
          b = (baseB + grainShift * 0.65 + topBevel * 32) * darkFactor;

          // Recessed iron nails near board ends
          if (!isOffice) {
            for (const ny of [0.22, 0.78]) {
              for (const nx of [0.045, 0.955]) {
                const nd = Math.hypot((jointU - nx) * 3.0, (localV - ny) * 1.4);
                if (nd < 0.05) {
                  r *= 0.42; g *= 0.42; b *= 0.45;
                }
              }
            }
          }
        } else if (id === 'cold_tile') {
          const grid = 4;
          const gx = u * grid;
          const gy = v * grid;
          const tx = Math.floor(gx) % grid;
          const ty = Math.floor(gy) % grid;
          const lx = gx - Math.floor(gx);
          const ly = gy - Math.floor(gy);
          const tileJitter = (hash2(tx, ty, seed) - 0.5) * 10;
          const frost = periodicFbm(u, v, 8, 8, 3, seed + 51);
          const edge = Math.min(lx, 1 - lx, ly, 1 - ly);
          const grout = edge < 0.045 ? 1 - edge / 0.045 : 0;
          const highlight = lx < 0.14 || ly < 0.14 ? 0.12 : 0;
          const sheen = Math.pow(clamp(1 - Math.hypot(lx - 0.3, ly - 0.3), 0, 1), 2) * 12;

          r = 205 + tileJitter + (frost - 0.5) * 16 + sheen + highlight * 35;
          g = 224 + tileJitter + (frost - 0.5) * 14 + sheen + highlight * 32;
          b = 228 + tileJitter + (frost - 0.5) * 12 + sheen + highlight * 28;
          if (grout > 0) {
            r = lerp(r, 146, grout * 0.85);
            g = lerp(g, 168, grout * 0.85);
            b = lerp(b, 174, grout * 0.85);
          }
        } else if (id === 'proc_stone') {
          const w = periodicWorley(u, v, 3, 3, seed + 12);
          const speckle = periodicFbm(u, v, 24, 24, 2, seed + 77);
          const damp = periodicFbm(u, v, 4, 4, 3, seed + 199);
          const mortar = w.edge < 0.055 ? 1 - w.edge / 0.055 : 0;
          const stoneVar = periodicNoise(u, v, 6, 6, seed + 3);
          const wet = damp > 0.54 ? (damp - 0.54) * 0.55 * wth : 0;

          r = 178 + (stoneVar - 0.5) * 26 + (speckle - 0.5) * 20;
          g = 175 + (stoneVar - 0.5) * 24 + (speckle - 0.5) * 18;
          b = 166 + (stoneVar - 0.5) * 20 + (speckle - 0.5) * 16;
          r *= 1 - wet * 0.25;
          g *= 1 - wet * 0.2;
          b *= 1 - wet * 0.14;
          if (mortar > 0) {
            r = lerp(r, 118, mortar * 0.85);
            g = lerp(g, 116, mortar * 0.85);
            b = lerp(b, 110, mortar * 0.85);
          }
        } else if (id === 'concrete_quay') {
          const macro = periodicFbm(u, v, 4, 4, 3, seed);
          const grit = periodicFbm(u, v, 28, 28, 2, seed + 61);
          const crackW = periodicWorley(u, v, 3, 3, seed + 141);
          const crackMask = periodicNoise(u, v, 5, 5, seed + 149);
          const crackFade = smoothstep(clamp((crackMask - 0.52) / 0.16, 0, 1));
          const crack = crackW.edge < 0.022 ? (1 - crackW.edge / 0.022) * crackFade * wth : 0;
          const salt = clamp((macro - 0.58) * 2.2, 0, 1) * wth;
          const moss = clamp((0.36 - macro) * 2.1, 0, 1) * wth * 0.45;

          r = 164 + (macro - 0.5) * 26 + (grit - 0.5) * 22 + salt * 32 - moss * 36 - crack * 44;
          g = 158 + (macro - 0.5) * 24 + (grit - 0.5) * 20 + salt * 30 - moss * 12 - crack * 42;
          b = 146 + (macro - 0.5) * 22 + (grit - 0.5) * 18 + salt * 26 - moss * 38 - crack * 38;
        } else if (id === 'wall_clapboard') {
          const boards = 9;
          const bv = v * boards;
          const bIdx = Math.floor(bv) % boards;
          const lb = bv - Math.floor(bv);
          const brush = periodicFbm(u, v, 20, 4, 2, seed + bIdx * 17);
          const shade = lb < 0.1 ? -0.22 * (1 - lb / 0.1) : (lb > 0.88 ? 0.08 : (0.5 - lb) * 0.08);
          const wear = periodicFbm(u, v, 6, 6, 3, seed + 99) * wth * 12;
          r = 236 * (1 + shade) + (brush - 0.5) * 10 - wear;
          g = 227 * (1 + shade) + (brush - 0.5) * 10 - wear;
          b = 207 * (1 + shade) + (brush - 0.5) * 10 - wear * 0.8;
        } else if (id === 'wall_cold_metal') {
          const ribs = 10;
          const phase = u * ribs * Math.PI * 2;
          const wave = Math.sin(phase);
          const frost = v > 0.65 ? ((v - 0.65) / 0.35) * 0.35 : 0;
          const brush = periodicFbm(u, v, 6, 22, 2, seed + 72);
          const rivetRow = (Math.abs(v - 0.12) < 0.02 || Math.abs(v - 0.88) < 0.02) && Math.abs(Math.cos(phase)) > 0.94;
          const lum = 205 + wave * 24 + (brush - 0.5) * 12 - (rivetRow ? 34 : 0);
          r = lerp(lum * 0.92, 228, frost);
          g = lerp(lum * 0.98, 244, frost);
          b = lerp(lum * 1.02, 248, frost);
        } else if (id === 'brick_smoker') {
          const rows = 8;
          const cols = 4;
          const rv = v * rows;
          const rIdx = Math.floor(rv) % rows;
          const lv = rv - Math.floor(rv);
          const cu = (((u + (rIdx % 2) * 0.5 / cols) % 1) + 1) % 1 * cols;
          const cIdx = Math.floor(cu) % cols;
          const lu = cu - Math.floor(cu);
          const mortar = lv < 0.14 || lu < 0.07;
          const tone = hash2(cIdx, rIdx, seed) * 2 - 1;
          const grit = periodicFbm(u, v, 16, 16, 2, seed + 15);
          const soot = clamp((1 - v) * 0.45 * wth, 0, 0.45);
          if (mortar) {
            r = 162 + (grit - 0.5) * 16 - soot * 50;
            g = 152 + (grit - 0.5) * 16 - soot * 50;
            b = 140 + (grit - 0.5) * 14 - soot * 45;
          } else {
            r = (164 + tone * 24 + (grit - 0.5) * 22) * (1 - soot * 0.55);
            g = (84 + tone * 14 + (grit - 0.5) * 16) * (1 - soot * 0.55);
            b = (64 + tone * 10 + (grit - 0.5) * 14) * (1 - soot * 0.5);
          }
        }

        data[idx] = clamp(r, 0, 255);
        data[idx + 1] = clamp(g, 0, 255);
        data[idx + 2] = clamp(b, 0, 255);
        data[idx + 3] = clamp(a, 0, 255);
      }
    }
    ctx.putImageData(img, 0, 0);
    return canvas;
  }

  /* ==========================================================================
   * 3. Shared Painterly Vector + Texture Helpers for Sprites
   * ========================================================================== */

  function drawWoodRect(ctx, x, y, w, h, baseHex, seed, horizontal) {
    ctx.save();
    ctx.fillStyle = baseHex;
    ctx.fillRect(x, y, w, h);
    const rng = mulberry32(seed || 11);
    const lines = Math.max(3, Math.round((horizontal ? h : w) / 4));
    ctx.strokeStyle = rgba(shadeHex(baseHex, -0.35), 0.42);
    ctx.lineWidth = 1;
    for (let i = 0; i < lines; i++) {
      ctx.beginPath();
      if (horizontal) {
        const yy = y + (i + 0.5) * (h / lines);
        ctx.moveTo(x, yy);
        ctx.bezierCurveTo(x + w * 0.33, yy + (rng() - 0.5) * 3, x + w * 0.66, yy + (rng() - 0.5) * 3, x + w, yy);
      } else {
        const xx = x + (i + 0.5) * (w / lines);
        ctx.moveTo(xx, y);
        ctx.bezierCurveTo(xx + (rng() - 0.5) * 3, y + h * 0.33, xx + (rng() - 0.5) * 3, y + h * 0.66, xx, y + h);
      }
      ctx.stroke();
    }
    ctx.restore();
  }

  function makeIsoProj(anchorX, anchorY, unit) {
    const P = (x, y, z = 0) => [
      anchorX + (x - y) * 0.8660254 * unit,
      anchorY + (x + y) * 0.5 * unit - z * unit
    ];
    return P;
  }

  function polyPath(ctx, pts) {
    ctx.beginPath();
    ctx.moveTo(pts[0][0], pts[0][1]);
    for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1]);
    ctx.closePath();
  }

  function fillPoly(ctx, pts, fill, stroke, lineWidth) {
    polyPath(ctx, pts);
    if (fill) {
      ctx.fillStyle = fill;
      ctx.fill();
    }
    if (stroke) {
      ctx.strokeStyle = stroke;
      ctx.lineWidth = lineWidth || 1.4;
      ctx.lineJoin = 'round';
      ctx.stroke();
    }
  }

  function drawIsoBox(ctx, P, x, y, z, w, d, h, topHex, opts) {
    const o = opts || {};
    const leftHex = o.leftColor || shadeHex(topHex, -0.17);
    const rightHex = o.rightColor || shadeHex(topHex, -0.31);
    const outline = o.outline || PALETTE.ink;
    const lw = o.lw || 1.3;

    const topPts = [P(x, y, z + h), P(x + w, y, z + h), P(x + w, y + d, z + h), P(x, y + d, z + h)];
    const leftPts = [P(x, y + d, z), P(x + w, y + d, z), P(x + w, y + d, z + h), P(x, y + d, z + h)];
    const rightPts = [P(x + w, y, z), P(x + w, y + d, z), P(x + w, y + d, z + h), P(x + w, y, z + h)];

    fillPoly(ctx, leftPts, leftHex, outline, lw);
    fillPoly(ctx, rightPts, rightHex, outline, lw);
    fillPoly(ctx, topPts, topHex, outline, lw);

    if (o.grain) {
      const rng = mulberry32(o.seed || 31);
      ctx.save();
      polyPath(ctx, topPts);
      ctx.clip();
      ctx.strokeStyle = rgba(shadeHex(topHex, -0.34), 0.35);
      ctx.lineWidth = 1;
      for (let t = 0.14; t < 0.92; t += 0.18) {
        const a = P(x, y + d * t, z + h);
        const b = P(x + w, y + d * t + (rng() - 0.5) * 0.05, z + h);
        ctx.beginPath();
        ctx.moveTo(a[0], a[1]);
        ctx.lineTo(b[0], b[1]);
        ctx.stroke();
      }
      ctx.restore();
    }
    if (o.highlight !== false) {
      const pA = P(x, y, z + h);
      const pB = P(x + w, y, z + h);
      const pC = P(x, y + d, z + h);
      ctx.save();
      ctx.strokeStyle = rgba(PALETTE.sunHighlight, 0.35);
      ctx.lineWidth = 1.2;
      ctx.beginPath();
      ctx.moveTo(pC[0], pC[1]);
      ctx.lineTo(pA[0], pA[1]);
      ctx.lineTo(pB[0], pB[1]);
      ctx.stroke();
      ctx.restore();
    }
  }

  /* ==========================================================================
   * 4. Detailed Customizable Characters (160x220, anchor {x: 80, y: 204})
   * ========================================================================== */

  const CHARACTER_PRESETS = {
    player_oilskin: {
      label: 'Player · Oilskin',
      coatStyle: 'oilskin',
      coatColor: '#efb42d',
      shirtColor: '#294c5b',
      pantsColor: '#2c3d47',
      hatType: 'sou',
      hatColor: '#efb42d',
      skinColor: '#efc49e',
      hairColor: '#4c3222',
      hairStyle: 'short',
      facialHair: 'stubble',
      prop: 'rod',
      pose: 'idle'
    },
    player_knit: {
      label: 'Player · Fisherman Knit',
      coatStyle: 'knit',
      coatColor: '#c8463d',
      shirtColor: '#f3ede0',
      pantsColor: '#293944',
      hatType: 'beanie',
      hatColor: '#254a5c',
      skinColor: '#e8b992',
      hairColor: '#362318',
      hairStyle: 'curly',
      facialHair: 'none',
      prop: 'rod',
      pose: 'idle'
    },
    player_captain: {
      label: 'Player · Harbor Captain',
      coatStyle: 'captain',
      coatColor: '#2d5c6a',
      shirtColor: '#f7f3e8',
      pantsColor: '#23323b',
      hatType: 'cap',
      hatColor: '#f4f0e4',
      skinColor: '#f2c9a6',
      hairColor: '#56463c',
      hairStyle: 'short',
      facialHair: 'beard',
      prop: 'rod',
      pose: 'idle'
    },
    staff_rosa: {
      label: 'Rosa Duarte · Skipper',
      coatStyle: 'windbreaker',
      coatColor: '#c8463d',
      shirtColor: '#f3efe5',
      pantsColor: '#2c414d',
      hatType: 'beanie',
      hatColor: '#224554',
      skinColor: '#d79e76',
      hairColor: '#2b1d19',
      hairStyle: 'curly',
      facialHair: 'none',
      prop: 'clipboard',
      pose: 'work'
    },
    staff_bertie: {
      label: 'Bertie Lowe · Skipper',
      coatStyle: 'windbreaker',
      coatColor: '#6b7e3e',
      shirtColor: '#e7dec9',
      pantsColor: '#3a3b34',
      hatType: 'cap',
      hatColor: '#5e7035',
      skinColor: '#f0bea0',
      hairColor: '#b9b4a8',
      hairStyle: 'short',
      facialHair: 'beard',
      prop: 'mug',
      pose: 'idle'
    },
    staff_tomas: {
      label: 'Tomás Reyes · Deckhand',
      coatStyle: 'overalls',
      coatColor: '#3969a8',
      shirtColor: '#f2efe6',
      pantsColor: '#315a90',
      hatType: 'sou',
      hatColor: '#efb42d',
      skinColor: '#d89b6e',
      hairColor: '#261b17',
      hairStyle: 'short',
      facialHair: 'stubble',
      prop: 'rope',
      pose: 'work'
    },
    staff_ines: {
      label: 'Ines Kaur · Processor',
      coatStyle: 'apron',
      coatColor: '#7a549c',
      shirtColor: '#f4efe6',
      pantsColor: '#2c343e',
      hatType: 'cap',
      hatColor: '#f4f0e5',
      skinColor: '#c98860',
      hairColor: '#231917',
      hairStyle: 'bun',
      facialHair: 'none',
      prop: 'tongs',
      pose: 'work'
    }
  };

  function drawCharProp(ctx, prop, handX, handY, coatColor, pose) {
    ctx.save();
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    if (prop === 'rod') {
      const tipX = pose === 'angler' ? handX + 54 : handX + 34;
      const tipY = pose === 'angler' ? handY - 62 : handY - 78;
      ctx.strokeStyle = '#4e3520';
      ctx.lineWidth = 4.2;
      ctx.beginPath();
      ctx.moveTo(handX - 6, handY + 12);
      ctx.quadraticCurveTo(handX + 18, handY - 28, tipX, tipY);
      ctx.stroke();
      ctx.strokeStyle = '#b98952';
      ctx.lineWidth = 2.2;
      ctx.beginPath();
      ctx.moveTo(handX - 5, handY + 11);
      ctx.quadraticCurveTo(handX + 18, handY - 28, tipX, tipY);
      ctx.stroke();
      // Reel spool
      ctx.fillStyle = '#9db2b8';
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.4;
      ctx.beginPath();
      ctx.arc(handX + 3, handY - 2, 4.5, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      // Dangling line + tiny float
      ctx.strokeStyle = rgba('#f8fafb', 0.85);
      ctx.lineWidth = 1.1;
      ctx.beginPath();
      ctx.moveTo(tipX, tipY);
      ctx.quadraticCurveTo(tipX + 4, tipY + 26, tipX - 3, tipY + 46);
      ctx.stroke();
      ctx.fillStyle = PALETTE.buoyOrange;
      ctx.beginPath();
      ctx.arc(tipX - 3, tipY + 46, 3.2, 0, Math.PI * 2);
      ctx.fill();
    } else if (prop === 'clipboard') {
      ctx.translate(handX - 2, handY + 2);
      ctx.rotate(-0.22);
      ctx.fillStyle = '#8d623b';
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.8;
      ctx.beginPath();
      ctx.roundRect(-11, -14, 22, 27, 3);
      ctx.fill();
      ctx.stroke();
      ctx.fillStyle = '#fbf7ec';
      ctx.fillRect(-8, -9, 16, 19);
      ctx.fillStyle = '#9aaeb4';
      ctx.fillRect(-4, -15, 8, 4);
      ctx.strokeStyle = '#6f858d';
      ctx.lineWidth = 1.2;
      for (let ly = -4; ly <= 6; ly += 4) {
        ctx.beginPath();
        ctx.moveTo(-5, ly);
        ctx.lineTo(5, ly);
        ctx.stroke();
      }
    } else if (prop === 'rope') {
      ctx.translate(handX - 2, handY - 12);
      for (let i = 0; i < 4; i++) {
        ctx.strokeStyle = i % 2 === 0 ? '#c8a66e' : '#a78450';
        ctx.lineWidth = 4.2;
        ctx.beginPath();
        ctx.ellipse(i * 1.4, i * 2.2, 11, 16, 0.25, 0, Math.PI * 2);
        ctx.stroke();
      }
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.2;
      ctx.beginPath();
      ctx.ellipse(2, 3, 13, 18, 0.25, 0, Math.PI * 2);
      ctx.stroke();
    } else if (prop === 'mug') {
      ctx.translate(handX + 8, handY - 1);
      ctx.fillStyle = '#f3eee2';
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.8;
      ctx.beginPath();
      ctx.roundRect(-6.5, -8, 13, 14, 2.5);
      ctx.fill();
      ctx.stroke();
      ctx.beginPath();
      ctx.arc(6.5, -1, 3.8, -Math.PI * 0.5, Math.PI * 0.5);
      ctx.stroke();
      ctx.fillStyle = '#5f3e29';
      ctx.fillRect(-4.5, -6, 9, 2.5);
      // Warm steam curl
      ctx.strokeStyle = rgba('#ffffff', 0.65);
      ctx.lineWidth = 1.4;
      ctx.beginPath();
      ctx.moveTo(-1, -11);
      ctx.quadraticCurveTo(3, -16, -1, -20);
      ctx.stroke();
    } else if (prop === 'tongs') {
      ctx.translate(handX + 7, handY - 4);
      ctx.rotate(0.28);
      ctx.strokeStyle = '#9db2b9';
      ctx.lineWidth = 2.8;
      ctx.beginPath();
      ctx.moveTo(-3, 8);
      ctx.lineTo(0, -18);
      ctx.lineTo(5, 8);
      ctx.stroke();
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.1;
      ctx.stroke();
    } else if (prop === 'crate') {
      ctx.translate(handX - 18, handY + 4);
      drawWoodRect(ctx, -16, -10, 32, 20, '#b58756', 77, true);
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.8;
      ctx.strokeRect(-16, -10, 32, 20);
      ctx.fillStyle = '#2f8f62';
      ctx.fillRect(-5, -5, 10, 10);
    }
    ctx.restore();
  }

  function renderCharacter(config) {
    const base = config && config.preset && CHARACTER_PRESETS[config.preset]
      ? CHARACTER_PRESETS[config.preset]
      : {};
    const c = Object.assign({
      coatStyle: 'oilskin',
      coatColor: '#efb42d',
      shirtColor: '#f3ede0',
      pantsColor: '#2c3d47',
      hatType: 'sou',
      hatColor: '#efb42d',
      skinColor: '#efc49e',
      hairColor: '#4c3222',
      hairStyle: 'short',
      facialHair: 'none',
      prop: 'rod',
      pose: 'idle',
      outlineWeight: 2.0,
      grain: 0.35,
      nightTint: 0,
      seed: 42
    }, base, config || {});

    const W = 160, H = 220;
    const anchorX = 80, anchorY = 204;
    const canvas = makeCanvas(W, H);
    const ctx = canvas.getContext('2d');
    const lw = clamp(c.outlineWeight, 1.0, 3.2);
    const angler = c.pose === 'angler';

    ctx.save();
    ctx.translate(anchorX, anchorY);
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';

    // 1. Contact shadow
    ctx.fillStyle = 'rgba(14, 28, 35, 0.28)';
    ctx.beginPath();
    ctx.ellipse(0, 2, angler ? 24 : 26, 8, 0, 0, Math.PI * 2);
    ctx.fill();

    // Walk / Idle / Work leg offset
    const stride = c.pose === 'walk' ? 5 : 0;
    const bob = c.pose === 'work' ? 2 : 0;

    // 2. Boots & Trousers
    const drawLeg = (lx, ly, wLeg, hLeg, bootColor) => {
      const grad = ctx.createLinearGradient(lx - wLeg / 2, ly, lx + wLeg / 2, ly);
      grad.addColorStop(0, shadeHex(c.pantsColor, 0.14));
      grad.addColorStop(0.55, c.pantsColor);
      grad.addColorStop(1, shadeHex(c.pantsColor, -0.26));
      ctx.fillStyle = grad;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = lw;
      ctx.beginPath();
      ctx.roundRect(lx - wLeg / 2, ly - hLeg, wLeg, hLeg - 8, 5);
      ctx.fill();
      ctx.stroke();

      // Knee crease
      ctx.strokeStyle = rgba(shadeHex(c.pantsColor, -0.45), 0.55);
      ctx.lineWidth = 1.4;
      ctx.beginPath();
      ctx.moveTo(lx - wLeg * 0.32, ly - hLeg * 0.45);
      ctx.quadraticCurveTo(lx, ly - hLeg * 0.41, lx + wLeg * 0.32, ly - hLeg * 0.45);
      ctx.stroke();

      // Rubber / Leather boot
      const bGrad = ctx.createLinearGradient(lx - 8, ly - 18, lx + 10, ly);
      bGrad.addColorStop(0, shadeHex(bootColor, 0.16));
      bGrad.addColorStop(1, shadeHex(bootColor, -0.32));
      ctx.fillStyle = bGrad;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = lw;
      ctx.beginPath();
      ctx.moveTo(lx - wLeg * 0.46, ly - 14);
      ctx.lineTo(lx + wLeg * 0.46, ly - 14);
      ctx.lineTo(lx + wLeg * 0.58 + (angler ? 5 : 1), ly - 2);
      ctx.quadraticCurveTo(lx + wLeg * 0.62 + (angler ? 6 : 1), ly + 2, lx - wLeg * 0.46, ly + 1);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
      // Boot sole rim
      ctx.fillStyle = '#20262a';
      ctx.fillRect(lx - wLeg * 0.46, ly - 2, wLeg * 1.05 + (angler ? 5 : 1), 3.2);
    };

    const bootHex = c.coatStyle === 'oilskin' ? '#2c373d' : '#4a3525';
    if (angler) {
      drawLeg(-4, 0, 14, 48, bootHex);
      drawLeg(7, 1, 14, 48, bootHex);
    } else {
      drawLeg(-11, -stride * 0.4, 15, 48, bootHex);
      drawLeg(11, stride * 0.4, 15, 48, bootHex);
    }

    // 3. Back arm (if angler or holding)
    const torsoTop = -104 + bob;
    const torsoBot = -40 + bob;
    const shoulderW = angler ? 19 : 27;
    const hemW = angler ? 21 : 29;

    const drawArm = (ax, ay, ex, ey, sleeveHex, handSkin) => {
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 14 + lw * 1.4;
      ctx.beginPath();
      ctx.moveTo(ax, ay);
      ctx.quadraticCurveTo((ax + ex) / 2 + (angler ? 3 : (ax < 0 ? -4 : 4)), (ay + ey) / 2 + 4, ex, ey);
      ctx.stroke();

      ctx.strokeStyle = sleeveHex;
      ctx.lineWidth = 13;
      ctx.beginPath();
      ctx.moveTo(ax, ay);
      ctx.quadraticCurveTo((ax + ex) / 2 + (angler ? 3 : (ax < 0 ? -4 : 4)), (ay + ey) / 2 + 4, ex, ey);
      ctx.stroke();

      // Cuff
      ctx.fillStyle = shadeHex(sleeveHex, -0.2);
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.4;
      ctx.beginPath();
      ctx.arc(ex, ey, 6.2, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();

      // Hand
      ctx.fillStyle = handSkin;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = lw * 0.85;
      ctx.beginPath();
      ctx.arc(ex + (angler ? 3 : 0), ey + 3, 5.8, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    };

    if (!angler) {
      drawArm(-24, torsoTop + 12, -29, torsoBot - 2 + (c.pose === 'work' ? -6 : 0), shadeHex(c.coatColor, -0.06), c.skinColor);
    } else {
      drawArm(5, torsoTop + 13, 24, torsoTop + 34, shadeHex(c.coatColor, -0.18), shadeHex(c.skinColor, -0.1));
    }

    // 4. Torso / Garment
    const bodyGrad = ctx.createLinearGradient(-hemW, torsoTop, hemW, torsoBot);
    bodyGrad.addColorStop(0, shadeHex(c.coatColor, 0.22));
    bodyGrad.addColorStop(0.5, c.coatColor);
    bodyGrad.addColorStop(1, shadeHex(c.coatColor, -0.28));

    const drawTorsoPath = () => {
      ctx.beginPath();
      ctx.moveTo(-shoulderW * 0.65, torsoTop);
      ctx.quadraticCurveTo(0, torsoTop - 5, shoulderW * 0.65, torsoTop);
      ctx.quadraticCurveTo(shoulderW, torsoTop + 8, hemW, torsoBot);
      ctx.quadraticCurveTo(0, torsoBot + 7, -hemW, torsoBot);
      ctx.quadraticCurveTo(-shoulderW, torsoTop + 8, -shoulderW * 0.65, torsoTop);
      ctx.closePath();
    };

    drawTorsoPath();
    ctx.fillStyle = bodyGrad;
    ctx.fill();

    // Garment-specific textures & details clipped to torso
    ctx.save();
    drawTorsoPath();
    ctx.clip();

    if (c.coatStyle === 'knit') {
      // Cable-knit diamonds & ribbed hem
      ctx.strokeStyle = rgba(shadeHex(c.coatColor, -0.45), 0.38);
      ctx.lineWidth = 1.6;
      for (let yy = torsoTop + 6; yy < torsoBot; yy += 11) {
        for (let xx = -hemW; xx <= hemW; xx += 12) {
          ctx.beginPath();
          ctx.moveTo(xx, yy - 5);
          ctx.lineTo(xx + 5, yy);
          ctx.lineTo(xx, yy + 5);
          ctx.lineTo(xx - 5, yy);
          ctx.closePath();
          ctx.stroke();
        }
      }
      ctx.fillStyle = shadeHex(c.coatColor, -0.22);
      ctx.fillRect(-hemW, torsoBot - 8, hemW * 2, 12);
    } else if (c.coatStyle === 'oilskin') {
      // Storm flap + vertical sheen + brass snaps
      ctx.fillStyle = rgba(PALETTE.sunHighlight, 0.28);
      ctx.beginPath();
      ctx.ellipse(-10, torsoTop + 26, 7, 22, -0.1, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = shadeHex(c.coatColor, -0.16);
      ctx.fillRect(-3, torsoTop, 7, torsoBot - torsoTop + 6);
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.1;
      ctx.strokeRect(-3, torsoTop, 7, torsoBot - torsoTop + 6);
      for (let sy = torsoTop + 12; sy < torsoBot - 4; sy += 13) {
        ctx.fillStyle = '#c89b3c';
        ctx.beginPath();
        ctx.arc(0.5, sy, 2.2, 0, Math.PI * 2);
        ctx.fill();
      }
      // Pocket flaps
      ctx.fillStyle = shadeHex(c.coatColor, -0.2);
      ctx.fillRect(-hemW + 5, torsoBot - 22, 12, 11);
      ctx.fillRect(hemW - 17, torsoBot - 22, 12, 11);
    } else if (c.coatStyle === 'captain') {
      // Shirt V-neck + double-breasted brass buttons + lapels
      ctx.fillStyle = c.shirtColor;
      ctx.beginPath();
      ctx.moveTo(-9, torsoTop);
      ctx.lineTo(9, torsoTop);
      ctx.lineTo(0, torsoTop + 22);
      ctx.closePath();
      ctx.fill();
      // Tie / cravat
      ctx.fillStyle = '#c8463d';
      ctx.fillRect(-2, torsoTop + 5, 4, 14);
      // Brass buttons
      for (let sy = torsoTop + 22; sy <= torsoBot - 10; sy += 12) {
        for (const sx of [-7, 7]) {
          ctx.fillStyle = '#f2c14e';
          ctx.strokeStyle = '#6f5117';
          ctx.lineWidth = 0.9;
          ctx.beginPath();
          ctx.arc(sx, sy, 2.4, 0, Math.PI * 2);
          ctx.fill();
          ctx.stroke();
        }
      }
    } else if (c.coatStyle === 'overalls') {
      // Underlying striped shirt at top + overall bib & straps + buckle
      ctx.fillStyle = c.shirtColor;
      ctx.fillRect(-hemW, torsoTop, hemW * 2, 22);
      ctx.fillStyle = '#294d66';
      for (let sy = torsoTop + 4; sy < torsoTop + 22; sy += 6) {
        ctx.fillRect(-hemW, sy, hemW * 2, 2.5);
      }
      ctx.fillStyle = c.coatColor;
      ctx.fillRect(-16, torsoTop + 15, 32, torsoBot - torsoTop);
      ctx.fillRect(-15, torsoTop, 6, 18);
      ctx.fillRect(9, torsoTop, 6, 18);
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.4;
      ctx.strokeRect(-16, torsoTop + 15, 32, torsoBot - torsoTop);
      // Brass buckles
      ctx.fillStyle = '#e7b949';
      ctx.fillRect(-14, torsoTop + 13, 5, 4);
      ctx.fillRect(9, torsoTop + 13, 5, 4);
      // Front bib pocket
      ctx.fillStyle = shadeHex(c.coatColor, -0.15);
      ctx.fillRect(-8, torsoTop + 25, 16, 11);
    } else if (c.coatStyle === 'apron') {
      // Sweaters underneath + cream waterproof apron
      ctx.fillStyle = '#ede8db';
      ctx.beginPath();
      ctx.moveTo(-14, torsoTop + 12);
      ctx.lineTo(14, torsoTop + 12);
      ctx.lineTo(20, torsoBot + 8);
      ctx.lineTo(-20, torsoBot + 8);
      ctx.closePath();
      ctx.fill();
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.4;
      ctx.stroke();
      // Neck strap
      ctx.strokeStyle = '#c8c0af';
      ctx.lineWidth = 3.5;
      ctx.beginPath();
      ctx.moveTo(-10, torsoTop + 12);
      ctx.lineTo(-6, torsoTop);
      ctx.moveTo(10, torsoTop + 12);
      ctx.lineTo(6, torsoTop);
      ctx.stroke();
    } else {
      // Windbreaker: collar, center zip & chest stripe
      ctx.fillStyle = shadeHex(c.coatColor, -0.18);
      ctx.fillRect(-hemW, torsoTop + 24, hemW * 2, 10);
      ctx.strokeStyle = '#eef2f3';
      ctx.lineWidth = 1.8;
      ctx.beginPath();
      ctx.moveTo(0, torsoTop);
      ctx.lineTo(0, torsoBot + 4);
      ctx.stroke();
    }

    // Soft bottom hem shadow
    const hemGrad = ctx.createLinearGradient(0, torsoBot - 16, 0, torsoBot + 8);
    hemGrad.addColorStop(0, 'rgba(20,38,48,0)');
    hemGrad.addColorStop(1, 'rgba(20,38,48,0.25)');
    ctx.fillStyle = hemGrad;
    ctx.fillRect(-hemW, torsoBot - 16, hemW * 2, 26);
    ctx.restore();

    // Torso outline
    drawTorsoPath();
    ctx.strokeStyle = PALETTE.ink;
    ctx.lineWidth = lw;
    ctx.stroke();

    // Collar
    ctx.fillStyle = shadeHex(c.coatColor, 0.1);
    ctx.strokeStyle = PALETTE.ink;
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.ellipse(0, torsoTop + 2, 13, 5.5, 0, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();

    // 5. Head, Hair, Face & Hat
    const headY = torsoTop - 22;
    const headR = 19.5;

    // Neck
    ctx.fillStyle = shadeHex(c.skinColor, -0.16);
    ctx.fillRect(-6, torsoTop - 9, 12, 12);

    // Hair back (for curly / bun)
    if (c.hairStyle === 'bun') {
      ctx.fillStyle = c.hairColor;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = lw * 0.9;
      ctx.beginPath();
      ctx.arc(angler ? -17 : -14, headY - 4, 8, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    } else if (c.hairStyle === 'curly') {
      ctx.fillStyle = c.hairColor;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.4;
      for (const [cx, cy, cr] of [[-17, 2, 7], [-16, -8, 7], [17, 2, 7], [16, -8, 7]]) {
        ctx.beginPath();
        ctx.arc(cx, headY + cy, cr, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
      }
    }

    // Ears
    ctx.fillStyle = shadeHex(c.skinColor, -0.08);
    ctx.strokeStyle = PALETTE.ink;
    ctx.lineWidth = 1.5;
    if (!angler) {
      for (const ex of [-headR + 1, headR - 1]) {
        ctx.beginPath();
        ctx.ellipse(ex, headY + 2, 4, 5.5, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
      }
    } else {
      ctx.beginPath();
      ctx.ellipse(-8, headY + 2, 4, 5.5, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    }

    // Head base
    const faceGrad = ctx.createRadialGradient(-5, headY - 6, 3, 0, headY, headR * 1.15);
    faceGrad.addColorStop(0, shadeHex(c.skinColor, 0.14));
    faceGrad.addColorStop(0.7, c.skinColor);
    faceGrad.addColorStop(1, shadeHex(c.skinColor, -0.18));
    ctx.fillStyle = faceGrad;
    ctx.strokeStyle = PALETTE.ink;
    ctx.lineWidth = lw;
    ctx.beginPath();
    ctx.arc(0, headY, headR, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();

    // Cheek blush
    ctx.fillStyle = 'rgba(218, 98, 86, 0.24)';
    if (angler) {
      ctx.beginPath();
      ctx.ellipse(6, headY + 5, 5, 3, 0, 0, Math.PI * 2);
      ctx.fill();
    } else {
      ctx.beginPath();
      ctx.ellipse(-9, headY + 5, 4.5, 2.8, 0, 0, Math.PI * 2);
      ctx.ellipse(9, headY + 5, 4.5, 2.8, 0, 0, Math.PI * 2);
      ctx.fill();
    }

    // Hair bangs / sideburns
    if (c.hairStyle !== 'bald') {
      ctx.fillStyle = c.hairColor;
      ctx.beginPath();
      ctx.arc(0, headY - 4, headR - 1, Math.PI * 1.05, Math.PI * 1.95);
      ctx.fill();
    }

    // Facial hair
    if (c.facialHair === 'stubble') {
      ctx.fillStyle = rgba(c.hairColor, 0.22);
      ctx.beginPath();
      ctx.arc(0, headY + 1, headR - 1, 0.15, Math.PI - 0.15);
      ctx.fill();
    } else if (c.facialHair === 'beard') {
      const bx = angler ? 4 : 0;
      ctx.fillStyle = c.hairColor;
      ctx.beginPath();
      if (angler) {
        ctx.arc(bx, headY + 2, headR - 0.8, -0.1, Math.PI * 0.72);
        ctx.quadraticCurveTo(bx + 2, headY + headR + 6, bx + (headR - 0.8), headY + 4);
      } else {
        ctx.arc(bx, headY + 2, headR - 0.5, 0.18, Math.PI - 0.18);
        ctx.quadraticCurveTo(bx, headY + headR + 9, bx + (headR - 0.5) * Math.cos(0.18), headY + 5.5);
      }
      ctx.closePath();
      ctx.fill();
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.6;
      ctx.beginPath();
      if (angler) {
        ctx.arc(bx, headY + 2, headR - 0.8, -0.05, Math.PI * 0.68);
      } else {
        ctx.arc(bx, headY + 2, headR - 0.5, 0.18, Math.PI - 0.18);
      }
      ctx.stroke();
      // Small mouth opening inside beard
      ctx.fillStyle = '#f2c9a6';
      ctx.beginPath();
      ctx.ellipse(angler ? 9 : 0, headY + 8.5, 4.5, 2.4, 0, 0, Math.PI * 2);
      ctx.fill();
    }

    // Eyes, Brows, Nose, Mouth
    const drawEye = (ex, ey) => {
      ctx.fillStyle = '#ffffff';
      ctx.beginPath();
      ctx.ellipse(ex, ey, 3.1, 3.6, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = '#1d2b32';
      ctx.beginPath();
      ctx.arc(ex + (angler ? 0.9 : 0.2), ey, 2.0, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = '#ffffff';
      ctx.beginPath();
      ctx.arc(ex + 0.9, ey - 1.1, 0.9, 0, Math.PI * 2);
      ctx.fill();
    };
    if (angler) {
      drawEye(9, headY);
      ctx.strokeStyle = shadeHex(c.hairColor, -0.2);
      ctx.lineWidth = 1.9;
      ctx.beginPath();
      ctx.moveTo(6, headY - 6);
      ctx.quadraticCurveTo(10, headY - 7.5, 13, headY - 5.5);
      ctx.stroke();
      // Nose & smile
      ctx.strokeStyle = shadeHex(c.skinColor, -0.35);
      ctx.lineWidth = 1.6;
      ctx.beginPath();
      ctx.moveTo(15, headY + 1);
      ctx.quadraticCurveTo(19, headY + 3, 15, headY + 6);
      ctx.stroke();
      ctx.strokeStyle = '#8b4d3f';
      ctx.beginPath();
      ctx.moveTo(7, headY + 10);
      ctx.quadraticCurveTo(11, headY + 12, 14, headY + 10);
      ctx.stroke();
    } else {
      drawEye(-6.8, headY);
      drawEye(6.8, headY);
      ctx.strokeStyle = shadeHex(c.hairColor, -0.2);
      ctx.lineWidth = 1.9;
      ctx.beginPath();
      ctx.moveTo(-10, headY - 5.5);
      ctx.quadraticCurveTo(-6.5, headY - 7.5, -3.5, headY - 5.8);
      ctx.moveTo(3.5, headY - 5.8);
      ctx.quadraticCurveTo(6.5, headY - 7.5, 10, headY - 5.5);
      ctx.stroke();
      ctx.fillStyle = shadeHex(c.skinColor, -0.18);
      ctx.beginPath();
      ctx.ellipse(0, headY + 4, 2.3, 1.7, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = '#8b4d3f';
      ctx.lineWidth = 1.6;
      ctx.beginPath();
      ctx.moveTo(-4.5, headY + 9.5);
      ctx.quadraticCurveTo(0, headY + 12.5, 4.5, headY + 9.5);
      ctx.stroke();
    }

    // Hat
    if (c.hatType && c.hatType !== 'none') {
      const hGrad = ctx.createLinearGradient(-20, headY - 30, 20, headY - 6);
      hGrad.addColorStop(0, shadeHex(c.hatColor, 0.2));
      hGrad.addColorStop(1, shadeHex(c.hatColor, -0.22));
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = lw;

      if (c.hatType === 'sou') {
        // Sou'wester dome + broad curved rain brim
        ctx.fillStyle = hGrad;
        ctx.beginPath();
        ctx.arc(0, headY - 8, 20, Math.PI, 0);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
        ctx.fillStyle = shadeHex(c.hatColor, -0.12);
        ctx.beginPath();
        ctx.moveTo(-28, headY - 4);
        ctx.quadraticCurveTo(0, headY - 15, 28, headY - 4);
        ctx.quadraticCurveTo(0, headY - 1, -28, headY - 4);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
      } else if (c.hatType === 'beanie') {
        ctx.fillStyle = hGrad;
        ctx.beginPath();
        ctx.arc(0, headY - 8, 20, Math.PI, 0);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
        // Ribbed knit lines on dome
        ctx.strokeStyle = rgba(shadeHex(c.hatColor, -0.45), 0.45);
        ctx.lineWidth = 1.3;
        for (let bx = -12; bx <= 12; bx += 6) {
          ctx.beginPath();
          ctx.moveTo(bx, headY - 10);
          ctx.quadraticCurveTo(bx * 0.5, headY - 24, 0, headY - 28);
          ctx.stroke();
        }
        // Folded brim cuff
        ctx.fillStyle = shadeHex(c.hatColor, -0.16);
        ctx.strokeStyle = PALETTE.ink;
        ctx.lineWidth = lw;
        ctx.beginPath();
        ctx.roundRect(-21, headY - 14, 42, 8.5, 4);
        ctx.fill();
        ctx.stroke();
      } else if (c.hatType === 'cap') {
        ctx.fillStyle = hGrad;
        ctx.beginPath();
        ctx.arc(0, headY - 8, 20, Math.PI, 0);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
        // Dark naval band + gold anchor pip
        ctx.fillStyle = '#1f3642';
        ctx.fillRect(-19, headY - 11, 38, 4.5);
        ctx.fillStyle = '#efc048';
        ctx.beginPath();
        ctx.arc(angler ? 6 : 0, headY - 16, 2.4, 0, Math.PI * 2);
        ctx.fill();
        // Visor peak
        ctx.fillStyle = '#1b2b34';
        ctx.strokeStyle = PALETTE.ink;
        ctx.lineWidth = lw * 0.9;
        ctx.beginPath();
        if (angler) {
          ctx.moveTo(2, headY - 7);
          ctx.lineTo(27, headY - 4);
          ctx.quadraticCurveTo(22, headY - 1, 2, headY - 4);
        } else {
          ctx.ellipse(5, headY - 6.5, 20, 4.5, 0.08, 0, Math.PI * 2);
        }
        ctx.fill();
        ctx.stroke();
      }
    }

    // 6. Front Arm + Prop
    const handX = angler ? 26 : 27;
    const handY = angler ? torsoTop + 31 : (c.pose === 'work' ? torsoBot - 10 : torsoBot - 2);
    const propBehindHand = c.prop === 'rod' || c.prop === 'rope' || c.prop === 'crate';
    if (c.prop && c.prop !== 'none' && propBehindHand) {
      drawCharProp(ctx, c.prop, handX, handY, c.coatColor, c.pose);
    }
    drawArm(angler ? -2 : 24, torsoTop + 12, handX, handY, c.coatColor, c.skinColor);
    if (c.prop && c.prop !== 'none' && !propBehindHand) {
      drawCharProp(ctx, c.prop, handX, handY, c.coatColor, c.pose);
    }

    ctx.restore();

    applyGrain(ctx, W, H, c.grain, c.seed);

    if (c.nightTint > 0) {
      ctx.save();
      ctx.globalCompositeOperation = 'source-atop';
      ctx.fillStyle = rgba('#0d2436', c.nightTint * 0.45);
      ctx.fillRect(0, 0, W, H);
      ctx.restore();
    }

    return canvas;
  }

  function renderPortrait(config, size) {
    const s = clamp(Math.round(size || 96), 48, 256);
    const full = renderCharacter(Object.assign({}, config, { prop: 'none', pose: 'idle' }));
    const canvas = makeCanvas(s, s);
    const ctx = canvas.getContext('2d');

    const bg = ctx.createRadialGradient(s * 0.35, s * 0.28, s * 0.08, s * 0.5, s * 0.5, s * 0.72);
    bg.addColorStop(0, '#eef6f8');
    bg.addColorStop(1, '#c5dce3');
    ctx.fillStyle = bg;
    ctx.beginPath();
    ctx.arc(s / 2, s / 2, s / 2 - 2, 0, Math.PI * 2);
    ctx.fill();

    ctx.save();
    ctx.beginPath();
    ctx.arc(s / 2, s / 2, s / 2 - 2, 0, Math.PI * 2);
    ctx.clip();
    // Crop head and upper shoulders from full 160x220 character (head centered near (80, 74))
    ctx.drawImage(full, 24, 24, 112, 112, 0, 2, s, s);
    ctx.restore();

    ctx.strokeStyle = rgba(PALETTE.ink, 0.32);
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(s / 2, s / 2, s / 2 - 2, 0, Math.PI * 2);
    ctx.stroke();

    return canvas;
  }

  /* ==========================================================================
   * 5. Painted Fish & Marine Life (160x96)
   * ========================================================================== */

  const FISH_SPECS = {
    sardine: { label: 'Sardine', body: '#9bc0d1', back: '#325a70', belly: '#eff7fa', fin: '#7a9eb0', pattern: 'scales', len: 0.78, thick: 0.28 },
    mackerel: { label: 'Mackerel', body: '#639ab8', back: '#1b4156', belly: '#e9f2f6', fin: '#48768f', pattern: 'stripes', len: 0.94, thick: 0.31 },
    bream: { label: 'Sea bream', body: '#d3a598', back: '#82554b', belly: '#f7ebe4', fin: '#b47c70', pattern: 'scales', len: 0.88, thick: 0.45 },
    squid: { label: 'Squid', body: '#e9b2c0', back: '#a45368', belly: '#fae3e8', fin: '#c97489', pattern: 'squid', len: 1.0, thick: 0.34 },
    cod: { label: 'Cod', body: '#b7a46e', back: '#5a502f', belly: '#ece6ce', fin: '#8a7b4d', pattern: 'mottled', len: 1.06, thick: 0.40 },
    snapper: { label: 'Golden snapper', body: '#f0b232', back: '#b25e18', belly: '#fff2c2', fin: '#d85535', pattern: 'snapper', len: 1.02, thick: 0.42 },
    jellyfish: { label: 'Moon jellyfish', body: '#e5a7d6', back: '#9f5997', belly: '#fcebf8', fin: '#d88cc5', pattern: 'jelly', len: 0.9, thick: 0.55 }
  };

  function renderFish(speciesId, opts) {
    const sp = FISH_SPECS[speciesId] || FISH_SPECS.mackerel;
    const o = Object.assign({ sizeScale: 1, seed: 21, bend: 0 }, opts || {});
    const W = 160, H = 96;
    const canvas = makeCanvas(W, H);
    const ctx = canvas.getContext('2d');
    const rng = mulberry32(o.seed);

    ctx.save();
    ctx.translate(W * 0.5, H * 0.5);
    ctx.scale(o.sizeScale, o.sizeScale);
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';

    if (speciesId === 'jellyfish') {
      const bellR = 30;
      const bellGrad = ctx.createRadialGradient(-6, -16, 4, 0, -4, bellR * 1.2);
      bellGrad.addColorStop(0, 'rgba(255, 240, 252, 0.92)');
      bellGrad.addColorStop(0.55, rgba(sp.body, 0.84));
      bellGrad.addColorStop(1, rgba(sp.back, 0.88));

      // Tentacles behind bell
      for (let i = -3; i <= 3; i++) {
        ctx.strokeStyle = i % 2 === 0 ? rgba(sp.fin, 0.72) : rgba(sp.back, 0.6);
        ctx.lineWidth = i === 0 ? 3.2 : 2;
        ctx.beginPath();
        const tx = i * 7.5;
        ctx.moveTo(tx, 2);
        ctx.bezierCurveTo(tx - 6 + o.bend * 6, 18, tx + 7 - o.bend * 6, 28, tx + (rng() - 0.5) * 6, 42);
        ctx.stroke();
      }
      // Bell dome
      ctx.fillStyle = bellGrad;
      ctx.strokeStyle = PALETTE.inkSoft;
      ctx.lineWidth = 1.8;
      ctx.beginPath();
      ctx.arc(0, 2, bellR, Math.PI, 0);
      for (let s = 3; s >= -3; s--) {
        ctx.quadraticCurveTo(s * 9, 8, (s - 0.5) * 8.5, 2);
      }
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
      // Inner glowing clover canals
      ctx.strokeStyle = rgba('#ffffff', 0.5);
      ctx.lineWidth = 1.5;
      for (let k = -2; k <= 2; k++) {
        ctx.beginPath();
        ctx.moveTo(0, -24);
        ctx.quadraticCurveTo(k * 9, -12, k * 10, 0);
        ctx.stroke();
      }
      ctx.restore();
      applyGrain(ctx, W, H, 0.25, o.seed);
      return canvas;
    }

    if (speciesId === 'squid') {
      // Flowing tentacles extending left
      for (let i = -2; i <= 2; i++) {
        ctx.strokeStyle = i % 2 === 0 ? sp.back : sp.fin;
        ctx.lineWidth = i === 0 ? 4.2 : 3;
        ctx.beginPath();
        ctx.moveTo(-18, i * 4.2);
        ctx.bezierCurveTo(-36, i * 7 + o.bend * 6, -50, i * 5 - o.bend * 6, -64, i * 7.5);
        ctx.stroke();
      }
      // Tail diamond fins
      ctx.fillStyle = sp.fin;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.8;
      ctx.beginPath();
      ctx.moveTo(32, 0);
      ctx.lineTo(54, -22);
      ctx.lineTo(66, 0);
      ctx.lineTo(54, 22);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();

      // Torpedo mantle
      const mGrad = ctx.createLinearGradient(0, -20, 0, 20);
      mGrad.addColorStop(0, sp.back);
      mGrad.addColorStop(0.45, sp.body);
      mGrad.addColorStop(1, sp.belly);
      ctx.fillStyle = mGrad;
      ctx.beginPath();
      ctx.moveTo(-22, -14);
      ctx.quadraticCurveTo(18, -22, 62, 0);
      ctx.quadraticCurveTo(18, 22, -22, 14);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();

      // Chromatophore speckles
      for (let s = 0; s < 14; s++) {
        ctx.fillStyle = rgba(sp.back, 0.42);
        ctx.beginPath();
        ctx.arc(-8 + rng() * 52, -10 + rng() * 18, 1.3 + rng() * 1.4, 0, Math.PI * 2);
        ctx.fill();
      }
      // Eye
      ctx.fillStyle = '#ffffff';
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.4;
      ctx.beginPath();
      ctx.arc(-11, -3, 5.2, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      ctx.fillStyle = '#18242b';
      ctx.beginPath();
      ctx.arc(-10, -3, 2.8, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = '#ffffff';
      ctx.beginPath();
      ctx.arc(-9, -4.2, 1.1, 0, Math.PI * 2);
      ctx.fill();

      ctx.restore();
      applyGrain(ctx, W, H, 0.25, o.seed);
      return canvas;
    }

    // Standard fish (facing right)
    const L = 58 * sp.len;
    const R = 48 * sp.thick;

    // Dorsal & anal fins behind body
    ctx.fillStyle = sp.fin;
    ctx.strokeStyle = PALETTE.ink;
    ctx.lineWidth = 1.6;
    // Dorsal fin
    ctx.beginPath();
    ctx.moveTo(-L * 0.28, -R * 0.85);
    ctx.quadraticCurveTo(-L * 0.05, -R * 1.72, L * 0.22, -R * 0.85);
    ctx.closePath();
    ctx.fill();
    ctx.stroke();
    if (speciesId === 'cod') {
      ctx.beginPath();
      ctx.moveTo(-L * 0.6, -R * 0.56);
      ctx.quadraticCurveTo(-L * 0.45, -R * 1.25, -L * 0.3, -R * 0.82);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
    }
    // Anal fin
    ctx.beginPath();
    ctx.moveTo(-L * 0.45, R * 0.65);
    ctx.quadraticCurveTo(-L * 0.25, R * 1.38, -L * 0.05, R * 0.88);
    ctx.closePath();
    ctx.fill();
    ctx.stroke();

    // Forked tail fin
    ctx.beginPath();
    ctx.moveTo(-L * 0.82, 0);
    ctx.lineTo(-L * 1.16, -R * 0.98 + o.bend * 6);
    ctx.quadraticCurveTo(-L * 0.98, 0, -L * 1.16, R * 0.98 + o.bend * 6);
    ctx.closePath();
    ctx.fill();
    ctx.stroke();

    // Main body shape
    const drawFishBody = () => {
      ctx.beginPath();
      ctx.moveTo(-L * 0.88, 0);
      ctx.bezierCurveTo(-L * 0.42, -R * 1.12, L * 0.48, -R * 1.12, L, 0);
      ctx.bezierCurveTo(L * 0.48, R * 1.12, -L * 0.42, R * 1.12, -L * 0.88, 0);
      ctx.closePath();
    };

    const bodyGrad = ctx.createLinearGradient(0, -R, 0, R);
    bodyGrad.addColorStop(0, sp.back);
    bodyGrad.addColorStop(0.42, sp.body);
    bodyGrad.addColorStop(0.84, sp.belly);
    bodyGrad.addColorStop(1, shadeHex(sp.belly, -0.1));

    drawFishBody();
    ctx.fillStyle = bodyGrad;
    ctx.fill();

    // Clipped scales / mackerel stripes / cod mottling
    ctx.save();
    drawFishBody();
    ctx.clip();

    if (sp.pattern === 'stripes') {
      ctx.strokeStyle = rgba(sp.back, 0.82);
      ctx.lineWidth = 2.6;
      for (let x = -L * 0.65; x < L * 0.45; x += 9) {
        ctx.beginPath();
        ctx.moveTo(x, -R);
        ctx.quadraticCurveTo(x + 4, -R * 0.35, x - 2, -R * 0.05);
        ctx.stroke();
      }
    } else if (sp.pattern === 'mottled') {
      for (let m = 0; m < 18; m++) {
        ctx.fillStyle = rgba(sp.back, 0.34);
        ctx.beginPath();
        ctx.ellipse(-L * 0.6 + rng() * L * 1.2, -R * 0.7 + rng() * R * 1.0, 4 + rng() * 5, 2.5 + rng() * 3, rng(), 0, Math.PI * 2);
        ctx.fill();
      }
    } else {
      // Crescent fish scales
      ctx.strokeStyle = rgba('#ffffff', 0.28);
      ctx.lineWidth = 1.1;
      for (let sx = -L * 0.62; sx < L * 0.44; sx += 9) {
        for (let sy = -R * 0.55; sy <= R * 0.45; sy += 7.5) {
          ctx.beginPath();
          ctx.arc(sx + ((Math.round(sy) % 2) * 4), sy, 4.2, -0.9, 0.9);
          ctx.stroke();
        }
      }
    }

    // Iridescent specular highlight along flank
    ctx.fillStyle = rgba('#ffffff', speciesId === 'snapper' ? 0.36 : 0.25);
    ctx.beginPath();
    ctx.ellipse(L * 0.1, -R * 0.22, L * 0.55, R * 0.22, 0, 0, Math.PI * 2);
    ctx.fill();

    // Lateral line
    ctx.strokeStyle = rgba(sp.pattern === 'mottled' ? '#f5efd8' : sp.back, 0.45);
    ctx.lineWidth = 1.3;
    ctx.beginPath();
    ctx.moveTo(-L * 0.72, 0);
    ctx.quadraticCurveTo(0, -R * 0.28, L * 0.42, -R * 0.06);
    ctx.stroke();
    ctx.restore();

    drawFishBody();
    ctx.strokeStyle = PALETTE.ink;
    ctx.lineWidth = 2.0;
    ctx.stroke();

    // Gill plate curve
    ctx.strokeStyle = rgba(PALETTE.inkSoft, 0.65);
    ctx.lineWidth = 1.8;
    ctx.beginPath();
    ctx.arc(L * 0.42, 0, R * 0.62, Math.PI * 0.66, Math.PI * 1.34);
    ctx.stroke();

    // Pectoral fin
    ctx.fillStyle = rgba(sp.fin, 0.85);
    ctx.strokeStyle = PALETTE.ink;
    ctx.lineWidth = 1.3;
    ctx.beginPath();
    ctx.moveTo(L * 0.34, R * 0.16);
    ctx.quadraticCurveTo(L * 0.04, R * 0.46, L * 0.12, R * 0.1);
    ctx.closePath();
    ctx.fill();
    ctx.stroke();

    // Chin barbel for cod
    if (speciesId === 'cod') {
      ctx.strokeStyle = sp.back;
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.moveTo(L * 0.76, R * 0.35);
      ctx.quadraticCurveTo(L * 0.82, R * 0.65, L * 0.72, R * 0.75);
      ctx.stroke();
    }

    // Crisp eye + specular gleam
    const ex = L * 0.65;
    const ey = -R * 0.18;
    ctx.fillStyle = '#ffffff';
    ctx.strokeStyle = PALETTE.ink;
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.arc(ex, ey, Math.max(4.2, R * 0.24), 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();
    ctx.fillStyle = '#18242b';
    ctx.beginPath();
    ctx.arc(ex + 0.8, ey, Math.max(2.3, R * 0.13), 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = '#ffffff';
    ctx.beginPath();
    ctx.arc(ex + 1.5, ey - 1.2, 1.1, 0, Math.PI * 2);
    ctx.fill();

    // Mouth line
    ctx.strokeStyle = PALETTE.ink;
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(L * 0.96, 1);
    ctx.lineTo(L * 0.78, 3.2);
    ctx.stroke();

    ctx.restore();
    applyGrain(ctx, W, H, 0.28, o.seed);
    return canvas;
  }

  /* ==========================================================================
   * 6. Painted Goods, Graded Fish Crates & Cargo (128x128, anchor {64, 102})
   * ========================================================================== */

  const GRADE_COLORS = ['#2f8f62', '#c9a21f', '#dd7431', '#b8403a'];
  const GRADE_LETTERS = ['A', 'B', 'C', 'D'];

  const GOOD_SPECS = [
    { id: 'crate', label: 'Fish crate' },
    { id: 'smoked_bundle', label: 'Smoked fish parcel' },
    { id: 'smoked_tray', label: 'Smoked cedar tray' },
    { id: 'ice_block', label: 'Ice block' },
    { id: 'bait_bucket', label: 'Bait bucket' },
    { id: 'net_bundle', label: 'Net & floats' },
    { id: 'fuel_can', label: 'Fuel jerrycan' },
    { id: 'barrel', label: 'Oak fish barrel' },
    { id: 'buoy', label: 'Harbor spar buoy' }
  ];

  function renderGood(kind, opts) {
    const o = Object.assign({
      grade: 0,
      species: 'mackerel',
      weathering: 0.45,
      iceLevel: 1.0,
      seed: 51
    }, opts || {});
    const W = 128, H = 128;
    const anchorX = 64, anchorY = 102;
    const canvas = makeCanvas(W, H);
    const ctx = canvas.getContext('2d');
    const P = makeIsoProj(anchorX, anchorY - 22, 44);
    const rng = mulberry32(o.seed);

    // Grounded contact shadow centered directly beneath object base
    const [shX, shY] = P(0, 0, 0);
    ctx.fillStyle = 'rgba(14, 28, 35, 0.24)';
    ctx.beginPath();
    ctx.ellipse(shX, shY + 3, 28, 12, 0, 0, Math.PI * 2);
    ctx.fill();

    if (kind === 'crate') {
      const gIdx = clamp(Math.round(o.grade), 0, 3);
      const wood = mixHex('#be925e', '#8e775a', o.weathering * 0.45);
      const leftWood = shadeHex(wood, -0.18);
      const rightWood = shadeHex(wood, -0.32);
      const ox = -0.45, oy = -0.45, oz = 0, w = 0.9, d = 0.9, h = 0.62;

      // Bottom base slats + inner dark shadow cavity
      drawIsoBox(ctx, P, ox, oy, oz, w, d, h * 0.92, shadeHex(wood, -0.45), {
        leftColor: leftWood,
        rightColor: rightWood,
        grain: true,
        seed: o.seed
      });

      // Slat gap grooves on left (y+d) and right (x+w) walls
      ctx.strokeStyle = rgba(PALETTE.ink, 0.45);
      ctx.lineWidth = 1.1;
      for (const sz of [0.22, 0.42]) {
        const l1 = P(ox, oy + d, sz), l2 = P(ox + w, oy + d, sz);
        const r1 = P(ox + w, oy, sz), r2 = P(ox + w, oy + d, sz);
        ctx.beginPath();
        ctx.moveTo(l1[0], l1[1]); ctx.lineTo(l2[0], l2[1]);
        ctx.moveTo(r1[0], r1[1]); ctx.lineTo(r2[0], r2[1]);
        ctx.stroke();
      }
      // Corner posts
      drawIsoBox(ctx, P, ox, oy + d - 0.14, oz, 0.14, 0.14, h, shadeHex(wood, 0.08));
      drawIsoBox(ctx, P, ox + w - 0.14, oy + d - 0.14, oz, 0.14, 0.14, h, shadeHex(wood, 0.04));
      drawIsoBox(ctx, P, ox + w - 0.14, oy, oz, 0.14, 0.14, h, wood);

      // Crushed ice bed (abundant at Grade A, fading at Grade D)
      const iceAmt = clamp(o.iceLevel * (1 - gIdx * 0.28), 0.1, 1.0);
      const iceCount = Math.round(6 + iceAmt * 12);
      for (let i = 0; i < iceCount; i++) {
        const ix = ox + 0.15 + rng() * 0.6;
        const iy = oy + 0.15 + rng() * 0.6;
        const iz = h * 0.72 + rng() * 0.14 * iceAmt;
        const [cx, cy] = P(ix, iy, iz);
        ctx.fillStyle = i % 2 === 0 ? '#ecf9fb' : '#a8e1ea';
        ctx.strokeStyle = rgba('#5196a8', 0.6);
        ctx.lineWidth = 0.9;
        ctx.beginPath();
        ctx.moveTo(cx - 5, cy);
        ctx.lineTo(cx, cy - 4);
        ctx.lineTo(cx + 5, cy - 1);
        ctx.lineTo(cx + 2, cy + 4);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
      }

      // 2-3 recognizable fish peeking out of the ice
      const fishSp = FISH_SPECS[o.species] || FISH_SPECS.mackerel;
      const fishDraw = renderFish(o.species, { sizeScale: 0.75, seed: o.seed + 9 });
      for (let f = 0; f < 2; f++) {
        const [fx, fy] = P(ox + 0.36 + f * 0.24, oy + 0.42 + f * 0.08, h * 0.92);
        ctx.save();
        ctx.translate(fx, fy);
        ctx.rotate(-0.42 + f * 0.28);
        ctx.drawImage(fishDraw, -24, -14, 48, 28);
        ctx.restore();
      }

      // Top rim slats framing the front edges so fish sit INSIDE the crate
      drawIsoBox(ctx, P, ox, oy + d - 0.1, h * 0.76, w, 0.1, 0.16, shadeHex(wood, 0.1));
      drawIsoBox(ctx, P, ox + w - 0.1, oy, h * 0.76, 0.1, d, 0.16, wood);

      // Grade badge & color stripe painted cleanly on the front-left face
      const badgePts = [
        P(ox + 0.18, oy + d + 0.01, 0.1),
        P(ox + 0.72, oy + d + 0.01, 0.1),
        P(ox + 0.72, oy + d + 0.01, 0.5),
        P(ox + 0.18, oy + d + 0.01, 0.5)
      ];
      fillPoly(ctx, badgePts, GRADE_COLORS[gIdx], PALETTE.ink, 1.3);
      const [bx, by] = P(ox + 0.45, oy + d + 0.02, 0.3);
      ctx.save();
      ctx.translate(bx, by);
      ctx.transform(0.866, 0.5, 0, 1, 0, 0);
      ctx.fillStyle = '#ffffff';
      ctx.font = '800 13px "Nunito Sans", system-ui, sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(GRADE_LETTERS[gIdx], 0, 1);
      ctx.restore();
    } else if (kind === 'smoked_bundle') {
      // Butcher-paper / waxed kraft smoked fish parcel tied with twine + red seal
      const paper = '#dfd0b4';
      drawIsoBox(ctx, P, -0.45, -0.32, 0, 0.9, 0.64, 0.38, paper, {
        leftColor: shadeHex(paper, -0.14),
        rightColor: shadeHex(paper, -0.25)
      });
      // Crisscross hemp twine
      ctx.strokeStyle = '#7b5835';
      ctx.lineWidth = 2.4;
      for (const line of [
        [P(-0.45, 0, 0.39), P(0.45, 0, 0.39), P(0.45, 0, 0)],
        [P(0, -0.32, 0.39), P(0, 0.32, 0.39), P(0, 0.32, 0)]
      ]) {
        ctx.beginPath();
        ctx.moveTo(line[0][0], line[0][1]);
        ctx.lineTo(line[1][0], line[1][1]);
        ctx.lineTo(line[2][0], line[2][1]);
        ctx.stroke();
      }
      // Red harbor wax seal
      const [sx, sy] = P(0, 0, 0.41);
      ctx.fillStyle = PALETTE.crimson;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.2;
      ctx.beginPath();
      ctx.ellipse(sx, sy, 8, 5.5, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    } else if (kind === 'smoked_tray') {
      // Cedar plank tray holding amber smoked fish fillets
      drawIsoBox(ctx, P, -0.5, -0.35, 0, 1.0, 0.7, 0.14, '#b8834d', { grain: true, seed: o.seed });
      for (let i = 0; i < 3; i++) {
        const [fx, fy] = P(-0.28 + i * 0.27, 0, 0.18);
        const g = ctx.createLinearGradient(fx - 10, fy - 6, fx + 10, fy + 6);
        g.addColorStop(0, '#c87228');
        g.addColorStop(0.5, '#9d4d18');
        g.addColorStop(1, '#6f320d');
        ctx.fillStyle = g;
        ctx.strokeStyle = PALETTE.ink;
        ctx.lineWidth = 1.2;
        ctx.beginPath();
        ctx.ellipse(fx, fy, 11, 5.5, -0.45, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
        ctx.strokeStyle = rgba('#fff3d6', 0.45);
        ctx.beginPath();
        ctx.moveTo(fx - 5, fy - 2);
        ctx.lineTo(fx + 5, fy - 1);
        ctx.stroke();
      }
    } else if (kind === 'ice_block') {
      drawIsoBox(ctx, P, -0.36, -0.36, 0, 0.72, 0.72, 0.56, '#dff6f9', {
        leftColor: '#b3e3ec',
        rightColor: '#84cbd9',
        outline: '#356a78'
      });
      // Internal crystal facets
      ctx.strokeStyle = rgba('#ffffff', 0.75);
      ctx.lineWidth = 1.4;
      const p1 = P(-0.2, -0.1, 0.55), p2 = P(0.18, 0.2, 0.55);
      ctx.beginPath();
      ctx.moveTo(p1[0], p1[1]);
      ctx.lineTo(p2[0], p2[1]);
      ctx.stroke();
    } else if (kind === 'bait_bucket') {
      const [bx, by] = P(0, 0, 0);
      ctx.fillStyle = '#899ca3';
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.6;
      ctx.beginPath();
      ctx.moveTo(bx - 16, by - 36);
      ctx.lineTo(bx - 12, by);
      ctx.ellipse(bx, by, 12, 6, 0, Math.PI, 0, true);
      ctx.lineTo(bx + 16, by - 36);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
      ctx.fillStyle = '#336172';
      ctx.beginPath();
      ctx.ellipse(bx, by - 36, 16, 7.5, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      // Wire handle
      ctx.strokeStyle = '#4f5d63';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(bx, by - 36, 17, Math.PI * 1.05, Math.PI * 1.95);
      ctx.stroke();
    } else if (kind === 'net_bundle') {
      const [nx, ny] = P(0, 0, 0.05);
      const grad = ctx.createRadialGradient(nx - 6, ny - 14, 4, nx, ny - 4, 34);
      grad.addColorStop(0, '#6c9181');
      grad.addColorStop(1, '#3b574c');
      ctx.fillStyle = grad;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.8;
      ctx.beginPath();
      ctx.ellipse(nx, ny - 4, 30, 17, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      // Diamond net mesh
      ctx.save();
      ctx.beginPath();
      ctx.ellipse(nx, ny - 4, 28, 15, 0, 0, Math.PI * 2);
      ctx.clip();
      ctx.strokeStyle = rgba('#253932', 0.6);
      ctx.lineWidth = 1.2;
      for (let d = -36; d <= 36; d += 8) {
        ctx.beginPath();
        ctx.moveTo(nx + d, ny - 22);
        ctx.lineTo(nx + d + 20, ny + 14);
        ctx.moveTo(nx + d, ny - 22);
        ctx.lineTo(nx + d - 20, ny + 14);
        ctx.stroke();
      }
      ctx.restore();
      // Orange cork floats
      for (const [fx, fy] of [[-14, -8], [4, -12], [17, -3]]) {
        ctx.fillStyle = PALETTE.buoyOrange;
        ctx.strokeStyle = PALETTE.ink;
        ctx.lineWidth = 1.3;
        ctx.beginPath();
        ctx.ellipse(nx + fx, ny + fy, 6, 4.2, 0.2, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
      }
    } else if (kind === 'fuel_can') {
      drawIsoBox(ctx, P, -0.25, -0.35, 0, 0.5, 0.7, 0.76, PALETTE.crimson, {
        leftColor: shadeHex(PALETTE.crimson, -0.2),
        rightColor: shadeHex(PALETTE.crimson, -0.35)
      });
      // Brass cap & X-emboss
      const [cx, cy] = P(0.1, -0.15, 0.8);
      ctx.fillStyle = '#e7b949';
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.3;
      ctx.beginPath();
      ctx.ellipse(cx, cy, 4.5, 3, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      const [hx, hy] = P(-0.08, 0.15, 0.84);
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 3;
      ctx.beginPath();
      ctx.moveTo(hx - 6, hy + 2);
      ctx.lineTo(hx + 6, hy - 3);
      ctx.stroke();
    } else if (kind === 'barrel') {
      const [bx, by] = P(0, 0, 0);
      const bGrad = ctx.createLinearGradient(bx - 18, by, bx + 18, by);
      bGrad.addColorStop(0, '#c2925b');
      bGrad.addColorStop(0.55, '#9d7041');
      bGrad.addColorStop(1, '#6f4c29');
      ctx.fillStyle = bGrad;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.7;
      ctx.beginPath();
      ctx.moveTo(bx - 14, by - 42);
      ctx.quadraticCurveTo(bx - 21, by - 21, bx - 14, by);
      ctx.ellipse(bx, by, 14, 7, 0, Math.PI, 0, true);
      ctx.quadraticCurveTo(bx + 21, by - 21, bx + 14, by - 42);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
      // Iron hoops
      ctx.strokeStyle = '#364147';
      ctx.lineWidth = 3.2;
      for (const hy of [-10, -32]) {
        ctx.beginPath();
        ctx.ellipse(bx, by + hy, 16.5, 6.2, 0, 0, Math.PI);
        ctx.stroke();
      }
      ctx.fillStyle = '#8b6136';
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.ellipse(bx, by - 42, 14, 6.8, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    } else if (kind === 'buoy') {
      const [bx, by] = P(0, 0, 0);
      // Water ripple ring
      ctx.strokeStyle = 'rgba(255, 255, 255, 0.55)';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.ellipse(bx, by + 2, 24, 9, 0, 0, Math.PI * 2);
      ctx.stroke();
      // Buoy body
      const bGrad = ctx.createLinearGradient(bx - 14, by, bx + 14, by);
      bGrad.addColorStop(0, shadeHex(PALETTE.buoyOrange, 0.18));
      bGrad.addColorStop(0.6, PALETTE.buoyOrange);
      bGrad.addColorStop(1, shadeHex(PALETTE.buoyOrange, -0.3));
      ctx.fillStyle = bGrad;
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.7;
      ctx.beginPath();
      ctx.moveTo(bx - 14, by);
      ctx.quadraticCurveTo(bx - 12, by - 36, bx, by - 46);
      ctx.quadraticCurveTo(bx + 12, by - 36, bx + 14, by);
      ctx.ellipse(bx, by, 14, 6, 0, 0, Math.PI);
      ctx.fill();
      ctx.stroke();
      // White band
      ctx.fillStyle = '#f4f0e4';
      ctx.beginPath();
      ctx.ellipse(bx, by - 16, 12.2, 4.5, 0, 0, Math.PI);
      ctx.lineTo(bx - 11.2, by - 25);
      ctx.ellipse(bx, by - 25, 11.2, 4.1, 0, Math.PI, 0, true);
      ctx.closePath();
      ctx.fill();
      // Top iron ring
      ctx.strokeStyle = '#334046';
      ctx.lineWidth = 2.2;
      ctx.beginPath();
      ctx.arc(bx, by - 50, 4.2, 0, Math.PI * 2);
      ctx.stroke();
    }

    applyGrain(ctx, W, H, 0.28, o.seed);
    return canvas;
  }

  /* ==========================================================================
   * 7. Detailed Isometric Building Props, Lighthouse & Boat
   * ========================================================================== */

  const PROP_SPECS = {
    desk_office: { label: 'Harbor office desk', w: 192, h: 192, anchorX: 86, anchorY: 88, unit: 44 },
    cabinet: { label: 'Logbook & chart shelf', w: 128, h: 176, anchorX: 72, anchorY: 112, unit: 44 },
    plant_pot: { label: 'Terracotta fern pot', w: 96, h: 128, anchorX: 48, anchorY: 88, unit: 44 },
    cold_shelf: { label: 'Cold-store rack', w: 288, h: 248, anchorX: 48, anchorY: 102, unit: 42 },
    chiller_unit: { label: 'Ice chiller unit', w: 112, h: 144, anchorX: 56, anchorY: 82, unit: 44 },
    smoker_unit: { label: 'Brick & iron smoker', w: 160, h: 224, anchorX: 80, anchorY: 144, unit: 42 },
    prep_table: { label: 'Stainless prep table', w: 176, h: 168, anchorX: 64, anchorY: 72, unit: 44 },
    net_bench: { label: 'Net mending bench', w: 208, h: 184, anchorX: 86, anchorY: 78, unit: 44 },
    lighthouse: { label: 'Coastal lighthouse', w: 320, h: 380, anchorX: 160, anchorY: 236, unit: 34 },
    lamp_post: { label: 'Cast-iron lamp post', w: 128, h: 208, anchorX: 64, anchorY: 166, unit: 44 },
    bollard: { label: 'Mooring bollard', w: 88, h: 96, anchorX: 44, anchorY: 58, unit: 44 },
    boat_repaired: { label: 'Trawler · Second Wind', w: 380, h: 290, anchorX: 112, anchorY: 104, unit: 34 },
    boat_tarped: { label: 'Tarped boat (needs work)', w: 380, h: 290, anchorX: 112, anchorY: 104, unit: 34 }
  };

  function renderProp(id, opts) {
    const spec = PROP_SPECS[id] || PROP_SPECS.desk_office;
    const o = Object.assign({ night: false, active: false, weathering: 0.45, seed: 88 }, opts || {});
    const canvas = makeCanvas(spec.w, spec.h);
    const ctx = canvas.getContext('2d');
    const P = makeIsoProj(spec.anchorX, spec.anchorY, spec.unit);

    if (id === 'desk_office') {
      // Swivel chair behind/in front
      drawIsoBox(ctx, P, 0.72, 1.05, 0, 0.55, 0.55, 0.42, '#355663');
      drawIsoBox(ctx, P, 0.72, 1.48, 0.42, 0.55, 0.14, 0.52, '#2d4954');
      // Desk legs + oak top
      drawIsoBox(ctx, P, 0.08, 0.08, 0, 0.18, 0.85, 0.74, '#6e492e');
      drawIsoBox(ctx, P, 1.94, 0.08, 0, 0.18, 0.85, 0.74, '#6e492e');
      drawIsoBox(ctx, P, 1.45, 0.12, 0.08, 0.58, 0.82, 0.66, '#8f5d3a', { grain: true, seed: o.seed });
      drawIsoBox(ctx, P, 0, 0, 0.74, 2.2, 1.0, 0.1, '#bd8b56', { grain: true, seed: o.seed + 3 });
      // Tide monitor
      drawIsoBox(ctx, P, 0.65, 0.2, 0.84, 0.75, 0.14, 0.55, '#2b3a40');
      const scrPts = [P(0.7, 0.35, 0.9), P(1.34, 0.35, 0.9), P(1.34, 0.35, 1.32), P(0.7, 0.35, 1.32)];
      fillPoly(ctx, scrPts, '#77ced9', '#1e2c32', 1);
      // Open ledger & mug
      drawIsoBox(ctx, P, 0.14, 0.42, 0.84, 0.45, 0.38, 0.04, '#f7f2e3');
      drawIsoBox(ctx, P, 1.62, 0.52, 0.84, 0.16, 0.16, 0.18, '#e6dfd0');
      // Banker's lamp
      drawIsoBox(ctx, P, 1.75, 0.18, 0.84, 0.22, 0.22, 0.08, '#c89b3c');
      drawIsoBox(ctx, P, 1.82, 0.25, 0.92, 0.08, 0.08, 0.32, '#c89b3c');
      drawIsoBox(ctx, P, 1.68, 0.14, 1.24, 0.34, 0.28, 0.16, '#2f8459');
      if (o.night) {
        const [gx, gy] = P(1.85, 0.3, 1.2);
        const g = ctx.createRadialGradient(gx, gy, 3, gx, gy, 42);
        g.addColorStop(0, 'rgba(255, 224, 145, 0.55)');
        g.addColorStop(1, 'rgba(255, 224, 145, 0)');
        ctx.fillStyle = g;
        ctx.beginPath();
        ctx.arc(gx, gy, 42, 0, Math.PI * 2);
        ctx.fill();
      }
    } else if (id === 'cabinet') {
      drawIsoBox(ctx, P, 0, 0, 0, 0.54, 1.12, 1.9, '#855838', { grain: true, seed: o.seed });
      // Shelf cubbies + colorful logbook spines
      for (const sz of [0.55, 1.15]) {
        const shelf = [P(0.55, 0.08, sz), P(0.55, 1.04, sz), P(0.55, 1.04, sz + 0.42), P(0.55, 0.08, sz + 0.42)];
        fillPoly(ctx, shelf, '#4b321f', PALETTE.ink, 1);
        const colors = ['#c8463d', '#2f5d6b', '#efb42d', '#5c8468'];
        for (let b = 0; b < 4; b++) {
          drawIsoBox(ctx, P, 0.32, 0.14 + b * 0.21, sz + 0.02, 0.22, 0.16, 0.34, colors[b]);
        }
      }
      // Rolled nautical charts on top
      drawIsoBox(ctx, P, 0.1, 0.18, 1.9, 0.34, 0.72, 0.14, '#e6dcc5');
    } else if (id === 'plant_pot') {
      const [px, py] = P(0.28, 0.28, 0);
      ctx.fillStyle = '#b4623d';
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.6;
      ctx.beginPath();
      ctx.moveTo(px - 14, py - 24);
      ctx.lineTo(px - 10, py);
      ctx.ellipse(px, py, 10, 5, 0, Math.PI, 0, true);
      ctx.lineTo(px + 14, py - 24);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
      ctx.fillStyle = '#c8724b';
      ctx.beginPath();
      ctx.ellipse(px, py - 24, 15, 7, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      // Leaf fronds
      const leaves = [[-16, -34, -0.5], [16, -36, 0.5], [-8, -44, -0.2], [9, -42, 0.25], [0, -48, 0]];
      for (const [lx, ly, rot] of leaves) {
        ctx.save();
        ctx.translate(px + lx * 0.7, py + ly);
        ctx.rotate(rot);
        ctx.fillStyle = rot < 0 ? '#4f8545' : '#639b56';
        ctx.strokeStyle = PALETTE.ink;
        ctx.lineWidth = 1.3;
        ctx.beginPath();
        ctx.ellipse(0, 0, 7, 14, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
        ctx.restore();
      }
    } else if (id === 'cold_shelf') {
      // Walk-in galvanized cold rack
      for (const sx of [0.05, 1.8, 3.6, 5.25]) {
        drawIsoBox(ctx, P, sx, 0.05, 0, 0.1, 0.1, 1.75, '#7e9399');
        drawIsoBox(ctx, P, sx, 0.45, 0, 0.1, 0.1, 1.75, '#7e9399');
      }
      for (const sz of [0.22, 0.88, 1.56]) {
        drawIsoBox(ctx, P, 0.05, 0.05, sz, 5.3, 0.5, 0.08, '#b8cacf');
        if (sz < 1.5) {
          for (let tx = 0.25; tx < 4.9; tx += 1.05) {
            drawIsoBox(ctx, P, tx, 0.1, sz + 0.08, 0.85, 0.4, 0.24, tx % 2 < 1 ? '#d8ecef' : '#96b4bd');
          }
        }
      }
    } else if (id === 'chiller_unit') {
      drawIsoBox(ctx, P, 0, 0, 0, 0.82, 0.82, 1.35, '#e8f1f2', {
        leftColor: '#cde0e3',
        rightColor: '#aec7cc'
      });
      // Intake vents & temperature dial
      const vent = [P(0.12, 0.83, 0.25), P(0.7, 0.83, 0.25), P(0.7, 0.83, 0.82), P(0.12, 0.83, 0.82)];
      fillPoly(ctx, vent, '#49636b', PALETTE.ink, 1.1);
      const [dx, dy] = P(0.42, 0.83, 1.08);
      ctx.fillStyle = '#33b583';
      ctx.beginPath();
      ctx.arc(dx, dy, 4.5, 0, Math.PI * 2);
      ctx.fill();
    } else if (id === 'smoker_unit') {
      // Brick masonry hearth base + cast-iron smoker cabinet + chimney
      drawIsoBox(ctx, P, 0, 0, 0, 1.4, 1.4, 0.42, '#9f4e3c', {
        leftColor: '#874031',
        rightColor: '#6d3226'
      });
      drawIsoBox(ctx, P, 0.06, 0.06, 0.42, 1.28, 1.28, 1.32, '#434b50', {
        leftColor: '#363d42',
        rightColor: '#292f33'
      });
      // Riveted iron door + brass thermometer + warm ember vent
      const door = [P(0.24, 1.35, 0.56), P(1.14, 1.35, 0.56), P(1.14, 1.35, 1.56), P(0.24, 1.35, 1.56)];
      fillPoly(ctx, door, '#535c62', PALETTE.ink, 1.5);
      const ember = [P(0.42, 1.36, 0.64), P(0.96, 1.36, 0.64), P(0.96, 1.36, 0.8), P(0.42, 1.36, 0.8)];
      fillPoly(ctx, ember, o.active ? '#f9952d' : '#2a2d30', PALETTE.ink, 1.1);
      const [tx, ty] = P(0.7, 1.36, 1.32);
      ctx.fillStyle = '#f2e8cf';
      ctx.strokeStyle = '#b98d3c';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(tx, ty, 5.5, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      // Flue pipe chimney
      drawIsoBox(ctx, P, 0.5, 0.5, 1.74, 0.42, 0.42, 1.12, '#343b3f');
      drawIsoBox(ctx, P, 0.42, 0.42, 2.86, 0.58, 0.58, 0.1, '#262b2e');
    } else if (id === 'prep_table') {
      for (const [lx, ly] of [[0.08, 0.08], [2.2, 0.08], [0.08, 0.82], [2.2, 0.82]]) {
        drawIsoBox(ctx, P, lx, ly, 0, 0.12, 0.12, 0.78, '#8fa4ab');
      }
      drawIsoBox(ctx, P, 0.08, 0.08, 0.25, 2.24, 0.86, 0.07, '#b5c5ca');
      drawIsoBox(ctx, P, 0, 0, 0.78, 2.4, 1.0, 0.1, '#dbe6e8');
      // Butcher board + filleting knife + cloth
      drawIsoBox(ctx, P, 0.26, 0.18, 0.88, 0.78, 0.55, 0.06, '#d4a76e', { grain: true, seed: o.seed });
      drawIsoBox(ctx, P, 1.24, 0.34, 0.88, 0.32, 0.26, 0.04, '#f3efe2');
    } else if (id === 'net_bench') {
      for (const [lx, ly] of [[0.1, 0.1], [1.6, 0.1], [0.1, 1.1], [1.6, 1.1]]) {
        drawIsoBox(ctx, P, lx, ly, 0, 0.14, 0.14, 0.74, '#6e4c2e');
      }
      drawIsoBox(ctx, P, 0, 0, 0.74, 1.85, 1.35, 0.1, '#b58654', { grain: true, seed: o.seed });
      // Draped woven green net & orange cork floats
      const [nx, ny] = P(0.9, 0.65, 0.9);
      ctx.fillStyle = '#4e7566';
      ctx.strokeStyle = PALETTE.ink;
      ctx.lineWidth = 1.6;
      ctx.beginPath();
      ctx.ellipse(nx, ny, 24, 13, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      for (const [fx, fy] of [[-12, -3], [2, -6], [13, 2]]) {
        ctx.fillStyle = PALETTE.buoyOrange;
        ctx.beginPath();
        ctx.arc(nx + fx, ny + fy, 4.2, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
      }
    } else if (id === 'lighthouse') {
      // Waterline seafoam halo under rock base
      const [fx, fy] = P(0, 0, -1.02);
      ctx.strokeStyle = 'rgba(255, 255, 255, 0.58)';
      ctx.lineWidth = 3.2;
      ctx.beginPath();
      ctx.ellipse(fx, fy + 2, 138, 68, 0, 0, Math.PI * 2);
      ctx.stroke();

      // Rocky coastal islet slab + white/crimson masonry tower + lantern cupola
      drawIsoBox(ctx, P, -2.0, -2.0, -1.1, 4.0, 4.0, 1.1, '#989182', {
        leftColor: '#767064',
        rightColor: '#615c51',
        grain: true,
        seed: o.seed
      });
      // Front waterline foam edge along base
      ctx.strokeStyle = 'rgba(255, 255, 255, 0.65)';
      ctx.lineWidth = 3;
      const frontFoam = [P(-2.05, 2.05, -0.95), P(2.05, 2.05, -0.95), P(2.05, -2.05, -0.95)];
      ctx.beginPath();
      ctx.moveTo(frontFoam[0][0], frontFoam[0][1]);
      ctx.lineTo(frontFoam[1][0], frontFoam[1][1]);
      ctx.lineTo(frontFoam[2][0], frontFoam[2][1]);
      ctx.stroke();

      // Tower base, red band, upper whitewashed tower
      drawIsoBox(ctx, P, -0.68, -0.68, 0, 1.36, 1.36, 1.8, '#f1ece0', { leftColor: '#dcd6c6', rightColor: '#c3bdb0' });
      drawIsoBox(ctx, P, -0.64, -0.64, 1.8, 1.28, 1.28, 0.85, PALETTE.crimson, { leftColor: shadeHex(PALETTE.crimson, -0.16), rightColor: shadeHex(PALETTE.crimson, -0.3) });
      drawIsoBox(ctx, P, -0.58, -0.58, 2.65, 1.16, 1.16, 1.35, '#f1ece0', { leftColor: '#dcd6c6', rightColor: '#c3bdb0' });
      // Gallery deck & dark railing
      drawIsoBox(ctx, P, -0.82, -0.82, 4.0, 1.64, 1.64, 0.22, '#2d3a40');
      // Lantern glass + warm beacon + pointed copper cap
      drawIsoBox(ctx, P, -0.45, -0.45, 4.22, 0.9, 0.9, 0.78, o.night ? '#ffe9a0' : '#bde3ec', {
        leftColor: o.night ? '#ffd56a' : '#96cbd8',
        rightColor: o.night ? '#f4ba45' : '#79b2c1'
      });
      drawIsoBox(ctx, P, -0.56, -0.56, 5.0, 1.12, 1.12, 0.25, '#2b363b');
      const [bx, by] = P(0, 0, 4.6);
      const glow = ctx.createRadialGradient(bx, by, 4, bx, by, o.night ? 72 : 34);
      glow.addColorStop(0, o.night ? 'rgba(255, 232, 148, 0.75)' : 'rgba(255, 240, 190, 0.38)');
      glow.addColorStop(1, 'rgba(255, 232, 148, 0)');
      ctx.fillStyle = glow;
      ctx.beginPath();
      ctx.arc(bx, by, o.night ? 72 : 34, 0, Math.PI * 2);
      ctx.fill();
    } else if (id === 'lamp_post') {
      drawIsoBox(ctx, P, -0.14, -0.14, 0, 0.28, 0.28, 0.28, '#2d383e');
      drawIsoBox(ctx, P, -0.07, -0.07, 0.28, 0.14, 0.14, 1.95, '#2f3b41');
      drawIsoBox(ctx, P, -0.24, -0.24, 2.23, 0.48, 0.48, 0.42, o.night ? '#ffe99d' : '#cfe7ec');
      drawIsoBox(ctx, P, -0.28, -0.28, 2.65, 0.56, 0.56, 0.12, '#222b2f');
      const [lx, ly] = P(0, 0, 2.44);
      const g = ctx.createRadialGradient(lx, ly, 3, lx, ly, o.night ? 46 : 20);
      g.addColorStop(0, o.night ? 'rgba(255, 224, 130, 0.65)' : 'rgba(255, 240, 195, 0.28)');
      g.addColorStop(1, 'rgba(255, 224, 130, 0)');
      ctx.fillStyle = g;
      ctx.beginPath();
      ctx.arc(lx, ly, o.night ? 46 : 20, 0, Math.PI * 2);
      ctx.fill();
    } else if (id === 'bollard') {
      drawIsoBox(ctx, P, -0.2, -0.2, 0, 0.4, 0.4, 0.14, '#364147');
      drawIsoBox(ctx, P, -0.14, -0.14, 0.14, 0.28, 0.28, 0.38, '#2b353b');
      drawIsoBox(ctx, P, -0.18, -0.18, 0.52, 0.36, 0.36, 0.1, '#3a464d');
      // Coiled hemp rope around base
      const [rx, ry] = P(0, 0, 0.22);
      ctx.strokeStyle = '#c5a26d';
      ctx.lineWidth = 3.2;
      ctx.beginPath();
      ctx.ellipse(rx, ry, 11, 5.5, 0, 0, Math.PI * 2);
      ctx.stroke();
    } else if (id === 'boat_repaired' || id === 'boat_tarped') {
      const tarped = id === 'boat_tarped';
      const zb = -0.45, zd = 0.25;
      // Water wake shadow
      const [wx, wy] = P(3.4, 1.0, zb - 0.05);
      ctx.fillStyle = 'rgba(10, 32, 42, 0.22)';
      ctx.beginPath();
      ctx.ellipse(wx, wy, 138, 30, -0.2, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = 'rgba(255, 255, 255, 0.48)';
      ctx.lineWidth = 2.4;
      ctx.beginPath();
      ctx.ellipse(wx, wy + 2, 146, 33, -0.2, 0.2, Math.PI - 0.2);
      ctx.stroke();

      // Hull outer white planking + pointed bow at x=6.8, y=1.0
      const sideHull = [P(0, 2.0, zd), P(5.2, 2.0, zd), P(5.0, 1.9, zb), P(0.25, 1.85, zb)];
      const bowHull = [P(5.2, 2.0, zd), P(6.8, 1.0, zd + 0.12), P(6.4, 1.0, zb), P(5.0, 1.9, zb)];
      fillPoly(ctx, sideHull, tarped ? '#cdd2cc' : '#f1ece0', PALETTE.ink, 1.8);
      fillPoly(ctx, bowHull, tarped ? '#b8beb8' : '#dbd5c7', PALETTE.ink, 1.8);

      // Lapstrake plank lines + teal sheer stripe + copper waterline
      const tealBand = [P(0.05, 2.0, zd - 0.06), P(5.18, 2.0, zd - 0.06), P(5.12, 1.97, zd - 0.24), P(0.1, 1.96, zd - 0.24)];
      const bowBand = [P(5.18, 2.0, zd - 0.06), P(6.74, 1.0, zd + 0.05), P(6.62, 1.0, zd - 0.13), P(5.12, 1.97, zd - 0.24)];
      fillPoly(ctx, tealBand, '#2e5d6b', PALETTE.ink, 1.1);
      fillPoly(ctx, bowBand, '#244b57', PALETTE.ink, 1.1);

      const copperSide = [P(0.22, 1.89, zb + 0.16), P(5.04, 1.92, zb + 0.16), P(5.0, 1.9, zb), P(0.25, 1.85, zb)];
      fillPoly(ctx, copperSide, PALETTE.copper, PALETTE.ink, 1);

      // Rubber tire fenders along port rail (fore & aft of hull lettering)
      for (const fx of [0.7, 4.3, 5.0]) {
        const [tx, ty] = P(fx, 2.02, zd - 0.16);
        ctx.fillStyle = '#252c30';
        ctx.strokeStyle = PALETTE.ink;
        ctx.lineWidth = 1.2;
        ctx.beginPath();
        ctx.ellipse(tx, ty, 5.5, 7, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
      }

      // Planked oak working deck
      const deckPts = [P(0, 0, zd), P(5.2, 0, zd), P(6.8, 1.0, zd + 0.12), P(5.2, 2.0, zd), P(0, 2.0, zd)];
      fillPoly(ctx, deckPts, '#bd8e58', PALETTE.ink, 1.8);
      ctx.save();
      polyPath(ctx, deckPts);
      ctx.clip();
      ctx.strokeStyle = rgba('#78532e', 0.45);
      ctx.lineWidth = 1.1;
      for (let py = 0.25; py < 2.0; py += 0.28) {
        const a = P(0, py, zd), b = P(6.8, py, zd + 0.1);
        ctx.beginPath();
        ctx.moveTo(a[0], a[1]);
        ctx.lineTo(b[0], b[1]);
        ctx.stroke();
      }
      ctx.restore();

      // Painted name "SECOND WIND" on port hull
      const [nx, ny] = P(2.45, 2.01, zd - 0.42);
      ctx.save();
      ctx.translate(nx, ny);
      ctx.transform(0.866, 0.5, 0, 1, 0, 0);
      ctx.fillStyle = '#244b57';
      ctx.font = '800 9.5px "Nunito Sans", system-ui, sans-serif';
      ctx.textAlign = 'center';
      ctx.fillText('SECOND WIND', 0, 0);
      ctx.restore();

      if (tarped) {
        // Draped grey-sage canvas tarp covering cabin & foredeck cleanly
        const tarpPts = [P(0.05, 0.05, zd + 0.06), P(5.2, 0.05, zd + 0.06), P(6.65, 1.0, zd + 0.14), P(5.2, 1.95, zd + 0.06), P(0.05, 1.95, zd + 0.06)];
        fillPoly(ctx, tarpPts, '#8e9891', PALETTE.ink, 1.6);
        drawIsoBox(ctx, P, 0.45, 0.3, zd + 0.05, 1.85, 1.4, 1.15, '#959f98', {
          leftColor: '#7f8982',
          rightColor: '#6a746d'
        });
        // Draped skirt corners & rope tie-downs
        ctx.strokeStyle = '#5f4932';
        ctx.lineWidth = 1.6;
        for (const px of [1.2, 2.9, 4.5]) {
          const a = P(px, 0.08, zd + 0.12), b = P(px + 0.15, 1.98, zd - 0.12);
          ctx.beginPath();
          ctx.moveTo(a[0], a[1]);
          ctx.lineTo(b[0], b[1]);
          ctx.stroke();
        }
        const patch = [P(3.3, 0.6, zd + 0.1), P(4.1, 0.6, zd + 0.1), P(4.1, 1.25, zd + 0.1), P(3.3, 1.25, zd + 0.1)];
        fillPoly(ctx, patch, '#a99e85', PALETTE.ink, 1.1);
      } else {
        // Fish hold hatch + wheelhouse cabin + orange lifebuoy + mast & boom
        drawIsoBox(ctx, P, 3.05, 0.48, zd, 1.25, 1.04, 0.16, '#87603b');
        drawIsoBox(ctx, P, 0.48, 0.34, zd, 1.82, 1.32, 1.18, '#f5f0e5', {
          leftColor: '#e2dcd0',
          rightColor: '#cbc4b7'
        });
        drawIsoBox(ctx, P, 0.4, 0.28, zd + 1.18, 1.96, 1.44, 0.14, '#2e5d6b');
        // Recessed sky-blue wheelhouse windows
        const fw = [P(2.31, 0.55, zd + 0.55), P(2.31, 1.45, zd + 0.55), P(2.31, 1.45, zd + 1.0), P(2.31, 0.55, zd + 1.0)];
        const sw = [P(0.85, 1.67, zd + 0.58), P(1.85, 1.67, zd + 0.58), P(1.85, 1.67, zd + 1.0), P(0.85, 1.67, zd + 1.0)];
        fillPoly(ctx, fw, o.night ? '#ffd984' : '#9ed9e8', '#2b4754', 1.4);
        fillPoly(ctx, sw, o.night ? '#ffd984' : '#9ed9e8', '#2b4754', 1.4);
        // Orange lifebuoy on cabin side
        const [lx, ly] = P(1.35, 1.69, zd + 0.35);
        ctx.strokeStyle = PALETTE.buoyOrange;
        ctx.lineWidth = 3.5;
        ctx.beginPath();
        ctx.ellipse(lx, ly, 5.5, 6.5, 0, 0, Math.PI * 2);
        ctx.stroke();
        // Radar + lantern on cabin roof
        drawIsoBox(ctx, P, 1.25, 0.85, zd + 1.32, 0.4, 0.3, 0.22, '#dce4e6');
        // Timber mast & boom rigging
        const [m0x, m0y] = P(4.4, 1.0, zd);
        const [m1x, m1y] = P(4.4, 1.0, 2.48);
        const [b0x, b0y] = P(4.4, 1.0, 2.3);
        const [b1x, b1y] = P(6.35, 1.0, 0.52);
        ctx.strokeStyle = '#5f4329';
        ctx.lineWidth = 3.6;
        ctx.beginPath();
        ctx.moveTo(m0x, m0y);
        ctx.lineTo(m1x, m1y);
        ctx.stroke();
        ctx.strokeStyle = '#473322';
        ctx.lineWidth = 1.6;
        ctx.beginPath();
        ctx.moveTo(b0x, b0y);
        ctx.lineTo(b1x, b1y);
        ctx.stroke();
        // Mast beacon light
        ctx.fillStyle = o.night ? '#ffe588' : '#fff7d4';
        ctx.beginPath();
        ctx.arc(m1x, m1y, 3.2, 0, Math.PI * 2);
        ctx.fill();
      }
    }

    applyGrain(ctx, spec.w, spec.h, 0.22, o.seed);
    return canvas;
  }

  /* ==========================================================================
   * 8. Catalog, Sheet Packing & Contact Sheet Showcase
   * ========================================================================== */

  const CATALOG = {
    characters: Object.keys(CHARACTER_PRESETS).map((id) => ({
      id,
      category: 'characters',
      label: CHARACTER_PRESETS[id].label,
      w: 160,
      h: 220,
      anchor: { x: 80, y: 204 },
      render: (opts) => renderCharacter(Object.assign({ preset: id }, opts))
    })),
    goods: [
      { id: 'crate_A', category: 'goods', label: 'Crate · Grade A', w: 128, h: 128, anchor: { x: 64, y: 102 }, render: (opts) => renderGood('crate', Object.assign({ grade: 0, species: 'mackerel' }, opts)) },
      { id: 'crate_B', category: 'goods', label: 'Crate · Grade B', w: 128, h: 128, anchor: { x: 64, y: 102 }, render: (opts) => renderGood('crate', Object.assign({ grade: 1, species: 'bream' }, opts)) },
      { id: 'crate_C', category: 'goods', label: 'Crate · Grade C', w: 128, h: 128, anchor: { x: 64, y: 102 }, render: (opts) => renderGood('crate', Object.assign({ grade: 2, species: 'cod' }, opts)) },
      { id: 'crate_D', category: 'goods', label: 'Crate · Grade D', w: 128, h: 128, anchor: { x: 64, y: 102 }, render: (opts) => renderGood('crate', Object.assign({ grade: 3, species: 'sardine' }, opts)) },
      ...GOOD_SPECS.filter((g) => g.id !== 'crate').map((g) => ({
        id: g.id,
        category: 'goods',
        label: g.label,
        w: 128,
        h: 128,
        anchor: { x: 64, y: 102 },
        render: (opts) => renderGood(g.id, opts)
      }))
    ],
    fish: Object.keys(FISH_SPECS).map((id) => ({
      id,
      category: 'fish',
      label: FISH_SPECS[id].label,
      w: 160,
      h: 96,
      anchor: { x: 80, y: 48 },
      render: (opts) => renderFish(id, opts)
    })),
    textures: TEXTURE_SPECS.map((t) => ({
      id: t.id,
      category: 'textures',
      label: t.label,
      w: 256,
      h: 256,
      anchor: { x: 0, y: 0 },
      tileable: true,
      render: (opts) => renderTexture(t.id, opts)
    })),
    props: Object.keys(PROP_SPECS).map((id) => ({
      id,
      category: 'props',
      label: PROP_SPECS[id].label,
      w: PROP_SPECS[id].w,
      h: PROP_SPECS[id].h,
      anchor: { x: PROP_SPECS[id].anchorX, y: PROP_SPECS[id].anchorY },
      render: (opts) => renderProp(id, opts)
    }))
  };

  function packSheet(items, opts) {
    const o = Object.assign({ maxWidth: 1024, padding: 8 }, opts || {});
    const pad = o.padding;
    let curX = pad;
    let curY = pad;
    let rowH = 0;
    let usedW = 0;
    const placed = [];

    for (const item of items) {
      const cw = item.canvas.width;
      const ch = item.canvas.height;
      if (curX + cw + pad > o.maxWidth && curX > pad) {
        curX = pad;
        curY += rowH + pad;
        rowH = 0;
      }
      placed.push({
        id: item.id,
        canvas: item.canvas,
        frame: { x: curX, y: curY, w: cw, h: ch },
        anchor: item.anchor || { x: Math.round(cw / 2), y: Math.round(ch / 2) }
      });
      usedW = Math.max(usedW, curX + cw + pad);
      curX += cw + pad;
      rowH = Math.max(rowH, ch);
    }

    const totalH = curY + rowH + pad;
    const sheet = makeCanvas(Math.max(64, usedW), Math.max(64, totalH));
    const ctx = sheet.getContext('2d');
    const frames = {};
    for (const p of placed) {
      ctx.drawImage(p.canvas, p.frame.x, p.frame.y);
      frames[p.id] = { frame: p.frame, anchor: p.anchor };
    }
    return { canvas: sheet, frames };
  }

  function renderContactSheet() {
    const W = 1360;
    const H = 1340;
    const canvas = makeCanvas(W, H);
    const ctx = canvas.getContext('2d');

    ctx.fillStyle = '#e7eff2';
    ctx.fillRect(0, 0, W, H);
    ctx.fillStyle = '#122630';
    ctx.font = '800 28px "Nunito Sans", system-ui, sans-serif';
    ctx.fillText('Harbor Hook · Procedural Textured Asset Contact Sheet', 28, 44);
    ctx.fillStyle = '#4c6570';
    ctx.font = '600 14px "Nunito Sans", system-ui, sans-serif';
    ctx.fillText('All sprites & tileable textures generated via assets/harbor-assets.js', 28, 68);

    const drawSection = (title, yStart, cols, cellW, cellH, entries, bgFill) => {
      ctx.fillStyle = '#122630';
      ctx.font = '800 16px "Nunito Sans", system-ui, sans-serif';
      ctx.fillText(title, 28, yStart);
      entries.forEach((entry, idx) => {
        const col = idx % cols;
        const row = Math.floor(idx / cols);
        const cx = 28 + col * (cellW + 10);
        const cy = yStart + 12 + row * (cellH + 10);
        ctx.fillStyle = entry.bg || bgFill || '#183442';
        ctx.strokeStyle = '#b9cbd3';
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.roundRect(cx, cy, cellW, cellH, 8);
        ctx.fill();
        ctx.stroke();

        const spr = entry.canvas;
        const scale = Math.min((cellW - 14) / spr.width, (cellH - 30) / spr.height, 1);
        const dw = spr.width * scale;
        const dh = spr.height * scale;
        ctx.drawImage(spr, cx + (cellW - dw) / 2, cy + 6 + (cellH - 28 - dh) / 2, dw, dh);

        ctx.fillStyle = (entry.bg || bgFill) === '#ffffff' ? '#122630' : '#eef5f7';
        ctx.font = '600 11px "Nunito Sans", system-ui, sans-serif';
        ctx.textAlign = 'center';
        ctx.fillText(entry.label, cx + cellW / 2, cy + cellH - 8);
        ctx.textAlign = 'start';
      });
    };

    const chars = CATALOG.characters.map((c) => ({ label: c.label.split(' · ')[0], canvas: c.render() }));
    drawSection('Characters (160×220)', 100, 7, 178, 190, chars, '#183442');

    const goods = CATALOG.goods.map((g) => ({ label: g.label, canvas: g.render() }));
    drawSection('Goods & Graded Crates (128×128)', 334, 6, 208, 128, goods, '#183442');

    const fish = CATALOG.fish.map((f) => ({ label: f.label, canvas: f.render() }));
    drawSection('Fish & Hazards (160×96)', 636, 7, 178, 108, fish, '#144459');

    const tex = CATALOG.textures.map((t) => ({ label: t.label, canvas: t.render({ size: 128 }), bg: t.id === 'water_caustics' ? '#144459' : undefined }));
    drawSection('Seamless Tileable Textures (256×256)', 790, 6, 208, 114, tex, '#ffffff');

    const props = CATALOG.props.slice(0, 12).map((p) => ({ label: p.label, canvas: p.render() }));
    drawSection('Isometric Props, Lighthouse & Trawler', 1064, 6, 208, 118, props, '#183442');

    return canvas;
  }

  return {
    PALETTE,
    CHARACTER_PRESETS,
    FISH_SPECS,
    GOOD_SPECS,
    TEXTURE_SPECS,
    PROP_SPECS,
    CATALOG,
    mulberry32,
    hexToRgb,
    shadeHex,
    mixHex,
    rgba,
    periodicNoise,
    periodicFbm,
    periodicWorley,
    renderTexture,
    renderCharacter,
    renderPortrait,
    renderFish,
    renderGood,
    renderProp,
    packSheet,
    renderContactSheet
  };
});
