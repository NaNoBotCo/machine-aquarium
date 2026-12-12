// made by tools/shaders.sh from tools/shaders/sprite.src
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
    @location(0) q: vec2f,
    @location(1) c: vec4f,
    @location(2) k: f32,
};

// q: corner. p: place, size. c: colour, strength. k: 0 glow 1 bubble 2 food 3 lantern 4 ring 5 mote 6 shadow
@vertex
fn vs(@location(0) q: vec2f, @location(1) p: vec4f, @location(2) c: vec4f, @location(3) k: vec4f) -> VO {
    var o: VO;
    var w = p.xyz + (F.right.xyz * q.x + F.up.xyz * q.y) * p.w;
    if (k.x > 5.5) { w = p.xyz + vec3f(q.x, 0.0, q.y * 0.6) * p.w; }
    o.pos = place(w);
    o.q = q;
    let d = length(p.xyz - F.cam.xyz);
    let near = smoothstep(0.25, 0.9, d);
    o.c = vec4f(c.rgb, c.a * exp(-max(d - 2.4, 0.0) * 0.26) * mix(near, 1.0, F.misc.y));
    o.k = k.x;
    return o;
}

@fragment
fn fs(v: VO) -> @location(0) vec4f {
    let r = length(v.q);
    let a = v.c.a;
    if (v.k > 5.5) { return vec4f(0.0, 0.0, 0.0, smoothstep(1.0, 0.1, r) * a); }
    if (v.k > 3.5 && v.k < 4.5) {
        let e = smoothstep(0.16, 0.0, abs(r - 0.82)) * a;
        return vec4f(v.c.rgb * e, 0.0);
    }
    if (v.k > 0.5 && v.k < 1.5) {
        let rim = smoothstep(0.55, 0.92, r) * smoothstep(1.0, 0.94, r);
        let hi = smoothstep(0.28, 0.0, length(v.q - vec2f(-0.36, 0.40)));
        let lo = 0.35 * smoothstep(0.35, 0.0, length(v.q - vec2f(0.34, -0.42)));
        return vec4f(v.c.rgb * (rim * 0.75 + hi + lo + 0.05 * step(r, 0.95)) * a, 0.0);
    }
    var g = max(1.0 - r, 0.0);
    g = g * g;
    if (v.k > 1.5 && v.k < 3.5) {
        let core = smoothstep(0.30, 0.16, r);
        return vec4f((v.c.rgb * g * 0.75 + mix(v.c.rgb, vec3f(1.0), 0.5) * core) * a, core * a * 0.6);
    }
    return vec4f(v.c.rgb * g * a, 0.0);
}
