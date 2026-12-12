// The sea under the Machine Aquarium. The page runs the fish and sends where each one is; everything here is drawn
// from that and from the callers' measured bodies. Numbers arrive as text, six bits to a character from '0' up.
import { Layout, Context } from "rive/host";
import { Renderer } from "rive/renderer";
import { ImageSampler, ImageWrap, ImageFilter } from "rive/image";
import { BlendMode } from "rive/paint";
import { Mat4 } from "rive/mat4";
import { Mat2D } from "rive/mat2d";
import { PropertyString, PropertyNumber } from "rive/data";
import {
    GPUBuffer, GPUCanvas, GPUTexture, GPUTextureDesc, GPUTextureView, GPUPipeline, GPUPipelineDesc, GPUBindGroup, GPUBindGroupUBO,
    GPUShaderModule, GPUColorTargetDesc, GPUBlendState, GPUVertexAttribute, GPUVertexBufferLayout, GPUDepthStencilDesc,
    GPUPassDesc, GPUColorAttachment, GPURenderPass,
} from "rive/gpu";
import {
    BufferUsage, TextureFormat, VertexFormat, VertexStepMode, CompareFunction, BlendFactor, LoadOp, StoreOp, IndexFormat,
} from "rive/gpu_enums";
import { Mesh, buildSkin, buildInside, buildProps } from "./shapes";
import { buildBeast } from "./beasts";

const KINDS: i32 = 14;
const BEASTS: i32 = 10;         // kinds 10 to 19
const NEAR: i32 = 26;           // up to this many of one kind are drawn fine
const DAYS: i32 = 93;
const HOURS: i32 = 24;
const SKIN: i32 = 37 * 4;
const FRAME: i32 = 96;
const FISH: i32 = 12;
const SPRITE: i32 = 12;
const MAX_FISH: i32 = 1200;
const MAX_MINI: i32 = 3200;
const MAX_SPRITE: i32 = 3600;
const F2: StaticArray<f32> = [0, 0];       // where now is on the ground
const MAX_SPOT: i32 = 4000;
const FRONT: i32 = 24;          // rows of ground in front of the data
const HALF: f32 = 0.32492;      // tangent of half the field of view

class Text {
    at: usize = 0;
    end: usize = 0;
    text: string = "";

    open(text: string): void {
        this.text = text;
        this.at = changetype<usize>(text);
        this.end = this.at + (<usize>text.length << 1);
    }
    one(): i32 {
        if (this.at >= this.end) { return 0; }
        let c = <i32>load<u16>(this.at) - 48;
        this.at += 2;
        return c & 63;
    }
    two(lo: f32, hi: f32): f32 {
        let a = this.one();
        let v = (a << 6) | this.one();
        return lo + (hi - lo) * <f32>v / 4095.0;
    }
    three(lo: f32, hi: f32): f32 {
        let a = this.one();
        let b = this.one();
        let v = (a << 12) | (b << 6) | this.one();
        return lo + (hi - lo) * <f32>v / 262143.0;
    }
}

function attr(stride: u32, step: VertexStepMode, parts: Array<i32>, slot: u32): GPUVertexBufferLayout {
    let out = new GPUVertexBufferLayout();
    out.stride = stride;
    out.stepMode = step;
    let at: u32 = 0;
    for (let i = 0; i < parts.length; i++) {
        let n = parts[i];
        let f = n == 2 ? VertexFormat.float2 : n == 3 ? VertexFormat.float3 : VertexFormat.float4;
        out.attributes.push(new GPUVertexAttribute(f, slot + <u32>i, at));
        at += <u32>n * 4;
    }
    return out;
}

function pipe(canvas: GPUCanvas, module: GPUShaderModule, fs: string, layouts: Array<GPUVertexBufferLayout>,
              samples: u32, write: bool, compare: CompareFunction, blended: bool): GPUPipeline {
    let d = new GPUPipelineDesc();
    d.vertexModule = module;
    d.vertexEntryPoint = "vs";
    d.fragmentModule = module;
    d.fragmentEntryPoint = fs;
    let target = new GPUColorTargetDesc();
    target.format = <TextureFormat>canvas.format;
    if (blended) {
        let b = new GPUBlendState();
        b.dstColor = BlendFactor.oneMinusSrcAlpha;
        b.dstAlpha = BlendFactor.oneMinusSrcAlpha;
        target.blend = b;
    }
    d.colorTargets = [target];
    d.vertexBuffers = layouts;
    let z = new GPUDepthStencilDesc();
    z.format = TextureFormat.depth32float;
    z.compare = compare;
    z.write = write;
    d.depthStencil = z;
    d.sampleCount = samples;
    return new GPUPipeline(d);
}

class Geo {
    v: GPUBuffer;
    i: GPUBuffer;
    n: u32;

    constructor(m: Mesh) {
        let vb = new ArrayBuffer(m.v.length * 4);
        for (let k = 0; k < m.v.length; k++) { store<f32>(changetype<usize>(vb) + (<usize>k << 2), m.v[k]); }
        let count = (m.i.length + 1) & ~1;
        let ib = new ArrayBuffer(count * 2);
        for (let k = 0; k < m.i.length; k++) { store<u16>(changetype<usize>(ib) + (<usize>k << 1), <u16>m.i[k]); }
        this.v = new GPUBuffer(BufferUsage.vertex, <u32>vb.byteLength, vb, true);
        this.i = new GPUBuffer(BufferUsage.index, <u32>ib.byteLength, ib, true);
        this.n = <u32>m.i.length;
    }
    draw(pass: GPURenderPass, copies: u32): void {
        pass.setVertexBuffer(0, this.v);
        pass.setIndexBuffer(this.i, <u32>IndexFormat.uint16);
        pass.drawIndexed(this.n, copies);
    }
}

function hash(n: f32): f32 {
    let s = Mathf.sin(n * 127.1 + 11.7) * 43758.5453;
    return s - Mathf.floor(s);
}

export class Sea extends Layout {
    canvas: GPUCanvas? = null;
    msaa: GPUTexture? = null;
    msaaView: GPUTextureView? = null;
    depth: GPUTexture? = null;
    depthView: GPUTextureView? = null;
    sampler: ImageSampler = ImageSampler(ImageWrap.clamp, ImageWrap.clamp, ImageFilter.bilinear);
    samples: u32 = 4;

    back: GPUPipeline? = null;
    back2: GPUPipeline? = null;
    ground: GPUPipeline? = null;
    props: GPUPipeline? = null;
    inside: GPUPipeline? = null;
    skin: GPUPipeline? = null;
    lights: GPUPipeline? = null;
    ways: GPUPipeline? = null;
    stems: GPUPipeline? = null;
    solid: GPUPipeline? = null;
    bells: GPUPipeline? = null;
    built: bool = false;

    frameU: GPUBuffer? = null;
    specU: GPUBuffer? = null;
    skinU: GPUBuffer? = null;
    groups: Array<GPUBindGroup> = [];     // per pipeline: sea, then specimen

    skinHi: Geo? = null;
    skinLo: Geo? = null;
    insideHi: Geo? = null;
    insideLo: Geo? = null;
    propGeo: Geo? = null;
    beast: Array<Geo> = [];        // per kind: solid fine, solid coarse, shell fine, shell coarse
    beastV: GPUBuffer? = null;
    beastB: ArrayBuffer = new ArrayBuffer(MAX_FISH * FISH * 4);
    beastRaw: StaticArray<f32> = new StaticArray<f32>(MAX_FISH * FISH);
    beastKind: StaticArray<i32> = new StaticArray<i32>(MAX_FISH);
    beastAt: StaticArray<i32> = new StaticArray<i32>(BEASTS + 1);
    beastN: i32 = 0;
    specKind: i32 = 0;
    floorV: GPUBuffer? = null;
    floorI: GPUBuffer? = null;
    floorN: u32 = 0;
    quadV: GPUBuffer? = null;
    quadI: GPUBuffer? = null;
    fishV: GPUBuffer? = null;
    miniV: GPUBuffer? = null;
    specV: GPUBuffer? = null;
    spriteV: GPUBuffer? = null;

    F: StaticArray<f32> = new StaticArray<f32>(FRAME);
    frameB: ArrayBuffer = new ArrayBuffer(FRAME * 4);
    skinB: ArrayBuffer = new ArrayBuffer(KINDS * SKIN * 4);
    fishB: ArrayBuffer = new ArrayBuffer(MAX_FISH * FISH * 4);
    miniB: ArrayBuffer = new ArrayBuffer(MAX_MINI * FISH * 4);
    specB: ArrayBuffer = new ArrayBuffer(FISH * 4);
    spriteB: ArrayBuffer = new ArrayBuffer(MAX_SPRITE * SPRITE * 4);
    raw: StaticArray<f32> = new StaticArray<f32>(MAX_FISH * FISH);
    far: StaticArray<f32> = new StaticArray<f32>(MAX_FISH);
    order: StaticArray<i32> = new StaticArray<i32>(MAX_FISH);
    colour: StaticArray<f32> = new StaticArray<f32>(32 * 3);

    // the ground: what is shown, where it came from, where it is going
    cols: i32 = 0;
    rows: i32 = 0;
    was: StaticArray<f32> = new StaticArray<f32>(DAYS * HOURS);
    now: StaticArray<f32> = new StaticArray<f32>(DAYS * HOURS);
    floorB: ArrayBuffer = new ArrayBuffer(0);
    rise: f32 = 1;
    tint: StaticArray<f32> = [0.3, 0.6, 0.6];
    tintNow: StaticArray<f32> = [0.3, 0.6, 0.6];

    // the map: how high the land is, rivers and roads, and where the places stand
    land: StaticArray<f32> = new StaticArray<f32>(0);
    grid: i32 = 0;
    span: f32 = 1.15;
    wayV: GPUBuffer? = null;
    wayI: GPUBuffer? = null;
    wayN: u32 = 0;
    stem: Geo? = null;
    spotV: GPUBuffer? = null;
    spotB: ArrayBuffer = new ArrayBuffer(MAX_SPOT * 24);
    spotWas: StaticArray<f32> = new StaticArray<f32>(MAX_SPOT);
    spotNow: StaticArray<f32> = new StaticArray<f32>(MAX_SPOT);
    spotN: i32 = 0;
    wasMap: bool = false;
    nowMap: bool = false;
    half: f32 = 1.2;
    mapR: f32 = 1;
    mapZ: f32 = -1.5;
    look: StaticArray<f32> = [0, 0, 0];
    map: PropertyString? = null;
    spots: PropertyString? = null;
    mapWas: string = "";
    spotsWas: string = "";

    stat: PropertyString? = null;
    floor: PropertyString? = null;
    frame: PropertyString? = null;
    ready: PropertyNumber? = null;
    statWas: string = "";
    floorWas: string = "";
    text: Text = new Text();

    width: f32 = 0;
    height: f32 = 0;
    scale: f32 = 1;
    quality: f32 = 1;
    cw: u32 = 0;
    ch: u32 = 0;
    time: f32 = 0;
    drawn: i32 = 0;
    fishN: i32 = 0;
    miniN: i32 = 0;
    shadowN: i32 = 0;
    spriteN: i32 = 0;
    specOn: bool = false;
    seen: bool = false;
    rect: StaticArray<f32> = new StaticArray<f32>(4);
    context: Context? = null;

    override init(context: Context): bool {
        let vm = context.viewModel();
        if (vm == null) { return true; }
        this.context = context;
        this.stat = vm.getString("stat");
        this.floor = vm.getString("floor");
        this.frame = vm.getString("frame");
        this.map = vm.getString("map");
        this.spots = vm.getString("spots");
        this.ready = vm.getNumber("ready");
        return true;
    }

    private build(context: Context): void {
        if (this.built) { return; }
        this.built = true;
        let canvas = context.gpuCanvas(16, 16);
        if (canvas == null) { context.log("no gpu canvas"); return; }
        this.canvas = canvas;
        let sBack = context.shader("shaders/back");
        let sFloor = context.shader("shaders/floor");
        let sProp = context.shader("shaders/prop");
        let sFish = context.shader("shaders/fish");
        let sSprite = context.shader("shaders/sprite");
        let sBeast = context.shader("shaders/beast");
        let sLines = context.shader("shaders/lines");
        let sSpot = context.shader("shaders/spot");
        if (sBack == null || sFloor == null || sProp == null || sFish == null || sSprite == null || sBeast == null || sLines == null || sSpot == null) { context.log("a shader is missing"); return; }
        let n = this.samples;
        let V = VertexStepMode.vertex;
        let I = VertexStepMode.instance;
        let less = CompareFunction.less;
        this.back = pipe(canvas, sBack, "fs", [], n, false, CompareFunction.lessEqual, false);
        this.back2 = pipe(canvas, sBack, "fs", [], n, true, CompareFunction.always, false);
        this.ground = pipe(canvas, sFloor, "fs", [attr(32, V, [4, 4], 0)], n, true, less, false);
        this.props = pipe(canvas, sProp, "fs", [attr(52, V, [3, 3, 3, 4], 0)], n, true, less, false);
        let fishL = [attr(16, V, [4], 0), attr(<u32>FISH * 4, I, [4, 4, 4], 1)];
        this.inside = pipe(canvas, sFish, "fsIn", fishL, n, true, less, false);
        this.skin = pipe(canvas, sFish, "fsOut", fishL, n, false, less, true);
        this.lights = pipe(canvas, sSprite, "fs", [attr(8, V, [2], 0), attr(<u32>SPRITE * 4, I, [4, 4, 4], 1)], n, false, less, true);

        let beastL = [attr(64, V, [4, 4, 4, 4], 0), attr(<u32>FISH * 4, I, [4, 4, 4], 4)];
        this.solid = pipe(canvas, sBeast, "fsIn", beastL, n, true, less, false);
        this.bells = pipe(canvas, sBeast, "fsOut", beastL, n, false, less, true);

        this.ways = pipe(canvas, sLines, "fs", [attr(32, V, [4, 4], 0)], n, false, less, true);
        this.stems = pipe(canvas, sSpot, "fs", [attr(24, V, [3, 3], 0), attr(24, I, [4, 2], 2)], n, true, less, false);

        let u = BufferUsage.uniform;
        this.frameU = new GPUBuffer(u, <u32>FRAME * 4);
        this.specU = new GPUBuffer(u, <u32>FRAME * 4);
        this.skinU = new GPUBuffer(u, <u32>this.skinB.byteLength);
        let list = [this.back!, this.back2!, this.ground!, this.props!, this.inside!, this.skin!, this.lights!, this.solid!, this.bells!, this.ways!, this.stems!];
        for (let i = 0; i < list.length; i++) {
            for (let k = 0; k < 2; k++) {
                let ubos = [new GPUBindGroupUBO(0, k == 0 ? this.frameU! : this.specU!)];
                if (i == 4 || i == 5 || i == 7 || i == 8) { ubos.push(new GPUBindGroupUBO(1, this.skinU!)); }
                this.groups.push(new GPUBindGroup(list[i].getBindGroupLayout(0), ubos));
            }
        }
        this.skinHi = new Geo(buildSkin(true));
        this.skinLo = new Geo(buildSkin(false));
        this.insideHi = new Geo(buildInside(true));
        this.insideLo = new Geo(buildInside(false));
        this.propGeo = new Geo(buildProps());
        for (let k = 0; k < BEASTS; k++) {
            let fine = buildBeast(10 + k, true), coarse = buildBeast(10 + k, false);
            this.beast.push(new Geo(fine[0])); this.beast.push(new Geo(coarse[0]));
            this.beast.push(new Geo(fine[1])); this.beast.push(new Geo(coarse[1]));
        }
        this.beastV = new GPUBuffer(BufferUsage.vertex, <u32>this.beastB.byteLength);
        this.stem = new Geo(this.buildStem());
        this.spotV = new GPUBuffer(BufferUsage.vertex, <u32>this.spotB.byteLength);
        this.buildFloor();
        let q = new ArrayBuffer(32);
        let c: StaticArray<f32> = [-1, -1, 1, -1, 1, 1, -1, 1];
        for (let i = 0; i < 8; i++) { store<f32>(changetype<usize>(q) + (<usize>i << 2), c[i]); }
        this.quadV = new GPUBuffer(BufferUsage.vertex, 32, q, true);
        let qi = new ArrayBuffer(12);
        let ci: StaticArray<u16> = [0, 1, 2, 0, 2, 3];
        for (let i = 0; i < 6; i++) { store<u16>(changetype<usize>(qi) + (<usize>i << 1), ci[i]); }
        this.quadI = new GPUBuffer(BufferUsage.index, 12, qi, true);
        this.fishV = new GPUBuffer(BufferUsage.vertex, <u32>this.fishB.byteLength);
        this.miniV = new GPUBuffer(BufferUsage.vertex, <u32>this.miniB.byteLength);
        this.specV = new GPUBuffer(BufferUsage.vertex, <u32>this.specB.byteLength);
        this.spriteV = new GPUBuffer(BufferUsage.vertex, <u32>this.spriteB.byteLength);
        this.fit();
    }

    // canvas and depth at the size the page asks for, inside a budget of pixels
    private fit(): void {
        let canvas = this.canvas;
        if (canvas == null || this.width < 2 || this.height < 2) { return; }
        let s = Mathf.min(this.scale, 2.0) * this.quality;
        let w = <u32>Mathf.max(16, Mathf.round(this.width * s));
        let h = <u32>Mathf.max(16, Mathf.round(this.height * s));
        if (w == this.cw && h == this.ch) { return; }
        if (!canvas.resize(w, h)) { return; }
        this.cw = w;
        this.ch = h;
        if (this.msaa != null) { this.msaa!.release(); this.msaa = null; this.msaaView = null; }
        if (this.depth != null) { this.depth!.release(); }
        let d = new GPUTextureDesc();
        d.width = w;
        d.height = h;
        d.renderTarget = true;
        d.sampleCount = this.samples;
        d.format = TextureFormat.depth32float;
        let depth = new GPUTexture(d);
        this.depth = depth;
        this.depthView = depth.view();
        if (this.samples > 1) {
            d.format = <TextureFormat>canvas.format;
            let m = new GPUTexture(d);
            this.msaa = m;
            this.msaaView = m.view();
        }
    }

    override resize(width: f64, height: f64, scale: f64): void {
        this.width = <f32>width;
        this.height = <f32>height;
        this.scale = <f32>scale;
        this.fit();
    }

    // the callers' bodies, once
    private readStat(text: string): void {
        let t = this.text;
        t.open(text);
        this.samples = t.one() == 1 ? 1 : 4;
        let at = changetype<usize>(this.skinB);
        for (let s = 0; s < KINDS; s++) {
            let p = at + <usize>(s * SKIN * 4);
            for (let k = 0; k < 3; k++) {
                let c = t.two(0, 1);
                this.colour[s * 3 + k] = c;
                store<f32>(p + (<usize>k << 2), c);
            }
            store<f32>(p, <f32>t.one(), 12);
            store<f32>(p, t.two(0, 0.5), 16);      // depth
            store<f32>(p, t.two(0, 0.5), 20);      // depth at the tail
            store<f32>(p, t.two(0, 2), 24);        // snout
            store<f32>(p, t.two(0, 1), 28);        // where it ends
            store<f32>(p, t.two(0, 1), 32);        // fork
            store<f32>(p, <f32>t.one(), 36);       // mark
            store<f32>(p, t.two(0, 0.5), 40);      // tail depth
            store<f32>(p, t.two(0, 2), 44);        // pace
            for (let k = 0; k < 3; k++) { store<f32>(p + (<usize>k << 2), t.two(-0.5, 0.5), 48); }
            for (let k = 0; k < 3; k++) { store<f32>(p + (<usize>k << 2), t.two(-0.5, 0.5), 64); }
            store<f32>(p, t.two(0, 1), 60);        // how often it reads the rules
            store<f32>(p, <f32>t.one(), 76);       // what it did when refused
            for (let k = 0; k < 6; k++) { store<f32>(p + (<usize>k << 2), t.two(0, 1), 80); }
            for (let k = 0; k < HOURS; k++) { store<f32>(p + (<usize>k << 2), t.two(0, 1), 112); }
            for (let k = 0; k < DAYS; k++) { store<f32>(p + (<usize>k << 2), t.two(0, 1), 208); }
        }
        let c = this.colour;
        let more: StaticArray<f32> = [
            1.0, 1.0, 1.0,   1.0, 0.80, 0.42,   1.0, 0.32, 0.30,   0.80, 0.94, 1.0,   1.0, 0.86, 0.62,   0.60, 0.85, 0.90,
        ];
        for (let k = 0; k < more.length; k++) { c[KINDS * 3 + k] = more[k]; }
    }

    private buildFloor(): void {
        // inside the data a vertex on each hour and between; around it, sand
        let cols = 16 + DAYS * 2 - 1;
        let rows = FRONT + 5 + HOURS * 4 - 3;
        this.cols = cols;
        this.rows = rows;
        this.floorB = new ArrayBuffer(cols * rows * 32);
        let ib = new ArrayBuffer((cols - 1) * (rows - 1) * 12);
        let p = changetype<usize>(ib);
        for (let r = 0; r < rows - 1; r++) {
            for (let c = 0; c < cols - 1; c++) {
                let a = <u16>(r * cols + c);
                let b = <u16>(a + <u16>cols);
                store<u16>(p, a); store<u16>(p, a + 1, 2); store<u16>(p, b, 4);
                store<u16>(p, a + 1, 6); store<u16>(p, b + 1, 8); store<u16>(p, b, 10);
                p += 12;
            }
        }
        this.floorI = new GPUBuffer(BufferUsage.index, <u32>ib.byteLength, ib, true);
        this.floorN = <u32>((cols - 1) * (rows - 1) * 6);
        this.floorV = new GPUBuffer(BufferUsage.vertex, <u32>this.floorB.byteLength);
        this.fillFloor();
    }
    private dayAt(c: i32): f32 {
        if (c < 8) { let k = <f32>(8 - c) / 8.0; return -0.9 * k * k; }
        let n = DAYS * 2 - 1;
        if (c >= 8 + n) { let k = <f32>(c - 7 - n) / 8.0; return 1.0 + 0.9 * k * k; }
        return <f32>(c - 8) / <f32>(n - 1);
    }
    private hourAt(r: i32): f32 {
        let n = HOURS * 4 - 3;
        if (r < FRONT) { return -0.95 * <f32>(FRONT - r) / <f32>FRONT; }
        if (r >= FRONT + n) { return 1.0 + 0.10 * <f32>(r + 1 - FRONT - n); }
        return <f32>(r - FRONT) / <f32>(n - 1);
    }
    private ground1(h: StaticArray<f32>, d: f32, o: f32): f32 {
        if (d < 0 || d > 1 || o < 0 || o > 1) { return 0; }
        let x = d * <f32>(DAYS - 1);
        let y = o * <f32>(HOURS - 1);
        let i = <i32>Mathf.min(Mathf.floor(x), <f32>(DAYS - 2));
        let j = <i32>Mathf.min(Mathf.floor(y), <f32>(HOURS - 2));
        let fx = x - <f32>i;
        let fy = y - <f32>j;
        fy = fy * fy * (3 - 2 * fy);
        let a = h[i * HOURS + j] * (1 - fy) + h[i * HOURS + j + 1] * fy;
        let b = h[(i + 1) * HOURS + j] * (1 - fy) + h[(i + 1) * HOURS + j + 1] * fy;
        return a + (b - a) * fx;
    }
    // the land at a place on the map, both across and up it from -1 to 1
    private landAt(u: f32, v: f32): f32 {
        let g = this.grid;
        if (g < 2) { return 0; }
        let x = (u / this.span + 1) * 0.5 * <f32>(g - 1);
        let y = (v / this.span + 1) * 0.5 * <f32>(g - 1);
        if (x < 0 || y < 0 || x >= <f32>(g - 1) || y >= <f32>(g - 1)) { return 0; }
        let i = <i32>x, j = <i32>y;
        let fx = x - <f32>i, fy = y - <f32>j;
        let h = this.land;
        let a = h[j * g + i] * (1 - fx) + h[j * g + i + 1] * fx;
        let b = h[(j + 1) * g + i] * (1 - fx) + h[(j + 1) * g + i + 1] * fx;
        return a + (b - a) * fy;
    }
    private groundAt(mapped: bool, h: StaticArray<f32>, d: f32, o: f32): f32 {
        if (!mapped) { return this.ground1(h, d, o); }
        let z: f32 = -0.46 - o * 2.7;
        return this.landAt((d * 2 - 1) * this.half / this.mapR, (this.mapZ - z) / this.mapR) * this.open(z);
    }
    // flat under the stands
    private open(z: f32): f32 { let k = Mathf.min(Mathf.max((-0.18 - z) / 0.57, 0), 1); return k * k * (3 - 2 * k); }
    private fillFloor(): void {
        let p = changetype<usize>(this.floorB);
        let cols = this.cols;
        let rows = this.rows;
        for (let r = 0; r < rows; r++) {
            let o = this.hourAt(r);
            for (let c = 0; c < cols; c++) {
                let d = this.dayAt(c);
                store<f32>(p, d);
                store<f32>(p, o, 4);
                store<f32>(p, this.groundAt(this.wasMap, this.was, d, o), 8);
                store<f32>(p, this.groundAt(this.nowMap, this.now, d, o), 12);
                p += 32;
            }
        }
        let b = changetype<usize>(this.floorB);
        for (let r = 0; r < rows; r++) {
            let r0 = max(r - 1, 0);
            let r1 = min(r + 1, rows - 1);
            for (let c = 0; c < cols; c++) {
                let c0 = max(c - 1, 0);
                let c1 = min(c + 1, cols - 1);
                let q = b + <usize>(r * cols + c) * 32;
                let x0 = b + <usize>(r * cols + c0) * 32;
                let x1 = b + <usize>(r * cols + c1) * 32;
                let y0 = b + <usize>(r0 * cols + c) * 32;
                let y1 = b + <usize>(r1 * cols + c) * 32;
                let dx = load<f32>(x1) - load<f32>(x0);
                let dy = load<f32>(y1, 4) - load<f32>(y0, 4);
                store<f32>(q, (load<f32>(x1, 8) - load<f32>(x0, 8)) / dx, 16);
                store<f32>(q, (load<f32>(y1, 8) - load<f32>(y0, 8)) / dy, 20);
                store<f32>(q, (load<f32>(x1, 12) - load<f32>(x0, 12)) / dx, 24);
                store<f32>(q, (load<f32>(y1, 12) - load<f32>(y0, 12)) / dy, 28);
            }
        }
        this.floorV!.update(0, this.floorB);
    }
    private readFloor(text: string): void {
        let t = this.text;
        t.open(text);
        let k = this.ease(this.rise);
        this.wasMap = k > 0.5 ? this.nowMap : this.wasMap;
        this.nowMap = t.one() > 0;
        t.one();                                // turns with every choice, so that the same ground still arrives
        for (let i = 0; i < 3; i++) { this.tint[i] = t.two(0, 1); }
        for (let i = 0; i < DAYS * HOURS; i++) {
            this.was[i] = this.was[i] + (this.now[i] - this.was[i]) * k;
            this.now[i] = t.two(0, 1);
        }
        this.rise = 0;
        this.fillFloor();
    }
    private buildStem(): Mesh {
        let m = new Mesh(6);
        let up: StaticArray<f32> = [0, 0.55, 0.86, 0.97, 1];
        let wide: StaticArray<f32> = [1, 0.62, 1.15, 0.75, 0];
        let N = 5;
        for (let r = 0; r < 5; r++) {
            for (let i = 0; i < N; i++) {
                let a: f32 = <f32>i / <f32>N * 6.2831853;
                let c = Mathf.cos(a), s = Mathf.sin(a);
                let rise: f32 = r < 2 ? <f32>0.1 : r == 2 ? <f32>0.35 : r == 3 ? <f32>0.8 : <f32>1;
                let out = Mathf.sqrt(Mathf.max(0, 1 - rise * rise));
                m.v.push(c * wide[r]); m.v.push(up[r]); m.v.push(s * wide[r]);
                m.v.push(c * out); m.v.push(rise); m.v.push(s * out);
            }
        }
        for (let r = 0; r < 4; r++) {
            for (let i = 0; i < N; i++) {
                let a = r * N + i, b = r * N + (i + 1) % N;
                m.i.push(a); m.i.push(a + N); m.i.push(b);
                m.i.push(b); m.i.push(a + N); m.i.push(b + N);
            }
        }
        return m;
    }
    // the map arrives once: land, then rivers and roads, then the places
    private readMap(text: string): void {
        let t = this.text;
        t.open(text);
        this.grid = <i32>Mathf.round(t.two(0, 4095));
        this.span = t.two(0, 4);
        this.land = new StaticArray<f32>(this.grid * this.grid);
        for (let i = 0; i < this.land.length; i++) { this.land[i] = t.two(0, 1); }
        let parts = <i32>Mathf.round(t.two(0, 4095)), points = <i32>Mathf.round(t.three(0, 262143));
        let segs = min(points - parts, 16000);
        let vb = new ArrayBuffer(segs * 128), ib = new ArrayBuffer(segs * 12);
        let p = changetype<usize>(vb), q = changetype<usize>(ib), n = 0;
        for (let k = 0; k < parts; k++) {
            let kind = <f32>(t.one() * 10 + t.one());
            let count = t.one();
            let x0 = t.two(-1.2, 1.2), y0 = t.two(-1.2, 1.2);
            let h0 = this.landAt(x0, y0);
            let run = hash(<f32>k) * 3;
            for (let i = 1; i < count; i++) {
                let x1 = t.two(-1.2, 1.2), y1 = t.two(-1.2, 1.2);
                let h1 = this.landAt(x1, y1);
                let dx = x1 - x0, dy = y1 - y0;
                let l = Mathf.sqrt(dx * dx + dy * dy) + 0.000001;
                if (n < segs) {
                    for (let c = 0; c < 4; c++) {
                        let far = c > 1;
                        store<f32>(p, far ? x1 : x0); store<f32>(p, far ? y1 : y0, 4); store<f32>(p, (c & 1) == 0 ? <f32>-1 : <f32>1, 8); store<f32>(p, kind, 12);
                        store<f32>(p, dx / l, 16); store<f32>(p, dy / l, 20); store<f32>(p, far ? h1 : h0, 24); store<f32>(p, far ? run + l : run, 28);
                        p += 32;
                    }
                    let a = <u16>(n * 4);
                    store<u16>(q, a); store<u16>(q, a + 1, 2); store<u16>(q, a + 2, 4);
                    store<u16>(q, a + 1, 6); store<u16>(q, a + 3, 8); store<u16>(q, a + 2, 10);
                    q += 12;
                    n++;
                }
                run += l;
                x0 = x1; y0 = y1; h0 = h1;
            }
        }
        this.wayV = new GPUBuffer(BufferUsage.vertex, <u32>vb.byteLength, vb, true);
        this.wayI = new GPUBuffer(BufferUsage.index, <u32>ib.byteLength, ib, true);
        this.wayN = <u32>(n * 6);
        this.spotN = min(<i32>Mathf.round(t.two(0, 4095)), MAX_SPOT);
        let b = changetype<usize>(this.spotB);
        for (let i = 0; i < this.spotN; i++) {
            let u = t.two(-1, 1), v = t.two(-1, 1);
            store<f32>(b, u); store<f32>(b, v, 4); store<f32>(b, this.landAt(u, v), 8); store<f32>(b, hash(<f32>i + 0.5), 12);
            b += 24;
        }
        if (this.nowMap) { this.fillFloor(); }
    }
    private readSpots(text: string): void {
        let t = this.text;
        t.open(text);
        let k = this.ease(this.rise);
        let b = changetype<usize>(this.spotB);
        for (let i = 0; i < this.spotN; i++) {
            this.spotWas[i] = this.spotWas[i] + (this.spotNow[i] - this.spotWas[i]) * k;
            this.spotNow[i] = <f32>t.one() / 63.0;
            store<f32>(b, this.spotWas[i], 16); store<f32>(b, this.spotNow[i], 20);
            b += 24;
        }
        this.spotV!.update(0, this.spotB);
    }
    private ease(x: f32): f32 { return x * x * (3 - 2 * x); }

    private camera(eyeX: f32, eyeY: f32, eyeZ: f32, aspect: f32, tan: f32): void {
        let F = this.F;
        let tx = this.look[0], ty = this.look[1], tz = this.look[2];
        let vp = Mat4.perspective(2 * Mathf.atan(tan), aspect, 0.08, 40) * Mat4.lookAt(eyeX + tx, eyeY + ty, eyeZ + tz, tx, ty, tz, 0, 1, 0);
        for (let i = 0; i < 16; i++) { F[i] = vp.m[i]; }
        let d = Mathf.sqrt(eyeX * eyeX + eyeY * eyeY + eyeZ * eyeZ);
        let fx = -eyeX / d, fy = -eyeY / d, fz = -eyeZ / d;
        let rx = -fz, rz = fx;
        let rl = Mathf.sqrt(rx * rx + rz * rz);
        rx /= rl; rz /= rl;
        F[16] = eyeX + tx; F[17] = eyeY + ty; F[18] = eyeZ + tz; F[19] = this.time;
        F[20] = rx; F[21] = 0; F[22] = rz; F[23] = aspect;
        // up is right crossed with forward
        F[24] = -rz * fy; F[25] = rz * fx - rx * fz; F[26] = rx * fy; F[27] = tan;
        F[28] = fx; F[29] = fy; F[30] = fz;
    }

    private push(at: usize, x: f32, y: f32, z: f32, size: f32, yaw: f32, pitch: f32, roll: f32, sp: f32, phase: f32, alpha: f32, amp: f32, bend: f32): void {
        store<f32>(at, x); store<f32>(at, y, 4); store<f32>(at, z, 8); store<f32>(at, size, 12);
        store<f32>(at, yaw, 16); store<f32>(at, pitch, 20); store<f32>(at, roll, 24); store<f32>(at, sp, 28);
        store<f32>(at, phase, 32); store<f32>(at, alpha, 36); store<f32>(at, amp, 40); store<f32>(at, bend, 44);
    }
    private light(x: f32, y: f32, z: f32, size: f32, colour: i32, alpha: f32, kind: f32): void {
        if (this.spriteN >= MAX_SPRITE) { return; }
        let at = changetype<usize>(this.spriteB) + <usize>(this.spriteN * SPRITE * 4);
        let c = this.colour;
        store<f32>(at, x); store<f32>(at, y, 4); store<f32>(at, z, 8); store<f32>(at, size, 12);
        store<f32>(at, c[colour * 3], 16); store<f32>(at, c[colour * 3 + 1], 20); store<f32>(at, c[colour * 3 + 2], 24); store<f32>(at, alpha, 28);
        store<f32>(at, kind, 32); store<f32>(at, 0, 36); store<f32>(at, 0, 40); store<f32>(at, 0, 44);
        this.spriteN++;
    }

    private readFrame(text: string): bool {
        if (text.length < 40) { return false; }
        let t = this.text;
        let F = this.F;
        t.open(text);
        let aspect = t.three(0, 8);
        let quality = t.two(0, 2);
        if (Mathf.abs(quality - this.quality) > 0.01) { this.quality = quality; this.fit(); }
        let light = t.two(0, 2);
        let hour = t.two(0, 24);
        let storm = t.two(0, 1);
        let yaw = t.three(-4, 4);
        let pitch = t.three(-2, 2);
        let dist = t.three(0.5, 8);
        for (let i = 0; i < 3; i++) { this.look[i] = t.three(-4, 4); }
        let cp = Mathf.cos(pitch);
        this.camera(dist * Mathf.sin(yaw) * cp, dist * Mathf.sin(pitch), dist * Mathf.cos(yaw) * cp, aspect, HALF);
        F[31] = hour;
        // the sun from six to six, then the moon
        let up = hour >= 6 && hour < 18;
        let a = ((up ? hour - 6 : hour >= 18 ? hour - 18 : hour + 6) / 12) * Mathf.PI;
        let sx = Mathf.cos(a) * 0.95;
        let sy = 0.45 + 0.65 * Mathf.sin(a);
        let sl = Mathf.sqrt(sx * sx + sy * sy + 0.16);
        F[32] = -sx / sl; F[33] = sy / sl; F[34] = -0.40 / sl; F[35] = light;
        for (let i = 0; i < 3; i++) { F[36 + i] = t.two(0, 1); }
        F[39] = storm;
        for (let i = 0; i < 3; i++) { F[40 + i] = t.two(0, 1); }
        F[43] = 1 - Mathf.min(light, 1);
        F[44] = 1; F[45] = 1; F[46] = 0; F[47] = 0;
        let feeder = t.two(0, 1);
        F[48] = 1; F[49] = 0; F[50] = 0; F[51] = feeder;
        let half = t.two(0, 8);
        F[52] = -0.46 - (hour / 24) * 2.7;
        let day = t.two(0, 93);
        F[53] = (day / <f32>(DAYS - 1) * 2 - 1) * half;
        F2[0] = F[53]; F2[1] = F[52];
        F[54] = this.ease(this.rise);
        F[55] = half;
        for (let i = 0; i < 3; i++) { F[56 + i] = this.tintNow[i]; }
        F[59] = t.two(0, 1);
        for (let i = 0; i < 6; i++) { F[60 + i] = t.two(0, 1); }
        F[66] = <f32>t.one() - 1;
        F[67] = <f32>t.one();
        for (let i = 0; i < 6; i++) { F[68 + i] = t.two(0, 6); }
        F[74] = day; F[75] = hour;
        for (let i = 0; i < KINDS; i++) { F[76 + i] = t.two(0, 1); }
        F[90] = 0; F[91] = 0;
        let lamps = <i32>Mathf.round(t.two(0, 4095));
        let mapR = t.two(0.5, 3), mapZ = t.three(-6, 6), mapped = t.two(0, 1);
        if (Mathf.abs(mapR - this.mapR) > 0.002 || Mathf.abs(mapZ - this.mapZ) > 0.002 || Mathf.abs(half - this.half) > 0.004) {
            this.mapR = mapR; this.mapZ = mapZ; this.half = half;
            if (this.nowMap || this.wasMap) { this.fillFloor(); }
        }
        F[92] = this.mapR; F[93] = this.mapZ; F[94] = mapped; F[95] = t.two(0, 1);
        memory.copy(changetype<usize>(this.frameB), changetype<usize>(F), FRAME * 4);

        // the specimen: its own camera, in its own window
        this.specOn = t.one() > 0;
        if (this.specOn) {
            let r = this.rect;
            for (let i = 0; i < 4; i++) { r[i] = t.two(-1, 2); }
            let sp = t.one();
            let sy2 = t.three(-4, 4);
            let sp2 = t.two(-2, 2);
            let organ = <f32>t.one();
            let far2 = t.three(0, 12);
            let sink = t.two(-1, 1);
            let claw2 = t.two(0, 1);
            let lift = t.two(0, 1);
            this.specKind = <i32>load<f32>(changetype<usize>(this.skinB) + <usize>(sp * SKIN * 4), 12);
            this.look[0] = 0; this.look[1] = 0; this.look[2] = 0;
            let asp = aspect * r[2] / Mathf.max(r[3], 0.001);
            let tan: f32 = 0.24;
            let turn = Mathf.abs(Mathf.sin(sy2));
            this.camera(0, lift * far2, far2 + 0.10 * turn, asp, tan);
            F[32] = -0.35; F[33] = 0.75; F[34] = 0.56; F[35] = 0.85;
            F[39] = 0;
            F[44] = r[2]; F[45] = r[3]; F[46] = (r[0] + r[2] * 0.5) * 2 - 1; F[47] = 1 - (r[1] + r[3] * 0.5) * 2;
            F[49] = 1; F[50] = organ;
            this.specU!.update(0, this.copySpec());
            this.push(changetype<usize>(this.specB), 0, sink, 0, 1, sy2, sp2, 0, <f32>sp, this.time * 2.4, 1, this.specKind >= 10 ? <f32>0.55 : <f32>0.30, this.specKind >= 10 ? claw2 : <f32>0);
            this.specV!.update(0, this.specB);
        }

        // the fish, farthest first
        let n = <i32>Mathf.round(t.two(0, 4095));
        let lights = <i32>Mathf.round(t.two(0, 4095));
        let raw = changetype<usize>(this.raw);
        let fx = F[0];
        let count = 0;
        let mini = 0;
        let walk = 0;
        let bRaw = changetype<usize>(this.beastRaw);
        this.spriteN = 0;
        let eye = changetype<usize>(this.frameB);
        let ex = load<f32>(eye, 64), ey = load<f32>(eye, 68), ez = load<f32>(eye, 72);
        let many = n > 40 ? (n > 200 ? 6 : 10) : 22;
        for (let i = 0; i < n; i++) {
            let x = t.three(-6, 6), y = t.three(-3, 3), z = t.three(-6, 6);
            let yw = t.two(-7, 7), pt = t.two(-2, 2), rl = t.two(-2, 2);
            let sp = t.one();
            let size = t.two(0, 1), ph = t.two(0, 6.2831853), al = t.two(0, 1), amp = t.two(0, 3), bend = t.two(-6, 6);
            if (al <= 0.004) { continue; }
            let kind = load<f32>(changetype<usize>(this.skinB) + <usize>(sp * SKIN * 4), 12);
            let near = 1 - Mathf.min(Mathf.max((y + 0.70) / 1.2, 0), 1);
            let on: f32 = z > -0.5 ? -0.668 : -0.685 + 0.5 * this.landAt(x / this.mapR, (this.mapZ - z) / this.mapR) * this.open(z);
            if ((z > -0.5 || mapped > 0.9) && near > 0.05) { this.light(x, on, z, size * (0.75 + 0.6 * (1 - near)), 14, al * near * 0.42, 6); }
            if (kind == 4) {
                // everyone else: many small callers holding the outline of one
                let cy = Mathf.cos(yw), s = Mathf.sin(yw);
                for (let k = 0; k < many && mini < MAX_MINI; k++) {
                    let f = <f32>k + 1;
                    let u = hash(f * 3.1) * 0.92 - 0.46;
                    let w: f32 = u < -0.26 ? 0.24 : 0.20 * Mathf.cos((u - 0.1) * 2.6);
                    let v = (hash(f * 7.7) * 2 - 1) * w * (u < -0.26 ? (-0.26 - u) * 4 + 0.15 : <f32>1);
                    let q = (hash(f * 5.3) * 2 - 1) * 0.13;
                    let tw = this.time * (0.7 + hash(f) * 0.8) + f;
                    u += 0.03 * Mathf.sin(tw); v += 0.02 * Mathf.cos(tw * 1.3); q += 0.03 * Mathf.sin(tw * 0.8);
                    let g = size * 1.45;
                    this.push(changetype<usize>(this.miniB) + <usize>(mini * FISH * 4),
                        x + (u * cy - q * s) * g, y + v * g, z + (u * s + q * cy) * g, size * (0.36 + 0.10 * hash(f * 9.1)),
                        yw + 0.25 * Mathf.sin(tw * 0.9), pt + 0.15 * Mathf.sin(tw * 1.1), rl, <f32>sp, ph + f * 1.7, al, amp, bend);
                    mini++;
                }
                continue;
            }
            if (kind >= 10) {
                if (walk >= MAX_FISH) { continue; }
                this.push(bRaw + <usize>(walk * FISH * 4), x, y, z, size, yw, pt, rl, <f32>sp, ph, al, amp, bend);
                this.beastKind[walk++] = <i32>kind - 10;
                continue;
            }
            if (count >= MAX_FISH) { continue; }
            this.push(raw + <usize>(count * FISH * 4), x, y, z, size, yw, pt, rl, <f32>sp, ph, al, amp, bend);
            let dx = x - ex, dy = y - ey, dz = z - ez;
            this.far[count] = dx * dx + dy * dy + dz * dz;
            this.order[count] = count;
            count++;
        }
        this.sort(count);
        let out = changetype<usize>(this.fishB);
        for (let i = 0; i < count; i++) { memory.copy(out + <usize>(i * FISH * 4), raw + <usize>(this.order[i] * FISH * 4), FISH * 4); }
        // the rest, one kind after another
        let bOut = changetype<usize>(this.beastB), put = 0;
        for (let k = 0; k < BEASTS; k++) {
            this.beastAt[k] = put;
            for (let i = 0; i < walk; i++) {
                if (this.beastKind[i] != k) { continue; }
                memory.copy(bOut + <usize>(put * FISH * 4), bRaw + <usize>(i * FISH * 4), FISH * 4);
                put++;
            }
        }
        this.beastAt[BEASTS] = put;
        this.beastN = put;
        if (put > 0) { this.beastV!.update(0, this.beastB, <u32>(put * FISH * 4)); }
        this.fishN = count;
        this.miniN = mini;
        this.shadowN = this.spriteN;
        for (let i = 0; i < lights; i++) {
            let x = t.three(-6, 6), y = t.three(-3, 3), z = t.three(-6, 6);
            let size = t.two(0, 1);
            let colour = min(t.one(), KINDS + 5);
            let al = t.two(0, 1);
            this.light(x, y, z, size, colour, al, <f32>t.one());
        }
        // people, as lanterns on the surface
        let T = this.time;
        for (let i = 0; i < lamps; i++) {
            let f = <f32>i + 1;
            let x = (hash(f * 1.3) * 2 - 1) * (aspect * 1.5 + 0.3);
            let z = -0.5 - hash(f * 2.9) * 2.6;
            let y = 1.10 + 0.10 * hash(f * 4.1) + 0.025 * Mathf.sin(T * 0.7 + f * 2.1);
            let g = 0.75 + 0.25 * Mathf.sin(T * (0.9 + hash(f)) + f);
            this.light(x + 0.05 * Mathf.sin(T * 0.21 + f), y, z, 0.050, KINDS + 1, g, 3);
        }
        // where this day meets this hour, a light stands on the ground
        {
            let d = day / <f32>(DAYS - 1), o = hour / 24;
            let bx = F2[0], bz = F2[1];
            let by: f32 = -0.70 + 0.50 * this.ground1(this.now, Mathf.min(d, 1), o);
            let beat = (0.75 + 0.25 * Mathf.sin(T * 1.6)) * (1 - mapped);
            for (let i = 0; i < 9; i++) { this.light(bx, by + 0.02 + 0.045 * <f32>i, bz, 0.11 - 0.008 * <f32>i, KINDS + 1, (0.55 - 0.055 * <f32>i) * beat, 0); }
        }
        // what drifts in any water
        for (let i = 0; i < 130; i++) {
            let f = <f32>i + 1;
            let x = (hash(f * 1.7) * 2 - 1) * (aspect + 0.5);
            let z = 1.0 - hash(f * 2.3) * 3.2;
            let r = hash(f * 3.9) + T * 0.010 * (0.4 + hash(f * 6.1)) * (1 + 6 * storm);
            let y = -0.68 + 1.9 * (r - Mathf.floor(r));
            this.light(x + 0.06 * Mathf.sin(T * 0.2 + f), y, z, 0.006 + 0.010 * hash(f * 8.3), KINDS + 3, 0.10 + 0.25 * hash(f * 5.9) * (0.4 + light), 0);
        }
        this.frameU!.update(0, this.frameB);
        if (count > 0) { this.fishV!.update(0, this.fishB, <u32>(count * FISH * 4)); }
        if (mini > 0) { this.miniV!.update(0, this.miniB, <u32>(mini * FISH * 4)); }
        this.spriteV!.update(0, this.spriteB, <u32>(this.spriteN * SPRITE * 4));
        return true;
    }
    private specBytes: ArrayBuffer = new ArrayBuffer(FRAME * 4);
    private copySpec(): ArrayBuffer {
        memory.copy(changetype<usize>(this.specBytes), changetype<usize>(this.F), FRAME * 4);
        return this.specBytes;
    }
    private sort(n: i32): void {
        let o = this.order;
        let d = this.far;
        let gap = n >> 1;
        while (gap > 0) {
            for (let i = gap; i < n; i++) {
                let v = o[i];
                let k = d[v];
                let j = i;
                while (j >= gap && d[o[j - gap]] < k) { o[j] = o[j - gap]; j -= gap; }
                o[j] = v;
            }
            gap >>= 1;
        }
    }

    override advance(seconds: f64): bool {
        this.time += <f32>Math.min(seconds, 0.1);
        if (this.time > 3600) { this.time -= 3600; }
        this.rise = Mathf.min(1, this.rise + <f32>seconds / 1.6);
        for (let i = 0; i < 3; i++) { this.tintNow[i] += (this.tint[i] - this.tintNow[i]) * Mathf.min(1, <f32>seconds * 2.5); }
        this.seen = this.read();
        return true;
    }

    private F2map(): bool { return load<f32>(changetype<usize>(this.frameB), 94 * 4) > 0.01; }
    private bind(pass: GPURenderPass, which: i32, spec: i32): void { pass.setBindGroup(0, this.groups[which * 2 + spec]); }

    private read(): bool {
        let stat = this.stat;
        let floor = this.floor;
        let frame = this.frame;
        let context = this.context;
        if (stat == null || floor == null || frame == null || context == null) { return false; }
        let s = stat.value;
        if (s.length < 100) { return false; }
        if (s != this.statWas) { this.statWas = s; this.readStat(s); this.build(context); if (this.skinU == null) { return false; } this.skinU!.update(0, this.skinB); }
        let canvas = this.canvas;
        if (canvas == null || this.depthView == null || this.skinU == null) { return false; }
        let m = this.map;
        if (m != null) { let v = m.value; if (v.length > 100 && v != this.mapWas) { this.mapWas = v; this.readMap(v); } }
        let g = this.spots;
        if (g != null && this.spotN > 0) { let v = g.value; if (v.length >= this.spotN && v != this.spotsWas) { this.spotsWas = v; this.readSpots(v); } }
        let f = floor.value;
        if (f.length > 100 && f != this.floorWas) { this.floorWas = f; this.readFloor(f); }
        return this.readFrame(frame.value);
    }

    override draw(renderer: Renderer): void {
        let canvas = this.canvas;
        if (canvas == null || !this.seen) { return; }
        let d = new GPUPassDesc();
        let c = new GPUColorAttachment();
        if (this.samples > 1) {
            c.view = this.msaaView;
            c.resolveTarget = canvas.colorView();
            c.storeOp = StoreOp.discard;
        } else {
            c.view = canvas.colorView();
        }
        c.loadOp = LoadOp.clear;
        d.color = [c];
        d.depthView = this.depthView;
        let pass = canvas.beginRenderPass(d);
        pass.setPipeline(this.ground!);
        this.bind(pass, 2, 0);
        pass.setVertexBuffer(0, this.floorV!);
        pass.setIndexBuffer(this.floorI!, <u32>IndexFormat.uint16);
        pass.drawIndexed(this.floorN);
        if (this.F2map() && this.wayN > 0) {
            pass.setPipeline(this.stems!);
            this.bind(pass, 10, 0);
            pass.setVertexBuffer(1, this.spotV!);
            this.stem!.draw(pass, <u32>this.spotN);
            pass.setPipeline(this.ways!);
            this.bind(pass, 9, 0);
            pass.setVertexBuffer(0, this.wayV!);
            pass.setIndexBuffer(this.wayI!, <u32>IndexFormat.uint16);
            pass.drawIndexed(this.wayN);
        }
        pass.setPipeline(this.props!);
        this.bind(pass, 3, 0);
        this.propGeo!.draw(pass, 1);
        let hi = this.fishN <= 70;
        if (this.fishN > 0) {
            pass.setPipeline(this.inside!);
            this.bind(pass, 4, 0);
            pass.setVertexBuffer(1, this.fishV!);
            (hi ? this.insideHi! : this.insideLo!).draw(pass, <u32>this.fishN);
        }
        this.beasts(pass, false);
        pass.setPipeline(this.back!);
        this.bind(pass, 0, 0);
        pass.draw(3);
        this.sprites(pass, 0, this.shadowN);
        if (this.miniN > 0) {
            pass.setPipeline(this.skin!);
            this.bind(pass, 5, 0);
            pass.setVertexBuffer(1, this.miniV!);
            this.skinLo!.draw(pass, <u32>this.miniN);
        }
        if (this.fishN > 0) {
            pass.setPipeline(this.skin!);
            this.bind(pass, 5, 0);
            pass.setVertexBuffer(1, this.fishV!);
            (hi ? this.skinHi! : this.skinLo!).draw(pass, <u32>this.fishN);
        }
        this.beasts(pass, true);
        this.sprites(pass, this.shadowN, this.spriteN - this.shadowN);
        if (this.specOn) { this.specimen(pass); }
        pass.finish();

        renderer.save();
        renderer.transform(Mat2D.withScale(this.width / <f32>this.cw, this.height / <f32>this.ch));
        renderer.drawImage(canvas.image, this.sampler, BlendMode.srcOver, 1);
        renderer.restore();
        this.drawn++;
        if (this.drawn == 2 && this.ready != null) { this.ready!.value = 1; }
    }

    // solid bodies with their shells, then whatever is glass
    private beasts(pass: GPURenderPass, glass: bool): void {
        if (this.beastN == 0) { return; }
        pass.setPipeline(glass ? this.bells! : this.solid!);
        this.bind(pass, glass ? 8 : 7, 0);
        for (let k = 0; k < BEASTS; k++) {
            let n = this.beastAt[k + 1] - this.beastAt[k];
            if (n <= 0 || (glass && k != 9)) { continue; }
            let lo = n > NEAR ? 1 : 0;
            pass.setVertexBuffer(1, this.beastV!, <u32>(this.beastAt[k] * FISH * 4));
            if (glass) { this.beast[k * 4 + 2 + lo].draw(pass, <u32>n); continue; }
            this.beast[k * 4 + lo].draw(pass, <u32>n);
            if (k != 9) { this.beast[k * 4 + 2 + lo].draw(pass, <u32>n); }
        }
    }

    private sprites(pass: GPURenderPass, from: i32, n: i32): void {
        if (n <= 0) { return; }
        pass.setPipeline(this.lights!);
        this.bind(pass, 6, 0);
        pass.setVertexBuffer(0, this.quadV!);
        pass.setVertexBuffer(1, this.spriteV!, <u32>(from * SPRITE * 4));
        pass.setIndexBuffer(this.quadI!, <u32>IndexFormat.uint16);
        pass.drawIndexed(6, <u32>n);
    }

    private specimen(pass: GPURenderPass): void {
        let r = this.rect;
        let w = <f32>this.cw, h = <f32>this.ch;
        let x0 = Mathf.max(0, Mathf.floor(r[0] * w)), y0 = Mathf.max(0, Mathf.floor(r[1] * h));
        let x1 = Mathf.min(w, Mathf.ceil((r[0] + r[2]) * w)), y1 = Mathf.min(h, Mathf.ceil((r[1] + r[3]) * h));
        if (x1 <= x0 || y1 <= y0) { return; }
        pass.setScissor(<u32>x0, <u32>y0, <u32>(x1 - x0), <u32>(y1 - y0));
        pass.setPipeline(this.back2!);
        this.bind(pass, 1, 1);
        pass.draw(3);
        if (this.specKind >= 10) {
            let k = (this.specKind - 10) * 4;
            pass.setPipeline(this.solid!);
            this.bind(pass, 7, 1);
            pass.setVertexBuffer(1, this.specV!);
            this.beast[k].draw(pass, 1);
            pass.setPipeline(this.bells!);
            this.bind(pass, 8, 1);
            pass.setVertexBuffer(1, this.specV!);
            this.beast[k + 2].draw(pass, 1);
            return;
        }
        pass.setPipeline(this.inside!);
        this.bind(pass, 4, 1);
        pass.setVertexBuffer(1, this.specV!);
        this.insideHi!.draw(pass, 1);
        pass.setPipeline(this.skin!);
        this.bind(pass, 5, 1);
        pass.setVertexBuffer(1, this.specV!);
        this.skinHi!.draw(pass, 1);
    }
}
