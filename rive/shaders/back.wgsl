// made by tools/shaders.sh from tools/shaders/back.src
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
struct VO { @builtin(position) pos: vec4f, @location(0) ndc: vec2f };

@vertex
fn vs(@builtin(vertex_index) i: u32) -> VO {
    var o: VO;
    let p = vec2f(f32(i32(i & 1u) * 4 - 1), f32(i32(i >> 1u) * 4 - 1));
    o.pos = vec4f(p, 1.0, 1.0);
    o.ndc = (p - F.win.zw) / F.win.xy;
    return o;
}

fn h1(x: f32) -> f32 { return fract(sin(x * 91.17) * 4375.5453); }
fn n1(x: f32) -> f32 {
    let i = floor(x);
    let f = x - i;
    return mix(h1(i), h1(i + 1.0), f * f * (3.0 - 2.0 * f));
}

@fragment
fn fs(v: VO) -> @location(0) vec4f {
    let t = F.cam.w;
    let d = normalize(F.fwd.xyz + F.right.xyz * v.ndc.x * F.right.w * F.up.w + F.up.xyz * v.ndc.y * F.up.w);
    var c = water(d);
    let L = F.sun.w;
    // the surface, seen from below
    if (d.y > 0.015) {
        let k = (1.42 - F.cam.y) / d.y;
        let p = F.cam.xyz + d * k;
        let storm = F.top.w;
        let w = caustic(p.xz * 0.62 + vec2f(t * 0.05, 0.0), t * (1.0 + 2.0 * storm));
        let far = exp(-k * 0.17);
        c += (F.top.rgb * 0.9 + vec3f(0.10, 0.13, 0.14)) * w * far * (0.16 + 0.75 * L);
        c += F.top.rgb * far * 0.35 * L;
    }
    // shafts of light, fanning from the sun or the moon
    let s = normalize(F.sun.xyz);
    let a = normalize(cross(s, vec3f(0.0, 0.0, 1.0)));
    let b = cross(s, a);
    let ang = atan2(dot(d, a), dot(d, b));
    let off = 1.0 - max(dot(d, s), 0.0);
    var r = n1(ang * 9.0 + t * 0.07) * n1(ang * 23.0 - t * 0.11) + 0.5 * n1(ang * 41.0 + t * 0.16) * n1(ang * 5.0);
    r = smoothstep(0.22, 1.0, r) * smoothstep(0.0, 0.18, off) * exp(-off * 2.1) * smoothstep(-0.55, 0.35, d.y);
    c += (F.top.rgb + vec3f(0.05, 0.10, 0.10)) * r * (0.10 + 0.85 * L);
    if (F.misc.y > 0.5) {
        let r = length(v.ndc * vec2f(0.8, 0.9));
        c = mix(vec3f(0.035, 0.125, 0.160), vec3f(0.008, 0.035, 0.050), smoothstep(0.1, 1.3, r));
    }
    return vec4f(c, 1.0);
}
