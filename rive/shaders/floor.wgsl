// made by tools/shaders.sh from tools/shaders/floor.src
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
    let k = 1.0 - exp(-max(d - 2.2, 0.0) * 0.30);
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
    @location(2) g: vec3f,   // day 0..1, hour 0..1, height 0..1
};

// a: day, hour, height before, height now. b: slopes before, slopes now.
@vertex
fn vs(@location(0) a: vec4f, @location(1) b: vec4f) -> VO {
    var o: VO;
    let m = F.now.z;
    let h = mix(a.z, a.w, m);
    let s = mix(b.xy, b.zw, m);
    let W = F.now.w;
    let x = (a.x * 2.0 - 1.0) * W;
    let z = -0.46 - a.y * 2.7;
    let dune = 0.016 * sin(x * 5.1 + z * 2.0) + 0.011 * sin(z * 9.0 - x * 2.2);
    let H = 0.50;
    let y = FLOOR + h * H + dune;
    o.w = vec3f(x, y, z);
    o.n = normalize(vec3f(-s.x * H / (2.0 * W), 1.0, s.y * H / 2.7) + vec3f(-0.07 * cos(x * 5.1 + z * 2.0), 0.0, -0.09 * cos(z * 9.0 - x * 2.2)));
    o.g = vec3f(a.x, a.y, h);
    o.pos = place(o.w);
    return o;
}

fn line(d: f32, w: f32) -> f32 {
    return 1.0 - smoothstep(0.0, 1.0, abs(d) / max(w, 1e-5));
}

@fragment
fn fs(v: VO) -> @location(0) vec4f {
    let n = normalize(v.n);
    let s = normalize(F.sun.xyz);
    let L = F.sun.w;
    let lit = max(dot(n, s), 0.0);
    let h = v.g.z;
    let t = F.cam.w;
    var c = mix(vec3f(0.035, 0.085, 0.095), vec3f(0.12, 0.23, 0.22), 0.25 + 0.5 * n.y * n.y);
    c *= 0.30 + 1.05 * lit * (0.25 + L);
    c += F.tint.rgb * h * (0.10 + 0.34 * h);
    // ripples in the sand, near the viewer
    let near = smoothstep(4.2, 2.0, length(v.w - F.cam.xyz));
    let rp = sin(v.w.z * 46.0 + 2.2 * sin(v.w.x * 5.0 + v.w.z * 3.0) + 1.1 * sin(v.w.x * 13.0));
    c *= 1.0 + 0.20 * rp * near * (1.0 - smoothstep(0.02, 0.12, h));
    let inside = smoothstep(-0.002, 0.004, v.g.x) * smoothstep(-0.002, 0.004, 1.0 - v.g.x) * smoothstep(-0.002, 0.004, v.g.y) * smoothstep(-0.002, 0.004, 1.0 - v.g.y);
    // contour lines: equal numbers of requests
    let q = h * 9.0;
    let e = fwidth(q);
    let ct = line(fract(q + 0.5) - 0.5, e * 1.1) * smoothstep(0.02, 0.09, h) * (1.0 - smoothstep(0.35, 0.9, e));
    c += (F.tint.rgb * 0.85 + vec3f(0.05)) * ct * inside * 0.75;
    // the hour now crosses the whole floor; the day now runs away from the viewer
    let dz = v.w.z - F.now.x;
    let ez = fwidth(v.w.z);
    let hr = line(dz, 0.010 + ez * 0.9) + 0.35 * exp(-abs(dz) * 18.0);
    let dx = v.w.x - F.now.y;
    let ex = fwidth(v.w.x);
    let dy = line(dx, 0.006 + ex * 0.9) + 0.30 * exp(-abs(dx) * 24.0);
    c += vec3f(1.0, 0.84, 0.50) * (hr * (0.35 + 0.9 * h) + dy * (0.25 + 0.9 * h)) * inside * 0.8;
    let sp = caustic(v.w.xz + s.xz * v.w.y, t);
    c += (F.top.rgb * 0.75 + vec3f(0.05, 0.07, 0.06)) * sp * (0.07 + 0.55 * L) * (0.35 + 0.65 * lit);
    for (var i = 0; i < 6; i++) {
        let fx = ((f32(i) + 0.5) / 3.0 - 1.0) * F.right.w;
        var g = F.glow[0][min(i, 3)];
        if (i > 3) { g = F.glow[1][i - 4]; }
        let d = length((v.w.xz - vec2f(fx, 0.0)) / max(F.misc.w, 0.01));
        c += foodCol(i) * exp(-d * d * 0.55) * (0.05 + 0.10 * g);
        c *= 1.0 - 0.35 * exp(-d * d * 1.6);
    }
    let edge = smoothstep(0.0, 0.30, 1.0 - abs(v.g.x * 2.0 - 1.0) * 0.42);
    let f = fog(c, v.w);
    return vec4f(mix(water(normalize(v.w - F.cam.xyz)) * 0.92, f, edge), 1.0);
}
