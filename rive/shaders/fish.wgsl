// made by tools/shaders.sh from tools/shaders/fish.src
struct Frame {
    vp: mat4x4f,
    cam: vec4f,      // xyz, time
    right: vec4f,    // xyz, aspect
    up: vec4f,       // xyz, tan of half the field of view
    fwd: vec4f,      // xyz, hour
    sun: vec4f,      // towards the light, strength
    top: vec4f,      // water above, storm
    bot: vec4f,      // water below, night
    win: vec4f,      // clip scale xy, clip offset xy
    misc: vec4f,     // depth scale, 1 for the specimen, organ read, size of a feeder
    now: vec4f,      // z of the hour, x of the day, floor mix, half width of the floor
    tint: vec4f,     // floor colour, 402 share
    lev: array<vec4f, 2>,   // requests this hour per feeder; [1].z chosen feeder, [1].w search missing
    glow: array<vec4f, 2>,  // feeders being eaten at; [1].z day read, [1].w hour read
    beat: array<vec4f, 4>,  // requests this minute per caller
    map: vec4f,      // half width of the map, z of its middle, 1 when the ground is the map, how far the eye has risen over it
};
@group(0) @binding(0) var<uniform> F: Frame;

const FLOOR: f32 = -0.70;

fn water(d: vec3f) -> vec3f {
    let t = clamp(d.y * 0.5 + 0.5, 0.0, 1.0);
    var c = mix(F.bot.rgb, F.top.rgb, smoothstep(0.30, 0.98, t));
    let s = max(dot(d, normalize(F.sun.xyz)), 0.0);
    c += F.top.rgb * (0.55 * pow(s, 6.0) + 0.9 * pow(s, 40.0)) * F.sun.w;
    return mix(c, vec3f(0.30, 0.03, 0.08) * (0.35 + 0.8 * t), 0.55 * F.top.w);
}

fn fog(c: vec3f, p: vec3f) -> vec3f {
    let v = p - F.cam.xyz;
    let d = length(v);
    let k = 1.0 - exp(-max(d - 2.2 - 0.6 * F.map.z - 4.0 * F.map.w, 0.0) * 0.30 * (1.0 - 0.45 * F.map.z));
    return mix(c, water(v / d) * 0.92, clamp(k, 0.0, 1.0) * (1.0 - F.misc.y));
}

// light bent by waves, falling on whatever is under it
fn caustic(q: vec2f, t: f32) -> f32 {
    var p = q * 3.1;
    var c = 0.0;
    var a = 1.0;
    for (var i = 0; i < 3; i++) {
        let w = vec2f(sin(p.y * 1.3 + t * 0.9 + f32(i)), cos(p.x * 1.2 - t * 0.7 + f32(i) * 1.7));
        p += w * 0.75;
        c += a * pow(abs(sin(p.x + w.y) * sin(p.y + w.x)), 5.0);
        p = p * 1.37 + vec2f(1.7, -2.3);
        a *= 0.7;
    }
    return c;
}

fn place(w: vec3f) -> vec4f {
    var c = F.vp * vec4f(w, 1.0);
    c = vec4f(c.xy * F.win.xy + F.win.zw * c.w, c.z * F.misc.x, c.w);
    return c;
}

// the land goes flat under the stands
fn under(z: f32) -> f32 { return smoothstep(0.0, 1.0, (-0.18 - z) / 0.57); }
fn dune(x: f32, z: f32) -> f32 { return 0.016 * sin(x * 5.1 + z * 2.0) + 0.011 * sin(z * 9.0 - x * 2.2); }

fn foodCol(i: i32) -> vec3f {
    if (i == 0) { return vec3f(0.90, 0.72, 0.40); }
    if (i == 1) { return vec3f(0.42, 0.84, 0.60); }
    if (i == 2) { return vec3f(0.72, 0.58, 0.96); }
    if (i == 3) { return vec3f(0.48, 0.70, 0.94); }
    if (i == 4) { return vec3f(0.34, 0.88, 0.84); }
    return vec3f(0.95, 0.52, 0.46);
}
// One caller's body, measured. x runs tail to head, -0.5 to 0.5.
struct Skin {
    col: vec4f,      // rgb, kind: 0 fish 1 card 2 no head 3 racks 4 many
    body: vec4f,     // depth, depth at the tail, snout, where the body ends
    tail: vec4f,     // fork, mark, tail depth, pace
    heart: vec4f,    // x, y, radius, how often it reads the rules
    eye: vec4f,      // x, y, radius
    gut: array<vec4f, 2>,    // share of each resource
    hours: array<vec4f, 6>,  // 24 hours
    days: array<vec4f, 24>,  // 93 days
};
@group(0) @binding(1) var<uniform> S: array<Skin, 14>;

const P0: f32 = -0.26;
const P1: f32 = 0.5;
const PI: f32 = 3.14159265;

struct VO {
    @builtin(position) pos: vec4f,
    @location(0) w: vec3f,
    @location(1) n: vec3f,
    @location(2) l: vec4f,                        // along, up, side, part
    @location(3) e: vec4f,                        // spare, spare, strength, phase
    @location(4) @interpolate(flat) sp: i32,
};

fn prof(b: vec4f, u: f32, kind: i32) -> f32 {
    let um = 0.55;
    if (u <= 0.0) { return b.y; }
    if (u < um) { return b.y + (b.x - b.y) * pow(sin(PI * 0.5 * u / um), 1.1); }
    if (kind == 2) { return b.x * (1.0 - 0.1 * (min(u, b.w) - um) / (1.0 - um)); }
    if (u >= 1.0) { return 0.0; }
    return b.x * pow(max(cos(PI * 0.5 * (u - um) / (1.0 - um)), 0.0), b.z);
}
fn wide(f: f32, h: f32) -> f32 { return f * 0.50 + 0.10 * h * smoothstep(0.0, 0.5 * h, f); }
fn ux(u: f32) -> f32 { return P0 + (P1 - P0) * u; }
fn hourAt(sp: i32, t: f32) -> f32 {
    let q = clamp(t * 24.0 - 0.5, 0.0, 23.0);
    let i = i32(floor(q));
    let j = min(i + 1, 23);
    return mix(S[sp].hours[i / 4][i % 4], S[sp].hours[j / 4][j % 4], q - f32(i));
}

@vertex
fn vs(@location(0) g: vec4f, @location(1) i0: vec4f, @location(2) i1: vec4f, @location(3) i2: vec4f) -> VO {
    var o: VO;
    let sp = i32(i1.w + 0.5);
    let b = S[sp].body;
    let kind = i32(S[sp].col.w + 0.5);
    let part = i32(g.z + 0.5);
    let h = b.x;
    let spec = F.misc.y > 0.5;
    let t = F.cam.w;
    var p = vec3f(0.0);
    var n = vec3f(0.0, 0.0, 1.0);
    var e = vec2f(0.0);
    var thin = 1.0;
    if (kind == 1) { thin = 0.10; }

    if (part == 0) {
        var u = g.x * b.w;
        var f = prof(b, u, kind);
        var s = sin(g.y);
        var c = cos(g.y);
        if (kind == 3) {
            // a stack of machines: nine boxes and the gaps between them
            let m = floor(min(g.x, 0.999) * 9.0);
            let q = fract(min(g.x, 0.999) * 9.0);
            f = prof(b, (m + 0.5) / 9.0, 0) * select(1.0, 0.55, q < 0.08 || q > 0.92);
            let k = 1.0 / max(abs(s), abs(c));
            s *= mix(1.0, k, 0.92);
            c *= mix(1.0, k, 0.92);
            e = vec2f(m, q);
        }
        let w = wide(f, h) * thin;
        p = vec3f(ux(u), f * s, w * c);
        let d = (prof(b, min(u + 0.02, 1.0), kind) - prof(b, max(u - 0.02, 0.0), kind)) / (0.04 * (P1 - P0));
        n = normalize(vec3f(-d * 0.9, s, c * f / max(w, 1e-4)));
        if (kind == 1) { n = normalize(vec3f(0.0, s * 0.08, c)); }
    } else if (part == 1) {
        let fork = S[sp].tail.x;
        let ht = S[sp].tail.z;
        let v = g.y;
        let a = abs(v);
        let edge = mix(-0.47 + 0.15 * fork, -0.5, pow(a, 1.5));
        p = vec3f(mix(P0 + 0.012, edge, g.x), v * mix(b.y * 0.9, ht, pow(g.x, 1.25)), 0.0);
        if (kind == 0 || kind >= 4) { p.z = 0.012 * g.x * sin(v * 9.0 + i2.x); }
        e = vec2f(g.x, v);
    } else if (part == 2) {
        let u = 0.3 + 0.48 * g.x;
        let f = prof(b, u, kind);
        let r = hourAt(sp, g.x);
        p = vec3f(ux(u), f * 0.97 + g.y * h * (0.05 + 0.62 * r), 0.0);
        p.z = 0.010 * g.y * sin(g.x * 14.0 - i2.x * 1.0) * thin;
        e = vec2f(g.x, g.y);
    } else if (part == 3) {
        let f = prof(b, 0.56, kind);
        let w = wide(f, h) * thin;
        let beat = 0.55 + 0.45 * sin(i2.x * 0.5 + g.w);
        let r = vec2f(g.x, g.y * (0.25 + 0.75 * g.x));
        let out = vec3f(-0.55, -0.42 - 0.5 * beat * 0.5, g.w * (0.35 + 0.65 * beat) * thin);
        p = vec3f(ux(0.56) - r.y * 0.075, -0.42 * f, g.w * w * 0.86) + out * r.x * (0.075 + 0.35 * h);
        n = normalize(vec3f(0.2, 0.8, g.w * 0.5));
        e = r;
    } else if (part == 4) {
        // eyes on both sides, only where there is a head
        let y = S[sp].eye;
        let u = (y.x - P0) / (P1 - P0);
        let f = prof(b, u, kind);
        n = vec3f(cos(g.x) * sin(g.y), cos(g.y), sin(g.x) * sin(g.y));
        let q = clamp(y.y / max(f, 1e-3), -0.95, 0.95);
        p = vec3f(y.x, y.y, g.w * wide(f, h) * thin * sqrt(1.0 - q * q) * 0.92) + n * y.z * vec3f(1.1, 1.1, select(0.75, 0.12, kind == 1));
        e = vec2f(n.z * g.w, n.x);
    } else if (part == 5) {
        // a vertebra a day
        let i = i32(floor(g.w + 0.01));
        let r = S[sp].days[i / 4][i % 4];
        let u = 0.06 + 0.74 * (f32(i) + g.x) / 92.0;
        let f = prof(b, u, kind);
        var rad = h * 0.018;
        if (g.x == 0.0) { rad = h * (0.028 + 0.17 * r) * select(1.0, 1.25, spec); }
        if (spec && abs(f32(i) - F.glow[1].z) < 0.5) { rad *= 1.5; }
        n = vec3f(0.0, sin(g.y), cos(g.y));
        p = vec3f(ux(u), 0.56 * f, 0.0) + n * rad * vec3f(1.0, 1.0, thin);
        e = vec2f(f32(i), r);
    } else if (part == 6) {
        let k = i32(g.w + 0.5);
        var a = 0.0;
        for (var i = 0; i < k; i++) { a += S[sp].gut[i / 4][i % 4]; }
        let v = S[sp].gut[k / 4][k % 4];
        let gl = 0.5 * (P1 - P0);
        let um = 0.14 + 0.5 * (a + v * 0.5);
        let f = prof(b, um, kind);
        n = vec3f(cos(g.y), sin(g.y) * cos(g.x), sin(g.y) * sin(g.x));
        // a squared-off capsule, so that a chamber's length is its share
        let q = sign(n) * pow(abs(n), vec3f(0.55, 0.85, 0.85));
        let r = 0.30 * f;
        p = vec3f(ux(um), -0.16 * h, 0.0) + q * vec3f(max(gl * v * 0.5 - 0.0018, 0.0), r, min(r, wide(f, h) * 0.62) * thin) * step(0.0005, v);
        e = vec2f(f32(k), v);
    } else if (part == 8) {
        // two whiskers under the chin, as long as it reads the rules often
        let l = h * (0.35 + 2.1 * S[sp].heart.w) * select(0.0, 1.0, kind == 5);
        let u = g.x;
        let probe = 0.5 + 0.5 * sin(t * 3.1 + g.w * 1.3 + i2.x * 0.2);
        let root = vec3f(0.435, -0.42 * prof(b, 0.9, kind), g.w * 0.010);
        let way = vec3f(mix(-0.10, 0.75, probe) * u + 0.35 * u * u, -0.95 * u + 0.25 * u * u, g.w * (0.35 * u + 0.12 * sin(t * 2.3 + u * 3.0)));
        n = vec3f(0.3 * cos(g.y), 0.2, sin(g.y));
        p = root + way * l + vec3f(cos(g.y), 0.0, sin(g.y)) * 0.0065 * (1.0 - 0.75 * u) * select(0.0, 1.0, kind == 5);
        e = vec2f(u, 0.0);
    } else {
        let k = F.beat[sp / 4][sp % 4];
        let q = pow(max(sin(t * 6.9115 + i2.x * 0.2 * (1.0 - F.misc.y)), 0.0), 3.0);
        n = vec3f(cos(g.x) * sin(g.y), cos(g.y), sin(g.x) * sin(g.y));
        let y = S[sp].heart;
        p = vec3f(y.x, y.y, 0.0) + n * y.z * (0.72 + 0.55 * k * q) * vec3f(1.0, 1.0, thin);
        e = vec2f(k, q);
    }
    let l = p;

    // swimming: the wave runs from head to tail and grows on the way
    var x = p.x;
    if (kind == 3 && x > P0) { x = (floor((x + 0.5) * 12.0) + 0.5) / 12.0 - 0.5; }
    let back = max(0.34 - x, 0.0);
    let A = (0.008 + 0.185 * back * sqrt(back)) * i2.z;
    let W = 5.6;
    var dz = A * sin(W * x + i2.x);
    var slope = A * W * cos(W * x + i2.x) - 0.277 * sqrt(back) * i2.z * sin(W * x + i2.x);
    let bend = i2.w * (1.0 - F.misc.y);
    dz += bend * (x - 0.12) * (x - 0.12);
    slope += 2.0 * bend * (x - 0.12);
    if (kind == 1) { dz = 0.0; slope = 0.0; }
    p.z += dz;
    n = normalize(vec3f(n.x - slope * n.z, n.y, n.z));

    let cp = cos(i1.y);
    let X = vec3f(cos(i1.x) * cp, sin(i1.y), sin(i1.x) * cp);
    let Z0 = normalize(cross(X, vec3f(0.0, 1.0, 0.0)));
    let Y0 = cross(Z0, X);
    let cr = cos(i1.z);
    let sr = sin(i1.z);
    let Y = Y0 * cr + Z0 * sr;
    let Z = Z0 * cr - Y0 * sr;
    o.w = i0.xyz + (X * p.x + Y * p.y + Z * p.z) * i0.w;
    o.n = X * n.x + Y * n.y + Z * n.z;
    o.l = vec4f(l, g.z);
    o.e = vec4f(e, i2.y, i2.x);
    o.sp = sp;
    o.pos = place(o.w);
    return o;
}

fn lamp(n: vec3f) -> f32 {
    let s = normalize(F.sun.xyz);
    let w = 0.5 + 0.5 * dot(n, s);
    return w * w;
}

// bones, gut, heart and eyes: solid, seen through the skin
@fragment
fn fsIn(v: VO) -> @location(0) vec4f {
    let part = i32(v.l.w + 0.5);
    let spec = F.misc.y;
    var n = normalize(v.n);
    let V = normalize(F.cam.xyz - v.w);
    let L = F.sun.w;
    let col = S[v.sp].col.rgb;
    var lit = 0.35 + (0.35 + 0.65 * L) * lamp(n);
    let hl = pow(max(dot(reflect(-V, n), normalize(F.sun.xyz)), 0.0), 24.0);
    var c = vec3f(0.0);
    let organ = F.misc.z;
    var keep = 1.0;
    if (part == 4) {
        let out = v.e.x;
        c = mix(col * 0.9 + 0.15, vec3f(0.01, 0.03, 0.04), smoothstep(0.62, 0.72, out));
        c = c * lit + vec3f(1.0) * smoothstep(0.80, 0.95, hl) + hl * 0.4;
    } else if (part == 5) {
        let today = step(abs(v.e.x - F.glow[1].z), 0.6);
        c = vec3f(0.80, 0.92, 0.95) * (lit + 0.35 * spec) * select(1.0, 0.45, v.e.x > 89.5);
        c = mix(c, vec3f(1.6, 1.5, 1.25), today * spec);
        if (organ > 0.5 && abs(organ - 2.0) > 0.5) { keep = 0.30; }
    } else if (part == 6) {
        let k = i32(v.e.x + 0.5);
        c = foodCol(k) * (lit + 0.18) + hl * 0.35;
        // the resource's own pattern, as in the table
        let q = v.l.xyz * 130.0;
        var m = 0.0;
        if (k == 0) { m = 1.0 - smoothstep(0.25, 0.45, length(fract(q.xy * 0.8) - 0.5)); }
        if (k == 1) { m = smoothstep(0.55, 0.85, abs(sin(q.x * 1.6))); }
        if (k == 2) { m = smoothstep(0.55, 0.85, abs(sin(q.y * 1.6))); }
        if (k == 3) { m = smoothstep(0.55, 0.85, abs(sin((q.x + q.y) * 1.2))); }
        if (k == 4) { m = step(0.55, fract(q.x * 0.7)) * step(0.55, fract(q.y * 0.7)); }
        c = mix(c, c * 0.45, m * spec * 0.7);
        if (organ > 0.5 && abs(organ - 1.0) > 0.5) { keep = 0.30; }
    } else if (part == 8) {
        c = mix(col, vec3f(1.0, 0.96, 0.85), 0.45 + 0.35 * v.e.x) * (lit + 0.2);
    } else {
        let k = v.e.x;
        c = mix(col, vec3f(1.0, 0.93, 0.82), 0.45) * (0.25 + k * (0.9 + 1.0 * v.e.y)) + hl * 0.3;
        if (organ > 0.5 && abs(organ - 4.0) > 0.5) { keep = 0.30; }
    }
    c *= keep;
    // a caller that is not being followed fades into the water, bones and all
    return vec4f(mix(water(-V) * 0.92, fog(c, v.w), max(smoothstep(0.0, 0.8, v.e.z), spec)), 1.0);
}

// the one mark each caller wears: above 0 light, below 0 dark
fn mark(id: i32, u: f32, y: f32, f: f32, h: f32) -> f32 {
    let w = y / max(f, 1e-4);
    let a = 0.012;
    let x = ux(u);
    if (id == 0) { return smoothstep(0.17, 0.10, abs(w)) * smoothstep(0.11, 0.13, u) * smoothstep(0.82, 0.78, u); }
    if (id == 1) {
        var m = 0.0;
        for (var i = 0; i < 3; i++) {
            let c = ux(0.32 + 0.16 * f32(i));
            m = max(m, smoothstep(0.32 * h + a * 0.4, 0.27 * h, length(vec2f(x - c, y - 0.12 * f))));
        }
        return m;
    }
    if (id == 2) { return -smoothstep(0.655, 0.665, u) * smoothstep(0.735, 0.725, u); }
    if (id == 3) {
        let d = u - (0.485 - 0.14 * abs(w) / 0.72);
        return smoothstep(0.045, 0.030, abs(d)) * smoothstep(0.78, 0.70, abs(w));
    }
    if (id == 4) { return -smoothstep(0.29, 0.31, u) * smoothstep(0.61, 0.59, u) * smoothstep(0.16, 0.24, w); }
    if (id == 5) {
        let p = smoothstep(0.355, 0.365, u) * smoothstep(0.415, 0.405, u);
        let q = smoothstep(0.525, 0.535, u) * smoothstep(0.585, 0.575, u);
        return -max(p, q);
    }
    if (id == 6) {
        let d = length(vec2f(x - ux(0.2), y)) / max(f, 1e-4);
        return smoothstep(0.66, 0.58, d) - 2.0 * smoothstep(0.34, 0.26, d);
    }
    if (id == 7) { return smoothstep(-0.24, -0.32, w) * smoothstep(0.15, 0.18, u) * smoothstep(0.88, 0.84, u); }
    if (id == 14) {
        // butterflyfish: a bar over the eye, a false eye by the tail, thin lines between
        let bar = smoothstep(0.045, 0.030, abs(u - 0.845 - 0.03 * w));
        let d = length(vec2f(x - ux(0.14), y - 0.30 * f)) / max(h, 1e-4);
        let eye = smoothstep(0.24, 0.20, d) - 2.0 * smoothstep(0.17, 0.14, d);
        let lines = 0.40 * smoothstep(0.55, 0.9, sin((u * 1.2 + abs(w) * 0.16) * 62.0)) * smoothstep(0.24, 0.30, u) * smoothstep(0.78, 0.74, u);
        return select(select(lines, eye, d < 0.24), -bar, bar > 0.01);
    }
    if (id == 15) {
        // goatfish: one long stripe, a dark patch at the tail
        let st = smoothstep(0.13, 0.07, abs(w - 0.10)) * smoothstep(0.16, 0.22, u);
        return st - smoothstep(0.13, 0.08, abs(u - 0.06)) * 0.9;
    }
    if (id == 16) {
        // sardine: a dark back, a row of spots
        let q = (u - 0.24) / 0.085;
        let d = length(vec2f((fract(q) - 0.5) * 1.1, (w - 0.18) * 2.2));
        return -max(smoothstep(0.40, 0.62, w) * 0.75, smoothstep(0.36, 0.24, d) * step(0.0, q) * step(q, 6.0));
    }
    if (id == 8) { return -smoothstep(0.79, 0.81, u); }
    if (id == 9) {
        let q = (u - 0.14) / 0.16;
        return smoothstep(0.18, 0.11, abs(w)) * step(0.0, q) * step(q, 4.0) * step(fract(q), 0.56);
    }
    if (id == 10) { return smoothstep(0.69, 0.705, u) * smoothstep(0.765, 0.755, u); }
    return 0.0;
}

// skin and fins: glass, over what is inside
@fragment
fn fsOut(v: VO, @builtin(front_facing) ff: bool) -> @location(0) vec4f {
    let sp = v.sp;
    let part = i32(v.l.w + 0.5);
    let kind = i32(S[sp].col.w + 0.5);
    let col = S[sp].col.rgb;
    let b = S[sp].body;
    let spec = F.misc.y;
    let organ = F.misc.z;
    let t = F.cam.w;
    let L = F.sun.w;
    var n = normalize(v.n);
    let V = normalize(F.cam.xyz - v.w);
    let face = dot(n, V);
    if (face < 0.0) { n = -n; }
    let fr = pow(1.0 - min(abs(face), 1.0), 2.4);
    let s = normalize(F.sun.xyz);
    let hl = pow(max(dot(n, normalize(s + V)), 0.0), 60.0);
    let lit = 0.50 + (0.35 + 0.75 * L) * lamp(n);
    let cs = caustic(v.w.xz * 1.6 + v.w.y, t) * max(n.y, 0.0) * L;
    let u = (v.l.x - P0) / (P1 - P0);
    let deep = col * col * 1.08 + col * 0.10;     // skin is richer than the dot in the legend
    var c = deep * lit * 1.12;
    var a = 0.0;

    if (part == 0) {
        let f = prof(b, u, kind);
        let m = mark(i32(S[sp].tail.y + 0.5), u, v.l.y, f, b.x);
        c = mix(c, vec3f(0.95, 0.99, 1.0) * (0.45 + 0.75 * lit), max(m, 0.0) * 0.82);
        c = mix(c, vec3f(0.015, 0.05, 0.07), max(-m, 0.0) * 0.78);
        // pale belly, darker back, scales that catch the light
        let w = v.l.y / max(f, 1e-4);
        c *= 1.0 + 0.30 * smoothstep(0.2, -0.9, w) - 0.22 * smoothstep(0.1, 1.0, w);
        let sc = abs(sin(v.l.x * 190.0 + floor(v.l.y * 120.0) * PI * 0.5)) * 0.5 + abs(sin(v.l.y * 120.0 * PI)) * 0.5;
        let film = 0.5 + 0.5 * cos(vec3f(0.0, 2.1, 4.2) + abs(face) * 7.0 + v.l.x * 5.0);
        c += film * fr * 0.28 * (0.4 + L);
        c *= 0.95 + 0.10 * sc * (1.0 - spec) * smoothstep(3.2, 1.8, length(v.w - F.cam.xyz));
        c += cs * (col * 0.5 + 0.2) * 0.55;
        c += mix(col, vec3f(1.0), 0.5) * fr * (0.55 + 0.5 * spec);
        c += vec3f(0.9, 1.0, 1.0) * hl * (0.35 + 0.75 * L);
        a = mix(0.78 + 0.22 * fr, 0.07 + 0.75 * fr, spec);
        a = max(a, abs(m) * mix(0.80, 0.22, spec));
        if (kind == 2) {
            // nobody at the front: the skin ends and the inside shows
            if (!ff) { c = mix(col * 0.16, vec3f(0.01, 0.015, 0.02), 0.5) * (0.5 + lit); a = mix(0.92, 0.30, spec); }
            let rim = smoothstep(0.80, 0.875, u);
            c = mix(c, vec3f(1.0, 0.90, 0.96) * (0.7 + 0.5 * lit), rim * 0.85);
            a = max(a, rim * 0.9);
        }
        if (kind == 4) {
            // sardines: mirrors that flash as they turn
            let g = pow(max(1.0 - abs(abs(n.y) - 0.25 - 0.25 * sin(t * 0.9 + v.w.x * 3.0)), 0.0), 5.0);
            c = mix(c, vec3f(0.80, 0.90, 0.96) * (0.45 + 0.75 * lit), 0.62 * smoothstep(0.55, 0.05, w) * (1.0 - 0.75 * max(-m, 0.0)));
            c += vec3f(0.75, 0.90, 1.0) * g * (0.15 + 0.55 * L) * (1.0 - 0.6 * spec);
        }
        if (organ > 0.5) { a *= 0.75; }
    } else if (part == 1) {
        let ray = 0.5 + 0.5 * sin(v.e.y * 34.0);
        let rim = smoothstep(0.86, 1.0, max(v.e.x, abs(v.e.y)));
        c = col * (0.45 + 0.7 * lit) * (0.80 + 0.35 * ray) + mix(col, vec3f(1.0), 0.5) * rim * 0.6;
        a = mix(0.74, 0.42, spec) * (0.72 + 0.28 * ray) + rim * 0.25;
        if (kind == 1) { a = 1.0; if (dot(v.n, V) < 0.0) { c = vec3f(0.62, 0.46, 0.30) * (0.42 + 0.7 * lit); } }
        if (organ > 0.5 && organ < 4.5) { c *= 0.45; a *= 0.6; }
        if (organ > 4.5 && organ < 5.5) { c += col * 0.45; a = max(a, 0.75); }
    } else if (part == 2) {
        // 24 hours, 00 at the back; the hour now is lit
        let q = v.e.x * 24.0;
        let on = smoothstep(0.62, 0.45, abs(q - 0.5 - floor(F.fwd.w)));
        let spine = smoothstep(0.16, 0.05, abs(fract(q) - 0.5));
        let rim = smoothstep(0.84, 1.0, v.e.y);
        c = col * (0.45 + 0.7 * lit) + mix(col, vec3f(1.0), 0.5) * (rim * 0.7 + spine * 0.28);
        a = mix(0.62, 0.34, spec) + 0.22 * spine + 0.35 * rim;
        c = mix(c, vec3f(1.25, 1.18, 1.0), on * (0.35 + 0.5 * spec));
        a = max(a, on * 0.75);
        if (kind == 1) { a = 1.0; if (dot(v.n, V) < 0.0) { c = vec3f(0.62, 0.46, 0.30) * (0.42 + 0.7 * lit); } }
        if (organ > 0.5 && abs(organ - 3.0) > 0.5) { c *= 0.45; a *= 0.6; }
    } else {
        let ray = 0.5 + 0.5 * sin(v.e.y * 26.0 / max(0.25 + 0.75 * v.e.x, 0.2));
        c = col * (0.55 + 0.7 * lit) + col * ray * 0.2;
        a = (0.40 + 0.2 * ray) * (1.0 - 0.45 * v.e.x);
        if (organ > 0.5) { a *= 0.5; }
    }
    if (part == 0 && !ff && kind != 2 && kind != 1) { a *= 0.25; }
    a = clamp(a, 0.0, 1.0) * v.e.z;
    return vec4f(fog(c, v.w) * a, a);
}
