// made by tools/shaders.sh from tools/shaders/prop.src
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
struct VO {
    @builtin(position) pos: vec4f,
    @location(0) w: vec3f,
    @location(1) n: vec3f,
    @location(2) m: vec4f,   // feeder, order, kind, hash
};

fn at8(a: array<vec4f, 2>, i: i32) -> f32 {
    if (i < 4) { return a[0][i]; }
    return a[1][i - 4];
}

// p: shape around its own pivot. piv: pivot around the feeder. m: feeder, order in which it appears, turning speed, kind
@vertex
fn vs(@location(0) p: vec3f, @location(1) n: vec3f, @location(2) piv: vec3f, @location(3) m: vec4f) -> VO {
    var o: VO;
    let t = F.cam.w;
    let i = i32(m.x + 0.5);
    let L = at8(F.lev, i);
    let hash = fract(m.y * 43.7 + m.x * 0.37);
    var s = smoothstep(m.y - 0.05, m.y + 0.02, L);
    if (m.w > 7.5) { s = smoothstep(0.0, 0.12, F.tint.w); }
    if (m.w > 5.5 && m.w < 6.5) { s = 1.0; }
    let lattice = m.w > 2.5 && m.w < 3.5;
    let a = select(t * m.z + hash * 6.283 * step(0.001, abs(m.z)), t * 0.22, lattice);
    let ca = cos(a);
    let sa = sin(a);
    var q = vec3f(p.x * ca + p.z * sa, p.y, -p.x * sa + p.z * ca) * s;
    let nn = vec3f(n.x * ca + n.z * sa, n.y, -n.x * sa + n.z * ca);
    var c = piv;
    if (m.w < 4.5) {
        // loose pieces drift round their feeder
        let b = select(t * 0.10 * (0.6 + hash), t * 0.22, lattice);
        let cb = cos(b);
        let sb = sin(b);
        c = vec3f(piv.x * cb + piv.z * sb, piv.y + select(0.05, 0.0, lattice) * sin(t * 0.8 + hash * 12.0), -piv.x * sb + piv.z * cb);
    }
    let x = ((f32(i) + 0.5) / 3.0 - 1.0) * F.right.w;
    o.w = vec3f(x, FLOOR + 0.012, 0.0) + (c + q) * F.misc.w;
    o.n = nn;
    o.m = vec4f(m.x, m.y, m.w, hash);
    o.pos = place(o.w);
    return o;
}

@fragment
fn fs(v: VO) -> @location(0) vec4f {
    let i = i32(v.m.x + 0.5);
    var n = normalize(v.n);
    let V = normalize(F.cam.xyz - v.w);
    if (dot(n, V) < 0.0) { n = -n; }
    let s = normalize(F.sun.xyz);
    let L = F.sun.w;
    var base = foodCol(i);
    let g = at8(F.glow, i);
    if (v.m.z > 7.5) { base = vec3f(1.0, 0.30, 0.28); }
    if (i == 0 && F.lev[1].w > 0.5) { base = vec3f(0.45, 0.52, 0.56); }
    if (v.m.z > 4.5 && v.m.z < 5.5) { base = mix(base, vec3f(0.05, 0.02, 0.03), 0.82); }
    let wrap = 0.5 + 0.5 * dot(n, s);
    var c = base * (0.27 + 0.78 * wrap * wrap * (0.35 + L));
    let rim = pow(1.0 - max(dot(n, V), 0.0), 2.6);
    c += base * rim * (0.75 + 0.5 * g);
    let hv = normalize(s + V);
    c += vec3f(0.9, 1.0, 1.0) * pow(max(dot(n, hv), 0.0), 42.0) * (0.15 + 0.6 * L);
    c += base * caustic(v.w.xz + v.w.y * 0.6, F.cam.w) * 0.35 * L;
    c += base * g * 0.16;
    if (v.m.z > 7.5) { c = base * (0.75 + 0.45 * sin(F.cam.w * 3.0 + v.w.y * 20.0)) * (0.7 + g); }
    let sel = F.lev[1].z;
    if (sel > -0.5 && abs(sel - v.m.x) > 0.5) { c *= 0.25; }
    return vec4f(fog(c, v.w), 1.0);
}
