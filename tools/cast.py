#!/usr/bin/env python3
"""Draws sea/cast.webp: each caller from the side, four moments of its movement, for the small
pictures on the page and for the flat tank. Works on a copy of rive/; the scene itself is not changed.

    python3 tools/cast.py <folder with sp0..sp13 .stat .floor .frame .r>

The folder holds what sea/sea.js sends Rive while each caller is under the lens (SEA.stat_, SEA.floor, SEA.frame)."""
import json, os, pathlib, shutil, subprocess, sys, tempfile
import numpy as np
from PIL import Image

root = pathlib.Path(__file__).resolve().parent.parent
data = pathlib.Path(sys.argv[1])
rive = pathlib.Path.home() / ".rive/bin/rive"
W, H, N = 208, 130, 4
# kind: turn, tilt, distance, up or down
VIEW = {10: (.46, -.10, 2.9, 0), 11: (1.22, -.16, 2.9, .04), 12: (1.22, -.10, 3.3, .04), 13: (1.10, -.16, 3.0, 0), 14: (1.28, -.10, 3.0, .02),
        15: (.62, -.06, 3.0, -.06), 16: (.50, -.26, 3.0, 0), 17: (.16, -.06, 2.9, -.02), 18: (.14, 0, 2.9, -.02), 19: (.10, 0, 3.6, .09), 2: (.62, -.06, 2.8, 0), 0: (.22, 0, 2.6, 0), 5: (.22, 0, 2.6, 0)}


def swap(path, pairs):
    s = path.read_text()
    for a, b in pairs:
        assert s.count(a) == 1, (path.name, a, s.count(a))
        s = s.replace(a, b)
    path.write_text(s)


def scene(bg):
    d = pathlib.Path(tempfile.mkdtemp(prefix="cast-"))
    shutil.copytree(root / "rive", d / "rive", ignore=shutil.ignore_patterns("build"))
    r = d / "rive"
    rows = "".join(f"if (k9 == {k}) {{ sy2 = {v[0]}; sp2 = {v[1]}; far2 = {v[2]}; sink = {v[3]}; }} " for k, v in VIEW.items())
    swap(r / "sea.as", [
        ("            let asp = aspect * r[2]", "            let k9 = this.specKind; r[0] = 0; r[1] = 0; r[2] = 1; r[3] = 1; lift = 0.10; claw2 = 0; sy2 = 0.10; sp2 = 0; far2 = 2.6; sink = 0; " + rows + "\n            let asp = aspect * r[2]"),
        ("            pass.setPipeline(this.bells!);\n            this.bind(pass, 8, 1);\n            pass.setVertexBuffer(1, this.specV!);",
         "            if (this.specKind != 19) { this.beast[k + 2].draw(pass, 1); return; }\n            pass.setPipeline(this.bells!);\n            this.bind(pass, 8, 1);\n            pass.setVertexBuffer(1, this.specV!);"),
        ("<f32>0.55 : <f32>0.30", "<f32>0.80 : <f32>0.80"),
    ])
    sh = r / "shaders"
    swap(sh / "back.wgsl", [("    return vec4f(c, 1.0);\n}", f"    return vec4f({bg}.0, {bg}.0, {bg}.0, 1.0 + c.x * 0.0);\n}}")])
    swap(sh / "fish.wgsl", [("a = mix(0.78 + 0.22 * fr, 0.07 + 0.75 * fr, spec);", "a = 0.92;")])
    swap(sh / "beast.wgsl", [("if (kind == 18 && spec > 0.5 && v.t.z < 0.5", "if (kind == 18 && spec > 9.5 && v.t.z < 0.5")])
    return r


def shoot(r, out, i, adv):
    q = [f"--data={k}={(data / f'sp{i}.{k}').read_text()}" for k in ("stat", "floor", "frame")]
    subprocess.run([str(rive), str(r), f"--screenshot={out}", f"--viewport={W*4}x{H*4}", f"--advance={adv}", *q], check=True, capture_output=True)
    return np.asarray(Image.open(out).convert("RGB"), dtype=np.float64) / 255


sheet = Image.new("RGBA", (W * N, H * 14))
names = []
dark, light = scene(0), scene(1)
tmp = pathlib.Path(tempfile.mkdtemp(prefix="cast-"))
for i in range(14):
    names.append(json.loads((data / f"sp{i}.r").read_text())[0])
    cells = []
    for n in range(N):
        adv = 40 + n * 39
        k, w = (shoot(r, tmp / "x.png", i, adv) for r in (dark, light))
        a = np.clip(1 - (w - k).mean(2), 0, 1)
        rgb = np.where(a[..., None] > .004, np.clip(k / np.maximum(a, .004)[..., None], 0, 1), 0)
        cells.append(np.dstack([rgb, a]))
    m = np.max([c[..., 3] for c in cells], 0) > .06
    y, x = np.where(m.any(1))[0], np.where(m.any(0))[0]
    x0, x1, y0, y1 = x[0] - 6, x[-1] + 7, y[0] - 6, y[-1] + 7
    k = min(W / (x1 - x0), H / (y1 - y0))
    for n, c in enumerate(cells):
        im = Image.fromarray((np.dstack([c[..., :3] * c[..., 3:], c[..., 3]]) * 255).astype("uint8"), "RGBA").crop((x0, y0, x1, y1))
        im = im.resize((max(1, round((x1 - x0) * k)), max(1, round((y1 - y0) * k))), Image.LANCZOS)
        q = np.asarray(im, dtype=np.float64)
        al = np.maximum(q[..., 3:], 1)
        im = Image.fromarray(np.dstack([np.clip(q[..., :3] * 255 / al, 0, 255), q[..., 3]]).astype("uint8"), "RGBA")
        sheet.paste(im, (n * W + (W - im.width) // 2, i * H + (H - im.height) // 2))
    print(names[-1], flush=True)
sheet.save(root / "sea/cast.webp", quality=62, alpha_quality=80, method=6)
print((root / "sea/cast.webp").stat().st_size, "bytes; order:", ", ".join(names))
