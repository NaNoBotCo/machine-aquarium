// Every shape in the sea, built from numbers when it starts.
const PI: f32 = 3.14159265;

export class Mesh {
    v: Array<f32> = [];
    i: Array<i32> = [];
    stride: i32;

    constructor(stride: i32) { this.stride = stride; }
    get count(): i32 { return this.v.length / this.stride; }
    tri(a: i32, b: i32, c: i32): void { this.i.push(a); this.i.push(b); this.i.push(c); }
    // a sheet of points laid out row by row
    sheet(at: i32, across: i32, rows: i32): void {
        for (let r = 0; r < rows - 1; r++) {
            for (let c = 0; c < across - 1; c++) {
                let a = at + r * across + c;
                this.tri(a, a + across, a + 1);
                this.tri(a + 1, a + across, a + across + 1);
            }
        }
    }
    g(a: f32, b: f32, part: f32, d: f32): void { this.v.push(a); this.v.push(b); this.v.push(part); this.v.push(d); }
}

// skin: tail, body, back fin, side fins. The shader gives each point its place from the caller's numbers.
export function buildSkin(hi: bool): Mesh {
    let m = new Mesh(4);
    let tu = hi ? 8 : 4, tv = hi ? 16 : 8;
    let at = m.count;
    for (let a = 0; a <= tu; a++) { for (let b = 0; b <= tv; b++) { m.g(<f32>a / <f32>tu, <f32>b / <f32>tv * 2 - 1, 1, 0); } }
    m.sheet(at, tv + 1, tu + 1);
    // nine rings of four, so that one caller can be a stack of nine machines
    let us: Array<f32> = [];
    if (hi) {
        for (let k = 0; k < 9; k++) { us.push((<f32>k + 0.001) / 9); us.push((<f32>k + 0.085) / 9); us.push((<f32>k + 0.36) / 9); us.push((<f32>k + 0.64) / 9); us.push((<f32>k + 0.915) / 9); }
        us.push(0.9995);
    } else {
        us.push(0);
        for (let k = 0; k < 9; k++) { us.push((<f32>k + 0.085) / 9); us.push((<f32>k + 0.915) / 9); }
        us.push(0.9995);
    }
    let seg = hi ? 24 : 8;
    at = m.count;
    for (let a = 0; a < us.length; a++) { for (let b = 0; b <= seg; b++) { m.g(us[a], <f32>b / <f32>seg * 2 * PI + (hi ? <f32>0 : PI / 4), 0, 0); } }
    for (let a = 0; a < us.length - 1; a++) {
        for (let b = 0; b < seg; b++) {
            let p = at + a * (seg + 1) + b;
            m.tri(p, p + seg + 1, p + 1);
            m.tri(p + 1, p + seg + 1, p + seg + 2);
        }
    }
    let du = hi ? 48 : 24, dv = hi ? 3 : 1;
    at = m.count;
    for (let a = 0; a <= du; a++) { for (let b = 0; b <= dv; b++) { m.g(<f32>a / <f32>du, <f32>b / <f32>dv, 2, 0); } }
    m.sheet(at, dv + 1, du + 1);
    for (let side = -1; side < 2; side += 2) {
        let pu = hi ? 6 : 2, pv = hi ? 4 : 1;
        at = m.count;
        for (let a = 0; a <= pu; a++) { for (let b = 0; b <= pv; b++) { m.g(<f32>a / <f32>pu, <f32>b / <f32>pv, 3, <f32>side); } }
        m.sheet(at, pv + 1, pu + 1);
    }
    return m;
}

// inside: eyes, 93 vertebrae, six chambers, a heart
export function buildInside(hi: bool): Mesh {
    let m = new Mesh(4);
    let ball = (m: Mesh, part: f32, d: f32, a: i32, b: i32): void => {
        let at = m.count;
        for (let i = 0; i <= a; i++) { for (let j = 0; j <= b; j++) { m.g(<f32>i / <f32>a * 2 * PI, <f32>j / <f32>b * PI, part, d); } }
        m.sheet(at, b + 1, a + 1);
    };
    ball(m, 4, 1, hi ? 14 : 6, hi ? 10 : 4);
    ball(m, 4, -1, hi ? 14 : 6, hi ? 10 : 4);
    let step = hi ? 1 : 4;
    let seg = hi ? 6 : 3;
    let at = m.count;
    let rings = 0;
    for (let d = 0; d < 93; d += step) {
        // valley, rise, crest, fall
        for (let k = 0; k < (hi ? 3 : 1); k++) {
            let off: f32 = hi ? <f32>(k - 1) * 0.30 : 0;
            for (let b = 0; b <= seg; b++) { m.g(off, <f32>b / <f32>seg * 2 * PI, 5, <f32>d); }
            rings++;
        }
    }
    m.sheet(at, seg + 1, rings);
    for (let k = 0; k < 6; k++) { ball(m, 6, <f32>k, hi ? 14 : 6, hi ? 12 : 5); }
    ball(m, 7, 0, hi ? 14 : 6, hi ? 10 : 4);
    // whiskers, for the one that has them
    for (let side = -1; side < 2; side += 2) {
        let n = hi ? 14 : 5, ring = hi ? 6 : 3;
        at = m.count;
        for (let a = 0; a <= n; a++) { for (let c = 0; c <= ring; c++) { m.g(<f32>a / <f32>n, <f32>c / <f32>ring * 2 * PI, 8, <f32>side); } }
        m.sheet(at, ring + 1, n + 1);
    }
    return m;
}

// feeders: place, normal, pivot, then feeder, order, turning, kind
class Maker {
    m: Mesh = new Mesh(13);
    px: f32 = 0; py: f32 = 0; pz: f32 = 0;
    feeder: f32 = 0; order: f32 = 0; spin: f32 = 0; kind: f32 = 0;
    // a tilt given to the shape itself, about z then y
    tz: f32 = 0; ty: f32 = 0;

    set(feeder: f32, order: f32, spin: f32, kind: f32, x: f32, y: f32, z: f32): void {
        this.feeder = feeder; this.order = order; this.spin = spin; this.kind = kind;
        this.px = x; this.py = y; this.pz = z; this.tz = 0; this.ty = 0;
    }
    point(x: f32, y: f32, z: f32, nx: f32, ny: f32, nz: f32): void {
        let c = Mathf.cos(this.tz), s = Mathf.sin(this.tz);
        let x1 = x * c - y * s, y1 = x * s + y * c;
        let a1 = nx * c - ny * s, b1 = nx * s + ny * c;
        c = Mathf.cos(this.ty); s = Mathf.sin(this.ty);
        let v = this.m.v;
        v.push(x1 * c + z * s); v.push(y1); v.push(-x1 * s + z * c);
        v.push(a1 * c + nz * s); v.push(b1); v.push(-a1 * s + nz * c);
        v.push(this.px); v.push(this.py); v.push(this.pz);
        v.push(this.feeder); v.push(this.order); v.push(this.spin); v.push(this.kind);
    }
    ring(radius: f32, tube: f32, seg: i32, plane: i32, part: f32): void {
        let at = this.m.count;
        for (let i = 0; i <= seg; i++) {
            let a = <f32>i / <f32>seg * 2 * PI * part;
            for (let j = 0; j <= 6; j++) {
                let b = <f32>j / 6 * 2 * PI;
                let r = radius + tube * Mathf.cos(b);
                let n = Mathf.cos(b), h = Mathf.sin(b);
                if (plane == 0) { this.point(r * Mathf.cos(a), r * Mathf.sin(a), tube * h, n * Mathf.cos(a), n * Mathf.sin(a), h); }
                else { this.point(r * Mathf.cos(a), tube * h, r * Mathf.sin(a), n * Mathf.cos(a), h, n * Mathf.sin(a)); }
            }
        }
        this.m.sheet(at, 7, seg + 1);
    }
    ball(x: f32, y: f32, z: f32, r: f32): void {
        let at = this.m.count;
        for (let i = 0; i <= 10; i++) {
            for (let j = 0; j <= 7; j++) {
                let a = <f32>i / 10 * 2 * PI, b = <f32>j / 7 * PI;
                let nx = Mathf.cos(a) * Mathf.sin(b), ny = Mathf.cos(b), nz = Mathf.sin(a) * Mathf.sin(b);
                this.point(x + nx * r, y + ny * r, z + nz * r, nx, ny, nz);
            }
        }
        this.m.sheet(at, 8, 11);
    }
    face(ax: f32, ay: f32, az: f32, bx: f32, by: f32, bz: f32, cx: f32, cy: f32, cz: f32, dx: f32, dy: f32, dz: f32, nx: f32, ny: f32, nz: f32): void {
        let at = this.m.count;
        this.point(ax, ay, az, nx, ny, nz); this.point(bx, by, bz, nx, ny, nz); this.point(cx, cy, cz, nx, ny, nz); this.point(dx, dy, dz, nx, ny, nz);
        this.m.tri(at, at + 1, at + 2); this.m.tri(at, at + 2, at + 3);
    }
    box(x: f32, y: f32, z: f32, w: f32, h: f32, d: f32): void {
        let a = x - w, b = x + w, c = y - h, e = y + h, f = z - d, g = z + d;
        this.face(a, c, g, b, c, g, b, e, g, a, e, g, 0, 0, 1);
        this.face(b, c, f, a, c, f, a, e, f, b, e, f, 0, 0, -1);
        this.face(b, c, g, b, c, f, b, e, f, b, e, g, 1, 0, 0);
        this.face(a, c, f, a, c, g, a, e, g, a, e, f, -1, 0, 0);
        this.face(a, e, g, b, e, g, b, e, f, a, e, f, 0, 1, 0);
        this.face(a, c, f, b, c, f, b, c, g, a, c, g, 0, -1, 0);
    }
    // six sides and a point
    crystal(r: f32, h: f32, tip: f32): void {
        for (let i = 0; i < 6; i++) {
            let a = <f32>i / 6 * 2 * PI, b = <f32>(i + 1) / 6 * 2 * PI, m = (a + b) / 2;
            let x0 = r * Mathf.cos(a), z0 = r * Mathf.sin(a), x1 = r * Mathf.cos(b), z1 = r * Mathf.sin(b);
            this.face(x0, 0, z0, x1, 0, z1, x1, h, z1, x0, h, z0, Mathf.cos(m), 0, Mathf.sin(m));
            this.face(x0, h, z0, x1, h, z1, 0, h + tip, 0, 0, h + tip, 0, Mathf.cos(m) * 0.8, 0.6, Mathf.sin(m) * 0.8);
        }
    }
}

function rnd(n: f32): f32 {
    let s = Mathf.sin(n * 91.7 + 3.1) * 24634.6345;
    return s - Mathf.floor(s);
}

export function buildProps(): Mesh {
    let b = new Maker();
    let N = 14;
    for (let f = 0; f < 6; f++) { b.set(<f32>f, 0, 0, 6, 0, 0, 0); b.ring(1.10, 0.022, 48, 1, 1); }
    // search: rings turning inside rings, and what they look for
    b.set(0, 0, 0.35, 6, 0, 1.0, 0); b.ring(0.66, 0.030, 44, 0, 1);
    b.set(0, 0, -0.60, 6, 0, 1.0, 0); b.tz = 1.0; b.ring(0.50, 0.026, 40, 1, 1);
    b.set(0, 0, 0.95, 6, 0, 1.0, 0); b.tz = 0.5; b.ring(0.34, 0.022, 34, 0, 1);
    b.set(0, 0, 0, 6, 0, 1.0, 0); b.ball(0, 0, 0, 0.12);
    for (let k = 0; k < N; k++) {
        let q = <f32>k, a = rnd(q) * 6.28, r = 0.78 + 0.34 * rnd(q + 20);
        b.set(0, (q + 0.3) / <f32>N, 0.8, 0, r * Mathf.cos(a), 0.35 + 1.25 * rnd(q + 40), r * Mathf.sin(a));
        b.ring(0.085, 0.016, 16, 0, 1); b.tz = -0.8; b.box(0, -0.145, 0, 0.013, 0.055, 0.013);
    }
    // the gate: a cage that closes over search when the answer is 402
    for (let k = 0; k < 9; k++) { b.set(0, 0, 0.12, 8, 0, 0, 0); b.ty = <f32>k / 9 * PI; b.ring(1.28, 0.014, 30, 0, 0.5); }
    b.set(0, 0, 0.12, 8, 0, 0.45, 0); b.ring(1.198, 0.014, 44, 1, 1);
    b.set(0, 0, 0.12, 8, 0, 0.90, 0); b.ring(0.910, 0.014, 40, 1, 1);
    // places: pins standing in the ground
    for (let k = 0; k < N; k++) {
        let q = <f32>k, a = q * 2.4, r = 0.16 + 0.80 * Mathf.sqrt(q / <f32>N), h = 0.50 + 0.95 * rnd(q + 3);
        b.set(1, (q + 0.3) / <f32>N, 0.2, 7, r * Mathf.cos(a), 0, r * Mathf.sin(a));
        b.box(0, h * 0.5, 0, 0.014, h * 0.5, 0.014);
        b.ball(0, h + 0.10, 0, 0.115);
        b.ring(0.05, 0.012, 12, 1, 1);
    }
    // forms: sheets adrift, each folded once, with a line or two written
    for (let k = 0; k < N; k++) {
        let q = <f32>k, a = q * 2.4 + 1, r = 0.15 + 0.80 * rnd(q + 7);
        b.set(2, (q + 0.3) / <f32>N, 0.25 + 0.35 * rnd(q), 2, r * Mathf.cos(a), 0.35 + 1.35 * rnd(q + 11), r * Mathf.sin(a));
        b.tz = (rnd(q + 5) - 0.5) * 0.9;
        b.face(-0.17, -0.23, 0.04, 0, -0.23, 0, 0, 0.23, 0, -0.17, 0.23, 0.04, 0.23, 0, 0.97);
        b.face(0, -0.23, 0, 0.17, -0.23, 0.04, 0.17, 0.23, 0.04, 0, 0.23, 0, -0.23, 0, 0.97);
        for (let l = 0; l < 4; l++) { b.box(-0.02 * <f32>l, 0.13 - 0.09 * <f32>l, 0.024, 0.10 - 0.02 * <f32>l, 0.011, 0.006); }
    }
    // files: crystals that grow with the hour
    for (let k = 0; k < N; k++) {
        let q = <f32>k, a = q * 2.4 + 0.5, r = 0.12 + 0.72 * Mathf.sqrt(q / <f32>N), h = (1.25 - 0.95 * r) * (0.7 + 0.6 * rnd(q + 2));
        b.set(3, (q + 0.3) / <f32>N, 0, 7, r * Mathf.cos(a), 0, r * Mathf.sin(a));
        b.tz = -0.42 * r; b.ty = -a;
        b.crystal(0.10 + 0.05 * rnd(q + 9), h, 0.18);
    }
    // data: a lattice
    let nodes: StaticArray<f32> = [0, 0, 0, 1, 1, 1, -1, -1, 1, 1, -1, -1, -1, 1, -1, -1, -1, -1, 1, 1, -1, 1, -1, 1, -1, 1, 1, 1.1, 0, 0, -1.1, 0, 0, 0, 1.1, 0, 0, -1.1, 0, 0, 0, 1.1];
    for (let k = 0; k < N; k++) {
        let o = (<f32>k + 0.3) / <f32>N, s: f32 = 0.50;
        let x = nodes[k * 3] * s, y = nodes[k * 3 + 1] * s, z = nodes[k * 3 + 2] * s;
        b.set(4, o, 0.22, 3, 0, 0.92, 0);
        b.ball(x, y, z, k == 0 ? 0.13 : 0.085);
        // the rod back to the middle
        let l = Mathf.sqrt(x * x + y * y + z * z);
        if (l > 0.01) { for (let j = 1; j < 9; j++) { let t = <f32>j / 9; b.box(x * t, y * t, z * t, 0.014, 0.014, 0.014); } }
    }
    // doors: one that is always there, and the ones that were tried this hour
    for (let k = 0; k < N + 1; k++) {
        let first = k == 0;
        let q = <f32>(k - 1), o = first ? <f32>0 : (q + 0.3) / <f32>N;
        let a = q * 2.4 + 0.9, r: f32 = first ? 0 : 0.62 + 0.40 * rnd(q + 13), s: f32 = first ? 0.62 : 0.24 + 0.14 * rnd(q + 17);
        b.set(5, o, 0, first ? 6 : 7, r * Mathf.cos(a), first ? 0 : 0.05 + 0.95 * rnd(q + 23), r * Mathf.sin(a));
        let turn: f32 = first ? 0.25 : (rnd(q + 29) - 0.5) * 1.6;
        b.ty = turn;
        b.box(-0.50 * s, 0.95 * s, 0, 0.05 * s, 0.95 * s, 0.09 * s);
        b.box(0.50 * s, 0.95 * s, 0, 0.05 * s, 0.95 * s, 0.09 * s);
        b.box(0, 1.90 * s, 0, 0.55 * s, 0.05 * s, 0.09 * s);
        b.ball(0.30 * s, 0.95 * s, 0.07 * s, 0.065 * s);
        b.kind = 5;
        b.box(0, 0.93 * s, 0, 0.45 * s, 0.92 * s, 0.035 * s);
    }
    return b.m;
}
