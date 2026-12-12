// made by tools/shaders.sh from tools/shaders/beast.src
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
// The cast that is not fish. The measured numbers are the same as for the fish; here they sit in shells, legs and arms.
struct Skin {
    col: vec4f,      // rgb, kind: 10 lobster 11 red crab 12 spider crab 13 decorator 14 fiddler 15 hermit 16 turtle 17 octopus 18 nautilus 19 siphonophore
    body: vec4f,
    tail: vec4f,
    heart: vec4f,    // w: how often it reads the rules, 0..1
    eye: vec4f,      // w: when refused: 0 not known, 1 asked more, 2 stopped
    gut: array<vec4f, 2>,
    hours: array<vec4f, 6>,
    days: array<vec4f, 24>,
};
@group(0) @binding(1) var<uniform> S: array<Skin, 14>;
const PI: f32 = 3.14159265;

struct VO {
    @builtin(position) pos: vec4f,
    @location(0) w: vec3f,
    @location(1) n: vec3f,
    @location(2) l: vec4f,                        // place on the body, part
    @location(3) t: vec4f,                        // data place, round the limb, spare, spare
    @location(4) e: vec4f,                        // along the limb, strength, beat, swing
    @location(5) @interpolate(flat) sp: i32,
};

fn hourOf(sp: i32, q: f32) -> f32 { let i = clamp(i32(floor(q)), 0, 23); return S[sp].hours[i / 4][i % 4]; }
fn dayOf(sp: i32, q: f32) -> f32 { let i = clamp(i32(floor(q)), 0, 92); return S[sp].days[i / 4][i % 4]; }
fn turnZ(v: vec3f, a: f32) -> vec3f { let c = cos(a); let s = sin(a); return vec3f(v.x * c - v.y * s, v.x * s + v.y * c, v.z); }
fn turnX(v: vec3f, a: f32) -> vec3f { let c = cos(a); let s = sin(a); return vec3f(v.x, v.y * c - v.z * s, v.y * s + v.z * c); }
// which food, at a share of the whole
fn foodAt(sp: i32, f: f32) -> i32 {
    var a = 0.0;
    for (var k = 0; k < 6; k++) { a += S[sp].gut[k / 4][k % 4]; if (f < a) { return k; } }
    return 1;
}

@vertex
fn vs(@location(0) a0: vec4f, @location(1) a1: vec4f, @location(2) a2: vec4f, @location(3) a3: vec4f,
      @location(4) i0: vec4f, @location(5) i1: vec4f, @location(6) i2: vec4f) -> VO {
    var o: VO;
    let sp = i32(i1.w + 0.5);
    let kind = i32(S[sp].col.w + 0.5);
    let part = i32(a0.w + 0.5);
    let spec = F.misc.y > 0.5;
    let T = F.cam.w;
    var p = a0.xyz;
    var n = a1.xyz;
    var t = a3;
    let w = a1.w;
    let hinge = a2.xyz;
    let ph = i2.x + a2.w * 2.0 * PI;
    let go = i2.z;
    let burst = 0.76 + 0.46 * S[sp].tail.x;
    var beat = 0.0;
    var swing = 0.0;

    if (part == 1) {
        // a step: on the ground it goes back, in the air it comes forward
        let k = pow(w, 1.15);
        let s = sin(ph);
        let up = max(cos(ph), 0.0);
        var dir = vec3f(0.0, 0.0, 1.0);          // crabs go sideways
        if (kind == 10 || kind == 15 || kind == 13) { dir = vec3f(1.0, 0.0, 0.0); }
        p += dir * s * k * 0.062 * go;
        p.y += up * k * 0.060 * go;
        p.y += 0.004 * k * sin(T * 1.7 + a2.w * 9.0) * (1.0 - min(go, 1.0));
        swing = up * go;
    } else if (part == 2) {
        let say = S[sp].eye.w;
        let up = select(select(0.10, 0.52, abs(say - 1.0) < 0.5), -0.30, abs(say - 2.0) < 0.5);
        var th = up + 0.05 * sin(T * 1.3 + i2.x * 0.3 + a2.w * 6.0) + i2.w * 0.9;
        if (t.w > 0.5 && t.w < 1.5) { th += 0.10 + 0.34 * pow(max(sin(T * 1.1 + i1.x), 0.0), 2.0); }
        if (t.w > 1.5) { th += 0.50 * max(sin(T * 4.2 + i1.x), 0.0); }       // the small one carries sand to the mouth
        let grip = smoothstep(0.05, 0.6, w);
        let r = turnZ((p - hinge) * mix(1.0, burst, grip), th * grip);
        p = hinge + r;
        n = turnZ(n, th * grip);
        if (abs(say - 2.0) < 0.5) { p.z -= sign(hinge.z) * 0.055 * grip; p.x -= 0.035 * grip; }
        let open = (0.5 + 0.5 * sin(T * 2.1 + i2.x * 0.4 + a2.w * 5.0)) * (0.3 + 0.7 * step(0.5, say) * step(say, 1.5)) + i2.w;
        p.y += t.z * max(t.x - 0.25, 0.0) * open * select(0.034, 0.075, t.w > 0.5 && t.w < 1.5);
    } else if (part == 4) {
        let k = 0.10 + 0.90 * S[sp].heart.w;
        var d = (p - hinge) * k;
        d += vec3f(0.02 * sin(T * 1.9 + a2.w * 8.0 + i2.x * 0.1), 0.03 * sin(T * 2.6 + a2.w * 5.0), 0.05 * sin(T * 1.4 + a2.w * 7.0 + i1.x)) * w * w * k * 1.4;
        p = hinge + d + n * 0.0012;
    } else if (part == 6) {
        // a chamber for each thing it asked for, as long as its share
        let k = i32(a2.w + 0.5);
        var a = 0.0;
        for (var i = 0; i < k; i++) { a += S[sp].gut[i / 4][i % 4]; }
        let v = S[sp].gut[k / 4][k % 4];
        let line = vec3f(t.x, t.z, t.w);
        let L = length(line);
        let X = line / max(L, 1e-4);
        var Y = vec3f(0.0, 1.0, 0.0);
        Y = normalize(Y - X * dot(X, Y));
        let Z = cross(X, Y);
        let q = sign(n) * pow(abs(n), vec3f(0.55, 0.85, 0.85));
        p = hinge + line * (a + v * 0.5) + (X * q.x * max(L * v * 0.5 - 0.0015, 0.0) + (Y * q.y + Z * q.z) * w) * step(0.0005, v);
        n = X * n.x + Y * n.y + Z * n.z;
        t = vec4f(f32(k), v, 0.0, 0.0);
        if (!spec) { p = vec3f(0.0); }
    } else if (part == 7) {
        let k = F.beat[sp / 4][sp % 4];
        let q = pow(max(sin(T * 6.9115), 0.0), 3.0);
        p = hinge + n * w * (0.72 + 0.55 * k * q);
        t = vec4f(k, q, 0.0, 0.0);
        if (!spec) { p = vec3f(0.0); }
    } else if (part == 9) {
        p += vec3f(0.6, 0.0, 1.0) * w * w * 0.030 * sin(T * 1.6 + a2.w * 6.28 + p.x * 9.0 + i2.x * 0.5);
    } else if (part == 10) {
        // a bell squeezes and the next one follows
        let h = hourOf(sp, t.z + 0.1);
        let q = pow(max(sin(T * 2.6 - t.z * 0.52 + i2.x * 0.2), 0.0), 2.0);
        let c = vec3f(hinge.x, 0.0, 0.0);
        let k = 0.30 + 0.95 * h;
        p = c + (p - c) * k * (1.0 + 0.10 * q);
        p.x -= q * w * 0.012;
        beat = q;
    } else if (part == 11) {
        let k = 0.18 + 1.0 * dayOf(sp, t.z + 0.1);
        p = hinge + (p - hinge) * vec3f(1.0, k, 1.0);
        p += vec3f(0.030 * sin(T * 1.1 - w * 2.6 + hinge.x * 11.0), 0.0, 0.034 * sin(T * 0.9 - w * 2.1 + hinge.x * 7.0)) * w;
    } else if (part == 12) {
        // streaming behind when it goes, spread when it settles
        let q = pow(max(sin(i2.x), 0.0), 1.5);
        let s = clamp(go, 0.0, 1.0);
        let wide1 = mix(1.0 + 1.15 * w, 1.0 - (0.35 + 0.35 * q) * w, s);
        let back = mix(1.0 - 0.62 * w, 1.0 + 0.10 * q * w, s);
        let wave = 0.050 * w * sin(T * 1.9 - w * 5.0 + a2.w * 12.0) * (1.0 - 0.45 * s);
        p = vec3f(p.x * back, p.y * wide1, p.z * wide1);
        p += vec3f(0.5 * wave, wave * t.z, wave * t.w) + vec3f(0.0, -t.w, t.z) * 0.065 * w * w * sin(T * 1.3 + a2.w * 9.0 + w * 3.0);
    } else if (part == 13) {
        let th = (0.50 * sin(ph - w * 0.9) * (0.35 + 0.65 * go) + 0.06) * t.w;
        let k = smoothstep(0.0, 0.35, w) * t.z;
        p = hinge + turnX((p - hinge) * vec3f(1.0, 1.0, mix(1.0, burst, k * t.z)), -th * k);
        n = turnX(n, -th * k);
        p.x += 0.045 * cos(ph) * w * w * t.w;
    } else if (part == 14) {
        let h = hourOf(sp, t.z + 0.1);
        p = hinge + (p - hinge) * vec3f(0.22 + 0.95 * h, 1.0, 1.0);
        p += vec3f(0.0, 0.030 * sin(T * 1.7 + a2.w * 7.0 - w * 2.0), 0.026 * sin(T * 1.3 + a2.w * 11.0 - w * 2.0)) * w;
    }
    if (kind == 10) {
        // the tail: fanned slowly at rest, snapped under when it flees
        let f = select(0.0, max(w, 0.0), part == 0 || part == 5);
        let curl = (0.20 + 0.07 * sin(T * 0.9 + i1.x) + 1.9 * max(i2.w - 0.45, 0.0)) * f;
        if (f > 0.0) { let c = vec3f(0.02, 0.0, 0.0); p = c + turnZ(p - c, curl * 0.55); n = turnZ(n, curl * 0.55); }
    }
    if (kind == 17 && part != 12) {
        let q = pow(max(sin(i2.x), 0.0), 1.5) * clamp(go, 0.0, 1.0);
        let k = 1.0 - 0.16 * q * smoothstep(0.06, 0.25, p.x) + 0.03 * sin(T * 1.6) * smoothstep(0.06, 0.25, p.x);
        p = vec3f(p.x * (1.0 + 0.04 * q), (p.y - 0.04) * k + 0.04, p.z * k);
    }
    if (kind == 19) {
        // one long body, every part following the one before
        let x = 0.5 - p.x;
        let g = smoothstep(0.0, 0.8, x) * select(1.0, 0.45, spec);
        p.y += g * 0.085 * sin(x * 4.6 - i2.x);
        p.z += g * 0.15 * sin(x * 3.1 - i2.x * 0.61 + 1.0) + i2.w * 0.22 * x * x;
    }
    if (kind == 17 && part == 3) { p = hinge + n * length(p - hinge) * (0.7 + 0.8 * S[sp].tail.x); }
    if (kind == 18 && part == 8 && t.z > 1.5) { let c = vec3f(0.08, 0.02, 0.0); p = c + (p - c) * vec3f(1.0, burst, burst); }
    if (kind == 19 && part == 8 && a0.x > 0.4675) { let c = vec3f(0.5, 0.01, 0.0); p = p + (a0.xyz - c) * (burst - 1.0) * 1.6; }
    let l = p;
    if (kind == 19 && spec) { p.x += 0.165; }    // the middle of it in the middle of the window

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
    o.l = vec4f(a0.xyz, a0.w);
    o.t = t;
    o.e = vec4f(w, i2.y, beat, swing);
    o.sp = sp;
    o.pos = place(o.w);
    return o;
}

fn lamp(n: vec3f) -> f32 { let w = 0.5 + 0.5 * dot(n, normalize(F.sun.xyz)); return w * w; }

// the shell, with its days on it
fn shell(v: VO, wide: f32) -> vec3f {
    let sp = v.sp;
    let kind = i32(S[sp].col.w + 0.5);
    let col = S[sp].col.rgb;
    let spec = F.misc.y;
    var deep = col * col * 1.05 + col * 0.12;
    let q = clamp(v.t.x, 0.0, 0.9999) * 93.0;
    let r = dayOf(sp, q);
    // a groove between two days, gone when too fine to see
    let groove = smoothstep(0.0, 0.22, min(fract(q), 1.0 - fract(q))) ;
    let fine = clamp(1.0 - wide * 1.6, 0.0, 1.0);
    let top = sin(v.t.y * 2.0 * PI);             // 1 on the back, -1 underneath
    if (kind == 15) {
        // a borrowed coat: the colours are somebody else's
        let turn = fract(v.t.y * 3.0 + v.t.x * 2.2);
        let red = vec3f(0.80, 0.17, 0.13);
        let yellow = vec3f(0.92, 0.68, 0.13);
        let green = vec3f(0.14, 0.52, 0.26);
        deep = mix(red, yellow, smoothstep(0.30, 0.36, turn));
        deep = mix(deep, green, smoothstep(0.63, 0.69, turn));
        deep = mix(deep, red, smoothstep(0.96, 1.0, turn));
    }
    if (kind == 18) {
        let z = smoothstep(0.38, 0.62, 0.5 + 0.5 * sin(v.t.x * 78.0 + 2.6 * cos(v.t.y * 2.0 * PI * 1.0)));
        deep = mix(vec3f(0.90, 0.87, 0.80), vec3f(0.52, 0.20, 0.10), z * smoothstep(0.20, 0.50, v.t.x) * smoothstep(1.0, 0.86, v.t.x));
    }
    var c = deep * mix(1.0, 0.46 + 1.0 * r, select(0.90, 0.62, kind == 15 || kind == 18 || kind == 16));
    c = mix(c, c * (0.55 + 0.45 * groove), fine);
    if (kind == 16) {
        // plates across the back; round the edge, twenty-four, one an hour
        let a = v.t.x * 5.0;
        let k = abs(v.t.y - 0.25) * 2.0;        // 0 along the spine, .5 at the edge
        let zig = 0.10 * abs(fract(a) - 0.5);
        let seam = min(abs(fract(a) - 0.5), abs(k - 0.15 - zig) * 5.0);
        if (top > 0.10) { c = mix(c * 0.42 + vec3f(0.10, 0.07, 0.02), c * 1.1 + vec3f(0.05, 0.04, 0.0), smoothstep(0.02, 0.12, seam)); }
        else if (top > -0.32) {
            let left = cos(v.t.y * 2.0 * PI) > 0.0;
            let h = select(24.0 - v.t.x * 12.0, v.t.x * 12.0, left);
            let on = smoothstep(0.62, 0.45, abs(h - 0.5 - floor(F.fwd.w)));
            let gap = smoothstep(0.03, 0.10, min(fract(h), 1.0 - fract(h)));
            c = mix(deep * 0.25, mix(col, vec3f(1.0, 0.95, 0.75), 0.35), 0.10 + 0.90 * hourOf(sp, h)) * (0.4 + 0.6 * gap);
            c = mix(c, vec3f(1.3, 1.2, 0.95), on * 0.8);
        } else { c = mix(vec3f(0.80, 0.78, 0.58), col, 0.25) * 0.8; }
    } else if (kind == 17) {
        c = mix(c, col * 0.9, 0.35) * (0.86 + 0.14 * sin(v.l.x * 190.0) * sin(v.l.z * 170.0 + v.l.y * 120.0));
    } else if (kind < 15) {
        // dark points on the back, pale beneath
        c = mix(c, mix(col, vec3f(0.95, 0.90, 0.82), 0.65) * 0.75, smoothstep(-0.05, -0.55, top));
        if (kind == 11) { c = mix(c, vec3f(0.10, 0.015, 0.02), 0.62 * smoothstep(0.75, 0.15, length(v.l.xz * vec2f(6.4, 4.3) - vec2f(-0.02, 0.0))) * smoothstep(0.1, 0.5, top) * (1.0 - 0.5 * r)); }
        if (kind == 12 || kind == 13) { c *= 0.80 + 0.35 * step(0.62, sin(v.l.x * 120.0) * sin(v.l.z * 120.0 + 1.0)); }
        if (kind == 10) { c += vec3f(0.10, 0.14, 0.20) * step(0.80, sin(v.l.x * 150.0 + 2.0 * sin(v.l.z * 60.0)) * sin(v.l.z * 110.0 + v.l.y * 90.0)); }
    }
    // the day in the tank
    let today = smoothstep(1.0, 0.4, abs(q - 0.5 - F.glow[1].z));
    return mix(c, vec3f(1.5, 1.4, 1.1), today * (0.45 + 0.4 * spec));
}

@fragment
fn fsIn(v: VO, @builtin(front_facing) ff: bool) -> @location(0) vec4f {
    let sp = v.sp;
    let part = i32(v.l.w + 0.5);
    let kind = i32(S[sp].col.w + 0.5);
    let spec = F.misc.y;
    let organ = F.misc.z;
    let wide = fwidth(v.t.x * 93.0);
    var n = normalize(v.n);
    let V = normalize(F.cam.xyz - v.w);
    if (dot(n, V) < 0.0) { n = -n; }
    let L = F.sun.w;
    let col = S[sp].col.rgb;
    let deep = col * col * 1.05 + col * 0.12;
    let lit = 0.30 + (0.40 + 0.85 * L) * lamp(n);
    let s = normalize(F.sun.xyz);
    let hl = pow(max(dot(n, normalize(s + V)), 0.0), 46.0);
    let fr = pow(1.0 - max(dot(n, V), 0.0), 3.0);
    var c = deep;
    var keep = 1.0;
    var shine = 0.45;
    if (part == 0) {
        c = shell(v, wide);
        // inside a shell: pale, and dark further in
        if ((kind == 15 || kind == 18) && dot(normalize(v.n), V) < 0.0) { c = mix(vec3f(0.30, 0.20, 0.17), vec3f(0.88, 0.76, 0.66), smoothstep(0.90, 1.0, v.t.x)); }
    } else if (part == 1 || part == 12) {
        // the hours go round the legs: a joint an hour, the one now lit
        let h = v.t.x;
        let r = hourOf(sp, h);
        let on = smoothstep(0.62, 0.45, abs(h - 0.5 - floor(F.fwd.w)));
        let edge = min(fract(h), 1.0 - fract(h));
        c = mix(deep * 0.34, mix(col, vec3f(1.0, 0.97, 0.90), 0.30), r * 0.92);
        c *= 0.55 + 0.45 * smoothstep(0.02, 0.10, edge);
        if (part == 12) {
            // cups underneath
            let under = smoothstep(0.30, -0.35, sin(v.t.y * 2.0 * PI));
            let q = fract(v.e.x * 22.0 * (0.6 + 0.7 * v.e.x)) - 0.5;
            let a = (v.t.y - 0.75) * 6.0;
            let cup = smoothstep(0.42, 0.30, length(vec2f(q, abs(a) - 0.45)));
            c = mix(c, mix(vec3f(0.95, 0.85, 0.80), vec3f(0.55, 0.35, 0.34), smoothstep(0.22, 0.10, length(vec2f(q, abs(a) - 0.45)))), cup * under);
        }
        if (kind == 12) { c = mix(c, vec3f(0.95, 0.90, 0.92) * 0.8, 0.55 * smoothstep(0.30, 0.5, abs(fract(v.e.x * 7.0) - 0.5))); }
        c = mix(c, vec3f(1.45, 1.32, 1.0), on * (0.55 + 0.30 * spec));
        if (organ > 0.5 && abs(organ - 3.0) > 0.5) { keep = 0.35; }
    } else if (part == 2) {
        let tip = smoothstep(0.72, 0.98, v.t.x);
        c = deep * (0.75 + 0.45 * v.t.x);
        if (kind == 14) { c = mix(c, vec3f(0.96, 0.92, 0.80), 0.70 * step(0.5, v.t.w) * step(v.t.w, 1.5) * smoothstep(0.0, 0.25, v.t.x)); }
        if (kind == 11) { c = mix(c, col * 1.05, 0.5); }
        c = mix(c, select(vec3f(0.95, 0.88, 0.78), vec3f(0.05, 0.03, 0.04), kind == 13 || kind == 12), tip * 0.8);
        if (organ > 0.5 && organ < 4.5) { keep = 0.5; }
        shine = 0.7;
    } else if (part == 3) {
        c = vec3f(0.012, 0.016, 0.022);
        if (kind > 15 && kind < 19) {
            let side = abs(normalize(v.l.xyz - vec3f(v.l.x, v.l.y, 0.0)).z);
            c = mix(vec3f(0.75, 0.62, 0.30), c, smoothstep(0.30, 0.45, v.t.y) * smoothstep(0.70, 0.55, v.t.y)) * side;
        }
        shine = 1.6;
    } else if (part == 4) {
        c = mix(col, vec3f(1.0), 0.35) * (0.55 + 0.45 * step(0.35, fract(v.e.x * 14.0)));
    } else if (part == 5) {
        c = deep * (0.75 + 0.35 * sin(v.t.y * 2.0 * PI * 9.0)) + col * 0.45 * smoothstep(0.80, 1.0, v.t.x);
        if (organ > 4.5 && organ < 5.5) { c += col * 0.6; } else if (organ > 0.5) { keep = 0.45; }
    } else if (part == 6) {
        let k = i32(v.t.x + 0.5);
        c = foodCol(k) * 1.15;
        let q = v.l.xyz * 5.0;
        var m = 0.0;
        if (k == 0) { m = 1.0 - smoothstep(0.25, 0.45, length(fract(q.xy) - 0.5)); }
        if (k == 1) { m = smoothstep(0.55, 0.85, abs(sin(q.x * 3.2))); }
        if (k == 2) { m = smoothstep(0.55, 0.85, abs(sin(q.y * 3.2))); }
        if (k == 3) { m = smoothstep(0.55, 0.85, abs(sin((q.x + q.y) * 2.4))); }
        if (k == 4) { m = step(0.5, fract(q.x)) * step(0.5, fract(q.y)); }
        c = mix(c, c * 0.45, m * 0.7);
        if (organ > 0.5 && abs(organ - 1.0) > 0.5) { keep = 0.30; }
    } else if (part == 7) {
        c = mix(col, vec3f(1.0, 0.93, 0.82), 0.45) * (0.35 + v.t.x * (0.9 + 1.0 * v.t.y));
        if (organ > 0.5 && abs(organ - 4.0) > 0.5) { keep = 0.30; }
    } else if (part == 8) {
        // a window in the side, to see what it ate
        if (kind == 18 && spec > 0.5 && v.t.z < 0.5 && v.l.x < 0.205 && abs(dot(n, V)) > 0.42) { discard; }
        c = mix(deep, col, 0.35) * 0.85;
        let k = i32(v.t.z + 0.5);
        if (kind == 15) { c = mix(vec3f(0.85, 0.48, 0.42), col, 0.45) * (0.6 + 0.4 * sin(v.l.x * 90.0 + v.l.z * 60.0) * 0.4 + 0.1); }
        if (k == 1 || kind == 16) { c = mix(deep * 0.55, vec3f(0.86, 0.80, 0.55), smoothstep(0.06, 0.16, 0.5 - length(fract(v.l.xz * 26.0 + v.l.y * 13.0) - 0.5) - 0.06)); }
        if (k == 2) { c = mix(vec3f(0.60, 0.30, 0.16), vec3f(0.95, 0.90, 0.80), smoothstep(0.34, 0.24, length(fract(v.l.xz * 30.0) - 0.5))); }
        else if (kind == 18) { c = vec3f(0.88, 0.80, 0.70); }
        if (k == 4) { c = foodCol(foodAt(sp, v.t.x)) * 1.1; if (organ > 1.5) { keep = 0.35; } }
        if (k == 3) { c = mix(col, vec3f(1.0, 0.75, 0.6), 0.3); }
    } else if (part == 9) {
        // a piece of each thing it took
        let k = foodAt(sp, v.t.x);
        c = foodCol(k) * (0.72 + 0.30 * sin(v.l.x * 210.0) * sin(v.l.y * 190.0 + v.l.z * 200.0));
        c = c * c * 0.75 + c * 0.35;
        if (organ > 1.5) { keep = 0.35; } else if (organ > 0.5) { c *= 1.3; }
    } else if (part == 11) {
        c = mix(col, vec3f(1.0, 0.85, 0.75), 0.4) * (0.5 + 0.6 * step(0.55, fract(v.e.x * 9.0)));
        if (abs(v.t.z - F.glow[1].z) < 0.6) { c = vec3f(1.6, 1.45, 1.1); }
        if (organ > 0.5 && abs(organ - 2.0) > 0.5) { keep = 0.35; }
    } else if (part == 13) {
        let q = fract(vec2f(v.e.x * 13.0, v.t.y * 9.0 + floor(v.e.x * 13.0) * 0.5)) - 0.5;
        c = mix(vec3f(0.85, 0.80, 0.55), deep * 0.55, smoothstep(0.46, 0.34, max(abs(q.x), abs(q.y))));
        if (organ > 4.5 && organ < 5.5) { c += col * 0.5; } else if (organ > 0.5) { keep = 0.45; }
    } else if (part == 14) {
        let r = hourOf(sp, v.t.z + 0.1);
        let on = smoothstep(0.62, 0.45, abs(v.t.z - floor(F.fwd.w)));
        c = mix(vec3f(0.62, 0.42, 0.34), vec3f(0.98, 0.92, 0.86), 0.35 + 0.6 * r) * (0.8 + 0.2 * sin(v.e.x * 60.0));
        c = mix(c, vec3f(1.5, 1.35, 1.0), on * 0.75);
        if (organ > 0.5 && abs(organ - 3.0) > 0.5) { keep = 0.4; }
    }
    var o = c * lit * 1.25;
    o += (c * 0.6 + 0.25) * hl * shine * (0.35 + 0.8 * L);
    o += mix(col, vec3f(0.7, 0.95, 1.0), 0.6) * fr * 0.22 * (0.4 + L);
    o += caustic(v.w.xz * 1.6 + v.w.y, F.cam.w) * max(n.y, 0.0) * L * (c * 0.5 + 0.05) * 0.7 * (1.0 - spec);
    // the shade of its own body
    o *= 0.62 + 0.38 * smoothstep(-0.9, 0.5, n.y);
    o *= keep;
    return vec4f(mix(water(-V) * 0.92, fog(o, v.w), max(smoothstep(0.0, 0.8, v.e.y), spec)), 1.0);
}

// glass: the swimming bells always, a shell only under the lens
@fragment
fn fsOut(v: VO, @builtin(front_facing) ff: bool) -> @location(0) vec4f {
    let sp = v.sp;
    let part = i32(v.l.w + 0.5);
    let col = S[sp].col.rgb;
    let spec = F.misc.y;
    let organ = F.misc.z;
    let wide = fwidth(v.t.x * 93.0);
    var n = normalize(v.n);
    let V = normalize(F.cam.xyz - v.w);
    let face = dot(n, V);
    if (face < 0.0) { n = -n; }
    let L = F.sun.w;
    let lit = 0.45 + (0.35 + 0.75 * L) * lamp(n);
    let fr = pow(1.0 - min(abs(face), 1.0), 2.2);
    let hl = pow(max(dot(n, normalize(normalize(F.sun.xyz) + V)), 0.0), 60.0);
    var c = vec3f(0.0);
    var a = 0.0;
    if (part == 10) {
        let h = v.t.z;
        let on = smoothstep(0.62, 0.45, abs(h - floor(F.fwd.w)));
        let hs = fract(sin((h + 1.0) * 12.98) * 43758.5);
        // each one has a light of its own, going on and off as a machine's does
        let lamp2 = step(0.42, fract(hs * 7.0 + F.cam.w * (0.6 + 1.7 * hs)));
        c = col * (0.35 + 0.5 * lit) + mix(col, vec3f(1.0), 0.6) * fr * 0.9 + mix(col, vec3f(1.0, 0.75, 0.5), hs) * lamp2 * smoothstep(0.5, 0.1, v.e.x) * 1.5;
        c = mix(c, vec3f(1.4, 1.25, 1.0), on * 0.6);
        a = 0.26 + 0.60 * fr + 0.35 * lamp2 * smoothstep(0.5, 0.1, v.e.x) + on * 0.3;
        if (organ > 0.5 && abs(organ - 3.0) > 0.5 && organ < 4.5) { a *= 0.4; }
    } else {
        let r = dayOf(sp, clamp(v.t.x, 0.0, 0.9999) * 93.0);
        let s = shell(v, wide);
        c = s * lit * 1.1 + mix(col, vec3f(1.0), 0.5) * fr * 0.7;
        a = 0.10 + 0.22 * r + 0.62 * fr;
        if (organ > 1.5 && organ < 2.5) { a = 0.25 + 0.65 * r; c *= 1.15; } else if (organ > 0.5) { a *= 0.6; }
        // the turtle's hours are round the edge of its shell
        let rim = sin(v.t.y * 2.0 * PI);
        if (i32(S[sp].col.w + 0.5) == 16 && rim < 0.10 && rim > -0.32 && (organ < 0.5 || abs(organ - 3.0) < 0.5)) { a = 0.92; }
    }
    c += vec3f(0.9, 1.0, 1.0) * hl * (0.35 + 0.75 * L);
    if (!ff) { a *= 0.45; }
    a = clamp(a, 0.0, 1.0) * v.e.y;
    return vec4f(fog(c, v.w) * a, a);
}
