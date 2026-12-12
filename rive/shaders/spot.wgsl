// made by tools/shaders.sh from tools/shaders/spot.src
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
    @location(2) k: vec3f,   // up the stem, how much is read here, hash
};

// a place, or a few next to each other, standing on the map: taller and brighter the more its pages were opened.
// p: stem, up 0 to 1. s: place on the map, height of the ground, hash. q: before, now
@vertex
fn vs(@location(0) p: vec3f, @location(1) n: vec3f, @location(2) s: vec4f, @location(3) q: vec2f) -> VO {
    var o: VO;
    let R = F.map.x;
    let v = mix(q.x, q.y, F.now.z) * F.map.z;
    let near = clamp(length(vec3f(s.x * R, FLOOR, F.map.y - s.y * R) - F.cam.xyz) / 3.2, 0.45, 1.0);
    let tall = mix(0.55, 1.0, near) * (0.012 + 0.200 * v * v) * smoothstep(0.0, 0.05, v);
    let fat = near * (0.0024 + 0.0072 * v) * smoothstep(0.0, 0.05, v) * mix(1.0, 1.35, F.map.w);
    var c = vec3f(s.x * R, 0.0, F.map.y - s.y * R);
    c.y = FLOOR + s.z * 0.50 * F.map.z * under(c.z) + dune(c.x, c.z);
    let t = F.cam.w;
    let lean = p.y * p.y * tall * 0.22;
    let sway = vec2f(sin(t * 0.9 + c.x * 5.0 + s.w * 2.0), cos(t * 0.7 + c.z * 6.0)) * lean;
    o.w = c + vec3f(p.x * fat + sway.x, p.y * tall, p.z * fat + sway.y);
    o.n = n;
    o.k = vec3f(p.y, v, s.w);
    o.pos = place(o.w);
    return o;
}

@fragment
fn fs(v: VO) -> @location(0) vec4f {
    let n = normalize(v.n);
    let V = normalize(F.cam.xyz - v.w);
    let s = normalize(F.sun.xyz);
    let lit = 0.5 + 0.5 * dot(n, s);
    let base = F.tint.rgb;
    var c = base * (0.34 + 0.50 * lit * (0.4 + F.sun.w)) * (0.35 + 0.80 * v.k.x);
    let tip = smoothstep(0.55, 1.0, v.k.x);
    let beat = 0.88 + 0.12 * sin(F.cam.w * 1.7 + v.k.z * 6.283);
    c += mix(base, vec3f(1.0, 0.97, 0.88), 0.18 + 0.22 * v.k.y) * tip * (0.30 + 0.75 * v.k.y) * beat;
    c += base * pow(1.0 - max(dot(n, V), 0.0), 2.0) * 0.35;
    return vec4f(fog(c, v.w), 1.0);
}
