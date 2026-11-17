// Point-cloud island renderer: terrain and props are sampled into points, then
// drawn through a z-buffer at low resolution with palette ramps, Bayer dither
// and depth outlines. One island = one spec object + a baked height map.

export const ZS = 1.2;
const P = 0.62, PITCH_MIN = 0.4, PITCH_MAX = 1.05;
const LIGHT = norm3(-0.55, 0.75, 0.4);
const OUTLINE_T = 14;
const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map((v) => (v + 0.5) / 16);
const EMPTY = 65535, SPRITE_PX = 65534, XRAY = 65533, RESERVED = 65532, MAX_MATERIALS = 255;
// Palette index offset for points outside the focused region; pix holds material * 4 + shade, plus this.
const GREY = 1024, NO_REGION = 255;
const CHUNK = 64;
const DEFAULT_WATER = { outline: "#241931", shades: ["#2a5f93", "#3577b0", "#4f93cb", "#86bfe6"], foam: "#eef5f2" };
const FACING = ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"];
const SPRITE_ROW = {
  south: [0, false], southwest: [1, false], west: [2, false], northwest: [3, false], north: [4, false],
  east: [2, true], southeast: [1, true], northeast: [3, true],
};
const SPRITE_W = 32, SPRITE_H = 48, SHEET_W = SPRITE_W * 5;
const WALK_SPEED = 170, BLOCK_HEIGHT = 26;

export function hex(h) { return [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)]; }
function rgba(c) { return (255 << 24) | (c[2] << 16) | (c[1] << 8) | c[0]; }
export function norm3(x, y, z) { const l = Math.hypot(x, y, z) || 1; return [x / l, y / l, z / l]; }
function shadeLit(dot, extra) {
  const s = 0.18 + 0.8 * (dot > 0 ? dot : 0) + extra;
  return s < 0 ? 0 : s > 1 ? 1 : s;
}
function shadeOf(n, extra = 0) { return shadeLit(n[0] * LIGHT[0] + n[1] * LIGHT[1] + n[2] * LIGHT[2], extra); }
const SIN_LUT = Float32Array.from({ length: 1024 }, (_, i) => Math.sin((i / 1024) * Math.PI * 2));
function fsin(a) { return SIN_LUT[((a * (1024 / (Math.PI * 2))) | 0) & 1023]; }
function hash(x, y) { let h = Math.imul(x | 0, 374761393) ^ Math.imul(y | 0, 668265263); h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; }
export function noise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = hash(xi, yi), b = hash(xi + 1, yi), c = hash(xi, yi + 1), d = hash(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
// Icicle profile along u: 0 to 1, one pointed tooth every 7 units with a random length.
function tooth(u) {
  const c = Math.floor(u / 7), s = u / 7 - c;
  return (1 - Math.abs(2 * s - 1)) ** 2 * (0.3 + 0.7 * hash(c, 17));
}

// A material is either four hex shades (dark to light) or one hex that gets expanded.
function makeRamp(v) {
  if (Array.isArray(v)) return v.map(hex);
  const c = hex(v);
  return [0.58, 0.78, 1, 1.2].map((f) => c.map((x) => Math.round(f <= 1 ? x * f : x + (255 - x) * (f - 1) * 1.1)));
}

function loadImage(src) {
  return new Promise((res, rej) => { const im = new Image(); im.onload = () => res(im); im.onerror = rej; im.src = src; });
}
function pixels(im) {
  const cv = document.createElement("canvas"); cv.width = im.width; cv.height = im.height;
  const cx = cv.getContext("2d"); cx.drawImage(im, 0, 0);
  return cx.getImageData(0, 0, im.width, im.height);
}

// Height-field features: return a height above the baked ground at art pixel (u, v), or 0.
export const TERRAIN = {
  peak(f, u, v) {
    const x = (u - f.u) / f.rx, z = (v - f.v) / f.rz;
    let d;
    if (f.sides) {
      const n = f.sides, r0 = ((f.rot ?? 0) * Math.PI) / 180;
      d = 0;
      for (let k = 0; k < n; k++) {
        const a = r0 + (k * 2 * Math.PI) / n, q = x * Math.cos(a) + z * Math.sin(a);
        if (q > d) d = q;
      }
      d /= Math.cos(Math.PI / n);
    } else d = Math.hypot(x, z);
    if (d >= 1) return 0;
    const rug = 1 + (f.rough ?? 0.12) * (noise(u * 0.04, v * 0.04) - 0.5) + 0.05 * (noise(u * 0.13, v * 0.13) - 0.5);
    return f.h * (1 - Math.pow(d, f.sharp ?? 1.7)) * rug;
  },
  rock(f, u, v) {
    const d = Math.pow(Math.pow(Math.abs(u - f.u) / f.rx, 4) + Math.pow(Math.abs(v - f.v) / f.rz, 4), 0.25);
    if (d >= 1) return 0;
    return f.h * Math.sqrt(1 - d * d * d) * (1 + 0.08 * (noise(u * 0.1, v * 0.1) - 0.5));
  },
  plateau(f, u, v) {
    const d = Math.pow(Math.pow(Math.abs(u - f.u) / f.rx, f.power ?? 6) + Math.pow(Math.abs(v - f.v) / f.rz, f.power ?? 6), 1 / (f.power ?? 6));
    return d < 1 ? f.h : 0;
  },
};

// Point builders. Each receives the feature spec (art pixel u, v; sizes in world units) and a context B.
export const BUILDERS = {
  palm(f, B) {
    const mt = B.mat(f.trunk ?? "trunk"), ml = B.mat(f.leaf ?? "leaf"), mn = B.mat(f.nut ?? "nut");
    const bz = f.v * ZS, by = B.baseY(f) - 2, du = f.du ?? 0, h = f.h;
    const crown = [f.u + du, by + h, bz - 6];
    const ctrl = [f.u - du * 0.15, by + h * 0.55, bz];
    const bez = (t) => {
      const a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t;
      return [a * f.u + b * ctrl[0] + c * crown[0], a * by + b * ctrl[1] + c * crown[1], a * bz + b * ctrl[2] + c * crown[2]];
    };
    for (let t = 0; t <= 1; t += 1 / (h / 1.4)) {
      const c = bez(t), r = 10 - t * 4;
      const ring = Math.sin((t * h) / 4.2) > 0.75 ? -0.2 : 0;
      const steps = Math.ceil((2 * Math.PI * r) / 1.6);
      for (let s = 0; s < steps; s++) {
        const a = (s / steps) * Math.PI * 2, n = [Math.cos(a), 0, Math.sin(a)];
        B.add(c[0] + n[0] * r, c[1], c[2] + n[2] * r, mt, shadeOf(n, ring));
      }
    }
    const fronds = f.fronds ?? 8, len = f.len ?? 110, phase = f.phase ?? 0;
    B.solid = false;
    for (let q = 0; q < fronds; q++) {
      const ang = phase + (q / fronds) * Math.PI * 2 + (B.rnd() - 0.5) * 0.3;
      const dir = [Math.cos(ang), 0, Math.sin(ang)], side = [-dir[2], 0, dir[0]];
      const L = len * (0.85 + B.rnd() * 0.3), lift = 18 + B.rnd() * 14;
      const path = (t) => [crown[0] + dir[0] * t * L, crown[1] + lift * Math.sin(Math.PI * t * 0.7) - 55 * t * t, crown[2] + dir[2] * t * L];
      for (let t = 0.02; t <= 1; t += 1.3 / L) {
        const c = path(t), c2 = path(Math.min(1, t + 0.01));
        const tan = norm3(c2[0] - c[0], c2[1] - c[1], c2[2] - c[2]);
        const n = norm3(tan[1] * side[2] - tan[2] * side[1], tan[2] * side[0] - tan[0] * side[2], tan[0] * side[1] - tan[1] * side[0]);
        const up = n[1] < 0 ? [-n[0], -n[1], -n[2]] : n;
        const w = 24 * Math.sin(Math.PI * Math.min(1, t * 1.15)) * (0.55 + 0.45 * Math.abs(Math.sin(t * 26)));
        for (let s = -w; s <= w; s += 1.4) {
          const rib = Math.abs(s) < 1.5 ? -0.25 : 0;
          B.add(c[0] + side[0] * s, c[1] - Math.abs(s) * 0.45, c[2] + side[2] * s, ml, shadeOf(up, rib - (Math.abs(s) / 24) * 0.1));
        }
      }
    }
    for (let q = 0; q < 3; q++) {
      const a = phase + q * 2.1;
      B.sphere([crown[0] + Math.cos(a) * 9, crown[1] - 10, crown[2] + Math.sin(a) * 9], 8.5, mn);
    }
  },

  umbrella(f, B) {
    const [ma, mb] = (f.mats ?? ["pink", "white"]).map(B.mat), pole = B.mat(f.pole ?? "white");
    const z = f.v * ZS, y0 = B.baseY(f), h = f.h ?? 52, r = f.r ?? 32;
    for (let y = 0; y < h; y += 1.2) B.add(f.u, y0 + y, z, pole, 0.5);
    B.solid = false;
    for (let rr = 0; rr <= r; rr += 1.2) {
      const steps = Math.max(6, Math.ceil((2 * Math.PI * rr) / 1.4));
      for (let s = 0; s < steps; s++) {
        const a = (s / steps) * Math.PI * 2, n = norm3(Math.cos(a) * 0.4, 1, Math.sin(a) * 0.4);
        B.add(f.u + Math.cos(a) * rr, y0 + h - rr * 0.42, z + Math.sin(a) * rr, Math.floor((a / (Math.PI * 2)) * 8) % 2 ? mb : ma, shadeOf(n));
      }
    }
  },

  lounger(f, B) {
    const [ma, mb] = (f.mats ?? ["pink", "white"]).map(B.mat);
    const cz = f.v * ZS, cy = B.baseY(f);
    for (let a = -14; a <= 14; a += 1.2) for (let b = 0; b <= 30; b += 1.2) {
      const back = b > 20;
      B.add(f.u + a, cy + (back ? 8 + (b - 20) * 1.1 : 8), cz + (back ? -20 - (b - 20) * 0.4 : -b), Math.floor(b / 4) % 2 ? mb : ma, back ? 0.55 : 0.8);
    }
  },

  // Vertical solid of revolution: towers, tanks, cooling towers, chimneys, cones.
  cylinder(f, B) {
    const m = B.mat(f.mat), x0 = f.u, z0 = f.v * ZS, y0 = B.baseY(f) - 2 + (f.y0 ?? 0), h = f.h, r0 = f.r, r1 = f.rTop ?? f.r;
    const bands = (f.bands ?? []).map((b) => ({ from: b.from, to: b.to, m: B.mat(b.mat) }));
    const radius = (t) => f.profile === "cooling" ? r0 * (0.68 + 0.32 * ((t - 0.72) / 0.72) ** 2) : r0 + (r1 - r0) * t;
    const st = B.step;
    for (let y = 0; y <= h; y += st) {
      const t = y / h, r = radius(t);
      if (r < 0.3) continue;
      let mm = m;
      for (const b of bands) if (t >= b.from && t <= b.to) mm = b.m;
      const steps = Math.max(4, Math.ceil((2 * Math.PI * r) / st)), row = Math.floor(y / 7);
      for (let s = 0; s < steps; s++) {
        const a = (s / steps) * Math.PI * 2, n = [Math.cos(a), (r0 - r1) / h, Math.sin(a)];
        let e = 0;
        if (f.pattern === "brick" && (y % 7 < 1.2 || (a * r + (row % 2) * 7) % 14 < 1.4)) e = -0.22;
        B.add(x0 + n[0] * r, y0 + y, z0 + n[2] * r, mm, shadeOf(n, e));
      }
    }
    const rt = radius(1), top = y0 + h;
    if (f.open) {
      const wall = f.wall ?? 6, depth = f.depth ?? 12, floor = B.mat(f.floor ?? f.mat), ri = rt - wall;
      for (let y = 0; y <= depth; y += st) {
        const steps = Math.ceil((2 * Math.PI * ri) / st);
        for (let s = 0; s < steps; s++) {
          const a = (s / steps) * Math.PI * 2;
          B.add(x0 + Math.cos(a) * ri, top - y, z0 + Math.sin(a) * ri, m, shadeOf([-Math.cos(a), 0, -Math.sin(a)], -0.15));
        }
      }
      B.disc(x0, top - depth, z0, 0, ri, floor, -0.25);
      B.disc(x0, top, z0, ri, rt, B.mat(f.rim ?? f.mat), 0.1);
    } else if (f.top) {
      B.disc(x0, top, z0, 0, rt, B.mat(f.top), 0);
    }
    if (f.crenels) {
      const n = f.crenels, ri = f.open ? rt - (f.wall ?? 6) : 0, mh = f.crenelHeight ?? 9, rim = B.mat(f.rim ?? f.mat);
      for (let y = 0; y <= mh; y += st) {
        const steps = Math.ceil((2 * Math.PI * rt) / st);
        for (let s = 0; s < steps; s++) {
          const a = (s / steps) * Math.PI * 2;
          if (Math.floor((a / (Math.PI * 2)) * n * 2) % 2) continue;
          B.add(x0 + Math.cos(a) * rt, top + y, z0 + Math.sin(a) * rt, m, shadeOf([Math.cos(a), 0, Math.sin(a)]));
          if (ri > 0) B.add(x0 + Math.cos(a) * ri, top + y, z0 + Math.sin(a) * ri, m, shadeOf([-Math.cos(a), 0, -Math.sin(a)], -0.15));
        }
      }
      for (let rr = ri; rr <= rt; rr += st) {
        const steps = Math.ceil((2 * Math.PI * Math.max(rr, 1)) / st);
        for (let s = 0; s < steps; s++) {
          const a = (s / steps) * Math.PI * 2;
          if (Math.floor((a / (Math.PI * 2)) * n * 2) % 2) continue;
          B.add(x0 + Math.cos(a) * rr, top + mh, z0 + Math.sin(a) * rr, rim, 0.85);
        }
      }
    }
    if (f.roof) {
      const rm = B.mat(f.roof.mat), rh = f.roof.h, ro = rt + (f.roof.overhang ?? 3);
      for (let y = 0; y <= rh; y += st) {
        const r = ro * (1 - y / rh), steps = Math.max(3, Math.ceil((2 * Math.PI * r) / st));
        for (let s = 0; s < steps; s++) {
          const a = (s / steps) * Math.PI * 2;
          B.add(x0 + Math.cos(a) * r, top + y, z0 + Math.sin(a) * r, rm, shadeOf(norm3(Math.cos(a), ro / rh, Math.sin(a))));
        }
      }
    }
  },

  // Rectangular block with optional flat or gable roof, window grid and spots.
  box(f, B) {
    const th = ((f.rot ?? 0) * Math.PI) / 180, ex = [Math.cos(th), 0, Math.sin(th)], ez = [-Math.sin(th), 0, Math.cos(th)];
    const cx = f.u, cz = f.v * ZS, y0 = (f.yAbs ?? B.baseY(f) - 1) + (f.y0 ?? 0);
    const w = f.w, d = f.d, h = f.h, hw = w / 2, hd = d / 2, st = B.step;
    const m = B.mat(f.mat), spots = f.spots ? B.mat(f.spots) : -1;
    const win = f.windows, wm = win ? B.mat(win.mat) : -1;
    const at = (a, y, c) => [cx + ex[0] * a + ez[0] * c, y0 + y, cz + ex[2] * a + ez[2] * c];
    const paint = (x, y, z) => (spots >= 0 && noise(x * 0.09, (z + y * 1.3) * 0.09) > 0.62 ? spots : m);
    const isWindow = (len, a, y) => {
      if (!win) return false;
      const cell = win.cell ?? 9, size = win.size ?? 5, from = win.from ?? 5, topGap = win.top ?? 5;
      const ncol = Math.floor((len - 4 + cell - size) / cell), nrow = Math.floor((h - from - topGap + cell - size) / cell);
      if (ncol < 1 || nrow < 1) return false;
      const k = a - (len - (ncol * cell - (cell - size))) / 2, j = y - from;
      const col = Math.floor(k / cell), row = Math.floor(j / cell);
      return col >= 0 && col < ncol && row >= 0 && row < nrow && k - col * cell < size && j - row * cell < size;
    };
    const faces = [
      [-hw, hd, 1, 0, w, ez], [hw, -hd, -1, 0, w, [-ez[0], 0, -ez[2]]],
      [hw, hd, 0, -1, d, ex], [-hw, -hd, 0, 1, d, [-ex[0], 0, -ex[2]]],
    ];
    for (const [a0, c0, da, dc, len, n] of faces) {
      for (let s = 0; s <= len; s += st) for (let y = 0; y <= h; y += st) {
        const p = at(a0 + da * s, y, c0 + dc * s);
        const isW = isWindow(len, s, y);
        B.add(p[0], p[1], p[2], isW ? wm : paint(p[0], y, p[2]), shadeOf(n, isW ? 0.1 : 0));
      }
    }
    const roof = f.roof ?? { type: "flat" };
    const rm = B.mat(roof.mat ?? f.mat);
    if (roof.type === "gable") {
      const rh = roof.h ?? d * 0.45, oh = roof.overhang ?? 3;
      for (const s of [1, -1]) {
        const n = norm3(ez[0] * s * (rh / hd), 1, ez[2] * s * (rh / hd));
        for (let a = -hw - oh; a <= hw + oh; a += st) for (let b = 0; b <= hd + oh; b += st) {
          const p = at(a, h + rh - (b * rh) / hd, s * b);
          B.add(p[0], p[1], p[2], rm, shadeOf(n, b > hd + oh - st ? -0.3 : 0));
        }
      }
      for (const s of [1, -1]) for (let c = -hd; c <= hd; c += st) for (let y = 0; y <= rh * (1 - Math.abs(c) / hd); y += st) {
        const p = at(s * hw, h + y, c);
        B.add(p[0], p[1], p[2], m, shadeOf([ex[0] * s, 0, ex[2] * s]));
      }
    } else if (roof.type === "flat") {
      for (let a = -hw; a <= hw; a += st) for (let c = -hd; c <= hd; c += st) {
        const p = at(a, h, c), rim = Math.min(hw - Math.abs(a), hd - Math.abs(c)) < 2.2;
        B.add(p[0], p[1], p[2], rm, rim ? 0.95 : 0.7);
      }
    }
  },

  // Straight wall between two art points; truss draws an open lattice instead of a solid slab.
  wall(f, B) {
    const [u0, v0] = f.from, [u1, v1] = f.to, dx = u1 - u0, dz = (v1 - v0) * ZS;
    const len = Math.hypot(dx, dz), rot = (Math.atan2(dz, dx) * 180) / Math.PI;
    const u = (u0 + u1) / 2, v = (v0 + v1) / 2, t = f.t ?? 6, h = f.h;
    if (f.pattern === "truss") {
      const y0 = B.baseY({ u, v, on: f.on }) + (f.y0 ?? 0), m = B.mat(f.mat), r = f.r ?? 1.4;
      const P0 = (s, y) => [u0 + (dx * s) / len, y0 + y, v0 * ZS + (dz * s) / len];
      B.tube(P0(0, 0), P0(len, 0), r, m);
      B.tube(P0(0, h), P0(len, h), r, m);
      const panel = f.panel ?? h;
      for (let s = 0; s + panel <= len + 0.1; s += panel) {
        B.tube(P0(s, 0), P0(s + panel, h), r, m);
        B.tube(P0(s, h), P0(s + panel, 0), r, m);
        B.tube(P0(s, 0), P0(s, h), r, m);
      }
      B.tube(P0(len, 0), P0(len, h), r, m);
      return;
    }
    BUILDERS.box({ u, v, w: len, d: t, h, rot, mat: f.mat, y0: f.y0, on: f.on, roof: { type: "flat", mat: f.top ?? f.mat }, spots: f.spots }, B);
    if (f.crenels) {
      const cw = f.crenelWidth ?? 7, ch = f.crenelHeight ?? 7;
      for (let s = cw / 2; s < len; s += cw * 2) {
        const cu = u0 + (dx * s) / len, cv = v0 + (dz * s) / len / ZS;
        BUILDERS.box({ u: cu, v: cv, w: cw, d: t, h: ch, rot, mat: f.mat, yAbs: B.baseY({ u, v, on: f.on }) - 1 + (f.y0 ?? 0) + h, roof: { type: "flat", mat: f.top ?? f.mat } }, B);
      }
    }
  },

  // Thick line between two points given as [u, v, height above ground].
  beam(f, B) {
    const p = (q) => [q[0], B.baseY({ u: q[0], v: q[1], on: f.on }) + q[2], q[1] * ZS];
    B.tube(p(f.from), p(f.to), f.r ?? 2, B.mat(f.mat));
  },

  // Vertical wheel (ferris wheel, windmill sails) facing along rot.
  wheel(f, B) {
    const th = ((f.rot ?? 0) * Math.PI) / 180, ex = [Math.cos(th), 0, Math.sin(th)], ez = [-Math.sin(th), 0, Math.cos(th)];
    const base = B.baseY(f), hub = [f.u, base + f.y, f.v * ZS], r = f.r, m = B.mat(f.mat), st = B.step;
    const at = (a, rr, off = 0) => [hub[0] + ex[0] * Math.cos(a) * rr + ez[0] * off, hub[1] + Math.sin(a) * rr, hub[2] + ex[2] * Math.cos(a) * rr + ez[2] * off];
    B.solid = false;
    const spokes = f.spokes ?? 12, depth = f.depth ?? 4;
    if (f.rim !== false) {
      const steps = Math.ceil((2 * Math.PI * r) / st);
      for (const off of [-depth, depth]) for (let s = 0; s < steps; s++) {
        const a = (s / steps) * Math.PI * 2, p = at(a, r, off);
        B.add(p[0], p[1], p[2], m, shadeOf([ex[0] * Math.cos(a), Math.sin(a), ex[2] * Math.cos(a)], 0.05));
      }
    }
    for (let k = 0; k < spokes; k++) {
      const a = (k / spokes) * Math.PI * 2 + (f.phase ?? 0);
      if (f.blades) {
        const bw = f.blades.w ?? 7, bm = B.mat(f.blades.mat ?? f.mat);
        const tang = [-ex[0] * Math.sin(a), Math.cos(a), -ex[2] * Math.sin(a)];
        for (let rr = r * 0.18; rr <= r; rr += st) for (let q = 0; q <= bw; q += st) {
          const p = at(a, rr, 0);
          const lattice = (Math.round(rr / 4) + Math.round(q / 3.5)) % 3 === 0 ? -0.25 : 0;
          B.add(p[0] + tang[0] * q, p[1] + tang[1] * q, p[2] + tang[2] * q, bm, shadeOf(ez, 0.1 + lattice));
        }
      } else {
        B.tube(hub, at(a, r, 0), f.spokeR ?? 1, m);
      }
      if (f.cabins) {
        const size = f.cabins.size ?? 10, p = at(a, r, 0);
        BUILDERS.box({ u: p[0], v: p[2] / ZS, w: size, d: size, h: size * 1.1, rot: f.rot, mat: f.cabins.mats[k % f.cabins.mats.length], yAbs: p[1] - size * 0.9, roof: { type: "flat", mat: f.cabins.roof ?? f.mat }, windows: { mat: f.cabins.window ?? f.mat, cell: size, size: size * 0.55, from: size * 0.35, top: 1 } }, B);
      }
    }
    B.sphere(hub, f.hubR ?? 5, B.mat(f.hub ?? f.mat));
    if (f.legs) {
      const lm = B.mat(f.legs.mat ?? f.mat), spread = f.legs.spread ?? r * 0.45, lr = f.legs.r ?? 2.5;
      B.solid = true;
      for (const side of [-1, 1]) for (const off of [-depth - 3, depth + 3]) {
        const foot = [hub[0] + ex[0] * spread * side + ez[0] * off, base - 2, hub[2] + ex[2] * spread * side + ez[2] * off];
        B.tube(foot, [hub[0] + ez[0] * off, hub[1], hub[2] + ez[2] * off], lr, lm);
      }
    }
  },

  // Flat rectangular panel (solar array, sign, flag) with a cell grid; tilt raises the back edge.
  panel(f, B) {
    const th = ((f.rot ?? 0) * Math.PI) / 180, ti = ((f.tilt ?? 0) * Math.PI) / 180;
    const ex = [Math.cos(th), 0, Math.sin(th)], ez = [-Math.sin(th), 0, Math.cos(th)];
    const ev = [ez[0] * Math.cos(ti), Math.sin(ti), ez[2] * Math.cos(ti)];
    const n = norm3(ex[1] * ev[2] - ex[2] * ev[1], ex[2] * ev[0] - ex[0] * ev[2], ex[0] * ev[1] - ex[1] * ev[0]);
    const up = n[1] < 0 ? [-n[0], -n[1], -n[2]] : n;
    const y0 = B.baseY(f) + (f.y0 ?? 0), m = B.mat(f.mat), fm = B.mat(f.frame ?? f.mat), st = B.step;
    const [nx, ny] = f.cells ?? [1, 1], w = f.w, d = f.d, cw = w / nx, cd = d / ny;
    const o = [f.u - ex[0] * w / 2 - ev[0] * d / 2, y0 - ev[1] * d / 2, f.v * ZS - ex[2] * w / 2 - ev[2] * d / 2];
    for (let a = 0; a <= w; a += st * 0.8) for (let b = 0; b <= d; b += st * 0.8) {
      const edge = a % cw < 1.6 || b % cd < 1.6 || a > w - 1.6 || b > d - 1.6;
      const fine = !edge && f.grid && ((a % (cw / f.grid)) < 0.9 || (b % (cd / f.grid)) < 0.9);
      B.add(o[0] + ex[0] * a + ev[0] * b, o[1] + ev[1] * b, o[2] + ex[2] * a + ev[2] * b, edge ? fm : m, shadeOf(up, fine ? -0.18 : 0));
    }
    if (f.legs) for (const [a, b] of [[4, 4], [w - 4, 4], [4, d - 4], [w - 4, d - 4]]) {
      const top = [o[0] + ex[0] * a + ev[0] * b, o[1] + ev[1] * b, o[2] + ex[2] * a + ev[2] * b];
      B.tube([top[0], B.baseY({ u: top[0], v: top[2] / ZS, on: f.on }) - 2, top[2]], top, 1.2, fm);
    }
  },

  // Loose spheres such as smoke or bushes; items are [u, v, height above ground, radius].
  puffs(f, B) {
    const m = B.mat(f.mat);
    B.solid = !!f.solid;
    for (const [u, v, y, r] of f.items) B.sphere([u, B.baseY({ u, v, on: f.on }) + y, v * ZS], r, m);
  },
};

// Sort points into CHUNK x CHUNK columns so render can skip columns that project off screen.
function chunkPoints(pts) {
  const n = pts.n;
  let x0 = Infinity, z0 = Infinity, x1 = -Infinity, z1 = -Infinity;
  for (let i = 0; i < n; i++) {
    const x = pts.x[i], z = pts.z[i];
    if (x < x0) x0 = x; if (x > x1) x1 = x; if (z < z0) z0 = z; if (z > z1) z1 = z;
  }
  const ncx = Math.floor((x1 - x0) / CHUNK) + 1, nc = ncx * (Math.floor((z1 - z0) / CHUNK) + 1);
  const key = new Int32Array(n), start = new Int32Array(nc + 1);
  for (let i = 0; i < n; i++) {
    key[i] = Math.floor((pts.x[i] - x0) / CHUNK) + Math.floor((pts.z[i] - z0) / CHUNK) * ncx;
    start[key[i] + 1]++;
  }
  for (let c = 0; c < nc; c++) start[c + 1] += start[c];
  const next = start.slice(0, nc);
  const X = new Float32Array(n), Y = new Float32Array(n), Z = new Float32Array(n), M = new Uint8Array(n), S = new Float32Array(n), R = new Uint8Array(n);
  for (let i = 0; i < n; i++) {
    const j = next[key[i]]++;
    X[j] = pts.x[i]; Y[j] = pts.y[i]; Z[j] = pts.z[i]; M[j] = pts.m[i]; S[j] = pts.s[i]; R[j] = pts.r[i];
  }
  const used = [];
  for (let c = 0; c < nc; c++) if (start[c + 1] > start[c]) used.push(c);
  const chunkStart = new Int32Array(used.length + 1), chunkBox = new Float32Array(used.length * 6);
  used.forEach((c, q) => {
    chunkStart[q] = start[c];
    let a = Infinity, b = -Infinity, ya = Infinity, yb = -Infinity, za = Infinity, zb = -Infinity;
    for (let i = start[c]; i < start[c + 1]; i++) {
      if (X[i] < a) a = X[i]; if (X[i] > b) b = X[i];
      if (Y[i] < ya) ya = Y[i]; if (Y[i] > yb) yb = Y[i];
      if (Z[i] < za) za = Z[i]; if (Z[i] > zb) zb = Z[i];
    }
    chunkBox.set([a, b, ya, yb, za, zb], q * 6);
  });
  chunkStart[used.length] = n;
  return { X, Y, Z, M, S, R, chunkStart, chunkBox };
}

// Devices that would run the renderer below a usable frame rate. The host shows its 2D map instead.
export function canRun() {
  if (typeof window === "undefined") return false;
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) return false;
  if (navigator.connection?.saveData) return false;
  if ((navigator.deviceMemory ?? 8) < 4 || (navigator.hardwareConcurrency ?? 8) < 4) return false;
  return Math.min(screen.width, screen.height) >= 360;
}

function gridSample(G, arr, u, v) {
  const x = Math.min(G.gw - 1.001, Math.max(0, u / 2 - 0.5)), y = Math.min(G.gh - 1.001, Math.max(0, v / 2 - 0.5));
  const i = Math.floor(x), j = Math.floor(y), fx = x - i, fy = y - j, k = j * G.gw + i;
  return (arr[k] * (1 - fx) + arr[k + 1] * fx) * (1 - fy) + (arr[k + G.gw] * (1 - fx) + arr[k + G.gw + 1] * fx) * fy;
}
function gridCell(G, u, v) {
  const i = Math.round(u / 2 - 0.5), j = Math.round(v / 2 - 0.5);
  if (i < 0 || j < 0 || i >= G.gw || j >= G.gh) return -1;
  return j * G.gw + i;
}

function setupMaterials(spec) {
  const matNames = Object.keys(spec.materials);
  if (matNames.length > MAX_MATERIALS) throw new Error(`${spec.name}: at most ${MAX_MATERIALS} materials`);
  const MAT = Object.fromEntries(matNames.map((n, i) => [n, i]));
  const mat = (n) => {
    if (!(n in MAT)) throw new Error(`${spec.name}: unknown material "${n}"`);
    return MAT[n];
  };
  const water = { ...DEFAULT_WATER, ...(spec.water ?? {}) };
  const OUTLINE = hex(water.outline);
  const PAL = new Uint32Array(GREY * 2), INK = new Uint32Array(GREY * 2);
  const ink = (c) => c.map((v, ch) => Math.round(v * 0.4736 + OUTLINE[ch] * 0.25));
  const FOG = hex(water.shades[1]);
  const grey = (c) => { const l = c[0] * 0.3 + c[1] * 0.59 + c[2] * 0.11; return FOG.map((f) => Math.round(f * 0.45 + (l * 0.6 + 60) * 0.55)); };
  matNames.forEach((name, m) => {
    const ramp = makeRamp(spec.materials[name]);
    ramp.forEach((c, i) => {
      const body = ramp[Math.max(0, i - 1)];
      PAL[m * 4 + i] = rgba(c);
      INK[m * 4 + i] = rgba(ink(body));
      PAL[GREY + m * 4 + i] = rgba(grey(c));
      INK[GREY + m * 4 + i] = rgba(ink(grey(body)));
    });
  });
  const OUT32 = rgba(OUTLINE), FOAM32 = rgba(hex(water.foam)), WATER32 = water.shades.map((h) => rgba(hex(h)));
  const classes = spec.ground.classes.map((c) => ({
    m: mat(c.material), cliff: mat(c.cliff ?? c.material), cliffShade: c.cliffShade ?? 0, bands: !!c.cliffBands, icicles: c.icicles ?? 0,
    tufts: c.tufts ?? 0, patch: c.patch ?? 0.3, stripes: c.stripes, region: c.region,
  }));
  const terrain = (spec.terrain ?? []).map((f) => {
    if (!TERRAIN[f.type]) throw new Error(`${spec.name}: unknown terrain type "${f.type}"`);
    return {
      f, fn: TERRAIN[f.type], m: mat(f.mat), side: mat(f.side ?? f.mat), cap: f.cap ? mat(f.cap) : -1,
      capAbove: f.capAbove ?? 0.86, capSlope: f.capSlope ?? true, drip: f.drip ?? 0, region: f.region,
      lines: f.lines ?? [], line: f.line ? mat(f.line) : -1,
      arch: f.arch ? { ...f.arch, m: mat(f.arch.mat), rim: mat(f.arch.rim ?? f.arch.mat) } : null,
    };
  });
  const edgeAgainst = new Int16Array(MAX_MATERIALS).fill(-1);
  for (const e of spec.edges ?? []) edgeAgainst[mat(e.mat)] = mat(e.against);
  return { mat, PAL, INK, OUT32, FOAM32, WATER32, classes, terrain, edgeAgainst };
}

// Ground grid and chunked point cloud for one spec. `hd` is the baked height map's RGBA pixels.
// Pure data in and out, so it can run in a worker.
export function buildScene(spec, hd) {
  const { mat, classes, terrain } = setupMaterials(spec);
  let seed = spec.seed ?? 7;
  const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };
  const G = buildGround(hd);

  function buildGround(hd) {
    const gw = hd.width, gh = hd.height, d = hd.data, n = gw * gh;
    const base = new Float32Array(n), cls = new Uint8Array(n), mask = new Uint8Array(n);
    const feat = new Float32Array(n), fidx = new Int16Array(n).fill(-1), top = new Float32Array(n);
    for (let k = 0; k < n; k++) {
      mask[k] = d[k * 4 + 2] > 127 ? 1 : 0;
      base[k] = d[k * 4];
      cls[k] = Math.min(d[k * 4 + 1], classes.length - 1);
    }
    // Every terrain shape is zero outside its rx by rz box, so only cells inside the box are evaluated.
    terrain.forEach(({ f, fn, region }, t) => {
      const i0 = Math.max(0, Math.floor((f.u - f.rx) / 2)), i1 = Math.min(gw - 1, Math.ceil((f.u + f.rx) / 2));
      const j0 = Math.max(0, Math.floor((f.v - f.rz) / 2)), j1 = Math.min(gh - 1, Math.ceil((f.v + f.rz) / 2));
      for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
        const k = j * gw + i;
        if (!mask[k] || (region !== undefined && classes[cls[k]].region !== region)) continue;
        const h = fn(f, i * 2 + 1, j * 2 + 1);
        if (h > feat[k]) { feat[k] = h; fidx[k] = t; }
      }
    });
    for (let k = 0; k < n; k++) {
      if (!mask[k]) { top[k] = -4; feat[k] = 0; fidx[k] = -1; continue; }
      if (feat[k] < 2) fidx[k] = -1;
      top[k] = base[k] + feat[k];
    }
    const dist = new Float32Array(n);
    for (let k = 0; k < n; k++) dist[k] = mask[k] ? 0 : 1e6;
    for (let j = 0; j < gh; j++) for (let i = 0; i < gw; i++) {
      const k = j * gw + i;
      if (i > 0) dist[k] = Math.min(dist[k], dist[k - 1] + 1);
      if (j > 0) dist[k] = Math.min(dist[k], dist[k - gw] + 1);
      if (i > 0 && j > 0) dist[k] = Math.min(dist[k], dist[k - gw - 1] + 1.414);
      if (i < gw - 1 && j > 0) dist[k] = Math.min(dist[k], dist[k - gw + 1] + 1.414);
    }
    for (let j = gh - 1; j >= 0; j--) for (let i = gw - 1; i >= 0; i--) {
      const k = j * gw + i;
      if (i < gw - 1) dist[k] = Math.min(dist[k], dist[k + 1] + 1);
      if (j < gh - 1) dist[k] = Math.min(dist[k], dist[k + gw] + 1);
      if (i < gw - 1 && j < gh - 1) dist[k] = Math.min(dist[k], dist[k + gw + 1] + 1.414);
      if (i > 0 && j < gh - 1) dist[k] = Math.min(dist[k], dist[k + gw - 1] + 1.414);
    }
    return { gw, gh, W: gw * 2, H: gh * 2, base, cls, mask, feat, fidx, top, dist, blocked: new Uint8Array(n) };
  }

  const sampleGrid = (arr, u, v) => gridSample(G, arr, u, v);
  const groundY = (u, v) => gridSample(G, G.base, u, v);
  const cellAt = (u, v) => gridCell(G, u, v);

  const pts = { n: 0, cap: 0, x: null, y: null, z: null, m: null, s: null, r: null };
  let region = NO_REGION;
  const grow = (cap) => {
    const copy = (Type, old) => { const a = new Type(cap); if (old) a.set(old.subarray(0, pts.n)); return a; };
    pts.x = copy(Float32Array, pts.x); pts.y = copy(Float32Array, pts.y); pts.z = copy(Float32Array, pts.z);
    pts.m = copy(Uint8Array, pts.m); pts.s = copy(Float32Array, pts.s); pts.r = copy(Uint8Array, pts.r);
    pts.cap = cap;
  };
  grow(1 << 18);
  const push = (x, y, z, m, s) => {
    if (pts.n === pts.cap) grow(pts.cap * 2);
    const i = pts.n++;
    pts.x[i] = x; pts.y[i] = y; pts.z[i] = z; pts.m[i] = m; pts.s[i] = s; pts.r[i] = region;
  };

  function buildTerrainPoints() {
    const { gw, gh, top, mask, cls, fidx, feat } = G;
    const T = (i, j) => (i < 0 || j < 0 || i >= gw || j >= gh) ? -4 : top[j * gw + i];
    for (let j = 0; j < gh; j++) for (let i = 0; i < gw; i++) {
      const k = j * gw + i;
      if (!mask[k]) continue;
      const u = i * 2 + 1, v = j * 2 + 1, h = top[k];
      const tr = T(i + 1, j), tl = T(i - 1, j), td = T(i, j + 1), tu = T(i, j - 1);
      const gx = (tr - tl) / 4, gz = (td - tu) / (4 * ZS);
      const nx0 = -(gx < -3 ? -3 : gx > 3 ? 3 : gx), nz0 = -(gz < -3 ? -3 : gz > 3 ? 3 : gz), nl = Math.sqrt(nx0 * nx0 + 1 + nz0 * nz0);
      const ny = 1 / nl, light = (nx0 * LIGHT[0] + LIGHT[1] + nz0 * LIGHT[2]) / nl;
      const fi = fidx[k], tf = fi >= 0 ? terrain[fi] : null;
      region = classes[cls[k]].region ?? NO_REGION;
      let m, extra;
      if (tf) {
        const fh = feat[k], fmax = tf.f.h, t = fh / fmax;
        const capped = tf.cap >= 0 && (t >= tf.capAbove - tf.drip * tooth(u) ||
          (tf.capSlope && ny > 0.72 && fh > 0.26 * fmax) ||
          (tf.capSlope && ny > 0.6 && noise(u * 0.06, v * 0.06) > 0.72 && fh > 0.17 * fmax));
        m = capped ? tf.cap : tf.m;
        extra = (noise(u * 0.1, v * 0.1) - 0.5) * 0.24;
        if (tf.line >= 0) {
          const wob = (noise(u * 0.02, v * 0.02) - 0.5) * 0.05;
          for (const L of tf.lines) if (Math.abs(t - L - wob) < 0.012) { m = tf.line; extra = 0; }
        }
        const a = tf.arch;
        if (a && v >= a.v0 && Math.abs(u - a.u) < a.w / 2) {
          const top = a.h * Math.sqrt(1 - ((2 * (u - a.u)) / a.w) ** 2);
          if (fh < top) { m = top - fh < 3 || Math.abs(u - a.u) > a.w / 2 - 4 ? a.rim : a.m; extra = 0; }
        }
      } else {
        const ju = (noise(u * 0.3, v * 0.3) - 0.5) * 11, jv = (noise(v * 0.3 + 9, u * 0.3) - 0.5) * 11;
        const kc = cellAt(u + ju, v + jv);
        const c = classes[kc >= 0 && mask[kc] ? cls[kc] : cls[k]];
        m = c.m;
        extra = (noise(u * 0.035, v * 0.035) - 0.5) * c.patch;
        if (c.stripes) {
          const a = (c.stripes.angle * Math.PI) / 180, q = u * Math.cos(a) + v * Math.sin(a), per = c.stripes.period;
          if (((q % per) + per) % per < per * (c.stripes.width ?? 0.3)) extra += c.stripes.shade ?? -0.4;
        }
      }
      const shade = shadeLit(light, extra);
      const reps = tf ? 2 : 1;
      for (let r = 0; r < reps; r++) {
        const ju = (rnd() - 0.5) * 2, jv = (rnd() - 0.5) * 2;
        push(u + ju, h + gx * ju + gz * jv * ZS, (v + jv) * ZS, m, shade);
      }
      const lo = Math.min(tr, tl, td, tu);
      if (h - lo > 2.2) {
        const c = classes[cls[k]], cm = tf ? tf.side : c.cliff;
        const nx = Math.max(0, h - tr) - Math.max(0, h - tl), nz = Math.max(0, h - td) - Math.max(0, h - tu);
        const cl = Math.hypot(nx, 0.25, nz) || 1, cliffLight = (nx * LIGHT[0] + 0.25 * LIGHT[1] + nz * LIGHT[2]) / cl;
        const base = tf ? 0 : c.cliffShade, banded = !tf && c.bands, phase = banded ? noise(u * 0.05, v * 0.05) * 6 : 0;
        const flat = shadeLit(cliffLight, base);
        const drip = !tf && c.icicles ? 1.5 + c.icicles * tooth(u + v * 0.5) : 0;
        for (let y = h - 1.8; y > lo; y -= 1.8) {
          const s = banded ? shadeLit(cliffLight, base + Math.sin(y * 0.45 + phase) * 0.08) : flat;
          push(u + (rnd() - 0.5) * 2, y, (v + (rnd() - 0.5) * 2) * ZS, h - y < drip ? c.m : cm, s);
        }
      }
    }
    classes.forEach((c, ci) => {
      region = c.region ?? NO_REGION;
      for (let t = 0; t < c.tufts; t++) {
        const u = rnd() * G.W, v = rnd() * G.H, k = cellAt(u, v);
        if (k < 0 || !G.mask[k] || G.fidx[k] >= 0 || G.cls[k] !== ci) continue;
        const y0 = groundY(u, v);
        for (let b = -1; b <= 1; b++) for (let y = 0; y < 5 - Math.abs(b) * 1.5; y += 1) push(u + b * 1.6 + y * b * 0.3, y0 + y, v * ZS, c.m, 0.05 + y * 0.04);
      }
    });
  }

  const B = {
    step: 1.6, solid: true, rnd, mat,
    baseY: (f) => (f.on === "top" ? sampleGrid(G.top, f.u, f.v) : groundY(f.u, f.v)),
    add(x, y, z, m, s) {
      push(x, y, z, m, s);
      if (!B.solid) return;
      const k = cellAt(x, z / ZS);
      if (k >= 0 && y - G.base[k] < BLOCK_HEIGHT) G.blocked[k] = 1;
    },
    sphere(c, r, m) {
      const n = Math.ceil((4 * Math.PI * r * r) / 1.8);
      for (let i = 0; i < n; i++) {
        const y = 1 - (2 * (i + 0.5)) / n, rr = Math.sqrt(1 - y * y), a = i * 2.39996;
        const nn = [Math.cos(a) * rr, y, Math.sin(a) * rr];
        B.add(c[0] + nn[0] * r, c[1] + nn[1] * r, c[2] + nn[2] * r, m, shadeOf(nn));
      }
    },
    disc(x, y, z, r0, r1, m, extra) {
      for (let rr = r0; rr <= r1; rr += B.step) {
        const steps = Math.max(1, Math.ceil((2 * Math.PI * rr) / B.step));
        for (let s = 0; s < steps; s++) {
          const a = (s / steps) * Math.PI * 2;
          B.add(x + Math.cos(a) * rr, y, z + Math.sin(a) * rr, m, shadeOf([0, 1, 0], extra));
        }
      }
    },
    tube(p0, p1, r, m) {
      const d = [p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]], len = Math.hypot(...d);
      if (len < 0.01) return;
      const t = [d[0] / len, d[1] / len, d[2] / len];
      const ref = Math.abs(t[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0];
      const a1 = norm3(t[1] * ref[2] - t[2] * ref[1], t[2] * ref[0] - t[0] * ref[2], t[0] * ref[1] - t[1] * ref[0]);
      const a2 = [t[1] * a1[2] - t[2] * a1[1], t[2] * a1[0] - t[0] * a1[2], t[0] * a1[1] - t[1] * a1[0]];
      const ring = Math.max(4, Math.ceil((2 * Math.PI * r) / 1.4));
      for (let s = 0; s <= len; s += 1.2) for (let q = 0; q < ring; q++) {
        const a = (q / ring) * Math.PI * 2, c = Math.cos(a), sn = Math.sin(a);
        const n = [a1[0] * c + a2[0] * sn, a1[1] * c + a2[1] * sn, a1[2] * c + a2[2] * sn];
        B.add(p0[0] + t[0] * s + n[0] * r, p0[1] + t[1] * s + n[1] * r, p0[2] + t[2] * s + n[2] * r, m, shadeOf(n));
      }
    },
  };

  buildTerrainPoints();
  for (const f of spec.features ?? []) {
    const build = BUILDERS[f.type];
    if (!build) throw new Error(`${spec.name}: unknown feature type "${f.type}"`);
    B.solid = f.solid ?? true;
    region = f.region ?? NO_REGION;
    build(f, B);
  }
  // A cell is walkable when it and the cells 6 units away on each axis are clear land.
  const { gw, gh, mask, feat, blocked } = G, R = 3;
  G.walk = new Uint8Array(gw * gh);
  for (let j = R; j < gh - R; j++) for (let i = R; i < gw - R; i++) {
    const k = j * gw + i;
    if (!mask[k] || feat[k] > 3 || blocked[k]) continue;
    let ok = true;
    for (const n of [k + R, k - R, k + R * gw, k - R * gw]) if (!mask[n] || feat[n] > 6 || blocked[n]) { ok = false; break; }
    G.walk[k] = ok ? 1 : 0;
  }
  // Connected walkable areas (8-neighbour), so a path search never floods an area the target is not in.
  G.comp = new Int32Array(gw * gh);
  const stack = new Int32Array(gw * gh);
  let label = 0;
  for (let s = 0; s < gw * gh; s++) {
    if (!G.walk[s] || G.comp[s]) continue;
    G.comp[s] = ++label;
    let top = 0;
    stack[top++] = s;
    while (top) {
      const k = stack[--top], i = k % gw;
      for (let dj = -gw; dj <= gw; dj += gw) for (let di = -1; di <= 1; di++) {
        const n = k + dj + di;
        if ((i === 0 && di < 0) || (i === gw - 1 && di > 0) || n < 0 || n >= gw * gh || !G.walk[n] || G.comp[n]) continue;
        G.comp[n] = label; stack[top++] = n;
      }
    }
  }
  return { G, N: pts.n, ...chunkPoints(pts) };
}

const sceneBuffers = (s) => [s.X, s.Y, s.Z, s.M, s.S, s.R, s.chunkStart, s.chunkBox, ...Object.values(s.G).filter(ArrayBuffer.isView)].map((a) => a.buffer);

function buildInWorker(workerUrl, spec, hd) {
  return new Promise((resolve, reject) => {
    const w = new Worker(workerUrl, { type: "module" });
    w.onmessage = ({ data }) => { w.terminate(); data.error ? reject(new Error(data.error)) : resolve(data.scene); };
    w.onerror = (e) => { w.terminate(); reject(e); };
    w.postMessage({ spec, hd: { width: hd.width, height: hd.height, data: hd.data } }, [hd.data.buffer]);
  });
}

if (typeof WorkerGlobalScope !== "undefined" && self instanceof WorkerGlobalScope) {
  self.onmessage = ({ data: { spec, hd } }) => {
    try { const scene = buildScene(spec, hd); self.postMessage({ scene }, sceneBuffers(scene)); }
    catch (e) { self.postMessage({ error: e.message }); }
  };
}

// `worker` is a URL to this module. With it, the point cloud is built off the main thread.
export async function mount(canvas, {
  spec, heightUrl, spriteUrl, worker = null, params = new URLSearchParams(), region = null, start = null,
  onStatus = () => {}, onSlow = () => {}, onFrame = () => {},
}) {
  const startedAt = performance.now();
  const ctx = canvas.getContext("2d");
  const { PAL, INK, OUT32, FOAM32, WATER32, classes, edgeAgainst } = setupMaterials(spec);
  const [himg, simg] = await Promise.all([loadImage(heightUrl), loadImage(spriteUrl)]);
  const hd = pixels(himg);
  let scene;
  if (worker && !params.has("noworker")) {
    try { scene = await buildInWorker(worker, spec, hd); }
    catch (e) { console.warn("island worker failed, building on the main thread", e); }
  }
  const builtIn = scene ? "worker" : "main";
  scene ??= buildScene(spec, worker ? pixels(himg) : hd);
  const { G, N, X, Y, Z, M, S, R, chunkStart, chunkBox } = scene;
  const sampleGrid = (arr, u, v) => gridSample(G, arr, u, v);
  const groundY = (u, v) => gridSample(G, G.base, u, v);
  const cellAt = (u, v) => gridCell(G, u, v);
  let walkRegion = region ?? (params.has("region") ? +params.get("region") : null), focus = -1;
  const regionOf = Int16Array.from(classes, (c) => c.region ?? -1);
  const cellWalkable = (k) => G.walk[k] === 1 && (walkRegion === null || regionOf[G.cls[k]] === walkRegion);
  const walkable = (u, v) => { const k = cellAt(u, v); return k >= 0 && cellWalkable(k); };

  let W, H, zb, pix, spr, img, buf32;
  const sd = pixels(simg);
  const sheet = new Uint32Array(sd.width * sd.height);
  for (let k = 0; k < sheet.length; k++) sheet[k] = sd.data[k * 4 + 3] > 127 ? rgba([sd.data[k * 4], sd.data[k * 4 + 1], sd.data[k * 4 + 2]]) : 0;

  const [su, sv] = spec.spawn ?? [G.W / 2, G.H / 2];
  const player = { u: su, v: sv, dirX: 0, dirZ: 1, moving: false, t: 0, path: [] };
  if (start) [player.u, player.v] = start;
  if (params.has("x")) player.u = +params.get("x");
  if (params.has("v")) player.v = +params.get("v");
  if (!walkable(player.u, player.v)) {
    const found = nearestWalkable(player.u, player.v);
    console.warn(`${spec.name}: spawn ${player.u},${player.v} is not walkable; using ${found}`);
    if (found) [player.u, player.v] = found;
  }
  const cam = { x: 0, y: 0, z: 0 };
  let reveal = Infinity, yaw = 0, targetYaw = 0, K = 0.45, introStart = 0, introOn = !params.has("static"), maxDelay = 0;
  if (params.has("yaw")) yaw = targetYaw = (+params.get("yaw") * Math.PI) / 180;
  let pitch = P, SP = Math.sin(P), CP = Math.cos(P);
  // With a frame the camera holds a region in view (centre at screen fraction x, y); without one it follows the player.
  let frame = null, zoom = 1, shiftX = 0, shiftY = 0, lastC = 1, lastS = 0, lastOx = 0, lastOy = 0, paused = false;
  const setPitch = (p) => { pitch = Math.min(PITCH_MAX, Math.max(PITCH_MIN, p)); SP = Math.sin(pitch); CP = Math.cos(pitch); };
  if (params.has("pitch")) setPitch((+params.get("pitch") * Math.PI) / 180);
  if (params.has("zoom")) K = +params.get("zoom");
  if (params.has("face")) { const a = (+params.get("face") * Math.PI) / 180; player.dirX = Math.cos(a); player.dirZ = Math.sin(a); }

  const introSpeed = Math.max(650, Math.hypot(G.W, G.H * ZS) / 2);
  const delayOf = (i) => Math.hypot(X[i] - player.u, Z[i] - player.v * ZS) / introSpeed + hash(i, 7) * 0.12;
  for (let c = 0; c + 1 < chunkStart.length; c++) {
    const b = chunkBox.subarray(c * 6, c * 6 + 6);
    const far = Math.hypot(Math.max(Math.abs(b[0] - player.u), Math.abs(b[1] - player.u)), Math.max(Math.abs(b[4] - player.v * ZS), Math.abs(b[5] - player.v * ZS)));
    maxDelay = Math.max(maxDelay, far / introSpeed + 0.12);
  }

  const walkCache = G.walk;

  // A* over ground cells. An unreachable target sends the player to the closest reachable cell.
  // Search state is allocated on the first click and reused; `stamp` marks which cells this search touched.
  let gCost = null, gFrom = null, gStamp = null, stamp = 0, heapK = new Int32Array(4096), heapF = new Float32Array(4096);
  function findPath(tu, tv) {
    const gw = G.gw, start = cellAt(player.u, player.v);
    if (start < 0 || !G.comp[start]) return [];
    let goal = cellAt(tu, tv);
    if (goal < 0 || G.comp[goal] !== G.comp[start] || !cellWalkable(goal)) {
      goal = nearestCellIn(G.comp[start], tu, tv);
      if (goal < 0) return [];
      tu = (goal % gw) * 2 + 1; tv = ((goal / gw) | 0) * 2 + 1;
    }
    if (!gCost) { gCost = new Float32Array(walkCache.length); gFrom = new Int32Array(walkCache.length); gStamp = new Uint32Array(walkCache.length); }
    stamp++;
    const gi = goal % gw, gj = (goal / gw) | 0;
    const h = (k) => { const di = Math.abs((k % gw) - gi), dj = Math.abs(((k / gw) | 0) - gj); return di > dj ? di + 0.414 * dj : dj + 0.414 * di; };
    let size = 0;
    const push = (k, f) => {
      if (size === heapK.length) { const nk = new Int32Array(size * 2), nf = new Float32Array(size * 2); nk.set(heapK); nf.set(heapF); heapK = nk; heapF = nf; }
      let i = size++;
      while (i > 0) { const p = (i - 1) >> 1; if (heapF[p] <= f) break; heapK[i] = heapK[p]; heapF[i] = heapF[p]; i = p; }
      heapK[i] = k; heapF[i] = f;
    };
    const pop = () => {
      const top = heapK[0], lk = heapK[--size], lf = heapF[size];
      let i = 0;
      for (;;) {
        const l = 2 * i + 1, r = l + 1;
        let m = i, mv = lf;
        if (l < size && heapF[l] < mv) { m = l; mv = heapF[l]; }
        if (r < size && heapF[r] < mv) m = r;
        if (m === i) break;
        heapK[i] = heapK[m]; heapF[i] = heapF[m]; i = m;
      }
      heapK[i] = lk; heapF[i] = lf;
      return top;
    };
    gStamp[start] = stamp; gCost[start] = 0; gFrom[start] = -1;
    push(start, h(start));
    let best = start, bestH = h(start), expanded = 0;
    while (size && expanded < 200000) {
      const k = pop();
      if (k === goal) { best = goal; break; }
      expanded++;
      const hk = h(k);
      if (hk < bestH) { bestH = hk; best = k; }
      const i = k % gw, ck = gCost[k];
      for (let dj = -1; dj <= 1; dj++) for (let di = -1; di <= 1; di++) {
        if (!di && !dj) continue;
        const ni = i + di, n = k + dj * gw + di;
        if (ni < 0 || ni >= gw || n < 0 || n >= walkCache.length || !cellWalkable(n)) continue;
        const nc = ck + (di && dj ? 1.414 : 1);
        if (gStamp[n] !== stamp || nc < gCost[n]) { gStamp[n] = stamp; gCost[n] = nc; gFrom[n] = k; push(n, nc + h(n)); }
      }
    }
    const cells = [];
    for (let k = best; k !== start && k >= 0; k = gFrom[k]) cells.push(k);
    cells.reverse();
    const pts = cells.map((k) => [(k % gw) * 2 + 1, ((k / gw) | 0) * 2 + 1]);
    if (best === goal && walkable(tu, tv)) pts.push([tu, tv]);
    // Keep only the corners: drop each point whose neighbours can see each other in a straight walkable line.
    const clear = (a, b) => {
      const n = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / 2);
      for (let s = 1; s < n; s++) {
        const k = cellAt(a[0] + ((b[0] - a[0]) * s) / n, a[1] + ((b[1] - a[1]) * s) / n);
        if (k < 0 || !cellWalkable(k)) return false;
      }
      return true;
    };
    const out = [];
    let from0 = [player.u, player.v];
    for (let q = 0; q < pts.length; q++) {
      if (q + 1 < pts.length && clear(from0, pts[q + 1])) continue;
      out.push(pts[q]); from0 = pts[q];
    }
    return out;
  }

  // Screen pixel to the point drawn there, solved from the pixel's depth in the last frame.
  function pick(sx, sy) {
    sx |= 0; sy |= 0;
    if (sx < 0 || sy < 0 || sx >= W || sy >= H) return null;
    const p = pix[sy * W + sx];
    if (p === EMPTY || p === XRAY) return null;
    const c = Math.cos(yaw), s = Math.sin(yaw);
    const ox = Math.round(W / 2 + shiftX - (c * cam.x - s * cam.z) * K);
    const oy = Math.round(H / 2 + shiftY - ((s * cam.x + c * cam.z) * SP - cam.y * CP) * K);
    const px = sx + 0.5 - ox, py = sy + 0.5 - oy, d = zb[sy * W + sx];
    // Inverse of the render projection: px = K(c x - s z), py = K SP(s x + c z) - K CP y, d = CP(s x + c z) + SP y.
    const a = px / K, along = (py / K) * SP + d * CP, y = d * SP - (py / K) * CP;
    const x = c * a + s * along, z = -s * a + c * along;
    return y > -2 ? [x, z / ZS] : null;
  }
  function walkTo(u, v) {
    player.path = findPath(u, v);
    return player.path.length > 0;
  }
  // Percent of each region's land cells reachable on foot from the player.
  function reachByRegion() {
    const seen = new Uint8Array(G.gw * G.gh), total = {}, hit = {};
    const ok = (k) => walkable((k % G.gw) * 2 + 1, Math.floor(k / G.gw) * 2 + 1);
    const start = cellAt(player.u, player.v), queue = [start];
    seen[start] = 1;
    while (queue.length) {
      const k = queue.pop(), r = classes[G.cls[k]].region ?? 0;
      hit[r] = (hit[r] ?? 0) + 1;
      const i = k % G.gw;
      for (const n of [i > 0 ? k - 1 : -1, i + 1 < G.gw ? k + 1 : -1, k - G.gw, k + G.gw]) {
        if (n < 0 || n >= seen.length || seen[n] || !G.mask[n]) continue;
        seen[n] = 1;
        if (ok(n)) queue.push(n);
      }
    }
    for (let k = 0; k < G.mask.length; k++) if (G.mask[k]) { const r = classes[G.cls[k]].region ?? 0; total[r] = (total[r] ?? 0) + 1; }
    return Object.keys(total).map((r) => `${r}:${Math.round((100 * (hit[r] ?? 0)) / total[r])}%`).join(",");
  }
  // Closest walkable cell in component `comp` to (u, v), searching square rings outward.
  function nearestCellIn(comp, u, v) {
    const ci = Math.min(G.gw - 1, Math.max(0, Math.round(u / 2 - 0.5))), cj = Math.min(G.gh - 1, Math.max(0, Math.round(v / 2 - 0.5)));
    let best = -1, bestD = Infinity;
    for (let r = 0; r < Math.max(G.gw, G.gh); r++) {
      if (r * r >= bestD) break;
      for (let j = cj - r; j <= cj + r; j++) {
        if (j < 0 || j >= G.gh) continue;
        const edge = j === cj - r || j === cj + r;
        for (let i = ci - r; i <= ci + r; i += edge ? 1 : 2 * r || 1) {
          if (i < 0 || i >= G.gw) continue;
          const k = j * G.gw + i, d = (i - ci) ** 2 + (j - cj) ** 2;
          if (d < bestD && G.comp[k] === comp && cellWalkable(k)) { best = k; bestD = d; }
        }
      }
    }
    return best;
  }

  function nearestWalkable(u, v) {
    for (let r = 2; r < Math.max(G.W, G.H); r += 2) for (let a = 0; a < 32; a++) {
      const cu = u + Math.cos((a / 32) * Math.PI * 2) * r, cv = v + Math.sin((a / 32) * Math.PI * 2) * r;
      if (walkable(cu, cv)) return [Math.round(cu), Math.round(cv)];
    }
    return null;
  }

  let lastRender = 0, visited = 0;
  function resize() {
    const cw = canvas.clientWidth || innerWidth, ch = canvas.clientHeight || innerHeight;
    const px = Math.max(3, Math.ceil(cw / 480));
    const nw = Math.max(160, Math.floor(cw / px)), nh = Math.max(120, Math.floor(ch / px));
    if (nw === W && nh === H) return;
    W = nw; H = nh;
    canvas.width = W; canvas.height = H;
    zb = new Float32Array(W * H); pix = new Uint16Array(W * H); spr = new Uint32Array(W * H);
    img = ctx.createImageData(W, H); buf32 = new Uint32Array(img.data.buffer);
    if (lastRender) render(lastRender);
  }

  function update(dt) {
    if (Math.abs(targetYaw - yaw) > 1e-4) yaw += (targetYaw - yaw) * Math.min(1, dt * 9);
    let step = WALK_SPEED * dt;
    player.moving = player.path.length > 0;
    while (step > 0 && player.path.length) {
      const [pu, pv] = player.path[0], du = pu - player.u, dz = (pv - player.v) * ZS, d = Math.hypot(du, dz);
      if (d > 1e-3) { player.dirX = du / d; player.dirZ = dz / d; }
      if (d <= step) { player.u = pu; player.v = pv; player.path.shift(); step -= d; }
      else { player.u += (du / d) * step; player.v += ((dz / d) * step) / ZS; step = 0; }
    }
    if (player.moving) player.t += dt;
    const a = Math.min(1, dt * 6);
    if (frame) {
      cam.x += (frame.cx - cam.x) * a; cam.z += (frame.cz - cam.z) * a; cam.y += (frame.cy - cam.y) * a;
      K += (fitZoom() * zoom - K) * a;
      shiftX += ((frame.x - 0.5) * W - shiftX) * a; shiftY += ((frame.y - 0.5) * H - shiftY) * a;
    } else {
      cam.x += (player.u - cam.x) * a; cam.z += (player.v * ZS - cam.z) * a; cam.y += (groundY(player.u, player.v) + 40 - cam.y) * a;
      shiftX -= shiftX * a; shiftY -= shiftY * a;
    }
  }

  // The zoom that fits the framed outline, at the current yaw, inside the room around the frame centre.
  function fitZoom() {
    const c = Math.cos(yaw), s = Math.sin(yaw);
    let x0 = Infinity, x1 = -Infinity, y0 = Infinity, y1 = -Infinity;
    for (const [u, v] of frame.outline) {
      const x = u - frame.cx, z = v * ZS - frame.cz, px = c * x - s * z, py = (s * x + c * z) * SP;
      x0 = Math.min(x0, px); x1 = Math.max(x1, px); y0 = Math.min(y0, py); y1 = Math.max(y1, py);
    }
    const roomX = 2 * Math.min(frame.x, 1 - frame.x) * W * frame.fill, roomY = 2 * Math.min(frame.y, 1 - frame.y) * H * frame.fill;
    return Math.min(1.35, Math.max(0.1, Math.min(roomX / (x1 - x0), roomY / (y1 - y0 + 60 * CP))));
  }

  function render(now) {
    lastRender = now;
    const c = Math.cos(yaw), s = Math.sin(yaw);
    const ox = Math.round(W / 2 + shiftX - (c * cam.x - s * cam.z) * K);
    const oy = Math.round(H / 2 + shiftY - ((s * cam.x + c * cam.z) * SP - cam.y * CP) * K);
    const ax = c * K, bx = -s * K, ay = s * SP * K, by = c * SP * K, gy = -CP * K, dzx = s * CP, dzz = c * CP;
    zb.fill(-1e9); pix.fill(EMPTY);
    // Ground points sit 2 units apart in u and 2*ZS in z; the splat must cover that gap on screen.
    const splat = Math.max(1, Math.min(3, Math.ceil(Math.max(2 * K, 2 * ZS * SP * K) - 0.1)));
    const tIntro = params.has("intro") ? +params.get("intro") : (now - introStart) / 1000;
    const intro = introOn && tIntro < maxDelay + 0.7;
    const drop = intro ? 140 : 0;
    visited = 0;
    for (let c = 0; c + 1 < chunkStart.length; c++) {
      const bx0 = chunkBox[c * 6], bx1 = chunkBox[c * 6 + 1], by0 = chunkBox[c * 6 + 2] - drop, by1 = chunkBox[c * 6 + 3];
      const bz0 = chunkBox[c * 6 + 4], bz1 = chunkBox[c * 6 + 5];
      const xa = ax * bx0, xb = ax * bx1, za = bx * bz0, zb2 = bx * bz1;
      const minX = ox + Math.min(xa, xb) + Math.min(za, zb2), maxX = ox + Math.max(xa, xb) + Math.max(za, zb2);
      const ya = ay * bx0, yb = ay * bx1, wa = by * bz0, wb = by * bz1, ga = gy * by0, gb = gy * by1;
      const minY = oy + Math.min(ya, yb) + Math.min(wa, wb) + Math.min(ga, gb), maxY = oy + Math.max(ya, yb) + Math.max(wa, wb) + Math.max(ga, gb);
      if (maxX < 0 || maxY < 0 || minX >= W || minY >= H) continue;
      visited += chunkStart[c + 1] - chunkStart[c];
      for (let i = chunkStart[c], end = chunkStart[c + 1]; i < end; i++) {
      let y = Y[i];
      if (intro) {
        const age = tIntro - delayOf(i);
        if (age < 0) continue;
        if (age < 0.6) { const q = 1 - age / 0.6; y -= q * q * 140; }
      }
      if (y < -1) continue;
      const x = X[i], z = Z[i];
      const fx = ox + ax * x + bx * z, fy = oy + ay * x + by * z + gy * y;
      if (fx < 0 || fy < 0 || fx >= W || fy >= H) continue;
      const sx = fx | 0, sy = fy | 0, d = dzx * x + dzz * z + y * SP;
      let sh = (S[i] * 3 + BAYER[(sx & 3) | ((sy & 3) << 2)]) | 0;
      if (sh > 3) sh = 3;
      const p = M[i] * 4 + sh + (focus >= 0 && R[i] !== focus ? GREY : 0);
      const k = sy * W + sx;
      if (d > zb[k]) { zb[k] = d; pix[k] = p; }
      if (splat > 1) {
        for (let dy = 0; dy < splat && sy + dy < H; dy++) for (let dx = 0; dx < splat && sx + dx < W; dx++) {
          const q = k + dy * W + dx;
          if (d > zb[q]) { zb[q] = d; pix[q] = p; }
        }
      }
    }
    }
    fillHoles();
    if (!intro || tIntro > 0.4) drawPlayer(ox, oy, ax, bx, ay, by, gy, dzx, dzz, c, s);
    reveal = intro ? Math.max(0, tIntro - 0.55) * introSpeed : Infinity;
    compose(now / 1000, ox, oy, c, s);
    ctx.putImageData(img, 0, 0);
    lastC = c; lastS = s; lastOx = ox; lastOy = oy;
    onFrame();
  }

  // Canvas CSS pixels for the terrain top at (u, v), as drawn in the last frame.
  function project(u, v) {
    const x = u, z = v * ZS, y = sampleGrid(G.top, u, v);
    const fx = lastOx + K * (lastC * x - lastS * z), fy = lastOy + K * ((lastS * x + lastC * z) * SP - CP * y);
    return { x: (fx / W) * canvas.clientWidth, y: (fy / H) * canvas.clientHeight };
  }

  function fillHoles() {
    for (let sy = 1; sy < H - 1; sy++) for (let sx = 1; sx < W - 1; sx++) {
      const k = sy * W + sx, d = zb[k];
      const l = zb[k - 1], r = zb[k + 1], u = zb[k - W], dn = zb[k + W];
      if (l > d + OUTLINE_T && r > d + OUTLINE_T && Math.abs(l - r) < OUTLINE_T) { zb[k] = Math.min(l, r); pix[k] = pix[l < r ? k - 1 : k + 1]; }
      else if (u > d + OUTLINE_T && dn > d + OUTLINE_T && Math.abs(u - dn) < OUTLINE_T) { zb[k] = Math.min(u, dn); pix[k] = pix[u < dn ? k - W : k + W]; }
    }
  }

  function drawPlayer(ox, oy, ax, bx, ay, by, gy, dzx, dzz, c, s) {
    const x = player.u, z = player.v * ZS, y = groundY(player.u, player.v);
    const fx = Math.round(ox + ax * x + bx * z), fy = Math.round(oy + ay * x + by * z + gy * y);
    const fd = dzx * x + dzz * z + y * SP;
    for (let yy = -3; yy <= 3; yy++) for (let xx = -10; xx <= 10; xx++) {
      if ((xx * xx) / 100 + (yy * yy) / 9 > 1) continue;
      const sx = fx + xx, sy = fy + yy;
      if (sx < 0 || sy < 0 || sx >= W || sy >= H) continue;
      const k = sy * W + sx, p = pix[k];
      if (p < RESERVED && Math.abs(zb[k] - fd) < 30 && (p & 3) > 0) pix[k] = p - 1;
    }
    const vx = c * player.dirX - s * player.dirZ, vy = s * player.dirX + c * player.dirZ;
    const [row, flip] = SPRITE_ROW[FACING[((Math.round(Math.atan2(vy, vx) / (Math.PI / 4)) % 8) + 8) % 8]];
    const col = player.moving ? 1 + (Math.floor(player.t / 0.13) % 4) : 0;
    const scale = Math.max(0.5, K / 0.45), sw = Math.round(SPRITE_W * scale), shh = Math.round(SPRITE_H * scale);
    for (let r = 0; r < shh; r++) {
      const sy = fy - shh + 2 + r;
      if (sy < 0 || sy >= H) continue;
      const d = fd + ((shh - 2 - r) / (K * CP)) * SP + 6;
      for (let q = 0; q < sw; q++) {
        const sx = fx - (sw >> 1) + q;
        if (sx < 0 || sx >= W) continue;
        const qx = Math.min(SPRITE_W - 1, (q / scale) | 0), ry = Math.min(SPRITE_H - 1, (r / scale) | 0);
        const px = sheet[(row * SPRITE_H + ry) * SHEET_W + col * SPRITE_W + (flip ? SPRITE_W - 1 - qx : qx)];
        if (!px) continue;
        const k = sy * W + sx;
        if (d > zb[k]) { zb[k] = d; pix[k] = SPRITE_PX; spr[k] = px; }
        else if (((sx + sy) & 1) === 0) pix[k] = XRAY;
      }
    }
  }

  function compose(t, ox, oy, c, s) {
    const invK = 1 / K, invKS = 1 / (K * SP), dxs = c * invK, dzs = (-s * invK) / ZS;
    const solid = (q) => q !== EMPTY && q !== XRAY;
    const tFoam = t * 1.8, tA = t * 1.2, tB = t * 0.4, tC = t * 0.9, introWater = reveal !== Infinity;
    let cachedAt = -2, foam = false, level = 0;
    for (let sy = 0; sy < H; sy++) {
      const zr = (sy - oy) * invKS, xr0 = -ox * invK;
      let x = c * xr0 + s * zr, z = (-s * xr0 + c * zr) / ZS;
      for (let sx = 0; sx < W; sx++, x += dxs, z += dzs) {
      const k = sy * W + sx, p = pix[k];
      if (p === EMPTY) {
        if ((sx > 0 && solid(pix[k - 1])) || (sx < W - 1 && solid(pix[k + 1])) || (sy > 0 && solid(pix[k - W])) || (sy < H - 1 && solid(pix[k + W]))) { buf32[k] = OUT32; continue; }
        if (introWater && Math.hypot(x - player.u, (z - player.v) * ZS) > reveal) { buf32[k] = WATER32[1]; continue; }
        // Water is sampled on even columns and reused for the odd column next to it.
        if ((sx & 1) === 0 || cachedAt !== k - 1) {
          let dist = 99;
          if (x > -40 && z > -40 && x < G.W + 40 && z < G.H + 40) {
            const q = cellAt(x < 1 ? 1 : x > G.W - 2 ? G.W - 2 : x, z < 1 ? 1 : z > G.H - 2 ? G.H - 2 : z);
            if (q >= 0) dist = G.dist[q] * 2 + Math.max(0, -x, x - G.W, -z, z - G.H);
          }
          foam = dist < 10 && dist < 7 + 3 * fsin(tFoam + (x + z) * 0.03);
          level = 0.5 + (dist < 60 ? (1 - dist / 60) * 1.4 : 0);
          if (fsin(x * 0.05 + tA + fsin(z * 0.025 + tB) * 2) + fsin(z * 0.07 - tC + x * 0.01) > 1.55) level += 1.2;
        }
        cachedAt = k;
        if (foam) { buf32[k] = FOAM32; continue; }
        let i = Math.floor(level + BAYER[(sx & 3) | ((sy & 3) << 2)]);
        if (i > 3) i = 3;
        buf32[k] = WATER32[i];
        continue;
      }
      if (p === XRAY) { buf32[k] = OUT32; continue; }
      const d = zb[k] + OUTLINE_T;
      let near = -1;
      if (sx > 0 && zb[k - 1] > d) near = k - 1;
      else if (sx < W - 1 && zb[k + 1] > d) near = k + 1;
      else if (sy > 0 && zb[k - W] > d) near = k - W;
      else if (sy < H - 1 && zb[k + W] > d) near = k + W;
      if (near >= 0) { const q = pix[near]; buf32[k] = q < RESERVED ? INK[q] : OUT32; continue; }
      if (p === SPRITE_PX) { buf32[k] = spr[k]; continue; }
      const against = edgeAgainst[(p & (GREY - 1)) >> 2];
      if (against >= 0) {
        const dd = zb[k], is = (q) => q < RESERVED && ((q & (GREY - 1)) >> 2) === against;
        if ((sy < H - 1 && is(pix[k + W]) && Math.abs(zb[k + W] - dd) < OUTLINE_T) || (sx < W - 1 && is(pix[k + 1]) && Math.abs(zb[k + 1] - dd) < OUTLINE_T)) { buf32[k] = PAL[p & ~3]; continue; }
      }
      buf32[k] = PAL[p];
      }
    }
  }

  // The first 90 frames after the intro decide whether this device keeps the 3D view.
  let last = 0, raf = 0, timed = 0, timedMs = 0;
  // The next frame is requested first so a callback that pauses or destroys the view can cancel it.
  function loop(now) {
    raf = requestAnimationFrame(loop);
    const dt = Math.min(0.05, (now - last) / 1000 || 0); last = now;
    update(dt);
    const t0 = performance.now();
    render(now);
    if (timed < 90 && now - introStart > (maxDelay + 0.7) * 1000) {
      timedMs += performance.now() - t0;
      if (++timed === 90 && timedMs / 90 > 28) onSlow(timedMs / 90);
    }
  }

  resize();
  cam.x = player.u; cam.z = player.v * ZS; cam.y = groundY(player.u, player.v) + 40;
  introStart = performance.now();

  const onKeyDown = (e) => {
    if (paused || e.defaultPrevented || e.target.closest?.("input, textarea, select, [contenteditable]")) return;
    if (e.code === "KeyQ") targetYaw -= Math.PI / 4;
    else if (e.code === "KeyE") targetYaw += Math.PI / 4;
    else if (e.code === "KeyR") { introOn = true; introStart = performance.now(); }
  };
  // A press that moves under 6px is a click (walk); more is a drag (rotate).
  let drag = null;
  const onDown = (e) => { drag = { x: e.clientX, x0: e.clientX, y0: e.clientY, moved: false }; canvas.setPointerCapture(e.pointerId); };
  const onMove = (e) => {
    if (drag === null) return;
    if (Math.hypot(e.clientX - drag.x0, e.clientY - drag.y0) > 6) drag.moved = true;
    if (drag.moved) { targetYaw += (e.clientX - drag.x) * 0.008; yaw = targetYaw; }
    drag.x = e.clientX;
  };
  const onUp = (e) => {
    if (drag && !drag.moved) {
      const r = canvas.getBoundingClientRect();
      const hit = pick(((e.clientX - r.left) / r.width) * W, ((e.clientY - r.top) / r.height) * H);
      if (hit) walkTo(hit[0], hit[1]);
    }
    drag = null;
  };
  const onCancel = () => { drag = null; };
  const onWheel = (e) => {
    e.preventDefault();
    if (frame) zoom = Math.min(3, Math.max(0.5, zoom * Math.exp(-e.deltaY * 0.0015)));
    else K = Math.min(1.35, Math.max(0.1, K * Math.exp(-e.deltaY * 0.0015)));
  };
  const ro = new ResizeObserver(resize);
  ro.observe(canvas);
  addEventListener("keydown", onKeyDown);
  canvas.addEventListener("pointerdown", onDown);
  canvas.addEventListener("pointermove", onMove);
  canvas.addEventListener("pointerup", onUp);
  canvas.addEventListener("pointercancel", onCancel);
  canvas.addEventListener("wheel", onWheel, { passive: false });

  const buildMs = performance.now() - startedAt;
  if (params.has("sim")) {
    let pathMs = 0, picked = "";
    const walk = (u, v) => { const t = performance.now(); walkTo(u, v); pathMs = performance.now() - t; };
    if (params.has("walkto")) { const [u, v] = params.get("walkto").split(",").map(Number); walk(u, v); }
    if (params.has("click")) {
      render(introStart + 1e7);
      const [fx, fy] = params.get("click").split(",").map(Number), hit = pick(fx * W, fy * H);
      picked = hit ? ` pick=${hit[0].toFixed(0)},${hit[1].toFixed(0)}` : " pick=none";
      if (hit) walk(hit[0], hit[1]);
    }
    const corners = player.path.length;
    let now = introStart;
    for (let f = 0; f < +params.get("sim") * 60; f++) { now += 1000 / 60; update(1 / 60); }
    const t1 = performance.now();
    for (let f = 0; f < 10; f++) render(now);
    const reach = params.has("reach") ? ` reach ${reachByRegion()}` : "";
    onStatus(`sim${reach}${picked} path ${corners} corners ${pathMs.toFixed(1)}ms ${N} pts ${visited} drawn ${chunkStart.length - 1} chunks build ${buildMs.toFixed(0)}ms on ${builtIn} ${((performance.now() - t1) / 10).toFixed(1)}ms/frame u=${player.u.toFixed(0)} v=${player.v.toFixed(0)} ${W}x${H}`);
    const hold = () => { render(now); raf = requestAnimationFrame(hold); };
    raf = requestAnimationFrame(hold);
  } else {
    render(introStart);
    raf = requestAnimationFrame(loop);
  }

  return {
    points: N,
    walkTo,
    project,
    // Grey every region but `r` and keep walking inside it; null shows and opens the whole world.
    setFocus(r) {
      focus = r ?? -1;
      walkRegion = r ?? null;
      player.path = [];
    },
    // `outline` is the region's [u, v] points; x and y are the screen fractions its centre lands on.
    frameRegion(outline, { x = 0.5, y = 0.5, fill = 0.9 } = {}) {
      if (!outline?.length) { frame = null; return; }
      const us = outline.map((p) => p[0]), vs = outline.map((p) => p[1]);
      const cu = (Math.min(...us) + Math.max(...us)) / 2, cv = (Math.min(...vs) + Math.max(...vs)) / 2;
      frame = { outline, x, y, fill, cx: cu, cz: cv * ZS, cy: sampleGrid(G.top, cu, cv) };
      zoom = 1;
    },
    // Puts the player on the walkable cell nearest (u, v).
    place(u, v) {
      player.path = [];
      const found = walkable(u, v) ? [u, v] : nearestWalkable(u, v);
      if (found) [player.u, player.v] = found;
    },
    pause() {
      paused = true;
      cancelAnimationFrame(raf);
    },
    resume() {
      if (!paused) return;
      paused = false;
      last = 0;
      raf = requestAnimationFrame(loop);
    },
    destroy() {
      cancelAnimationFrame(raf);
      ro.disconnect();
      removeEventListener("keydown", onKeyDown);
      canvas.removeEventListener("pointerdown", onDown);
      canvas.removeEventListener("pointermove", onMove);
      canvas.removeEventListener("pointerup", onUp);
      canvas.removeEventListener("pointercancel", onCancel);
      canvas.removeEventListener("wheel", onWheel);
    },
  };
}
