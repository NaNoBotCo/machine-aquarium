// made by tools/shaders.sh from tools/shaders/lines.src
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
    @location(1) k: vec4f,   // across, kind, strength, along
};

// rivers and roads of the north, laid over the relief. a: place on the map, side, kind and width. b: direction, height, length so far
@vertex
fn vs(@location(0) a: vec4f, @location(1) b: vec4f) -> VO {
    var o: VO;
    let R = F.map.x;
    let kind = floor(a.w / 10.0);
    let wide = a.w - kind * 10.0;
    var p = vec3f(a.x * R, 0.0, F.map.y - a.y * R);
    p.y = FLOOR + b.z * 0.50 * F.map.z * under(p.z) + dune(p.x, p.z) + 0.004;
    let d = max(dot(p - F.cam.xyz, F.fwd.xyz), 0.2);
    let px = d * F.up.w * 0.0026;                // about a pixel and a half at that distance
    let want = (0.0014 + 0.0014 * wide) * select(1.0, 1.35, kind != 1.0) * clamp(d / 3.2, 0.42, 1.0);
    let thick = max(want, px);
    let side = normalize(vec3f(b.y, 0.0, b.x));
    o.w = p + side * a.z * thick;
    o.k = vec4f(a.z, kind, want / thick, b.w);
    o.pos = place(o.w);
    o.pos.z -= 0.0035 * o.pos.w;
    return o;
}

@fragment
fn fs(v: VO) -> @location(0) vec4f {
    let r = length(v.w.xz - vec2f(0.0, F.map.y)) / F.map.x;
    var a = (1.0 - smoothstep(0.55, 1.0, abs(v.k.x))) * mix(0.35, 1.0, v.k.z) * F.map.z * smoothstep(1.04, 0.86, r);
    let L = max(F.sun.w, 0.50 * F.map.w);
    let t = F.cam.w;
    var c = vec3f(0.74, 0.74, 0.60) * (0.42 + 0.45 * L);
    if (v.k.y != 1.0) {
        let go = 0.5 + 0.5 * sin(v.k.w * 60.0 - t * 2.2);
        c = vec3f(0.16, 0.62, 0.82) * (0.55 + 0.45 * L) + vec3f(0.30, 0.45, 0.45) * pow(go, 6.0);
        if (v.k.y > 1.5) { c = vec3f(0.62, 0.95, 1.0) * (0.85 + 0.4 * L); }
        a *= 0.95;
    } else { a *= 0.70; }
    return vec4f(fog(c, v.w) * a, a);
}
