#!/usr/bin/env python3
"""Turn OpenStreetMap building data into godot/data/<ap>_bld.json for the 3D airport models.

Input: OSM API map tiles downloaded per airport (see download()), parsed by parse().
The OSM coordinates are fitted onto the game's map frame with a similarity transform
computed from the runway centrelines, so buildings line up with the existing runways.

Usage: python3 osm_buildings.py <tile-cache-dir>      (downloads missing tiles first)
Data © OpenStreetMap contributors, ODbL.
"""
import glob, json, math, os, re, sys, time, urllib.request
import xml.etree.ElementTree as ET
from shapely.geometry import Polygon, Point
from shapely.validation import make_valid

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data")
BBOX = {"MUC": (11.72, 48.335, 11.85, 48.375), "FRA": (8.51, 50.015, 8.62, 50.055), "LHR": (-0.50, 51.460, -0.41, 51.487)}
FILE = {"MUC": "muc", "FRA": "fra", "LHR": "lhr"}
KEEP = ("building", "building:part", "height", "min_height", "building:levels", "building:min_level", "roof:shape", "roof:height",
        "roof:levels", "roof:colour", "building:colour", "building:material", "roof:material", "name", "aeroway", "amenity",
        "parking", "man_made", "roof:direction", "roof:orientation", "layer", "location")


def download(cache, ap):
    x0, y0, x1, y1 = BBOX[ap]
    os.makedirs(os.path.join(cache, ap), exist_ok=True)
    x = x0
    while x < x1 - 1e-9:
        y = y0
        while y < y1 - 1e-9:
            fn = os.path.join(cache, ap, f"{x:.3f}_{y:.3f}.xml")
            if not os.path.exists(fn):
                u = f"https://api.openstreetmap.org/api/0.6/map?bbox={x:.3f},{y:.3f},{min(x + .02, x1):.3f},{min(y + .01, y1):.3f}"
                d = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "atc-sim-3d-builder/1.0"}), timeout=120).read()
                open(fn, "wb").write(d)
                time.sleep(1)
            y += 0.01
        x += 0.02


def parse(cache, ap):
    nodes, ways, rels = {}, {}, {}
    for f in glob.glob(os.path.join(cache, ap, "*.xml")):
        r = ET.parse(f).getroot()
        for n in r.iter("node"):
            nodes[n.get("id")] = (float(n.get("lat")), float(n.get("lon")))
        for w in r.iter("way"):
            ways[w.get("id")] = ([nd.get("ref") for nd in w.iter("nd")], {t.get("k"): t.get("v") for t in w.iter("tag")})
        for rl in r.iter("relation"):
            tags = {t.get("k"): t.get("v") for t in rl.iter("tag")}
            if "building" in tags or "building:part" in tags:
                rels[rl.get("id")] = ([(m.get("ref"), m.get("role")) for m in rl.iter("member") if m.get("type") == "way"], tags)
    ring = lambda ids: None if any(i not in nodes for i in ids) else [nodes[i] for i in ids]
    bld, rws, jbs = [], [], []
    for wid, (ids, tags) in ways.items():
        if tags.get("aeroway") == "runway" and ring(ids):
            rws.append((tags.get("ref", ""), ring(ids)))
        if tags.get("aeroway") == "jet_bridge" and ring(ids):
            jbs.append(ring(ids))
        if ("building" in tags or "building:part" in tags) and len(ids) >= 4 and ids[0] == ids[-1] and ring(ids):
            if tags.get("location") == "underground" or tags.get("building") == "no":
                continue
            bld.append({"t": tags, "p": ring(ids), "holes": []})
    for rid, (mem, tags) in rels.items():
        outer, inner = [], []
        for ref, role in mem:
            if ref in ways and ways[ref][0][0] == ways[ref][0][-1] and ring(ways[ref][0]):
                (inner if role == "inner" else outer).append(ring(ways[ref][0]))
        for o in outer:
            bld.append({"t": tags, "p": o, "holes": inner})
    return bld, rws, jbs


def fit(ap, rws):
    """similarity transform lat/lon -> game map metres, from runway ends"""
    game = json.load(open(os.path.join(DATA, FILE[ap] + ".json")))["rw"]
    lat0 = (BBOX[ap][1] + BBOX[ap][3]) / 2
    k = math.cos(math.radians(lat0))
    loc = lambda q: (q[1] * 111320.0 * k, q[0] * 110540.0)
    src, dst = [], []
    for g in game:
        for ref, p in rws:
            ends = ref.split("/")
            if g["n1"] in ends and g["n2"] in ends:
                a, b = loc(p[0]), loc(p[-1])
                # orient the OSM way like the game runway (n1 end first)
                ga, gb = g["a"], g["b"]
                if (b[0] - a[0]) * (gb[0] - ga[0]) + (b[1] - a[1]) * (gb[1] - ga[1]) < 0:
                    a, b = b, a
                src += [a, b]; dst += [tuple(ga), tuple(gb)]
                break
    n = len(src)
    if n < 2:
        raise SystemExit(f"{ap}: no runway match")
    mx = sum(p[0] for p in src) / n; my = sum(p[1] for p in src) / n
    gx = sum(p[0] for p in dst) / n; gy = sum(p[1] for p in dst) / n
    sxx = sxy = ss = 0.0
    for (x, y), (u, v) in zip(src, dst):
        x -= mx; y -= my; u -= gx; v -= gy
        sxx += x * u + y * v; sxy += x * v - y * u; ss += x * x + y * y
    a, b = sxx / ss, sxy / ss          # scale*cos, scale*sin
    f = lambda q: (lambda x, y: (round(a * (x - mx) - b * (y - my) + gx, 2), round(b * (x - mx) + a * (y - my) + gy, 2)))(*loc(q))
    err = max(math.dist(f2, d) for f2, d in zip([(a * (x - mx) - b * (y - my) + gx, b * (x - mx) + a * (y - my) + gy) for x, y in src], dst))
    print(f"{ap}: fitted on {n // 2} runways, scale {math.hypot(a, b):.4f}, rotation {math.degrees(math.atan2(b, a)):.3f} deg, max error {err:.1f} m")
    return f


def num(s, default=None):
    if s is None:
        return default
    m = re.match(r"\s*(-?\d+(?:[.,]\d+)?)", str(s))
    return float(m.group(1).replace(",", ".")) if m else default


COLOURS = {"white": "#f2f2ee", "grey": "#9a9c9e", "gray": "#9a9c9e", "lightgrey": "#c8cacc", "darkgrey": "#5a5c5e", "silver": "#b8bcc0",
           "red": "#a03a2c", "brown": "#7a5440", "beige": "#d8ccb0", "black": "#2a2a2a", "blue": "#3c5a80", "green": "#4a6a48", "yellow": "#d8c060"}


def colour(s):
    if not s:
        return ""
    s = s.strip().lower()
    if re.match(r"^#[0-9a-f]{6}$", s):
        return s
    if re.match(r"^#[0-9a-f]{3}$", s):
        return "#" + "".join(c * 2 for c in s[1:])
    return COLOURS.get(s, "")


def classify(t):
    b = (t.get("building") or t.get("building:part") or "yes").lower()
    name = (t.get("name") or "").lower()
    if b == "hotel" or "hotel" in name or "hilton" in name or "inn" in name.split():
        return "office"
    if t.get("aeroway") == "terminal" or b in ("terminal", "transportation") or "terminal" in name or "satellit" in name or "pier" in name:
        return "terminal"
    if t.get("aeroway") == "hangar" or b == "hangar" or "hangar" in name:
        return "hangar"
    if t.get("amenity") == "parking" or b in ("parking", "carport") or "parkhaus" in name or t.get("parking") == "multi-storey" or b == "parking":
        return "parking"
    if b in ("roof", "canopy"):
        return "canopy"
    if b in ("storage_tank", "tank", "silo") or t.get("man_made") in ("storage_tank", "silo"):
        return "tank"
    if t.get("man_made") == "tower" or b == "tower":
        return "tower"
    if b in ("house", "detached", "semidetached_house", "terrace", "residential", "apartments", "farm", "bungalow", "dormitory"):
        return "house" if b in ("house", "detached", "semidetached_house", "terrace", "farm", "bungalow") else "residential"
    if b in ("garage", "garages", "shed", "hut", "cabin", "barn", "farm_auxiliary", "greenhouse"):
        return "shed"
    if b in ("office", "commercial", "hotel", "retail", "civic", "public", "government", "school", "hospital", "university") or "hotel" in name or "hilton" in name or "center" in name or "centre" in name:
        return "office"
    if b in ("warehouse", "industrial", "manufacture", "service", "transformer_tower", "hall", "storage") or "fracht" in name or "cargo" in name or "logistic" in name:
        return "industrial"
    return "generic"


DEF_H = {"terminal": 20, "hangar": 24, "parking": 15, "canopy": 9, "tank": 14, "tower": 30, "house": 6.5, "residential": 12,
         "shed": 3.5, "office": 16, "industrial": 11, "generic": 9}
LEVEL_H = {"terminal": 5.0, "parking": 3.0, "office": 3.6, "residential": 3.0, "house": 2.8, "industrial": 4.5, "hangar": 6.0}


def build(cache, ap):
    download(cache, ap)
    raw, rws, jbs = parse(cache, ap)
    f = fit(ap, rws)
    polys = []
    for b in raw:
        try:
            pg = Polygon([f(q) for q in b["p"]], [[f(q) for q in h] for h in b["holes"]])
            if not pg.is_valid:
                pg = make_valid(pg)
                if pg.geom_type != "Polygon":
                    pg = max(getattr(pg, "geoms", [pg]), key=lambda g: g.area if g.geom_type == "Polygon" else 0)
                    if pg.geom_type != "Polygon":
                        continue
            pg = pg.simplify(0.35, preserve_topology=True)
            if pg.area < 6 or pg.is_empty:
                continue
            polys.append((b, pg))
        except Exception:
            continue
    parts = [pg for b, pg in polys if "building:part" in b["t"] and "building" not in b["t"]]
    out = []
    seen = set()
    for b, pg in polys:
        t = b["t"]
        is_part = "building:part" in t and "building" not in t
        if not is_part and parts and t.get("height") is None:
            # outline of a building drawn with parts: the parts carry the 3D shape
            c = [p for p in parts if p.representative_point().within(pg)]
            if c and sum(p.area for p in c) > 0.5 * pg.area:
                continue
        key = (round(pg.centroid.x, 1), round(pg.centroid.y, 1), round(pg.area))
        if key in seen:
            continue
        seen.add(key)
        cls = classify(t)
        lv = num(t.get("building:levels"))
        h = num(t.get("height"))
        rh = num(t.get("roof:height"), 0.0)
        z0 = num(t.get("min_height"))
        if z0 is None:
            ml = num(t.get("building:min_level"))
            z0 = ml * LEVEL_H.get(cls, 3.2) if ml else 0.0
        if cls == "canopy" and z0 == 0.0:
            z0 = 6.0
        if h is None:
            h = (z0 + lv * LEVEL_H.get(cls, 3.2) + rh) if lv else z0 + DEF_H[cls]
        if h - z0 < 1.0:
            h = z0 + 1.0
        roof = (t.get("roof:shape") or "").lower()
        if not roof:
            roof = {"house": "gabled", "shed": "gabled" if pg.area < 120 else "flat", "hangar": "round" if pg.area < 15000 else "flat",
                    "tank": "dome"}.get(cls, "flat")
        if roof in ("gabled", "hipped", "pyramidal", "round", "skillion", "gambrel", "half-hipped", "mansard", "dome", "onion") and rh <= 0:
            rh = {"house": 3.5, "shed": 1.5, "hangar": 0.22 * (h - z0)}.get(cls, min(4.0, 0.3 * (h - z0)))
        ext = list(pg.exterior.coords)[:-1]
        rec = {"p": [v for q in ext for v in q], "z0": round(z0, 2), "z1": round(h, 2), "r": roof, "rh": round(rh, 2), "c": cls}
        if pg.interiors:
            rec["h"] = [[v for q in list(i.coords)[:-1] for v in q] for i in pg.interiors]
        if t.get("name"):
            rec["n"] = t["name"]
        if lv:
            rec["lv"] = lv
        wc = colour(t.get("building:colour"))
        rc = colour(t.get("roof:colour"))
        if wc: rec["wc"] = wc
        if rc: rec["rc"] = rc
        if t.get("building:material"): rec["m"] = t["building:material"].lower()
        if t.get("roof:direction") or t.get("roof:orientation"): rec["ro"] = (t.get("roof:orientation") or t.get("roof:direction")).lower()
        out.append(rec)
    jb = [[v for q in p for v in f(q)] for p in jbs]
    json.dump({"b": out, "jb": jb}, open(os.path.join(DATA, FILE[ap] + "_bld.json"), "w"), separators=(",", ":"))
    from collections import Counter
    print(ap, len(out), "buildings", Counter(r["c"] for r in out).most_common(), "jet bridges", len(jb))


if __name__ == "__main__":
    cache = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "osm_cache")
    for ap in sys.argv[2:] or BBOX:
        build(cache, ap)
