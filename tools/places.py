#!/usr/bin/env python3
"""Which places the callers read, and the ground those places stand on. Writes sea/places.json.

    python3 tools/places.py

Reads (never writes): the request log built by the Voight-Kampff export (r.db), and Mot Dang's place records, map and
elevation archives. A request counts as "on the map" when it opened one place's page (/cm/p/… or /cr/p/…) and that
place's record has coordinates. Everything else the feeder holds (lists, tags, maps, toilets) stays at the feeder."""
import collections, hashlib, json, math, os, pickle, random, re, subprocess, io
import duckdb, numpy as np
from PIL import Image
from mvt import box, tx, CACHE

HOME = os.path.expanduser("~/Developer/claude code projects/")
MD = HOME + "mot-dang/"
DB = HOME + "machine-aquarium-anatomy/tools/work/r.db"
MAP, TERRAIN = MD + "assets/tiles/cm-cr.pmtiles", MD + "assets/tiles/cm-cr-terrain.pmtiles"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sea", "places.json")
random.seed(7)

page = open(os.path.join(os.path.dirname(OUT), "..", "index.html"), encoding="utf8").read()
VK = json.loads(re.search(r"^const VK=(\{.*?\});?$", page, re.M).group(1))
SPS, FOODS, DAYS = VK["species"], VK["foods"], list(VK["replay"])
FIRST, LAST = VK["days"][0], VK["days"][-1]

# ---------- projection: true directions from the middle of the old city, distance squeezed more the farther it is ----------
C0, P, NEAR, FAR = (98.9866, 18.7877), .44, .45, 190.0
bend = lambda r: ((r * r + NEAR * NEAR) ** (P / 2) - NEAR ** P) / ((FAR * FAR + NEAR * NEAR) ** (P / 2) - NEAR ** P)
flat = lambda q: math.sqrt(max(0, (q * ((FAR * FAR + NEAR * NEAR) ** (P / 2) - NEAR ** P) + NEAR ** P) ** (2 / P) - NEAR * NEAR))
def km(lon, lat): return (lon - C0[0]) * 111.32 * math.cos(math.radians((lat + C0[1]) / 2)), (lat - C0[1]) * 110.8
def uv(lon, lat):
    x, y = km(lon, lat); r = math.hypot(x, y) + 1e-9; k = bend(r) / r
    return x * k, y * k
def back(u, v):
    q = math.hypot(u, v) + 1e-9; r = flat(q); y = v / q * r; lat = C0[1] + y / 110.8
    return C0[0] + u / q * r / (111.32 * math.cos(math.radians((lat + C0[1]) / 2))), lat

# ---------- numbers as text: six bits a character, the same as sea/sea.js ----------
one = lambda v: chr(48 + (int(v) & 63))
def two(v, a, b):
    q = round(max(0, min(1, (v - a) / (b - a))) * 4095); return chr(48 + (q >> 6)) + chr(48 + (q & 63))

# ---------- page address -> place ----------
load = lambda f: json.load(open(MD + f)) if os.path.exists(MD + f) else {}
idx, by = {}, {}
safe = re.compile(r"[^a-z0-9]+")
for pv in ("cm", "cr"):
    for r in load(f"data/canonical/{pv}.json"):
        num = re.sub(r"\D", "", r["id"]) or re.sub(r"[^a-z0-9]", "", r["id"].lower())
        name = safe.sub("-", (r.get("nameEn") or r.get("name") or "").strip().lower()).strip("-")[:60].rstrip("-")
        by[r["id"]] = r
        idx.setdefault((pv, f"{name}-{num}" if name else num), r)
        idx.setdefault((pv, "#" + num), r)
key = lambda p: (p.split("/")[0], re.sub(r"\.(html|json)$", "", p.split("/")[-1]))
now_at = {}
for i, p in load("cache/place_paths.json").items():
    if isinstance(p, str) and i in by: idx[key(p)] = by[i]; now_at[i] = p
for _ in range(3):
    for table in (load("cache/merged_paths.json"), load("data/curated/moved.json").get("moved") or {}):
        for a, b in table.items():
            if not isinstance(b, str): continue
            t = by.get(b) or idx.get(key(b))
            if t: idx.setdefault(key(a), t)
def find(pv, slug):
    r = idx.get((pv, slug))
    if r: return r
    m = re.search(r"(\d{6,})(-[0-9a-f]{7})?$", slug)
    return idx.get((pv, "#" + m.group(1))) if m else None

db = duckdb.connect(DB, read_only=True)
PLACE = "(path like '/cm/p/%' or path like '/cr/p/%')"
rows = db.sql(f"""select split_part(path,'/',2), regexp_replace(split_part(path,'/',4),'\\.(html|json)$',''), sp, t::date::varchar d, hour(t) h, sum(w)::bigint n
 from r where {PLACE} and sp is not null and t::date between '{FIRST}' and '{max(LAST, DAYS[-1])}' group by all order by all""").fetchall()
seen = {}
good = []
tally = collections.Counter()
for pv, slug, sp, d, h, n in rows:
    k = (pv, slug)
    if k not in seen:
        r = find(pv, slug)
        seen[k] = r if r and r.get("lat") and math.hypot(*uv(r["lng"], r["lat"])) < 1 else None
        if r and not r.get("lat"): tally["nopin"] += 0
    r = seen[k]
    if d <= LAST: tally["all"] += n; tally["on"] += n if r else 0
    if r: good.append((r["id"], sp, d, h, n))
print("place pages opened", tally["all"], "on the map", tally["on"], round(100 * tally["on"] / tally["all"], 1), "%")

# ---------- areas: subdistricts in the two cities, districts everywhere else ----------
en = {}
for lv in load("data/admin_boundaries.json")["levels"].values():
    for f in lv["features"]:
        p = f["properties"]; en[(p["province"], p.get("amphoe"), p["name"])] = p["nameEn"]
CITY = {"เมืองเชียงใหม่": "Chiang Mai city", "เมืองเชียงราย": "Chiang Rai city"}
def area(r):
    a = r.get("attrs") or {}; am, tb, pv = a.get("amphoe"), a.get("tambon"), r["province"]
    if am and am.startswith("กิ่งอำเภอ"): am = am[9:]
    if not am: return (pv, None, None)
    return (pv, am, tb) if am in CITY and tb else (pv, am, None)
KINDS = [(c["key"], c["th"], c["en"]) for c in load("data/categories.json")["categories"]]
MY = {"wat": "ဘုရားကျောင်းများ", "food": "အစားအသောက်", "hotel": "တည်းခိုခန်းများ", "essentials": "နေ့စဉ်လိုအပ်ချက်", "repair": "ပြုပြင်ရေး", "shopping": "ဈေးဝယ်", "transport": "သယ်ယူပို့ဆောင်ရေး",
      "business": "စီးပွားရေး", "school": "ကျောင်းများ", "medical": "ဆေးဘက်", "beauty": "အလှအပ", "sights": "ကြည့်စရာများ", "community": "လူမှုအသိုင်းအဝိုင်း", "realestate": "အိမ်ခြံမြေ", "massage": "နှိပ်နယ်ခန်း",
      "market": "ဈေးများ", "sport": "အားကစား", "pets": "အိမ်မွေးတိရစ္ဆာန်", "parks": "ပန်းခြံများ", "cannabis": "ဆေးခြောက်", "whats-on": "ပွဲများ", "tattoo": "တက်တူး", "museums-galleries": "ပြတိုက်များ",
      "home-services": "အိမ်သုံးဝန်ဆောင်မှု", "cooking": "ချက်ပြုတ်သင်တန်း", "muaythai": "မွေထိုင်း", "chang": "ဆင်များ"}
kinds = [k for k in KINDS]
kn = {k[0]: i for i, k in enumerate(kinds)}

# ---------- spots: places near each other on the floor stand together ----------
STEP = .019
place = {}
for pid in {g[0] for g in good}:
    r = by[pid]; u, v = uv(r["lng"], r["lat"]); place[pid] = (u, v, kn.get(r["cat"][0], 0), area(r))
cell, ar = collections.defaultdict(lambda: [0, 0, 0, collections.Counter(), collections.defaultdict(collections.Counter), collections.Counter()]), collections.defaultdict(lambda: [0, 0, 0])
tot = {"": {sp: [collections.Counter(), collections.Counter(), collections.Counter()] for sp in SPS}}
for d in DAYS: tot[d] = {sp: [collections.Counter(), collections.Counter(), collections.Counter()] for sp in SPS}
hour = {d: {sp: [collections.Counter() for _ in range(24)] for sp in SPS} for d in DAYS}
for pid, sp, d, h, n in good:
    u, v, k, a = place[pid]
    if d <= LAST:
        c = cell[(round(u / STEP), round(v / STEP))]; c[0] += u * n; c[1] += v * n; c[2] += n; c[3][a] += n; c[4][k][sp] += n; c[5][pid] += n
        q = ar[a]; q[0] += u * n; q[1] += v * n; q[2] += n
        t = tot[""][sp]; t[0][a] += n; t[1][k] += n; t[2][pid] += n
    if d in hour:
        hour[d][sp][h][pid] += n
        t = tot[d][sp]; t[0][a] += n; t[1][k] += n; t[2][pid] += n
areas = [a for a, _ in sorted(ar.items(), key=lambda x: -x[1][2])]
an = {a: i for i, a in enumerate(areas)}
def named(a):
    pv, am, tb = a
    if am is None: return ["เชียงใหม่ ไม่ระบุอำเภอ", "Chiang Mai, district not recorded"] if pv == "cm" else ["เชียงราย ไม่ระบุอำเภอ", "Chiang Rai, district not recorded"]
    if tb: return [tb + " · " + ("เชียงใหม่" if pv == "cm" else "เชียงราย"), (en.get((pv, am, tb)) or tb) + " · " + ("Chiang Mai" if pv == "cm" else "Chiang Rai")]
    if am in CITY: return [am, CITY[am]]
    return [am, en.get((pv, None, am)) or am]
cells = [c for c in sorted(cell.values(), key=lambda c: -c[2]) if c[2] >= 3]
level = lambda n, top: 0 if not n else max(1, round(63 * math.log1p(n) / math.log1p(top)))
TOP = max(c[2] for c in cells)
spots, cube = "", []
for c in cells:
    u, v = place[c[5].most_common(1)[0][0]][:2]   # it stands where its most opened place stands, so that streets stay streets
    spots += two(u, -1, 1) + two(v, -1, 1) + two(an[c[3].most_common(1)[0][0]], 0, 4095)
    cube.append("".join(one(k) + "".join(one(level(c[4][k][sp], TOP)) for sp in SPS) for k in sorted(c[4])))
print("areas", len(areas), "spots", len(cells), "cube", sum(map(len, cube)))

# ---------- names: what is opened, hour by hour on the replayed days, and the most opened ----------
pn, names = {}, []
def ref(pid, link=False):
    if pid not in pn:
        r = by[pid]; u, v, k, a = place[pid]; th, e = r.get("nameTh") or r.get("name") or "", r.get("nameEn") or ""
        if not e and re.fullmatch(r"[\x20-\x7eÀ-ɏ’–·]+", r.get("name") or ""): e = r["name"]
        if e == th: th = ""
        pn[pid] = len(names); names.append([th, e, two(u, -1, 1) + two(v, -1, 1), k, an.get(a, 0), 0])
    if link and pid in now_at: names[pn[pid]][5] = re.sub(r"\.html$", "", now_at[pid])
    return pn[pid]
def pick(c, n):
    ids, w = list(c), list(c.values()); out = []
    for _ in range(min(n, len(ids))):
        i = random.choices(range(len(ids)), w)[0]; out.append(ids[i]); w[i] = 0
        if not any(w): break
    return out
visits = {d: [["" if not c else ".".join(str(ref(p)) for p in pick(c, 6)) for c in hour[d][sp]] for sp in SPS] for d in DAYS}
def table(T):
    out = []
    for sp in [None] + SPS:
        t = [collections.Counter(), collections.Counter(), collections.Counter()]
        for s in (SPS if sp is None else [sp]):
            for i in range(3): t[i].update(T[s][i])
        out.append([sum(t[0].values()), [[an[a], n] for a, n in t[0].most_common() if a in an], [[k, n] for k, n in t[1].most_common()], [[ref(p, True), n] for p, n in t[2].most_common(12)], len(t[2])])
    return out
tables = {d or "all": table(T) for d, T in tot.items()}
# the most opened in each area and of each kind, for everyone
inside = {"a": collections.defaultdict(collections.Counter), "k": collections.defaultdict(collections.Counter)}
for sp in SPS:
    for pid, n in tot[""][sp][2].items(): inside["a"][an[place[pid][3]]][pid] += n; inside["k"][place[pid][2]][pid] += n
best = {w: {i: [[ref(p, True), n] for p, n in c.most_common(8)] for i, c in T.items()} for w, T in inside.items()}
# of what a caller took from the feeder, the share that is on the map
group = {"places", "pages", "toilets"}
share = {}
for d in DAYS:
    share[d] = []
    for si, sp in enumerate(SPS):
        s = ""
        for h in range(24):
            whole = sum(n for f, n in zip(FOODS, VK["replay"][d]["diet"][sp][h]) if f in group); on = sum(hour[d][sp][h].values())
            s += one(round(63 * min(1, on / whole))) if whole else "0"
        share[d].append(s)
whole = sum(n for g in VK["guide"].values() for f, n in zip(FOODS, g["diet"]) if f in group)

# ---------- the ground itself ----------
W = {"water", "roads"}
prov, mid, city = box(MAP, 9, 97.3, 17.1, 100.6, 20.5, W, "prov"), box(MAP, 11, 98.6, 18.4, 99.4, 19.2, W, "mid"), box(MAP, 13, 98.90, 18.72, 99.06, 18.86, W, "city")
near = collections.Counter()
for u, v, k, a in place.values():
    i, j = round(u / .02), round(v / .02)
    for x in (-1, 0, 1):
        for y in (-1, 0, 1): near[(i + x, j + y)] += 1
def rdp(P, e):
    if len(P) < 3: return P
    (x0, y0), (x1, y1) = P[0], P[-1]; L = math.hypot(x1 - x0, y1 - y0) or 1e-9
    d = [abs((x1 - x0) * (y0 - y) - (x0 - x) * (y1 - y0)) / L if L > 1e-8 else math.hypot(x - x0, y - y0) for x, y in P]
    i = max(range(len(P)), key=d.__getitem__)
    return [P[0], P[-1]] if d[i] < e else rdp(P[:i + 1], e)[:-1] + rdp(P[i:], e)
lines = []
def take(o, layer, test, lo, hi):
    for ty, pr, parts in o.get(layer, []):
        c = test(ty, pr, parts)
        if c is None: continue
        for q in parts:
            run = []
            for p in q + [None]:
                ok = p is not None and lo <= math.hypot(*km(*p)) < hi
                if ok and c[0] == 1:
                    u, v = uv(*p); ok = near[(round(u / .02), round(v / .02))] > 0
                if ok: run.append(uv(*p)); continue
                if len(run) > 1:
                    for _ in range(3 if c[0] == 0 else 0): run = [run[0]] + [((a[0] + 2 * b[0] + e[0]) / 4, (a[1] + 2 * b[1] + e[1]) / 4) for a, b, e in zip(run, run[1:], run[2:])] + [run[-1]]
                    s = rdp(run, .0012)
                    if sum(math.dist(a, b) for a, b in zip(s, s[1:])) > {0: .010, 1: .022, 2: .004}[c[0]]: lines.append((c, s))
                run = []
# kind: 0 river, 1 road, 2 moat; then how wide
def water(ty, p, g): return (0, 3) if ty == 2 and p.get("kind") == "river" else (0, 1) if ty == 3 and p.get("kind") in ("lake", "water") else None
MOAT = (98.9774, 98.9940, 18.7809, 18.7961)
def water_city(ty, p, g):
    if ty == 3 and p.get("kind") == "water" and all(MOAT[0] < x < MOAT[1] and MOAT[2] < y < MOAT[3] and min(x - MOAT[0], MOAT[1] - x, y - MOAT[2], MOAT[3] - y) < .0012 for q in g for x, y in q): return (2, 2)
    if ty == 3 and str(p.get("kind_detail")) == "canal": return (0, 2)
    return (0, 4) if ty == 2 and p.get("kind") == "river" else None
def road(ty, p, g):
    if p.get("kind") != "major_road" or str(p.get("kind_detail", "")).endswith("link"): return None
    return (1, {"motorway": 3, "trunk": 3, "primary": 2}.get(p.get("kind_detail"), 1))
big = lambda ty, p, g: water(ty, p, g) if ty == 2 else None
city["water"] = [(ty, p, [q]) for ty, p, g in city["water"] for q in g]
take(prov, "water", big, 20, 175); take(mid, "water", big, 5, 20); take(city, "water", water_city, 0, 5)
take(prov, "roads", road, 20, 175); take(mid, "roads", road, 5, 20); take(city, "roads", road, 0, 5)
text, parts, points = "", 0, 0
for (k, w), s in lines:
    for i in range(0, len(s) - 1, 62):
        part = s[i:i + 63]; parts += 1; points += len(part); text += one(k) + one(w) + one(len(part)) + "".join(two(u, -1.2, 1.2) + two(v, -1.2, 1.2) for u, v in part)
print("lines", len(lines), "points", sum(len(s) for _, s in lines), collections.Counter(c for c, _ in lines))

Z, GRID, SPAN = 9, 128, 1.15
f = os.path.join(CACHE, "terrain.pkl")
if os.path.exists(f): x0, y0, H = pickle.load(open(f, "rb"))
else:
    (x0, y1), (x1, y0) = tx(97.0, 16.9, Z), tx(100.9, 20.85, Z); H = np.full(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256), 300.0)
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            b = subprocess.run(["pmtiles", "tile", TERRAIN, str(Z), str(x), str(y)], capture_output=True).stdout
            if b:
                a = np.asarray(Image.open(io.BytesIO(b)).convert("RGB")).astype(float); H[(y - y0) * 256:(y - y0 + 1) * 256, (x - x0) * 256:(x - x0 + 1) * 256] = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
    pickle.dump((x0, y0, H), open(f, "wb"))
def ele(lon, lat):
    n = 2 ** Z * 256; x = (lon + 180) / 360 * n - x0 * 256; y = (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n - y0 * 256
    i, j = int(max(0, min(H.shape[0] - 1, y))), int(max(0, min(H.shape[1] - 1, x))); return H[i, j]
g = np.zeros((GRID, GRID))
for j in range(GRID):
    for i in range(GRID):
        s = 0
        for dj in range(5):
            for di in range(5):
                u, v = ((i + (di - 2) * .3) / (GRID - 1) * 2 - 1) * SPAN, ((j + (dj - 2) * .3) / (GRID - 1) * 2 - 1) * SPAN; s += ele(*back(u, v))
        u, v = (i / (GRID - 1) * 2 - 1) * SPAN, (j / (GRID - 1) * 2 - 1) * SPAN; q = math.hypot(u, v)
        g[j, i] = max(0, s / 25 - 330) / 1900 * max(0, min(1, (1.13 - q) / .25))
for _ in range(1): # the floor is seen at a slant: take off what would only flicker
    g = (g + .5 * (np.roll(g, 1, 0) + np.roll(g, -1, 0) + np.roll(g, 1, 1) + np.roll(g, -1, 1))) / 3
print("relief", round(float(g.max()), 3))
relief = "".join(two(v, 0, 1) for v in g.flatten())

# places to steer by
MARK = [("เชียงใหม่", "Chiang Mai", "ချင်းမိုင်", 98.9866, 18.7877, 2), ("เชียงราย", "Chiang Rai", "ချင်းရိုင်", 99.8309, 19.9086, 2), ("ดอยสุเทพ", "Doi Suthep", "ဒွိုင်စုထေပ", 98.9217, 18.8049, 0),
        ("เชียงดาว", "Chiang Dao", "ချင်းဒေါင်", 98.9640, 19.3660, 1), ("ฝาง", "Fang", "ဖန်", 99.2130, 19.9180, 1), ("แม่สาย", "Mae Sai", "မယ်ဆိုင်", 99.8790, 20.4310, 1), ("จอมทอง", "Chom Thong", "ဂျုံထောင်", 98.6780, 18.4170, 1),
        ("สันกำแพง", "San Kamphaeng", "ဆန်ကန်ပန်", 99.1200, 18.7450, 1), ("แม่ริม", "Mae Rim", "မယ်ရင်", 98.9450, 18.9140, 1), ("เชียงของ", "Chiang Khong", "ချင်းခေါင်", 100.4060, 20.2600, 1), ("ฮอด", "Hot", "ဟော့", 98.6120, 18.1920, 1), ("ดอยอินทนนท์", "Doi Inthanon", "ဒွိုင်အင်ထနွန်", 98.4870, 18.5880, 0)]
out = dict(first=FIRST, last=LAST, species=SPS, days=DAYS, opened=tally["all"], on=tally["on"], feeder=whole,
           kinds=[[k[1], k[2], MY.get(k[0], k[2]), k[0]] for k in kinds], areas=[named(a) + [two(ar[a][0] / ar[a][2], -1, 1) + two(ar[a][1] / ar[a][2], -1, 1)] for a in areas],
           spots=spots, cube="!".join(cube), top=TOP, names=names, visits=visits, tables=tables, best=best, share=share, lines=text, parts=parts, points=points, grid=GRID, span=SPAN, relief=relief,
           marks=[[a, b, c, two(uv(x, y)[0], -1, 1) + two(uv(x, y)[1], -1, 1), n] for a, b, c, x, y, n in MARK])
s = json.dumps(out, ensure_ascii=False, separators=(",", ":"))
open(OUT, "w", encoding="utf8").write(s)
print("names", len(names), "bytes", len(s.encode()), {k: len(json.dumps(v, ensure_ascii=False).encode()) for k, v in out.items() if len(str(v)) > 8000})
for r in tables["all"][0][1][:12]: print(named(areas[r[0]])[1], r[1])
print([(names[i][1] or names[i][0], n) for i, n in tables["all"][0][3]])
