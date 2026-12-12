// The cast that is not fish: six that walk, four that drift. Each is built from a few lines of points.
// A vertex: place, part | normal, how far out along its limb | hinge, phase | data place, round the limb, two spare.
import { Mesh } from "./shapes";
const PI: f32 = 3.14159265;

// parts: 0 shell, 1 leg, 2 claw, 3 eye, 4 feeler, 5 tail fan, 6 gut, 7 heart, 8 soft body, 9 scrap, 10 bell, 11 thread, 12 arm, 13 flipper, 14 tentacle
class Hand {
    solid: Mesh = new Mesh(16);
    glass: Mesh = new Mesh(16);
    m: Mesh = this.solid;
    hi: bool = false;
    part: f32 = 0; phase: f32 = 0;
    px: f32 = 0; py: f32 = 0; pz: f32 = 0;
    t2: f32 = 0; t3: f32 = 0;
    R: Array<f32> = [];

    of(part: f32, phase: f32, px: f32, py: f32, pz: f32, t2: f32 = 0, t3: f32 = 0): void {
        this.part = part; this.phase = phase; this.px = px; this.py = py; this.pz = pz; this.t2 = t2; this.t3 = t3;
        this.m = part == 0 || part == 10 ? this.glass : this.solid;
    }
    to(x: f32, y: f32, z: f32, up: f32, side: f32, w: f32, t0: f32): void {
        let r = this.R;
        r.push(x); r.push(y); r.push(z); r.push(up); r.push(side); r.push(w); r.push(t0);
    }
    put(x: f32, y: f32, z: f32, nx: f32, ny: f32, nz: f32, w: f32, t0: f32, t1: f32): void {
        let v = this.m.v;
        v.push(x); v.push(y); v.push(z); v.push(this.part);
        v.push(nx); v.push(ny); v.push(nz); v.push(w);
        v.push(this.px); v.push(this.py); v.push(this.pz); v.push(this.phase);
        v.push(t0); v.push(t1); v.push(this.t2); v.push(this.t3);
    }
    private cat(k: i32, i: i32, n: i32, f: f32): f32 {
        let r = this.R;
        let a = r[max(i - 1, 0) * 7 + k], b = r[i * 7 + k], c = r[min(i + 1, n - 1) * 7 + k], d = r[min(i + 2, n - 1) * 7 + k];
        return 0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f * f * f);
    }
    // a tube through the points, round or flat, with a lower side of its own and ribs if asked
    loft(steps: i32, seg: i32, ux: f32, uy: f32, uz: f32, belly: f32 = 1, ribs: f32 = 0, depth: f32 = 0): void {
        let n = this.R.length / 7;
        let at = this.m.count;
        let P: Array<f32> = [];
        for (let s = 0; s <= steps; s++) {
            let q = <f32>s / <f32>steps * <f32>(n - 1);
            let i = min(<i32>Mathf.floor(q), n - 2);
            let f = q - <f32>i;
            for (let k = 0; k < 7; k++) { P.push(this.cat(k, i, n, f)); }
        }
        for (let s = 0; s <= steps; s++) {
            let a = max(s - 1, 0) * 7, b = min(s + 1, steps) * 7, o = s * 7;
            let tx = P[b] - P[a], ty = P[b + 1] - P[a + 1], tz = P[b + 2] - P[a + 2];
            let l = Mathf.sqrt(tx * tx + ty * ty + tz * tz) + 1e-9;
            tx /= l; ty /= l; tz /= l;
            let sx = ty * uz - tz * uy, sy = tz * ux - tx * uz, sz = tx * uy - ty * ux;
            let m = Mathf.sqrt(sx * sx + sy * sy + sz * sz) + 1e-9;
            sx /= m; sy /= m; sz /= m;
            let vx = sy * tz - sz * ty, vy = sz * tx - sx * tz, vz = sx * ty - sy * tx;
            let up = Mathf.max(P[o + 3], 0.0002), side = Mathf.max(P[o + 4], 0.0002);
            let slope = (Mathf.max(P[b + 3], 0) - Mathf.max(P[a + 3], 0)) / l;
            let slope2 = (Mathf.max(P[b + 4], 0) - Mathf.max(P[a + 4], 0)) / l;
            if (ribs > 0) {
                let q = <f32>s / <f32>steps * ribs;
                let k = 1 - depth * Mathf.pow(1 - (q - Mathf.floor(q)), 2.0);
                up *= k; side *= k;
            }
            for (let c = 0; c <= seg; c++) {
                let g = <f32>c / <f32>seg * 2 * PI;
                let cs = Mathf.cos(g), sn = Mathf.sin(g);
                let u = up * (sn < 0 ? belly : <f32>1);
                let x = P[o] + vx * u * sn + sx * side * cs, y = P[o + 1] + vy * u * sn + sy * side * cs, z = P[o + 2] + vz * u * sn + sz * side * cs;
                let a1 = sn / u, b1 = cs / side;
                let r = Mathf.sqrt(a1 * a1 + b1 * b1);
                a1 /= r; b1 /= r;
                let back = -(slope * sn * sn + slope2 * cs * cs);
                let nx = vx * a1 + sx * b1 + tx * back, ny = vy * a1 + sy * b1 + ty * back, nz = vz * a1 + sz * b1 + tz * back;
                let nl = Mathf.sqrt(nx * nx + ny * ny + nz * nz) + 1e-9;
                this.put(x, y, z, nx / nl, ny / nl, nz / nl, P[o + 5], P[o + 6], <f32>c / <f32>seg);
            }
        }
        this.m.sheet(at, seg + 1, steps + 1);
        this.R = [];
    }
    ball(x: f32, y: f32, z: f32, rx: f32, ry: f32, rz: f32, w: f32, t0: f32, a: i32, b: i32): void {
        let at = this.m.count;
        for (let i = 0; i <= a; i++) {
            for (let j = 0; j <= b; j++) {
                let g = <f32>i / <f32>a * 2 * PI, h = <f32>j / <f32>b * PI;
                let nx = Mathf.cos(g) * Mathf.sin(h), ny = Mathf.cos(h), nz = Mathf.sin(g) * Mathf.sin(h);
                let qx = nx / rx, qy = ny / ry, qz = nz / rz;
                let l = Mathf.sqrt(qx * qx + qy * qy + qz * qz);
                this.put(x + nx * rx, y + ny * ry, z + nz * rz, qx / l, qy / l, qz / l, w, t0, <f32>j / <f32>b);
            }
        }
        this.m.sheet(at, b + 1, a + 1);
    }
    // six chambers along a line and a heart; the shader gives each its share
    organs(x0: f32, y0: f32, z0: f32, x1: f32, y1: f32, z1: f32, r: f32, hx: f32, hy: f32, hz: f32, hr: f32): void {
        if (!this.hi) { return; }
        for (let k = 0; k < 6; k++) {
            this.of(6, <f32>k, x0, y0, z0, y1 - y0, z1 - z0);
            this.ball(0, 0, 0, 1, 1, 1, r, x1 - x0, 14, 12);
        }
        this.of(7, 0, hx, hy, hz);
        this.ball(0, 0, 0, 1, 1, 1, hr, 0, 12, 8);
    }
    eye(x: f32, y: f32, z: f32, r: f32): void { this.of(3, 0, x, y, z); this.ball(x, y, z, r, r, r, 0, 0, this.hi ? 12 : 6, this.hi ? 8 : 4); }
    // a leg of three joints, hip to foot, carrying hours from h0 to h1
    leg(x0: f32, y0: f32, z0: f32, x1: f32, y1: f32, z1: f32, x2: f32, y2: f32, z2: f32, x3: f32, y3: f32, z3: f32, r: f32, phase: f32, h0: f32, h1: f32): void {
        this.of(1, phase, x0, y0, z0, z0 < 0 ? -1 : 1);
        let d = (h1 - h0) / 3;
        this.to(x0, y0, z0, r * 0.9, r * 0.8, 0.0, h0);
        this.to(x0 * 0.45 + x1 * 0.55, y0 * 0.45 + y1 * 0.55 + r * 0.6, z0 * 0.45 + z1 * 0.55, r * 1.15, r * 0.85, 0.18, h0 + d * 0.55);
        this.to(x1, y1, z1, r * 0.80, r * 0.66, 0.34, h0 + d);
        this.to(x1 * 0.4 + x2 * 0.6, y1 * 0.4 + y2 * 0.6, z1 * 0.4 + z2 * 0.6, r * 0.86, r * 0.66, 0.52, h0 + d * 1.6);
        this.to(x2, y2, z2, r * 0.58, r * 0.50, 0.68, h0 + d * 2);
        this.to(x2 * 0.5 + x3 * 0.5, y2 * 0.5 + y3 * 0.5, z2 * 0.5 + z3 * 0.5, r * 0.46, r * 0.36, 0.84, h0 + d * 2.5);
        this.to(x3, y3, z3, r * 0.06, r * 0.06, 1.0, h1);
        this.loft(this.hi ? 24 : 6, this.hi ? 8 : 4, 0, 1, 0);
    }
    // an arm, a hand and two fingers. s is the side, k the size of the hand, big 1 for the claw that waves
    claw(x0: f32, y0: f32, z0: f32, x1: f32, y1: f32, z1: f32, x2: f32, y2: f32, z2: f32, dx: f32, dy: f32, dz: f32, r: f32, k: f32, s: f32, big: f32): void {
        let hi = this.hi;
        this.of(2, s > 0 ? <f32>0 : <f32>0.5, x0, y0, z0, 0, big);
        this.to(x0, y0, z0, r * 0.8, r * 0.8, 0, 0); this.to((x0 + x1) / 2, (y0 + y1) / 2 + r * 0.3, (z0 + z1) / 2, r * 1.2, r, 0.2, 0);
        this.to(x1, y1, z1, r * 0.85, r * 0.8, 0.4, 0); this.to(x2, y2, z2, r * 0.75, r * 0.75, 0.6, 0);
        this.loft(hi ? 12 : 4, hi ? 8 : 4, 0, 1, 0);
        // the hand: a fat palm, then the finger that stays and the one that moves
        this.to(x2, y2, z2, 0.14 * k, 0.12 * k, 0.6, 0.0);
        this.to(x2 + dx * 0.16 * k, y2 + dy * 0.16 * k, z2 + dz * 0.16 * k, 0.24 * k, 0.17 * k, 0.65, 0.1);
        this.to(x2 + dx * 0.42 * k, y2 + dy * 0.42 * k, z2 + dz * 0.42 * k, 0.28 * k, 0.18 * k, 0.75, 0.3);
        this.to(x2 + dx * 0.60 * k, y2 + dy * 0.60 * k - 0.07 * k, z2 + dz * 0.60 * k, 0.17 * k, 0.13 * k, 0.8, 0.5);
        this.to(x2 + dx * 0.88 * k, y2 + dy * 0.88 * k - 0.10 * k, z2 + dz * 0.88 * k, 0.085 * k, 0.07 * k, 0.9, 0.8);
        this.to(x2 + dx * 1.10 * k, y2 + dy * 1.10 * k - 0.02 * k, z2 + dz * 1.10 * k, 0.012 * k, 0.012 * k, 1, 1);
        this.loft(hi ? 18 : 6, hi ? 12 : 5, 0, 1, 0);
        this.t2 = 1;
        this.to(x2 + dx * 0.46 * k, y2 + dy * 0.46 * k + 0.10 * k, z2 + dz * 0.46 * k, 0.12 * k, 0.10 * k, 0.75, 0.3);
        this.to(x2 + dx * 0.68 * k, y2 + dy * 0.68 * k + 0.17 * k, z2 + dz * 0.68 * k, 0.085 * k, 0.075 * k, 0.85, 0.6);
        this.to(x2 + dx * 0.92 * k, y2 + dy * 0.92 * k + 0.12 * k, z2 + dz * 0.92 * k, 0.055 * k, 0.05 * k, 0.9, 0.8);
        this.to(x2 + dx * 1.08 * k, y2 + dy * 1.08 * k + 0.01 * k, z2 + dz * 1.08 * k, 0.010 * k, 0.010 * k, 1, 1);
        this.loft(hi ? 12 : 4, hi ? 8 : 4, 0, 1, 0);
    }
    // a feeler that grows from its root; the points are for the longest
    feeler(x0: f32, y0: f32, z0: f32, x1: f32, y1: f32, z1: f32, x2: f32, y2: f32, z2: f32, r: f32): void {
        this.of(4, z0 < 0 ? 0 : 0.5, x0, y0, z0);
        this.to(x0, y0, z0, r, r, 0, 0); this.to(x1, y1, z1, r * 0.7, r * 0.7, 0.5, 0.5); this.to(x2, y2, z2, r * 0.25, r * 0.25, 1, 1);
        this.loft(this.hi ? 16 : 5, this.hi ? 6 : 3, 0, 1, 0.01);
    }
}

function rnd(n: f32): f32 { let s = Mathf.sin(n * 91.7 + 3.1) * 24634.6345; return s - Mathf.floor(s); }

function lobster(b: Hand): void {
    let hi = b.hi;
    // the tail: six plates, then the shield; the days run from the tail to the nose
    b.of(0, 0, 0.02, 0, 0);
    b.to(-0.335, -0.010, 0, 0.036, 0.048, 1.0, 0.00); b.to(-0.24, 0.002, 0, 0.052, 0.062, 0.70, 0.16); b.to(-0.12, 0.010, 0, 0.064, 0.070, 0.35, 0.36); b.to(0.0, 0.012, 0, 0.068, 0.072, 0.0, 0.55);
    b.loft(hi ? 48 : 12, hi ? 22 : 8, 0, 1, 0, 0.62, 6, 0.16);
    b.to(-0.015, 0.012, 0, 0.066, 0.070, 0, 0.55); b.to(0.03, 0.016, 0, 0.080, 0.082, 0, 0.62); b.to(0.12, 0.018, 0, 0.084, 0.084, 0, 0.76); b.to(0.20, 0.016, 0, 0.066, 0.064, 0, 0.89); b.to(0.245, 0.020, 0, 0.040, 0.036, 0, 0.96); b.to(0.315, 0.048, 0, 0.004, 0.005, 0, 1.0);
    b.loft(hi ? 26 : 8, hi ? 22 : 8, 0, 1, 0, 0.72);
    for (let k = -2; k < 3; k++) {
        let a = <f32>k * 0.50, c = Mathf.cos(a), s = Mathf.sin(a), l: f32 = k == 0 ? 0.135 : 0.125;
        b.of(5, 0, 0.02, 0, 0, <f32>k);
        b.to(-0.325, -0.010, 0.020 * s, 0.014, 0.014, 1.0, 0); b.to(-0.325 - l * 0.5 * c, -0.012, 0.02 * s - l * 0.55 * s, 0.009, 0.042, 1.25, 0.5); b.to(-0.325 - l * c, -0.014, 0.02 * s - l * s, 0.004, 0.034, 1.5, 0.92); b.to(-0.325 - l * 1.10 * c, -0.014, 0.02 * s - l * 1.10 * s, 0.001, 0.006, 1.6, 1);
        b.loft(hi ? 12 : 4, hi ? 10 : 4, 0, 1, 0);
    }
    for (let g = -1; g < 2; g += 2) {
        let s = <f32>g;
        for (let j = 0; j < 4; j++) {
            let q = <f32>j, x = 0.165 - 0.052 * q, f = 0.075 - 0.062 * q, h = (s < 0 ? <f32>0 : <f32>12) + q * 3;
            b.leg(x, -0.025, s * 0.050, x + f * 0.5, 0.022, s * 0.145, x + f * 0.9, -0.055, s * 0.205, x + f * 1.25, -0.135, s * 0.225, 0.0165, (j % 2 == (g < 0 ? 0 : 1) ? <f32>0 : <f32>0.5) + 0.05 * q, h, h + 3);
        }
        let k: f32 = g < 0 ? 0.255 : 0.215;
        b.claw(0.195, -0.010, s * 0.050, 0.262, 0.012, s * 0.125, 0.305, 0.006, s * 0.120, 0.98, 0.04, -0.06 * s, 0.021, k, s, 0);
        b.feeler(0.262, 0.030, s * 0.020, 0.42, 0.22, s * 0.16, 0.02, 0.42, s * 0.34, 0.0062);
        b.eye(0.258, 0.052, s * 0.032, 0.0125);
    }
    b.organs(-0.30, 0.004, 0, 0.14, 0.010, 0, 0.036, 0.085, 0.062, 0, 0.018);
}

// a shield seen from above: back x, front x, half width, height
function shield(b: Hand, x0: f32, x1: f32, w: f32, h: f32, front: f32, back: f32, y: f32): void {
    let l = x1 - x0;
    b.of(0, 0, 0, 0, 0);
    b.to(x0, y - h * 0.15, 0, h * 0.10, w * back * 0.7, 0, 0.0); b.to(x0 + l * 0.06, y - h * 0.08, 0, h * 0.42, w * back, 0, 0.06); b.to(x0 + l * 0.28, y, 0, h * 0.86, w * (0.62 + 0.30 * back), 0, 0.28);
    b.to(x0 + l * 0.58, y, 0, h, w, 0, 0.58); b.to(x0 + l * 0.80, y - h * 0.02, 0, h * 0.82, w * (0.40 + 0.55 * front), 0, 0.80); b.to(x0 + l * 0.95, y - h * 0.10, 0, h * 0.46, w * front, 0, 0.95); b.to(x1, y - h * 0.16, 0, h * 0.06, w * front * 0.8, 0, 1.0);
    b.loft(b.hi ? 46 : 12, b.hi ? 30 : 10, 0, 1, 0, 0.62);
}

function redCrab(b: Hand): void {
    shield(b, -0.175, 0.165, 0.255, 0.115, 0.46, 0.34, 0.02);
    for (let g = -1; g < 2; g += 2) {
        let s = <f32>g;
        for (let j = 0; j < 4; j++) {
            let q = <f32>j, a = 0.55 - 0.42 * q, x = 0.075 - 0.062 * q, r: f32 = 0.90 + (j == 1 || j == 2 ? <f32>0.12 : <f32>0), h = (s < 0 ? <f32>0 : <f32>12) + q * 3;
            let c = Mathf.cos(a) * r, n = Mathf.sin(a) * r;
            b.leg(x, -0.03, s * (0.165 - 0.012 * q), x + 0.14 * n, 0.065, s * (0.16 + 0.155 * c), x + 0.25 * n, -0.035, s * (0.16 + 0.265 * c), x + 0.31 * n, -0.170, s * (0.16 + 0.315 * c), 0.0215, (j % 2 == (g < 0 ? 0 : 1) ? <f32>0 : <f32>0.5) + 0.06 * q, h, h + 3);
        }
        b.claw(0.115, -0.020, s * 0.150, 0.205, 0.008, s * 0.262, 0.258, -0.010, s * 0.215, 0.62, -0.10, -0.78 * s, 0.030, 0.225, s, 0);
        b.feeler(0.160, 0.020, s * 0.035, 0.30, 0.13, s * 0.10, 0.36, 0.31, s * 0.20, 0.0055);
        b.of(8, 0, 0, 0, 0); b.to(0.138, 0.040, s * 0.072, 0.012, 0.012, 0, 0); b.to(0.160, 0.078, s * 0.078, 0.010, 0.010, 0, 1); b.loft(hiN(b, 4, 2), hiN(b, 8, 4), 1, 0, 0);
        b.eye(0.164, 0.090, s * 0.079, 0.0185);
    }
    b.organs(0.035, 0.004, -0.185, 0.035, 0.004, 0.185, 0.044, -0.065, 0.045, 0, 0.026);
}
function hiN(b: Hand, a: i32, c: i32): i32 { return b.hi ? a : c; }

function spiderCrab(b: Hand): void {
    let hi = b.hi;
    b.of(0, 0, 0, 0, 0);
    b.to(-0.120, 0.0, 0, 0.012, 0.040, 0, 0); b.to(-0.100, 0.006, 0, 0.058, 0.082, 0, 0.12); b.to(-0.03, 0.012, 0, 0.082, 0.112, 0, 0.42); b.to(0.04, 0.010, 0, 0.066, 0.086, 0, 0.70); b.to(0.092, 0.006, 0, 0.038, 0.044, 0, 0.90); b.to(0.150, 0.014, 0, 0.004, 0.012, 0, 1);
    b.loft(hi ? 40 : 10, hi ? 24 : 8, 0, 1, 0, 0.66);
    for (let g = -1; g < 2; g += 2) {
        let s = <f32>g;
        for (let j = 0; j < 4; j++) {
            let q = <f32>j, a = 0.78 - 0.52 * q, x = 0.045 - 0.038 * q, h = (s < 0 ? <f32>0 : <f32>12) + q * 3;
            let c = Mathf.cos(a), n = Mathf.sin(a), r: f32 = j == 0 ? 0.94 : j == 3 ? 0.90 : 1.06;
            b.leg(x, 0.0, s * 0.080, x + 0.22 * n * r, 0.205, s * (0.08 + 0.21 * c * r), x + 0.40 * n * r, 0.070, s * (0.08 + 0.40 * c * r), x + 0.47 * n * r, -0.235, s * (0.08 + 0.47 * c * r), 0.0165, (j % 2 == (g < 0 ? 0 : 1) ? <f32>0 : <f32>0.5) + 0.06 * q, h, h + 3);
        }
        b.claw(0.085, -0.010, s * 0.055, 0.230, 0.030, s * 0.175, 0.350, -0.055, s * 0.120, 0.80, -0.50, -0.34 * s, 0.0155, 0.135, s, 0);
        b.feeler(0.125, 0.020, s * 0.018, 0.25, 0.12, s * 0.07, 0.33, 0.27, s * 0.15, 0.0048);
        b.eye(0.098, 0.044, s * 0.038, 0.0135);
    }
    b.organs(-0.005, 0.006, -0.078, -0.005, 0.006, 0.078, 0.034, -0.060, 0.036, 0, 0.018);
}

function decorator(b: Hand): void {
    let hi = b.hi;
    b.of(0, 0, 0, 0, 0);
    b.to(-0.165, 0.0, 0, 0.012, 0.06, 0, 0); b.to(-0.140, 0.008, 0, 0.074, 0.122, 0, 0.10); b.to(-0.05, 0.016, 0, 0.104, 0.150, 0, 0.36); b.to(0.05, 0.012, 0, 0.078, 0.098, 0, 0.64); b.to(0.12, 0.010, 0, 0.044, 0.048, 0, 0.86); b.to(0.190, 0.018, 0, 0.005, 0.016, 0, 1);
    b.loft(hi ? 40 : 10, hi ? 24 : 8, 0, 1, 0, 0.62);
    for (let g = -1; g < 2; g += 2) {
        let s = <f32>g;
        for (let j = 0; j < 4; j++) {
            let q = <f32>j, a = 0.72 - 0.50 * q, x = 0.055 - 0.050 * q, h = (s < 0 ? <f32>0 : <f32>12) + q * 3, c = Mathf.cos(a), n = Mathf.sin(a);
            b.leg(x, -0.01, s * 0.100, x + 0.15 * n, 0.095, s * (0.10 + 0.14 * c), x + 0.26 * n, -0.005, s * (0.10 + 0.25 * c), x + 0.31 * n, -0.175, s * (0.10 + 0.30 * c), 0.0195, (j % 2 == (g < 0 ? 0 : 1) ? <f32>0 : <f32>0.5) + 0.06 * q, h, h + 3);
        }
        b.claw(0.100, -0.015, s * 0.070, 0.190, 0.010, s * 0.150, 0.250, -0.025, s * 0.110, 0.86, -0.28, -0.40 * s, 0.018, 0.150, s, 0);
        b.feeler(0.165, 0.022, s * 0.018, 0.28, 0.12, s * 0.08, 0.34, 0.27, s * 0.16, 0.005);
        b.eye(0.128, 0.052, s * 0.040, 0.0145);
    }
    // what it wears: a piece for each part of what it took, stuck on as they came
    let N = hi ? 64 : 20;
    for (let k = 0; k < N; k++) {
        let q = <f32>k, f = (q + 0.5) / <f32>N, z = (rnd(q) * 2 - 1), x = -0.145 + 0.235 * rnd(q + 31);
        let w: f32 = x < -0.02 ? 0.140 : 0.140 - (x + 0.02) * 0.62, h: f32 = x < -0.02 ? 0.098 : 0.098 - (x + 0.02) * 0.42;
        let pz = z * w * 0.95, py = 0.014 + h * Mathf.sqrt(Mathf.max(1 - z * z * 0.92, 0.05)), leg = k % 5 == 4;
        if (leg) { let s: f32 = k % 2 == 0 ? -1 : 1; x = -0.12 + 0.30 * rnd(q + 7); pz = s * (0.20 + 0.06 * rnd(q + 9)); py = 0.085; }
        b.of(9, rnd(q + 3), x, py, pz);
        let a = rnd(q + 13) * 6.28, t = rnd(q + 17);
        if (k % 3 != 1) {
            let r: f32 = (0.018 + 0.022 * t) * (hi ? <f32>1 : <f32>1.45);
            b.ball(x, py + r * 0.5, pz, r, r * (1.0 + 0.8 * rnd(q + 23)), r, 0.25, f, hi ? 9 : 5, hi ? 6 : 4);
        } else {
            let l = 0.08 + 0.10 * t, cx = Mathf.cos(a) * 0.35 - 0.2, cz = Mathf.sin(a) * 0.35 + z * 0.4;
            b.to(x, py - 0.01, pz, 0.006, 0.010, 0, f); b.to(x + cx * l * 0.5, py + l * 0.6, pz + cz * l * 0.5, 0.004, 0.019, 0.6, f); b.to(x + cx * l, py + l, pz + cz * l, 0.001, 0.003, 1, f);
            b.loft(hi ? 8 : 3, hi ? 6 : 4, 1, 0, 0.3);
        }
    }
    b.organs(-0.035, 0.008, -0.108, -0.035, 0.008, 0.108, 0.040, -0.095, 0.045, 0, 0.022);
}

function fiddler(b: Hand): void {
    shield(b, -0.155, 0.135, 0.215, 0.105, 0.86, 0.50, 0.01);
    let hi = b.hi;
    for (let g = -1; g < 2; g += 2) {
        let s = <f32>g;
        for (let j = 0; j < 4; j++) {
            let q = <f32>j, a = 0.45 - 0.40 * q, x = 0.060 - 0.058 * q, h = (s < 0 ? <f32>0 : <f32>12) + q * 3, c = Mathf.cos(a), n = Mathf.sin(a);
            b.leg(x, -0.03, s * 0.140, x + 0.12 * n, 0.060, s * (0.14 + 0.130 * c), x + 0.21 * n, -0.030, s * (0.14 + 0.225 * c), x + 0.26 * n, -0.165, s * (0.14 + 0.270 * c), 0.0185, (j % 2 == (g < 0 ? 0 : 1) ? <f32>0 : <f32>0.5) + 0.06 * q, h, h + 3);
        }
        // eyes on poles, to see over the sand
        b.of(8, 0, 0, 0, 0); b.to(0.115, 0.050, s * 0.058, 0.010, 0.010, 0, 0); b.to(0.132, 0.120, s * 0.066, 0.0075, 0.0075, 0, 0.5); b.to(0.136, 0.178, s * 0.070, 0.0085, 0.0085, 0, 1); b.loft(hiN(b, 8, 3), hiN(b, 8, 4), 1, 0, 0);
        b.eye(0.137, 0.190, s * 0.071, 0.0165);
        b.feeler(0.132, 0.015, s * 0.026, 0.25, 0.10, s * 0.08, 0.32, 0.22, s * 0.16, 0.005);
    }
    // one claw as big as the rest of it, one for eating
    b.claw(0.090, -0.020, 0.120, 0.205, -0.010, 0.215, 0.262, -0.005, 0.165, 0.30, -0.02, -0.95, 0.034, 0.390, 1, 1);
    b.claw(0.095, -0.030, -0.110, 0.165, -0.035, -0.165, 0.205, -0.050, -0.120, 0.60, 0.15, 0.65, 0.016, 0.085, -1, 2);
    b.organs(0.0, 0.0, -0.160, 0.0, 0.0, 0.160, 0.042, -0.085, 0.040, 0, 0.024);
}

function hermit(b: Hand): void {
    let hi = b.hi;
    // the shell grows as it turns: the days are laid down along it
    b.of(0, 0, 0, 0, 0);
    let T: f32 = 3.15, n = 26;
    for (let k = 0; k <= n; k++) {
        let f = <f32>k / <f32>n, g = (1 - f) * T, e = Mathf.exp(-g * 0.62), a = 0.55 - g * 2 * PI, r = 0.142 * e, t = 0.150 * e;
        let up = 0.330 * (1 - e);
        // round an axis that leans back and up
        let cx = Mathf.cos(a) * r, cz = Mathf.sin(a) * r;
        b.to(-0.030 + cx * 0.80 - up * 0.62, 0.055 + cx * 0.50 + up * 0.80, cz, t, t * 1.02, 0, f);
    }
    b.loft(hi ? 120 : 34, hi ? 18 : 7, -0.62, 0.80, 0);
    b.of(8, 0, 0, 0, 0);
    b.to(-0.02, 0.01, 0.02, 0.095, 0.10, 0, 0); b.to(0.09, -0.015, 0.01, 0.078, 0.086, 0, 0.5); b.to(0.17, -0.012, 0, 0.048, 0.056, 0, 0.8); b.to(0.225, -0.004, 0, 0.010, 0.016, 0, 1);
    b.loft(hi ? 14 : 5, hi ? 16 : 7, 0, 1, 0);
    for (let g = -1; g < 2; g += 2) {
        let s = <f32>g;
        for (let j = 0; j < 2; j++) {
            let q = <f32>j, a = 0.62 - 0.62 * q, x = 0.110 - 0.055 * q, h = (s < 0 ? <f32>0 : <f32>12) + q * 6, c = Mathf.cos(a), n2 = Mathf.sin(a);
            b.leg(x, -0.02, s * 0.065, x + 0.17 * n2, 0.050, s * (0.07 + 0.145 * c), x + 0.29 * n2, -0.045, s * (0.07 + 0.235 * c), x + 0.36 * n2, -0.165, s * (0.07 + 0.275 * c), 0.0235, (j % 2 == (g < 0 ? 0 : 1) ? <f32>0 : <f32>0.5), h, h + 6);
        }
        b.claw(0.150, -0.030, s * 0.055, 0.225, -0.020, s * 0.115, 0.268, -0.045, s * 0.085, 0.92, -0.18, -0.25 * s, 0.024, g < 0 ? 0.215 : 0.150, s, 0);
        b.feeler(0.205, 0.015, s * 0.022, 0.36, 0.17, s * 0.12, 0.42, 0.36, s * 0.26, 0.005);
        b.of(8, 0, 0, 0, 0); b.to(0.185, 0.018, s * 0.026, 0.009, 0.009, 0, 0); b.to(0.218, 0.078, s * 0.034, 0.007, 0.007, 0, 1); b.loft(hiN(b, 4, 2), hiN(b, 8, 4), 1, 0, 0);
        b.eye(0.220, 0.088, s * 0.035, 0.0135);
    }
    b.organs(-0.02, -0.005, 0, 0.17, -0.012, 0, 0.034, 0.030, 0.050, 0, 0.018);
}

function turtle(b: Hand): void {
    let hi = b.hi;
    b.of(0, 0, 0, 0, 0);
    b.to(-0.315, -0.012, 0, 0.006, 0.020, 0, 0.0); b.to(-0.255, 0.000, 0, 0.044, 0.108, 0, 0.11); b.to(-0.13, 0.012, 0, 0.088, 0.196, 0, 0.33); b.to(0.02, 0.016, 0, 0.106, 0.232, 0, 0.59); b.to(0.14, 0.010, 0, 0.086, 0.206, 0, 0.80); b.to(0.215, 0.002, 0, 0.050, 0.130, 0, 0.94); b.to(0.245, 0.0, 0, 0.020, 0.060, 0, 1);
    b.loft(hi ? 48 : 14, hi ? 36 : 12, 0, 1, 0, 0.42);
    b.of(8, 0, 0, 0, 0, 1);
    b.to(0.17, 0.0, 0, 0.044, 0.060, 0, 0); b.to(0.26, 0.012, 0, 0.040, 0.044, 0, 0.3); b.to(0.335, 0.026, 0, 0.056, 0.054, 0, 0.6); b.to(0.395, 0.016, 0, 0.038, 0.034, 0, 0.85); b.to(0.430, -0.002, 0, 0.006, 0.008, 0, 1);
    b.loft(hi ? 20 : 8, hi ? 18 : 8, 0, 1, 0, 0.85);
    for (let g = -1; g < 2; g += 2) {
        let s = <f32>g;
        b.eye(0.362, 0.034, s * 0.043, 0.0125);
        b.of(13, 0, 0.150, -0.008, s * 0.150, s, 1);
        b.to(0.130, -0.008, s * 0.130, 0.026, 0.062, 0, 0); b.to(0.190, -0.012, s * 0.250, 0.020, 0.058, 0.30, 0.3); b.to(0.165, -0.016, s * 0.370, 0.013, 0.058, 0.62, 0.6); b.to(0.065, -0.020, s * 0.470, 0.007, 0.040, 0.88, 0.85); b.to(-0.020, -0.022, s * 0.520, 0.001, 0.006, 1, 1);
        b.loft(hi ? 18 : 7, hi ? 12 : 6, 0, 1, 0);
        b.of(13, 0.5, -0.210, -0.010, s * 0.110, s, 0.35);
        b.to(-0.195, -0.010, s * 0.095, 0.020, 0.042, 0, 0); b.to(-0.265, -0.014, s * 0.165, 0.013, 0.050, 0.5, 0.5); b.to(-0.355, -0.018, s * 0.215, 0.002, 0.014, 1, 1);
        b.loft(hi ? 12 : 5, hi ? 10 : 6, 0, 1, 0);
    }
    b.of(8, 0, 0, 0, 0, 1); b.to(-0.28, -0.012, 0, 0.018, 0.022, 0, 0); b.to(-0.36, -0.020, 0, 0.002, 0.002, 0, 1); b.loft(hiN(b, 6, 2), hiN(b, 8, 4), 0, 1, 0);
    b.organs(-0.22, 0.012, 0, 0.14, 0.014, 0, 0.044, 0.075, 0.070, 0, 0.026);
}

function octopus(b: Hand): void {
    let hi = b.hi;
    // it goes bag first, arms behind
    b.of(0, 0, 0, 0, 0);
    b.to(-0.010, 0.0, 0, 0.050, 0.062, 0, 0.0); b.to(0.050, 0.012, 0, 0.058, 0.066, 0, 0.12); b.to(0.095, 0.026, 0, 0.060, 0.062, 0, 0.24); b.to(0.19, 0.048, 0, 0.112, 0.104, 0, 0.48); b.to(0.31, 0.058, 0, 0.122, 0.112, 0, 0.74); b.to(0.40, 0.046, 0, 0.082, 0.076, 0, 0.92); b.to(0.440, 0.036, 0, 0.006, 0.006, 0, 1);
    b.loft(hi ? 44 : 14, hi ? 24 : 10, 0, 1, 0);
    for (let g = -1; g < 2; g += 2) { b.of(8, 0, 0, 0, 0); b.ball(0.045, 0.052, <f32>g * 0.046, 0.030, 0.028, 0.026, 0, 0.4, hi ? 12 : 6, hi ? 8 : 4); b.eye(0.045, 0.062, <f32>g * 0.062, 0.0165); }
    for (let k = 0; k < 8; k++) {
        let a = (<f32>k + 0.5) / 8 * 2 * PI, c = Mathf.cos(a), s = Mathf.sin(a), h = <f32>k * 3, l = 0.94 + 0.12 * rnd(<f32>k);
        b.of(12, <f32>k / 8, -0.005, 0, 0, s, c);
        b.to(0.010, s * 0.030, c * 0.036, 0.030, 0.030, 0.0, h); b.to(-0.07, s * 0.085, c * 0.092, 0.029, 0.028, 0.16, h + 0.5); b.to(-0.17 * l, s * 0.135, c * 0.145, 0.0235, 0.023, 0.34, h + 1); b.to(-0.28 * l, s * 0.150, c * 0.165, 0.018, 0.018, 0.54, h + 1.6); b.to(-0.39 * l, s * 0.130, c * 0.145, 0.0125, 0.0125, 0.74, h + 2.2); b.to(-0.48 * l, s * 0.105, c * 0.115, 0.007, 0.007, 0.90, h + 2.7); b.to(-0.53 * l, s * 0.110, c * 0.120, 0.0008, 0.0008, 1, h + 3);
        b.loft(hi ? 34 : 9, hi ? 10 : 5, 0, s, c);
    }
    b.organs(0.10, 0.030, 0, 0.375, 0.046, 0, 0.044, 0.215, 0.112, 0, 0.024);
}

function nautilus(b: Hand): void {
    let hi = b.hi;
    b.of(0, 0, 0, 0, 0);
    // a tube that winds in its own plane, growing three times wider with each turn
    let T: f32 = 1.95, n = 22;
    for (let k = 0; k <= n; k++) {
        let f = <f32>k / <f32>n, g = (1 - f) * T, e = Mathf.exp(-g * 1.08), a = -1.22 - g * 2 * PI, r = 0.205 * e;
        b.to(-0.085 + Mathf.cos(a) * r, 0.120 + Mathf.sin(a) * r, 0, 0.176 * e, 0.138 * e, 0, f);
    }
    b.loft(hi ? 110 : 30, hi ? 22 : 9, 0.001, 0.002, 1);
    b.of(8, 0, 0, 0, 0);
    b.to(-0.06, -0.078, 0, 0.140, 0.118, 0, 0); b.to(0.060, -0.075, 0, 0.138, 0.116, 0, 0.4); b.to(0.160, -0.085, 0, 0.098, 0.086, 0, 0.8); b.to(0.225, -0.095, 0, 0.040, 0.040, 0, 1);
    b.loft(hi ? 14 : 6, hi ? 16 : 8, 0, 1, 0);
    // the hood, spotted, that shuts the door
    b.of(8, 0, 0, 0, 0, 2);
    b.to(-0.040, 0.070, 0, 0.034, 0.085, 0, 0); b.to(0.070, 0.056, 0, 0.044, 0.112, 0, 0.5); b.to(0.180, 0.002, 0, 0.034, 0.078, 0, 0.9); b.to(0.232, -0.038, 0, 0.006, 0.014, 0, 1);
    b.loft(hi ? 12 : 5, hi ? 14 : 7, 0, 1, 0);
    for (let g = -1; g < 2; g += 2) { b.of(8, 0, 0, 0, 0); b.ball(0.112, -0.052, <f32>g * 0.104, 0.040, 0.040, 0.020, 0, 0.2, hi ? 14 : 6, hi ? 9 : 4); b.eye(0.114, -0.052, <f32>g * 0.118, 0.0160); }
    for (let k = 0; k < 24; k++) {
        let q = <f32>k, a = q * 2.399, r = Mathf.sqrt((q + 0.5) / 24), y = -0.088 + 0.052 * r * Mathf.sin(a), z = 0.055 * r * Mathf.cos(a);
        b.of(14, rnd(q), 0.205, y, z, q);
        b.to(0.205, y, z, 0.0085, 0.0085, 0, q); b.to(0.300, y * 1.15 - 0.010, z * 1.6, 0.0070, 0.0070, 0.4, q); b.to(0.395, y * 1.35 - 0.045 * rnd(q + 3), z * 2.3, 0.0052, 0.0052, 0.75, q); b.to(0.465, y * 1.5 - 0.10 * rnd(q + 5), z * 2.7, 0.001, 0.001, 1, q);
        b.loft(hi ? 12 : 4, hi ? 6 : 3, 0, 1, 0.01);
    }
    b.organs(-0.05, -0.080, 0, 0.165, -0.085, 0, 0.050, 0.020, 0.0, 0, 0.024);
}

function siphonophore(b: Hand): void {
    let hi = b.hi;
    b.of(8, 0, 0, 0, 0, 3);
    b.ball(0.500, 0.010, 0, 0.032, 0.026, 0.022, 0, 0, hi ? 12 : 7, hi ? 10 : 5);
    b.to(0.480, 0, 0, 0.008, 0.008, 0, 0); b.to(0.10, 0, 0, 0.0085, 0.0085, 0, 0.3); b.to(-0.35, 0, 0, 0.0065, 0.0065, 0, 0.7); b.to(-0.86, 0, 0, 0.0015, 0.0015, 0, 1);
    b.loft(hi ? 60 : 20, hi ? 7 : 4, 0, 1, 0);
    // twenty-four bells that swim, one an hour
    for (let k = 0; k < 24; k++) {
        let q = <f32>k, x = 0.450 - q * 0.0150, s: f32 = k % 2 == 0 ? 1 : -1, a = s * 0.95 + 1.5708 + 0.18 * Mathf.sin(q * 1.7), dy = Mathf.sin(a), dz = Mathf.cos(a);
        b.of(10, rnd(q), x, 0, 0, q);
        b.to(x, dy * 0.006, dz * 0.006, 0.006, 0.006, 0, q); b.to(x - 0.004, dy * 0.030, dz * 0.030, 0.026, 0.026, 0.35, q); b.to(x - 0.012, dy * 0.062, dz * 0.062, 0.031, 0.031, 0.75, q); b.to(x - 0.018, dy * 0.085, dz * 0.085, 0.024, 0.024, 1, q);
        b.loft(hi ? 10 : 4, hi ? 12 : 6, 1, 0, 0);
    }
    // ninety-three bodies that eat, one a day, each with a line out
    let step = hi ? 1 : 3;
    for (let k = 0; k < 93; k += step) {
        let q = <f32>k, f = q / 92, x = 0.085 - f * 0.93, t = 1 - 0.62 * f, a = q * 2.4, dz = Mathf.sin(a) * 0.030 * t;
        b.of(8, 0, 0, 0, 0, 4);
        b.ball(x, -0.016 * t, dz * 0.5, 0.010 * t, 0.018 * t, 0.010 * t, 0, f, hi ? 7 : 4, hi ? 5 : 3);
        b.of(11, rnd(q), x, -0.02 * t, dz, q);
        b.to(x, -0.018 * t, dz * 0.6, 0.0030, 0.0030, 0, f); b.to(x - 0.020, -0.11, dz * 1.6, 0.0020, 0.0020, 0.45, f); b.to(x - 0.055, -0.24, dz * 2.6, 0.0007, 0.0007, 1, f);
        b.loft(hi ? 9 : 3, 3, 1, 0, 0.1);
    }
    b.organs(0.085, 0.012, 0, -0.82, 0.012, 0, 0.013, 0.470, -0.030, 0, 0.018);
}

// kinds 10 to 19, in the order the page names them
export function buildBeast(kind: i32, hi: bool): Array<Mesh> {
    let b = new Hand();
    b.hi = hi;
    if (kind == 10) { lobster(b); }
    else if (kind == 11) { redCrab(b); }
    else if (kind == 12) { spiderCrab(b); }
    else if (kind == 13) { decorator(b); }
    else if (kind == 14) { fiddler(b); }
    else if (kind == 15) { hermit(b); }
    else if (kind == 16) { turtle(b); }
    else if (kind == 17) { octopus(b); }
    else if (kind == 18) { nautilus(b); }
    else { siphonophore(b); }
    return [b.solid, b.glass];
}
