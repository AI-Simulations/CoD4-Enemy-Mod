"""Builds CoD4 multiplayer maps as single-player Survival levels surv_<map> (e.g. surv_backlot) for iw3sp.exe.
Usage: python tools/port_mp_map.py [map ...]   (default: all of MAPS; map = backlot, crash, ...)
Output: survival/zone/surv_<map>.ff (the d3d9.dll loads it from there) and survival/surv_<map>/maps/surv_<map>.gsc.
Needs tools/oat-src/build/bin/Release_x86/Linker.exe built with the mp_port3 creators (tools/oat-src, ObjLoaderIW3.cpp):
the MP world (clipmap, comworld, gfxworld, mapents) is copied under the SP name and a gameworldsp is built from the
path nodes generated here from the map's collision (flood fill from the MP spawn points)."""
import heapq, math, os, re, struct, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ZONE = r"E:\Call of Duty 4 Modern Warfare\zone\english"
OAT = os.path.join(ROOT, "tools", "oat-src", "build", "bin", "Release_x86")
LINKER, UNLINKER = os.path.join(OAT, "Linker.exe"), os.path.join(OAT, "Unlinker.exe")
PORT = os.path.join(ROOT, "mp_port")
OUT = os.path.join(ROOT, "survival", "zone")
CLIP_MASK = 0x1 | 0x10000 | 0x20000 | 0x1000000  # solid, player clip, monster clip, AI clip
STEP = 64.0         # node grid spacing
MAX_NODES = 7000


def run(args, env=None):
    r = subprocess.run(args, capture_output=True, text=True, env=dict(os.environ, **(env or {})))
    return r.returncode, r.stdout + r.stderr


def unlink(mp):
    """Entity string and rawfiles of the MP map (cached in mp_port/dump/<mp>)."""
    dump = os.path.join(PORT, "dump", mp)
    ents = os.path.join(dump, "maps", "mp", mp + ".d3dbsp.ents")
    if not os.path.exists(ents):
        code, out = run([UNLINKER, "--no-color", "--include-assets", "mapents,rawfile", "-o", dump, os.path.join(ZONE, mp + ".ff")])
        if code: raise SystemExit(out[-2000:])
    return open(ents, encoding="latin-1").read()


def parse_ents(text):
    return [dict(re.findall(r'"([^"]*)" "([^"]*)"', block)) for block in re.findall(r"\{([^{}]*)\}", text)]


def ent_text(e):
    return "{\n" + "".join('"%s" "%s"\n' % kv for kv in e.items()) + "}\n"


def vec(s):
    return tuple(float(v) for v in s.split())


class Clip:
    """Collision of the MP map (MP_PORT_DUMPCLIP dump of the Linker): line traces against brushes and triangles."""

    def __init__(self, path):
        import numpy as np
        self.np = np
        d = open(path, "rb").read()
        nb, = struct.unpack_from("<I", d, 0); p = 4
        mins, maxs, sides = [], [], []
        for _ in range(nb):
            v = struct.unpack_from("<6fiI", d, p); p += 32
            planes = [struct.unpack_from("<4f", d, p + 16 * k) for k in range(v[7])]; p += 16 * v[7]
            if v[6] & CLIP_MASK:
                mins.append(v[0:3]); maxs.append(v[3:6]); sides.append(planes)
        self.bmin, self.bmax, self.sides = np.array(mins, float).reshape(-1, 3), np.array(maxs, float).reshape(-1, 3), sides
        nt, = struct.unpack_from("<I", d, p); p += 4
        t = np.frombuffer(d, dtype=np.dtype([("v", "<f4", (9,)), ("c", "<i4")]), count=nt, offset=p); p += 40 * nt
        v = t["v"][(t["c"] & CLIP_MASK) != 0].astype(float).reshape(-1, 3, 3)
        self.v0, self.e1, self.e2 = v[:, 0], v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]
        self.tmin, self.tmax = v.min(axis=1), v.max(axis=1)
        self.lo = np.minimum(self.bmin.min(axis=0) if len(self.bmin) else [1e9] * 3, self.tmin.min(axis=0) if len(self.tmin) else [1e9] * 3)
        self.hi = np.maximum(self.bmax.max(axis=0) if len(self.bmax) else [-1e9] * 3, self.tmax.max(axis=0) if len(self.tmax) else [-1e9] * 3)
        # 2D buckets for fast candidate selection
        self.cell = 256.0
        self.bb, self.tb = {}, {}
        for store, lo, hi in ((self.bb, self.bmin, self.bmax), (self.tb, self.tmin, self.tmax)):
            for k in range(len(lo)):
                for cx in range(int(lo[k][0] // self.cell), int(hi[k][0] // self.cell) + 1):
                    for cy in range(int(lo[k][1] // self.cell), int(hi[k][1] // self.cell) + 1):
                        store.setdefault((cx, cy), []).append(k)
        self.cache = {}

    def drop_containing(self, points):
        """Drops brushes that enclose a player spawn (map-wide volumes some maps carry, e.g. mp_bog's): not real walls."""
        np = self.np
        keep = []
        for k in range(len(self.bmin)):
            inside = False
            for p in points:
                q = (p[0], p[1], p[2] + 40)
                if all(self.bmin[k][a] <= q[a] <= self.bmax[k][a] for a in range(3)) and all(pl[0] * q[0] + pl[1] * q[1] + pl[2] * q[2] <= pl[3] for pl in self.sides[k]):
                    inside = True; break
            keep.append(not inside)
        idx = [k for k in range(len(keep)) if keep[k]]
        dropped = len(keep) - len(idx)
        self.bmin, self.bmax, self.sides = self.bmin[idx], self.bmax[idx], [self.sides[k] for k in idx]
        self.bb = {}
        for k in range(len(self.bmin)):
            for cx in range(int(self.bmin[k][0] // self.cell), int(self.bmax[k][0] // self.cell) + 1):
                for cy in range(int(self.bmin[k][1] // self.cell), int(self.bmax[k][1] // self.cell) + 1):
                    self.bb.setdefault((cx, cy), []).append(k)
        self.cache = {}
        return dropped

    def candidates(self, store, lo, hi, key):
        ck = (key, int(lo[0] // self.cell), int(lo[1] // self.cell), int(hi[0] // self.cell), int(hi[1] // self.cell))
        r = self.cache.get(ck)
        if r is None:
            s = set()
            for cx in range(ck[1], ck[3] + 1):
                for cy in range(ck[2], ck[4] + 1):
                    s.update(store.get((cx, cy), ()))
            r = self.np.array(sorted(s), dtype=int)
            if len(self.cache) > 200000: self.cache.clear()
            self.cache[ck] = r
        return r

    def trace(self, a, b):
        """Fraction of the segment a-b before the first solid (1.0: clear)."""
        np = self.np
        a, b = np.array(a, float), np.array(b, float)
        d = b - a
        lo, hi = np.minimum(a, b) - 0.5, np.maximum(a, b) + 0.5
        best = 1.0
        cand = self.candidates(self.bb, lo, hi, 0)
        if len(cand):
            sel = cand[np.all((self.bmin[cand] <= hi) & (self.bmax[cand] >= lo), axis=1)]
            for k in sel:
                t0, t1 = 0.0, best
                bmin, bmax = self.bmin[k], self.bmax[k]
                planes = [((1, 0, 0), bmax[0]), ((0, 1, 0), bmax[1]), ((0, 0, 1), bmax[2]),
                          ((-1, 0, 0), -bmin[0]), ((0, -1, 0), -bmin[1]), ((0, 0, -1), -bmin[2])] + [(pl[:3], pl[3]) for pl in self.sides[k]]
                for n, dist in planes:
                    den = n[0] * d[0] + n[1] * d[1] + n[2] * d[2]
                    num = dist - (n[0] * a[0] + n[1] * a[1] + n[2] * a[2])
                    if abs(den) < 1e-9:
                        if num < 0: t0 = 2.0; break
                    elif den < 0: t0 = max(t0, num / den)
                    else: t1 = min(t1, num / den)
                    if t0 > t1: break
                if t0 <= t1: best = min(best, t0)
        cand = self.candidates(self.tb, lo, hi, 1)
        if len(cand):
            m = cand[np.all((self.tmin[cand] <= hi) & (self.tmax[cand] >= lo), axis=1)]
            if len(m):  # Moller-Trumbore, both faces
                e1, e2, s = self.e1[m], self.e2[m], a - self.v0[m]
                h = np.cross(d, e2); det = np.einsum("ij,ij->i", e1, h)
                ok = np.abs(det) > 1e-9; inv = np.where(ok, 1.0 / np.where(ok, det, 1.0), 0.0)
                u = np.einsum("ij,ij->i", s, h) * inv; q = np.cross(s, e1)
                w = np.einsum("j,ij->i", d, q) * inv; t = np.einsum("ij,ij->i", e2, q) * inv
                hit = ok & (u >= 0) & (w >= 0) & (u + w <= 1) & (t >= 0) & (t <= best)
                if hit.any(): best = min(best, float(t[hit].min()))
        return best

    def clear(self, a, b):
        return self.trace(a, b) >= 1.0

    def ground(self, x, y, z, up=24.0, down=72.0):
        """Floor height under (x, y) searched from z + up down to z - down, or None (also when the start is in solid)."""
        f = self.trace((x, y, z + up), (x, y, z - down))
        return None if f >= 1.0 or f <= 0.0 else z + up - f * (up + down)


def load_clip(mp):
    """The MP map's collision, dumped once by the Linker into mp_port/dump/<mp>/clip.bin."""
    out = os.path.join(PORT, "dump", mp, "clip.bin")
    if not os.path.exists(out):
        proj = os.path.join(PORT, "dump", "clipdump")
        os.makedirs(os.path.join(proj, "zone_source"), exist_ok=True)
        open(os.path.join(proj, "zone_source", "clipdump.zone"), "w").write(">game,IW3\n\nrawfile,clipdump.txt\n")
        open(os.path.join(proj, "clipdump.txt"), "w").write("collision dump project for tools/port_mp_map.py\n")
        run([LINKER, "--no-color", "-b", proj, "--output-folder", os.path.join(proj, "out"), "-l", os.path.join(ZONE, mp + ".ff"), "clipdump"],
            {"MP_PORT_DUMPCLIP": "maps/mp/%s.d3dbsp=%s" % (mp, out)})
        if not os.path.exists(out): raise SystemExit("clip dump failed for " + mp)
    return Clip(out)


def walkable(clip, a, b):
    """AI can walk from floor point a to floor point b (both on the floor): no gap, no step over 18, room for a body."""
    hd = math.dist(a[:2], b[:2])
    if hd < 1.0: return abs(a[2] - b[2]) <= 18.0
    n = max(1, int(hd // 8))
    z = a[2]
    for k in range(1, n + 1):
        t = k / n
        x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
        g = clip.ground(x, y, z, 20.0, 40.0)
        if g is None or g - z > 18.0 or z - g > 18.0: return False
        z = g
    if abs(z - b[2]) > 4.0: return False
    for h in (24.0, 48.0, 68.0):
        if not clip.clear((a[0], a[1], a[2] + h), (b[0], b[1], b[2] + h)): return False
    # shoulders: AI is about 30 wide
    ux, uy = (b[0] - a[0]) / hd, (b[1] - a[1]) / hd
    for side in (-14.0, 14.0):
        ox, oy = -uy * side, ux * side
        if not clip.clear((a[0] + ox, a[1] + oy, a[2] + 36), (b[0] + ox, b[1] + oy, b[2] + 36)): return False
    return True


def standable(clip, p):
    """Room for a standing AI at floor point p: its box (-16 -16 0)-(16 16 72) is clear (the game rejects nodes in solid)."""
    x, y, z = p
    if not clip.clear((x, y, z + 2), (x, y, z + 72)): return False
    for dx, dy in ((17, 17), (17, -17), (-17, 17), (-17, -17)):
        if not clip.clear((x + dx, y + dy, z + 4), (x + dx, y + dy, z + 72)): return False
        if not clip.clear((x, y, z + 40), (x + dx, y + dy, z + 40)): return False
        if not clip.clear((x, y, z + 6), (x + dx, y + dy, z + 6)): return False
    for r in (15, 18):
        c = ((r, r), (r, -r), (-r, -r), (-r, r))
        for h in (10, 20, 36, 52, 70): # the box's sides: thin walls between the corners
            for k in range(4):
                if not clip.clear((x + c[k][0], y + c[k][1], z + h), (x + c[k - 1][0], y + c[k - 1][1], z + h)): return False
    return True


def flood_nodes(clip, seeds, bounds):
    """Grid nodes reachable on foot from the seed points (MP spawns): BFS over 8 directions, one node per STEP cell and
    floor; a cell's node may sit off its centre (doorways, gaps between props)."""
    big = [k for k in range(len(clip.bmin)) if (clip.bmax[k][0] - clip.bmin[k][0]) * (clip.bmax[k][1] - clip.bmin[k][1]) > 4e6]
    if big: clip.drop_containing(seeds)
    nodes, links, index, cellof = [], [], {}, []
    q = []
    offsets = sorted({(ox, oy) for ox in (0, 16, -16, 32, -32) for oy in (0, 16, -16, 32, -32)}, key=lambda o: o[0] * o[0] + o[1] * o[1])
    def find(cell, z):
        for dz in (-1, 0, 1):
            j = index.get((cell[0], cell[1], round(z / 48.0) + dz))
            if j is not None and abs(nodes[j][2] - z) < 40: return j
        return None
    def add(cell, p):
        index[(cell[0], cell[1], round(p[2] / 48.0))] = len(nodes); nodes.append(p); links.append(set()); cellof.append(cell)
        return len(nodes) - 1
    for s in seeds:
        g = clip.ground(s[0], s[1], s[2] + 8, 16.0, 96.0)
        if g is None or not standable(clip, (s[0], s[1], g)): continue
        cell = (round(s[0] / STEP), round(s[1] / STEP))
        if find(cell, g) is None: q.append(add(cell, (s[0], s[1], g)))
    dirs = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)]
    while q and len(nodes) < MAX_NODES:
        i = q.pop(0)
        p = nodes[i]
        for dx, dy in dirs:
            cell = (cellof[i][0] + dx, cellof[i][1] + dy)
            x0, y0 = cell[0] * STEP, cell[1] * STEP
            if not (bounds[0] <= x0 <= bounds[2] and bounds[1] <= y0 <= bounds[3]): continue
            g0 = clip.ground(x0, y0, p[2], 40.0, 64.0)
            j = find(cell, g0 if g0 is not None else p[2])
            if j is not None:
                if j != i and j not in links[i] and walkable(clip, p, nodes[j]):
                    links[i].add(j); links[j].add(i)
                continue
            for ox, oy in offsets:
                x, y = x0 + ox, y0 + oy
                g = clip.ground(x, y, p[2], 40.0, 64.0)
                if g is None: continue
                c = (x, y, g)
                if find(cell, g) is not None: break
                if not standable(clip, c) or not walkable(clip, p, c): continue
                j = add(cell, c)
                q.append(j)
                links[i].add(j); links[j].add(i)
                break
    return nodes, links


def keep_largest(nodes, links):
    """Drops node islands smaller than the biggest connected part (AI there could never reach the player)."""
    seen, parts = [-1] * len(nodes), []
    for s in range(len(nodes)):
        if seen[s] >= 0: continue
        part, st = [], [s]; seen[s] = len(parts)
        while st:
            i = st.pop(); part.append(i)
            for j in links[i]:
                if seen[j] < 0: seen[j] = len(parts); st.append(j)
        parts.append(part)
    big = max(parts, key=len)
    keep = sorted(big); remap = {o: n for n, o in enumerate(keep)}
    return [nodes[i] for i in keep], [{remap[j] for j in links[i] if j in remap} for i in keep]


def write_paths(path, nodes, links, info=None):
    """Path node file read by the mp_port3 GameWorldSp creator (version MPP2). info: traverse nodes (plan_traverses);
    a negotiation node pair is joined one way, begin to end, by the negotiation link."""
    info = info or {}
    out = [struct.pack("<2I", 0x3250504D, len(nodes))]
    for i, o in enumerate(nodes):
        d = info.get(i, {})
        ls = set(links[i]) | ({d["neg"]} if "neg" in d else set())
        out.append(struct.pack("<4f2I", o[0], o[1], o[2] + 2.0, d.get("angle", 0.0), d.get("type", 1), len(ls)))
        for j in sorted(ls):
            out.append(struct.pack("<If", j | (0x80000000 if j == d.get("neg") else 0), math.dist(o, nodes[j])))
        for k in ("targetname", "target", "animscript"):
            s = d.get(k, "").encode()
            out.append(struct.pack("<B", len(s)) + s)
    open(path, "wb").write(b"".join(out))



def listing(zone):
    """(type, name) pairs of a fastfile, cached in mp_port/dump/<zone>.list."""
    cache = os.path.join(PORT, "dump", zone + ".list")
    if not os.path.exists(cache):
        code, out = run([UNLINKER, "--list", os.path.join(ZONE, zone + ".ff")])
        if code: raise SystemExit(out[-2000:])
        os.makedirs(os.path.dirname(cache), exist_ok=True)
        open(cache, "w").write(out)
    return [m.groups() for m in (re.match(r"^(\w+), (\S.*?)\s*$", l) for l in open(cache).read().splitlines()) if m]


def rawfile(zone, name):
    """A rawfile of an SP zone (unlinked once into mp_port/dump/<zone>), or None."""
    dump = os.path.join(PORT, "dump", zone)
    if not os.path.exists(os.path.join(dump, "zone_source")):
        code, out = run([UNLINKER, "--no-color", "--include-assets", "rawfile", "-o", dump, os.path.join(ZONE, zone + ".ff")])
        if code: raise SystemExit(out[-2000:])
    p = os.path.join(dump, name)
    return open(p, encoding="latin-1").read() if os.path.exists(p) else None


# SP zones the survival assets come from: Russian Ultranationalist (opforce) soldiers and dogs, the Mi-28 and the
# armory's weapons (CoD4's SP weapon set as far as the campaign has them).
SOURCE_ZONES = ["village_assault", "launchfacility_a", "airplane", "bog_b", "ambush", "jeepride"]
ENEMIES = ["enemy_opforce_ar_ak47", "enemy_opforce_ar_g36c", "enemy_opforce_ar_g3", "enemy_opforce_ar_ak47grenadier", "enemy_opforce_smg_mp5",
           "enemy_opforce_smg_miniuzi", "enemy_opforce_lmg_rpd", "enemy_opforce_at_rpg7", "enemy_opforce_snpr_dragunov", "enemy_opforce_shtgn_winchester", "enemy_dog"]
ALLIES = ["ally_sas_woodland_ar_m4grunt", "ally_sas_woodland_smg_mp5", "ally_sas_woodland_lmg_saw"]
WEAPONS = ["beretta", "colt45", "usp", "usp_silencer", "deserteagle", "mp5", "mp5_silencer", "uzi", "skorpion", "ak74u", "p90",
           "winchester1200", "m1014", "ak47", "ak47_grenadier", "g36c", "g3", "m4_grunt", "m4_silencer", "m4_grenadier",
           "m16_basic", "m16_grenadier", "dragunov", "remington700", "m14_scoped", "saw", "rpd", "m60e4",
           "rpg", "rpg_player", "javelin", "c4", "claymore", "m203_m4", "m203", "gp25", "dog_bite",
           "fraggrenade", "flash_grenade", "smoke_grenade_american"]
COMMON_WEAPONS = ("fraggrenade", "flash_grenade", "smoke_grenade_american", "defaultweapon")
HELI = ("vehicle_mi-28_flying", "mi28")
CFG = {"crate": "com_plasticcase_beige_big", "fx": "explosions/large_vehicle_explosion", "fx_small": "explosions/small_vehicle_explosion",
       "boom_sound": "clusterbomb_explode_default", "small_sound": "rocket_explode_default", "grenade_model": "projectile_m203grenade",
       "pistol": "beretta", "viewhands": "viewhands_player_sas_woodland"}


def weapon_sounds(zone, weapon):
    """Sound aliases a weapon names (IW3 weapons refer to their sounds by name); weapon files unlinked once."""
    dump = os.path.join(PORT, "dump", zone + "_weap")
    if not os.path.exists(os.path.join(dump, "weapons")):
        code, out = run([UNLINKER, "--no-color", "--include-assets", "weapon", "-o", dump, os.path.join(ZONE, zone + ".ff")])
        if code: raise SystemExit(out[-2000:])
    p = os.path.join(dump, "weapons", weapon)
    if not os.path.exists(p): return []
    kv = open(p, encoding="latin-1").read().split("\\")
    out = []
    for k, v in zip(kv[1::2], kv[2::2]):
        if "sound" in k.lower() and v: out += v.split()
    return out


def find_raw(name):
    for z in SOURCE_ZONES:
        t = rawfile(z, name)
        if t is not None: return z, t
    return None, None


SP_EXTRA_ZONES = set()   # campaign zones survival_assets() takes weapons from besides SOURCE_ZONES


def survival_assets():
    """Asset lines every survival level needs besides its map (rawfiles, models, anims, weapons, fx, sounds)."""
    have = {}
    for z in SOURCE_ZONES:
        for t, n in listing(z):
            if not n.startswith(","): have.setdefault((t, n), z)
    out, seen = [], set()
    def add(t, n, need=True):
        if (t, n) in seen: return
        if (t, n) not in have:
            if need: print("  missing %s %s" % (t, n))
            return
        seen.add((t, n)); out.append((t, n))
    for ai in ENEMIES + ALLIES:
        z, text = find_raw("aitype/%s.gsc" % ai)
        if not text: print("  missing aitype " + ai); continue
        add("rawfile", "aitype/%s.gsc" % ai)
        for w in re.findall(r'precacheItem\("([^"]+)"\)', text): add("weapon", w, w not in COMMON_WEAPONS)
        for ch in sorted(set(re.findall(r"character\\(\w+)::precache", text))):
            add("rawfile", "character/%s.gsc" % ch)
            _, ct = find_raw("character/%s.gsc" % ch)
            for m in re.findall(r'precacheModel\("([^"]+)"\)', ct or ""): add("xmodel", m)
            for al in re.findall(r"xmodelalias\\(\w+)::main", ct or ""):
                add("rawfile", "xmodelalias/%s.gsc" % al)
                _, at = find_raw("xmodelalias/%s.gsc" % al)
                for m in re.findall(r'"([^"]+)"', at or ""): add("xmodel", m, False)
    for w in WEAPONS: add("weapon", w, w not in COMMON_WEAPONS)
    import survival
    # the armory's upgrades: each gun's attachment variants (survival.ATTACHMENTS), SP's where the SP zones have them, else
    # CoD4 multiplayer's (common_mp.ff, sounds from localized_common_mp.ff), with their grenade launchers (gl_<gun>_mp)
    for t, n in listing("common_mp") + listing("localized_common_mp"):
        if not n.startswith(","): have.setdefault((t, n), "common_mp" if (t, n) in set(listing("common_mp")) else "localized_common_mp")
    names = set(WEAPONS)
    for base in survival.MP_STEM:
        if base not in names and not any(base == w for w in WEAPONS): continue
        for att, _, _, _ in survival.ATTACHMENTS:
            sp = survival.SP_VARIANT.get((base, att))
            if sp and ("weapon", sp) in have and have[("weapon", sp)] != "common_mp": add("weapon", sp); continue
            z = next((z for z in SP_ZONES if sp and ("weapon", sp) in set(listing(z))), None)
            if z:   # an SP variant from another campaign level (g36c_grenadier: launchfacility_b), linked with that zone loaded
                have[("weapon", sp)] = z; add("weapon", sp); SP_EXTRA_ZONES.add(z); continue
            mp = "%s_%s_mp" % (survival.MP_STEM[base], att)
            if ("weapon", mp) in have:
                add("weapon", mp)
                if att == "gl": add("weapon", "gl_%s_mp" % survival.MP_STEM[base], False); add("weapon", "gl_mp", False)
    add("sound", "mp_level_up", False)   # the promotion's sound (CoD4 multiplayer's rank up)
    for t, n in list(out):
        if t == "weapon":
            for s in weapon_sounds(have[(t, n)], n): add("sound", s, False)
    for (t, n), z in sorted(have.items()):   # dogs: their scripts and anims; the Mi-28's rotor anims
        if z == "village_assault" and ((t == "rawfile" and n.startswith("animscripts/dog_")) or (t == "xanim" and re.search(r"german_shepherd|^dog_|mi28", n))):
            add(t, n)
    add("xmodel", HELI[0])
    add("rawfile", "maps/_c4.gsc")       # the armory's C4 and Javelin, as the campaign levels set them up
    add("rawfile", "maps/_javelin.gsc")
    # names the included scripts use (dog sounds, the Mi-28's pilot anims, turret and fx)
    texts = [rawfile(have[(t, n)], n) or "" for t, n in out if t == "rawfile"] + [open(os.path.join(ROOT, "dump", "common", "maps", f), encoding="latin-1").read()
                                                              for f in ("_mi28.gsc", "_global_fx.gsc", "_interactive_objects.gsc")]
    names = set(re.findall(r'"([\w/.\-]+)"', "\n".join(texts)))
    for (t, n), z in sorted(have.items()):
        if n in names and t in ("sound", "fx", "xanim", "xmodel", "weapon", "material"): add(t, n)
    for (t, n), z in sorted(have.items()):
        if z == "village_assault" and t == "xanim" and re.match(r"helicopter_pilot|player_view_dog", n): add(t, n)
    # the generic sounds every SP level carries (footsteps on each surface, physics impacts) and its light defs
    shared = set.intersection(*({n for t, n in listing(z) if t == "sound"} for z in SOURCE_ZONES))
    for n in sorted(shared): add("sound", n, False)
    for (t, n), z in sorted(have.items()):
        if t == "lightdef": add(t, n, False)
    for k in ("crate", "grenade_model", "viewhands"): add("xmodel", CFG[k])
    for k in ("fx", "fx_small"): add("fx", CFG[k])
    for k in ("boom_sound", "small_sound"): add("sound", CFG[k])
    for f in ("explosions/helicopter_explosion", "fire/fire_smoke_trail_L", "explosions/aerial_explosion", "explosions/aerial_explosion_large",
              "props/barrelexp", "fire/fire_barrel_fragm_a", "fire/fire_barrel_fragm_b", "fire/fire_barrel_fragm_c"):  # explodable barrels
        add("fx", f, False)
    return out


SP_ZONES = ["village_assault", "launchfacility_a", "airplane", "bog_b", "ambush", "jeepride", "armada", "hunted", "icbm", "bog_a", "blackout",
            "village_defend", "sniperescape", "cargoship", "jeepride", "ac130", "airlift", "aftermath", "coup", "killhouse", "launchfacility_b", "scoutsniper"]


def destructibles(ents):
    """SP destructible cars for the MP ones: (assets, extra zones). An MP car whose SP model set no SP zone has stays a
    plain prop (its destructible_type is dropped). The ents are changed in place."""
    types = open(os.path.join(ROOT, "dump", "common", "maps", "_destructible_types.gsc"), encoding="latin-1").read()
    assets, zones, have = [], [], {}
    for e in ents:
        d = e.get("destructible_type")
        if not d: continue
        src = next((z for z in SOURCE_ZONES + SP_ZONES if ("xmodel", d + "_destructible") in set(listing(z))), None)
        if not src:
            print("  no SP model set for destructible %s: plain prop" % d)
            del e["destructible_type"]; e.pop("targetname", None)
            continue
        e["model"] = d + "_destructible"
        if d in have: continue
        have[d] = src
        if src not in SOURCE_ZONES and src not in zones: zones.append(src)
        m = re.search(r'case "%s":\s*(\w+)\(' % re.escape(d), types)
        fn = m.group(1) if m else d
        b = re.search(r"\n%s\s*\([^)]*\)\s*\n\{(.*?)\n\}" % re.escape(fn), types, re.S)
        body = b.group(1) if b else ""
        names = set(re.findall(r'"([\w/.\-]+)"', body))
        full = {(a, n) for a, n in listing(src) if not n.startswith(",")}
        color = d[len(fn) + 1:] if d.startswith(fn + "_") else ""
        for a, n in sorted(full):
            if a == "xmodel" and n.startswith(fn + "_") and (not color or n.startswith(fn + "_" + color) or not any(n.startswith(fn + "_" + c) for c in ("green", "red", "silv", "tan", "yel", "brn", "blue", "white"))):
                assets.append((a, n))
            elif a in ("fx", "sound") and n in names:
                assets.append((a, n))
    return list(dict.fromkeys(assets)), zones


def link_zone(name, mp, ents_text, nodes, links, assets, extra_zones=(), info=None):
    """Writes survival/zone/<name>.ff: the MP world under maps/<name>.d3dbsp, its gameworldsp from the nodes, plus assets."""
    src = os.path.join(PORT, "build", name)
    os.makedirs(os.path.join(src, "zone_source"), exist_ok=True)
    bsp = "maps/%s.d3dbsp" % name
    open(os.path.join(src, "ents.txt"), "w", encoding="latin-1", newline="\n").write(ents_text)
    write_paths(os.path.join(src, "nodes.bin"), nodes, links, info)
    open(os.path.join(src, "mp_port.txt"), "w", newline="\n").write("src maps/mp/%s.d3dbsp\ndst %s\nents ents.txt\npaths nodes.bin\n" % (mp, bsp))
    lines = [">game,IW3", ""] + ["%s,%s" % (t, bsp) for t in ("clipmap", "comworld", "gfxworld", "gameworldsp", "mapents")] + ["%s,%s" % a for a in assets]
    open(os.path.join(src, "zone_source", name + ".zone"), "w", newline="\n").write("\n".join(lines) + "\n")
    import survival
    for t, n in assets:   # the MP attachment variants with their SP gun's ammo (MP's hold less): a raw copy the Linker takes instead
        mp_file = os.path.join(PORT, "dump", "common_mp_weap", "weapons", n)
        gun = next((b for b, stem in survival.MP_STEM.items() for a, _, _, _ in survival.ATTACHMENTS if n == "%s_%s_mp" % (stem, a)), None)
        sp_file = next((p for p in (os.path.join(PORT, "dump", z + "_weap", "weapons", gun or "") for z in SOURCE_ZONES) if gun and os.path.isfile(p)), None)
        if t != "weapon" or not sp_file or not os.path.isfile(mp_file): continue
        sp = open(sp_file, encoding="latin-1").read().split("\\")
        kv = open(mp_file, encoding="latin-1").read().split("\\")
        spv = dict(zip(sp[1::2], sp[2::2]))
        for i in range(1, len(kv) - 1, 2):
            # the ammo, and the HUD pictures (some of MP's, as hud_icon_g36c_mp, are not in common_mp: the game showed its default)
            if (kv[i] in ("maxAmmo", "startAmmo", "clipSize") or kv[i].endswith("Icon")) and kv[i] in spv: kv[i + 1] = spv[kv[i]]
        os.makedirs(os.path.join(src, "weapons"), exist_ok=True)
        open(os.path.join(src, "weapons", n), "w", encoding="latin-1", newline="").write("\\".join(kv))
    os.makedirs(OUT, exist_ok=True)
    zones = [os.path.join(ZONE, z + ".ff") for z in [mp, "common_mp", "localized_common_mp"] + SOURCE_ZONES + list(extra_zones)]
    code, log = run([LINKER, "--no-color", "-b", src, "--asset-search-path", src, "--output-folder", OUT] + sum((["-l", z] for z in zones), []) + [name])
    if code or not os.path.exists(os.path.join(OUT, name + ".ff")):
        raise SystemExit("link %s failed:\n%s" % (name, "\n".join(l for l in log.splitlines() if "rror" in l or "issing" in l)[-3000:]))
    return log


def node_ents(nodes, info=None):
    """node_* entities, one per compiled node in order (SP numbers path nodes by them), plus each traverse's script_origin
    at the obstacle top (maps/_load.gsc traverseThink reads the begin node's traverse_height from it)."""
    info = info or {}
    ents, extra = [], []
    for i, o in enumerate(nodes):
        d = info.get(i, {})
        e = {"classname": {16: "node_negotiation_begin", 17: "node_negotiation_end"}.get(d.get("type"), "node_pathnode"),
             "origin": "%g %g %g" % (o[0], o[1], o[2] + 2.0), "angles": "0 %g 0" % d.get("angle", 0.0)}
        for k in ("targetname", "target", "animscript"):
            if k in d: e[k] = d[k]
        ents.append(e)
        if "top" in d:
            extra.append({"classname": "script_origin", "targetname": d["target"], "origin": "%g %g %g" % d["top"], "angles": "0 %g 0" % d["angle"]})
    return ents + extra


def spread(points, gap, most):
    out = []
    for p in points:
        if all(math.dist(p, q) >= gap for q in out): out.append(p)
        if len(out) >= most: break
    return out


def gv(p):
    return "( %g, %g, %g )" % tuple(round(x) for x in p)


# MW3-style tiers by playable area / difficulty: 4 maps each, smallest first.
TIERS = {
    "showdown": 1, "crash": 1, "vacant": 1, "cargoship": 1,
    "carentan": 2, "backlot": 2, "bog": 2, "citystreets": 2,
    "broadcast": 3, "convoy": 3, "crossfire": 3, "strike": 3,
    "bloc": 4, "countdown": 4, "farm": 4, "overgrown": 4,
}
# the names the maps carry in the CoD4 multiplayer menu
TITLES = {
    "showdown": "Showdown", "crash": "Crash", "vacant": "Vacant", "cargoship": "Wet Work",
    "carentan": "Chinatown", "backlot": "Backlot", "bog": "Bog", "citystreets": "District",
    "broadcast": "Broadcast", "convoy": "Ambush", "crossfire": "Crossfire", "strike": "Strike",
    "bloc": "Bloc", "countdown": "Countdown", "farm": "Downpour", "overgrown": "Overgrown",
}

# MW3-style map details for the main menu (where the map is set, as the CoD4 multiplayer menu describes it)
PLACES = {
    "showdown": "Middle East. A walled town square with a market and a long open centre.",
    "crash": "Middle East. City blocks around a downed Cobra helicopter.",
    "vacant": "Russia. An abandoned office building and its yard.",
    "cargoship": "Bering Strait. The deck of a cargo ship in a storm at night.",
    "carentan": "Chinatown. Narrow streets and shops under lanterns at night.",
    "backlot": "Middle East. A construction site in a bombed-out city.",
    "bog": "Middle East. Container yards and a swamp at night.",
    "citystreets": "Middle East. A crowded market district of alleys and rooftops.",
    "broadcast": "Middle East. A television station with studios and offices.",
    "convoy": "Middle East. A desert town where a convoy was ambushed.",
    "crossfire": "Middle East. A hillside street with houses on both sides.",
    "strike": "Middle East. A town square with a statue and side streets.",
    "bloc": "Pripyat. Two abandoned apartment blocks across a courtyard.",
    "countdown": "Russia. A missile launch site in a forest clearing.",
    "farm": "Russia. A farm and its barns in a downpour.",
    "overgrown": "Russia. An overgrown farm valley with a stream.",
}
RANK_ICONS = ["pfc1", "cpl1", "sgt1", "ssgt1", "gysgt1", "msgt1", "mgysgt1", "2ndlt1", "1stlt1", "capt1", "maj1", "ltcol1",
              "col1", "bgen1", "majgen1", "ltgen1", "gen1", "comm", "lcpl1", "pvt1"]


def iwd_images(names, dest):
    """Copies images/<name>.iwi out of the game's iwd files (a later iwd overrides an earlier one, as in the game)."""
    import glob, zipfile
    want = {"images/%s.iwi" % n: n for n in names}
    found = {}
    os.makedirs(dest, exist_ok=True)
    for path in sorted(glob.glob(os.path.join(os.path.dirname(os.path.dirname(ZONE)), "main", "*.iwd"))):
        with zipfile.ZipFile(path) as z:
            for entry in z.namelist():
                if entry.lower() in want:
                    open(os.path.join(dest, want[entry.lower()] + ".iwi"), "wb").write(z.read(entry))
                    found[want[entry.lower()]] = path
    return found


def ui_zone():
    """survival/zone/mod.ff: the pictures of the main menu and the loading screen (loadscreen_mp_<map>, rank_<rank>).
    The d3d9.dll makes the game load it as its "mod" zone (a fastfile that stays loaded in the menu and in levels)."""
    import json
    src = os.path.join(PORT, "build", "mod")
    os.makedirs(os.path.join(src, "zone_source"), exist_ok=True)
    os.makedirs(os.path.join(src, "materials"), exist_ok=True)
    template = os.path.join(PORT, "dump", "common_mp_mat", "materials", "rank_rec1.json")
    if not os.path.exists(template):
        code, out = run([UNLINKER, "--no-color", "--include-assets", "material", "-o", os.path.join(PORT, "dump", "common_mp_mat"), os.path.join(ZONE, "common_mp.ff")])
        if code: raise SystemExit(out[-2000:])
    base = json.load(open(template))
    # the minimaps (compass_map_mp_<map>) and their frame from multiplayer (minimap_background) are here too: the
    # Survival HUD draws CoD4 multiplayer's minimap (menu.cpp survivalCompass)
    names = ["loadscreen_mp_" + m for m in TIERS] + ["rank_" + r for r in RANK_ICONS] + ["compass_map_mp_" + m for m in TIERS] + \
        ["minimap_background", "compass_objpoint_ammo", "compass_objpoint_helicopter", "specialty_pistoldeath"]
    # armory and helicopter on the minimap (SP's common.ff has the airstrike one), the self-revive icon (MP's Last Stand perk)
    found = iwd_images(names, os.path.join(src, "images"))
    missing = [n for n in names if n not in found]
    if missing: raise SystemExit("images not in the iwd files: %s" % missing)
    for n in names:
        m = json.loads(json.dumps(base))
        m["textures"][0]["image"] = n
        json.dump(m, open(os.path.join(src, "materials", n + ".json"), "w"), indent=4)
    # 3D icons (hud elements with setwaypoint): single player draws them as world geometry, which wants an effect material;
    # code_post_gfx's gfx_missing_fx is the template, drawn over walls (no depth test). Armories, the last enemies.
    effect = os.path.join(PORT, "dump", "code_post_gfx_mat", "materials", "gfx_missing_fx.json")
    if not os.path.exists(effect):
        code, out = run([UNLINKER, "--no-color", "--include-assets", "material", "-o", os.path.join(PORT, "dump", "code_post_gfx_mat"), os.path.join(ZONE, "code_post_gfx.ff")])
        if code: raise SystemExit(out[-2000:])
    ways = {"surv_way_weapons": "hud_m4carbine", "surv_way_equipment": "grenadeicon",
            "surv_way_air": "compass_objpoint_airstrike", "surv_way_kill": "waypoint_kill"}
    found = iwd_images(list(ways.values()), os.path.join(src, "images"))
    if len(found) < len(ways): raise SystemExit("waypoint images not in the iwd files")
    for n, image in ways.items():
        m = json.load(open(effect))
        m["textures"][0]["image"] = image
        m["textures"][0]["samplerState"] = {"clampU": True, "clampV": True, "clampW": True, "filter": "linear", "mipMap": "disabled"}
        m["stateBits"][0]["depthTest"] = "disabled"
        m["stateBits"][0]["cullFace"] = "none"
        json.dump(m, open(os.path.join(src, "materials", n + ".json"), "w"), indent=4)
    # the armories on the minimap, each by its type: a rifle, a grenade (2D copies of the same pictures; the jet is SP's
    # compass_objpoint_airstrike)
    marks = {"surv_mm_weapons": "hud_m4carbine", "surv_mm_equipment": "grenadeicon"}
    for n, image in marks.items():
        m = json.loads(json.dumps(base))
        m["textures"][0]["image"] = image
        json.dump(m, open(os.path.join(src, "materials", n + ".json"), "w"), indent=4)
    names = names + list(ways) + list(marks)
    open(os.path.join(src, "zone_source", "mod.zone"), "w", newline="\n").write(">game,IW3\n\n" + "".join("material,%s\n" % n for n in names))
    code, log = run([LINKER, "--no-color", "-b", src, "--asset-search-path", src, "--output-folder", OUT, "-l", os.path.join(ZONE, "code_post_gfx.ff"), "mod"])
    if code or not os.path.exists(os.path.join(OUT, "mod.ff")):
        raise SystemExit("link mod failed:\n" + log[-3000:])
    print("mod.ff: %d materials, %d bytes" % (len(names), os.path.getsize(os.path.join(OUT, "mod.ff"))))


def write_menu_header():
    """src/survival_maps.h: the main menu's Survival list (menu.cpp)."""
    rows = ['    {"surv_%s", "%s", %d, "%s"},' % (m, TITLES[m], t, PLACES[m]) for m, t in TIERS.items()]
    text = "\n".join(["// Survival levels on the main menu (written by tools/port_mp_map.py).", "#pragma once",
                       "struct SurvivalMap { const char* map; const char* title; int tier; const char* place; };",
                       "constexpr SurvivalMap kSurvivalMaps[] = {"] + rows + ["};", ""])
    with open(os.path.join(ROOT, "src", "survival_maps.h"), "w", newline="\r\n") as f: f.write(text)


def level_gsc(name, mp, cfg_lines):
    return "\n".join([
        "// %s: Survival on the multiplayer map %s (generated by tools/port_mp_map.py)" % (name, mp),
        "main()",
        "{",
        "\tcfg = cod4mod_survival_config();",
        "\tmaps\\_mi28::main( \"%s\" );" % HELI[0],
        "\tmaps\\_cod4mod_survival::preload( cfg );",
        "\tmaps\\_c4::main();",
        "\tmaps\\_load::set_player_viewhand_model( \"%s\" );" % CFG["viewhands"],
        "\tmaps\\_load::main();",
        "\tmaps\\_javelin::init();",
        "\tanimscripts\\dog_init::initDogAnimations();",
        "\tmaps\\_utility::battlechatter_off( \"axis\" ); // the voices are not in the level",
        "\tmaps\\_utility::battlechatter_off( \"allies\" );",
        "\tvisionsetnaked( \"%s\", 0 );" % mp,
        "\tlevel thread maps\\_cod4mod_survival::start();",
        "}",
        "",
        "cod4mod_survival_config()",
        "{",
        "\tcfg = spawnstruct();"] + ["\t" + l for l in cfg_lines] + ["\treturn cfg;", "}", ""])


def settle(clip, nodes, links):
    """The game rejects a node whose AI box (15 units around, 72 high, from the node up) touches solid. Lifts each node over
    the highest floor under its box (slopes, stairs) and drops the ones whose box is still blocked."""
    out, keep = [], []
    for i, (x, y, g) in enumerate(nodes):
        top = g
        for dx in (-16, -8, 0, 8, 16):
            for dy in (-16, -8, 0, 8, 16):
                f = clip.ground(x + dx, y + dy, g, 18.0, 2.0)
                if f is not None: top = max(top, f)
        z = top + 1.0                      # write_paths adds 2: the node sits 3 units over the highest floor
        o = z + 2.0
        ok = top - g <= 18.0
        for r in (15,):
            c = ((r, r), (r, -r), (-r, -r), (-r, r))
            for h in range(1, 64, 4):    # the engine accepts ceilings a little under 72 (cargoship's corridors)
                if not ok: break
                for k in range(4):
                    if not clip.clear((x + c[k][0], y + c[k][1], o + h), (x + c[k - 1][0], y + c[k - 1][1], o + h)) or \
                       not clip.clear((x + c[k][0], y + c[k][1], o + h), (x - c[k][0], y - c[k][1], o + h)):
                        ok = False; break
        if ok: keep.append(i); out.append((x, y, z))
    remap = {o: n for n, o in enumerate(keep)}
    return out, [{remap[j] for j in links[i] if j in remap} for i in keep]


WALL_SCRIPTS = (("wall_over_40", 100, 45), ("wall_hop", 38, 28))  # obstacle 18-56 over level floors: (script, begin before, end after)
STEPUP = ("stepup_52", 52, 40)  # ledge 20-64 up
DROPS = ((44, "jumpdown_40"), (76, "jumpdown_56"), (144, "jumpdown_96"))  # ledge down up to the key height; begin 16 before the edge, end 40 past


def plan_traverses(clip, nodes, links):
    """Negotiation node pairs (common's animscripts/traverse) between nearby nodes the walk links do not join: low walls
    (both ways), ledges (jump down; step up when low). Appends to nodes/links; returns {index: info} for the new nodes and
    a count per animscript. As tools/port_mp_map.py of the MW2 port, on this grid's node pairs."""
    info, counts = {}, {}
    cell = {}
    for i, p in enumerate(nodes): cell.setdefault((int(p[0] // 128), int(p[1] // 128)), []).append(i)
    def near_hops(i, depth=4):
        seen = {i}; front = [i]
        for _ in range(depth):
            front = [j for k in front for j in links[k] if j not in seen]
            seen.update(front)
        return seen
    def at(p, z, u=(0.0, 0.0), k=0.0):
        return (p[0] + u[0] * k, p[1] + u[1] * k, z)
    def add(start, stop, script, begin, end, top, top_xy, step=0.0):
        bz, ez = clip.ground(begin[0], begin[1], begin[2], 16.0, 16.0), clip.ground(end[0], end[1], end[2], 16.0, 16.0)
        if bz is None or ez is None or abs(ez - bz) < step: return False
        if not (standable(clip, (begin[0], begin[1], bz)) and standable(clip, (end[0], end[1], ez))): return False
        so, eo = nodes[start], nodes[stop]
        if not (clip.clear(at(so, so[2] + 20), at(begin, bz + 20)) and clip.clear(at(end, ez + 20), at(eo, eo[2] + 20))): return False
        yaw = math.degrees(math.atan2(end[1] - begin[1], end[0] - begin[0]))
        b, e = len(nodes), len(nodes) + 1
        tag = "trav%d" % b
        nodes.append((begin[0], begin[1], bz)); links.append({start})
        nodes.append((end[0], end[1], ez)); links.append({stop})
        links[start].add(b); links[stop].add(e)
        info[b] = {"type": 16, "angle": yaw, "neg": e, "animscript": script, "target": tag, "targetname": "traverse", "top": (top_xy[0], top_xy[1], top)}
        info[e] = {"type": 17, "angle": yaw, "targetname": tag}
        counts[script] = counts.get(script, 0) + 1
        return True
    n0 = len(nodes)
    pairs = set()
    for i in range(n0):
        a = nodes[i]
        cx, cy = int(a[0] // 128), int(a[1] // 128)
        close = None
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for j in cell.get((cx + dx, cy + dy), ()):
                    if j <= i or j in links[i] or not 40 <= math.dist(a[:2], nodes[j][:2]) <= 100: continue
                    if close is None: close = near_hops(i)
                    if j not in close: pairs.add((i, j))
    for i, j in sorted(pairs):
        a, b = nodes[i], nodes[j]
        hd = math.dist(a[:2], b[:2])
        dz = b[2] - a[2]
        u = ((b[0] - a[0]) / hd, (b[1] - a[1]) / hd)
        if abs(dz) <= 16:  # level floors: a low wall between them?
            fa = clip.trace(at(a, a[2] + 20), at(b, b[2] + 20))
            if fa >= 1.0: continue
            fb = clip.trace(at(b, b[2] + 20), at(a, a[2] + 20))
            P, Q = at(a, 0, u, fa * hd), at(b, 0, u, -fb * hd)
            thick = hd * (1 - fa - fb)
            H = next((h for h in range(24, 61, 4) if clip.clear(at(a, a[2] + h), at(b, b[2] + h))), None)
            if H is None or thick < 0 or thick > 48: continue
            mid = ((P[0] + Q[0]) / 2, (P[1] + Q[1]) / 2)
            top = clip.ground(mid[0], mid[1], max(a[2], b[2]) + H, 2.0, H + 8.0)
            fa_z = clip.ground(P[0] - u[0] * 8, P[1] - u[1] * 8, a[2], 16.0, 24.0)
            fb_z = clip.ground(Q[0] + u[0] * 8, Q[1] + u[1] * 8, b[2], 16.0, 24.0)
            if top is None or fa_z is None or fb_z is None or abs(fa_z - fb_z) > 16 or not 18 <= top - max(fa_z, fb_z) <= 56: continue
            if not clip.clear(at(a, a[2] + H + 36), at(b, b[2] + H + 36)): continue  # window or low ceiling
            for s, t2, p0, p1, v, z0, z1 in ((i, j, P, Q, u, fa_z, fb_z), (j, i, Q, P, (-u[0], -u[1]), fb_z, fa_z)):
                for script, pre, post in WALL_SCRIPTS:
                    if add(s, t2, script, at(p0, z0, v, -pre), at(p1, z1, v, post), top, mid): break
        else:  # ledge: walk from the high node toward the low one until the floor drops away
            lo, hi = (i, j) if dz > 0 else (j, i)
            l, h = nodes[lo], nodes[hi]
            v = ((l[0] - h[0]) / hd, (l[1] - h[1]) / hd)
            z, E, low = h[2], None, None
            for k in range(4, int(hd) + 33, 4):
                g = clip.ground(h[0] + v[0] * k, h[1] + v[1] * k, z, 8.0, 160.0)
                if g is None or g > z + 7.9: break
                if z - g >= 18: E, low = at(h, 0, v, k - 2), g; break
                z = g
            if E is None: continue
            top = z
            if not clip.clear(at(h, h[2] + 20), at(E, top + 20, v, -4)): continue
            if top - low <= DROPS[-1][0] and clip.clear(at(E, top + 20, v, -16), at(E, top + 20, v, 8)):  # no railing on the edge
                add(hi, lo, next(s for k2, s in DROPS if top - low <= k2), at(E, top, v, -16), at(E, low, v, 40), top, E, 18)
            if 20 <= top - low <= 64:
                add(lo, hi, STEPUP[0], at(E, low, v, STEPUP[1]), at(E, top, v, -STEPUP[2]), top, E, 18)
    return info, counts


def keep_largest_info(nodes, links, info):
    """keep_largest for nodes that carry traverse info (indices remapped); a negotiation link joins its two ends."""
    adj = [set(l) for l in links]
    for i, d in info.items():
        if "neg" in d: adj[i].add(d["neg"]); adj[d["neg"]].add(i)
    seen, parts = [-1] * len(nodes), []
    for s in range(len(nodes)):
        if seen[s] >= 0: continue
        part, st = [], [s]; seen[s] = len(parts)
        while st:
            i = st.pop(); part.append(i)
            for j in adj[i]:
                if seen[j] < 0: seen[j] = len(parts); st.append(j)
        parts.append(part)
    keep = sorted(max(parts, key=len)); remap = {o: n for n, o in enumerate(keep)}
    new_info = {}
    for o in keep:
        if o in info:
            d = dict(info[o])
            if "neg" in d: d["neg"] = remap[d["neg"]]
            new_info[remap[o]] = d
    return [nodes[i] for i in keep], [{remap[j] for j in links[i] if j in remap} for i in keep], new_info


def cached_nodes(mp, clip, spawns, bounds):
    """flood_nodes (every island), cached in mp_port/dump/<mp>/nodes.pkl while the node code is unchanged."""
    import pickle, hashlib, inspect
    key = hashlib.sha1(b"raw" + "".join(inspect.getsource(f) for f in (flood_nodes, walkable, standable, Clip)).encode()
                       + repr((STEP, MAX_NODES, CLIP_MASK, bounds, len(spawns))).encode()).hexdigest()
    path = os.path.join(PORT, "dump", mp, "nodes.pkl")
    if os.path.exists(path):
        with open(path, "rb") as f: cached = pickle.load(f)
        if cached[0] == key: return cached[1], cached[2]
    nodes, links = flood_nodes(clip, spawns, bounds)
    with open(path, "wb") as f: pickle.dump((key, nodes, links), f)
    return nodes, links


def compass_range(mp):
    """The MP map's own minimap scale (its script sets compassmaxrange); 2000 when the dump lacks it."""
    p = os.path.join(PORT, "dump", mp, "maps", "mp", mp + ".gsc")
    m = re.search(r'setdvar\(\s*"compassmaxrange"\s*,\s*"(\d+)"', open(p).read(), re.I) if os.path.exists(p) else None
    return int(m.group(1)) if m else 2000


def build(short, gsc_only=False):
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    import survival
    mp = "mp_" + short
    name = "surv_" + short
    ents = parse_ents(unlink(mp))
    clip = load_clip(mp)
    spawns = [vec(e["origin"]) for e in ents if e.get("classname", "").startswith("mp_") and "spawn" in e["classname"]]
    xs, ys = [p[0] for p in spawns], [p[1] for p in spawns]
    if any((clip.bmax[k][0] - clip.bmin[k][0]) * (clip.bmax[k][1] - clip.bmin[k][1]) > 4e6 for k in range(len(clip.bmin))):
        clip.drop_containing(spawns)   # as flood_nodes does; needed when the nodes come from the cache
    nodes, links = cached_nodes(mp, clip, spawns, (min(xs) - 800, min(ys) - 800, max(xs) + 800, max(ys) + 800))
    n0 = len(nodes)
    nodes, links = settle(clip, nodes, links)
    n1 = len(nodes)
    info, counts = plan_traverses(clip, nodes, links)
    nodes, links, info = keep_largest_info(nodes, links, info)
    walk = [n for i, n in enumerate(nodes) if i not in info]   # path nodes, not traverse ends: starts, armories, spawns
    print("  settle: %d of %d nodes kept; traverses %s; largest part %d nodes" % (n1, n0, " ".join("%s=%d" % kv for kv in sorted(counts.items())) or "none", len(walk)))
    # the player starts near the middle of the team deathmatch spawns, where the most nodes are around
    tdm = [vec(e["origin"]) for e in ents if e.get("classname", "") in ("mp_tdm_spawn", "mp_dm_spawn")] or spawns
    cx, cy = sum(p[0] for p in tdm) / len(tdm), sum(p[1] for p in tdm) / len(tdm)
    def score(n): return sum(1 for o in walk if math.dist(o, n) < 300) - math.dist(n[:2], (cx, cy)) / 60
    starts = spread(sorted(walk, key=score, reverse=True), 150, 24)
    start = starts[0]
    near = [n for n in walk if 160 < math.dist(n, start) < 700 and abs(n[2] - start[2]) < 60]
    # MW3 spreads the armories over the map: the first a short run from the start, the others on open ground in other
    # areas, 700+ units from each other (as far apart as the map allows, up to 1600), all on the walkable part
    grid = {}
    for o in walk: grid.setdefault((int(o[0] // 160), int(o[1] // 160)), []).append(o)
    def room(n):   # walkable nodes within 160 units (open ground)
        cx, cy = int(n[0] // 160), int(n[1] // 160)
        return sum(1 for i in (-1, 0, 1) for j in (-1, 0, 1) for o in grid.get((cx + i, cy + j), ()) if math.dist(o, n) < 160)
    armories = [max(near, key=room)]
    open_ground = [n for n in walk if room(n) >= room(armories[0]) * 0.6]
    for _ in range(2):
        far_enough = [n for n in open_ground if min(math.dist(n, a) for a in armories) >= 700 and math.dist(n, start) >= 700]
        if not far_enough: break
        armories.append(max(far_enough, key=lambda n: min(1600, min(math.dist(n, a) for a in armories)) + 8 * room(n)))
    if len(armories) < 3:   # a small map: the old rule, near the start
        armories += spread(sorted(near, key=lambda n: -room(n)), 300, 3)[len(armories):]
    print("  armories %s, %d units from the start, %d apart at least" % ([gv(a) for a in armories], max(math.dist(a, start) for a in armories),
          min(math.dist(a, b) for a in armories for b in armories if a is not b)))
    sp_points = spread([min(walk, key=lambda n: math.dist(n, s)) for s in spawns] + sorted(walk, key=lambda n: math.dist(n, start)), 200, 120)
    keep = [e for e in ents if not re.match(r"weapon_|misc_turret|mp_", e.get("classname", "")) and not e.get("script_gameobjectname") and not re.search(r"sab_|sd_|bomb|flag|hq|dom_|ctf_|perk", e.get("targetname", "") + e.get("model", ""), re.I)]
    dest, dest_zones = destructibles(keep)
    models = sorted({e["model"] for e in keep if e.get("model", "") and not e["model"].startswith("*") and not e.get("destructible_type")})
    far = max(walk, key=lambda n: math.dist(n, start))
    spawners = [{"classname": "actor_" + a, "origin": "%g %g %g" % far, "angles": "0 0 0", "spawnflags": "1", "count": "9999", "export": str(900 + i)}
                for i, a in enumerate(ENEMIES + ALLIES)]
    # a placed Mi-28 (removed at start): maps\_vehicle wants one of each vehicle type the level sets up
    heli = {"classname": "script_vehicle", "model": HELI[0], "vehicletype": HELI[1], "origin": "%g %g %g" % (far[0], far[1], far[2] + 3000), "angles": "0 0 0", "targetname": "surv_heli_placed"}
    keep = [e for e in keep if e.get("classname") != "info_player_start"]
    for e in keep:  # swaying trees need anims each SP level sets up itself (maps/_animatedmodels.gsc): keep them still
        if e.get("targetname") == "animated_model": del e["targetname"]
    player = {"classname": "info_player_start", "origin": "%g %g %g" % (start[0], start[1], start[2] + 2),
              "angles": "0 %d 0" % round(math.degrees(math.atan2(cy - start[1], cx - start[0])))}
    # the armories' stations: MP's headquarters radios (a case with a laptop, each with its clip brushes), three of them;
    # the script moves the clips under its stations, so the cases are solid
    hq = [e for e in ents if "hq" in e.get("script_gameobjectname", "").split()]
    stations = []
    for c in [e for e in hq if e.get("model", "").startswith("com_plasticcase")]:
        clips = [e for e in hq if e.get("classname") == "script_brushmodel" and e.get("targetname") == c.get("targetname")]
        laptop = next((e for e in hq if e.get("model") == "com_laptop_2_open" and e.get("target") == c.get("targetname")), None)
        if clips and laptop: stations.append((c, clips, laptop))
    stations = stations[:3]
    station_clips = []
    for i, (c, clips, laptop) in enumerate(stations):
        for b in clips:   # spawnflags 1: DYNAMICPATH (disconnectpaths)
            station_clips.append({"classname": "script_brushmodel", "spawnflags": "1", "model": b["model"], "origin": b["origin"], "targetname": "surv_station_clip", "script_noteworthy": str(i)})
    out = keep + [player] + spawners + [heli] + station_clips + node_ents(nodes, info)
    sp_full = {(a, n) for z in ("common", "code_post_gfx") for a, n in listing(z) if not n.startswith(",")}
    techsets = sorted({n for z in (mp, "common_mp") for a, n in listing(z) if a == "techniqueset" and not n.startswith(",") and (a, n) not in sp_full})
    assets = survival_assets() + dest + [("xmodel", m) for m in models] + [("techniqueset", n) for n in techsets] \
        + [("lightdef", n) for t, n in listing(mp) if t == "lightdef"]   # the map's lights are not pulled with its world
    dest_zones += [z for z in sorted(SP_EXTRA_ZONES) if z not in SOURCE_ZONES + dest_zones]
    for a in [("xmodel", "com_laptop_2_open"), ("xmodel", "com_transistor_radio"), ("xmodel", "weapon_ak47"), ("xmodel", "weapon_m4grunt_sp"),
              ("xmodel", "weapon_claymore"), ("xmodel", "weapon_c4"), ("weapon", "hind_turret"), ("xmodel", "viewmodel_base_viewhands"), ("sound", "ui_pulse_text_type"), ("sound", "ui_pulse_text_delete"), ("fx", "fire/fire_smoke_trail_l")]:
        z = next((z for z in SOURCE_ZONES + dest_zones + SP_ZONES if a in set(listing(z))), None)
        if z is None: print("  missing " + " ".join(a)); continue
        assets.append(a)
        if z not in SOURCE_ZONES + dest_zones: dest_zones.append(z)
    weapons = [n for t, n in assets if t == "weapon"] + ["fraggrenade", "flash_grenade", "smoke_grenade_american"]   # these three are in SP common.ff
    rows, pistol = survival.shop(name, weapons, spawners)
    cfg = ["cfg.tier = %d;" % TIERS.get(short, 1), 'cfg.title = "%s";' % TITLES.get(short, short.title()), "cfg.start = %s;" % gv(start),
           "cfg.yaw = %d;" % round(math.degrees(math.atan2(cy - start[1], cx - start[0]))),
           'cfg.crate = "%s";' % CFG["crate"], 'cfg.fx = "%s";' % CFG["fx"], 'cfg.fx_small = "%s";' % CFG["fx_small"],
           'cfg.boom_sound = "%s";' % CFG["boom_sound"], 'cfg.small_sound = "%s";' % CFG["small_sound"],
           'cfg.grenade_model = "%s";' % CFG["grenade_model"], 'cfg.pistol = "%s";' % pistol, 'cfg.level_weapons = "%s";' % " ".join(weapons),
           "cfg.compass_range = %d;" % compass_range(mp), 'cfg.heli_model = "%s";' % HELI[0], 'cfg.heli_type = "%s";' % HELI[1], "cfg.starts = [];"]
    cfg += ["cfg.starts[ %d ] = %s;" % (i, gv(p)) for i, p in enumerate(starts)]
    cfg += ["cfg.spawns = [];"] + ["cfg.spawns[ %d ] = %s;" % (i, gv(p)) for i, p in enumerate(sp_points)]
    cfg += ["cfg.armories = [];", "cfg.armory_yaw = [];"]
    for i, a in enumerate(armories):
        cfg += ["cfg.armories[ %d ] = %s;" % (i, gv(a)), "cfg.armory_yaw[ %d ] = %d;" % (i, round(math.degrees(math.atan2(start[1] - a[1], start[0] - a[0]))))]
    def yaw(e): return float(e.get("angles", "0 0 0").split()[1])
    cfg += ["cfg.station_base = [];", "cfg.station_yaw = [];", "cfg.station_laptop = [];", "cfg.station_laptop_angles = [];"]
    for i, (c, clips, laptop) in enumerate(stations):
        o, l = vec(c["origin"]), vec(laptop["origin"])
        cfg += ["cfg.station_base[ %d ] = %s;" % (i, gv(o)), "cfg.station_yaw[ %d ] = %g;" % (i, round(yaw(c), 2) + 0),
                "cfg.station_laptop[ %d ] = %s;" % (i, gv(tuple(l[k] - o[k] for k in range(3)))),
                "cfg.station_laptop_angles[ %d ] = ( %s );" % (i, ", ".join("%g" % (round(float(v), 2) + 0) for v in laptop.get("angles", "0 0 0").split()))]   # GSC reads no 1e-6
    cfg += ["cfg.shop = [];"]
    for r, row in enumerate(rows):
        cfg += ["cfg.shop[ %d ] = [];" % r] + ['cfg.shop[ %d ][ %d ] = "%s";' % (r, i, s) for i, s in enumerate(row)]
    gsc = os.path.join(ROOT, "survival", name, "maps", name + ".gsc")
    os.makedirs(os.path.dirname(gsc), exist_ok=True)
    open(gsc, "w", newline="\n").write(level_gsc(name, mp, cfg))
    if not os.path.exists(os.path.join(ROOT, "dump", "common", "vision", mp + ".vision")):
        assets.append(("rawfile", "vision/%s.vision" % mp))  # SP's common zone has most MP visions, not this one: from the MP zone
    if gsc_only: print("%s: level script only" % name); return
    link_zone(name, mp, "".join(ent_text(e) for e in out), nodes, links, list(dict.fromkeys(assets)), dest_zones, info)
    print("%s: %d nodes, %d ents, %d assets, start %s, %d spawns, %d armories" % (name, len(nodes), len(out), len(assets), gv(start), len(sp_points), len(armories)), flush=True)


if __name__ == "__main__":
    # python -B tools/port_mp_map.py all | <short name>...  (e.g. backlot for mp_backlot)
    # python -B tools/port_mp_map.py ui  builds only survival/zone/mod.ff (menu and loading screen pictures)
    write_menu_header()
    if sys.argv[1:] == ["all"] or "ui" in sys.argv[1:]: ui_zone()
    # --gsc: only the level scripts (survival/surv_<map>/maps), not the zones
    args = [a for a in sys.argv[1:] if a != "--gsc"]
    for m in (list(TIERS) if args == ["all"] else [a for a in args if a != "ui"]): build(m, "--gsc" in sys.argv)
