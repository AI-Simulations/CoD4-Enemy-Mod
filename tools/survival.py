"""Builds the Survival scripts: survival/<map>/maps/<map>.gsc for each map below (the map's own script, its main()
renamed campaign_main(), and a new main() that loads only what the level needs, then the Survival mode with the map's
data), and survival/common/maps/_introscreen.gsc / _autosave.gsc. Reads the game's fastfiles (read only) for the map
entities, dump/ for the scripts, tools/survival_weapons.txt for each level's weapons (the test DLL's "test_weapons").
The mode itself is survival/common/maps/_cod4mod_survival*.gsc (written by hand). Usage: survival.py [map ...]"""
import math, os, re, sys, zlib
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ZONE = r"E:\Call of Duty 4 Modern Warfare\zone\english"

# map: (tier, title, arena centre). The centre is the busiest part of the mission (most path nodes and enemy spawners
# around it); the player starts at the open path node nearest to it.
MAPS = {
    "village_defend": (1, "Heat", (216, 384, 344)),
    "village_assault": (1, "Safehouse", (-956, 688, 515)),
    "ambush": (1, "The Sins of the Father", (-4770, -5964, -103)),
    "hunted": (2, "Hunted", (6753, 6648, 61)),
    "bog_b": (2, "War Pig", (4217, -1708, 75)),
    "launchfacility_a": (2, "All In", (-8345, -15372, -975)),
    "bog_a": (3, "The Bog", (8421, 552, 87)),
    "icbm": (3, "Ultimatum", (1220, -10908, -29)),
    "sniperescape": (4, "One Shot, One Kill", (-3700, -1721, 60)),
    "blackout": (4, "Blackout", (-4343, -823, 148)),
}
PLAY_RADIUS = 3600   # spawn points come from this far around the arena centre
CRATES = ["com_plasticcase_beige_big", "com_plasticcase_green_big", "ch_crate48x64", "ch_crate32x48", "me_woodcrateclosed", "ch_crate24x36", "com_cardboardbox01"]
FX = ["explosions/artilleryexp_dirt_brown", "explosions/artilleryexp_dirt_brown_low", "explosions/large_vehicle_explosion", "explosions/small_vehicle_explosion", "explosions/helicopter_explosion"]
FX_SMALL = ["explosions/grenadeexp_mud_1", "explosions/grenadeexp_dirt", "explosions/grenadeexp_concrete_1", "explosions/small_vehicle_explosion", "explosions/small_vehicle_explosion_nofire"]
SOUNDS = ["clusterbomb_explode_default", "artillery_explosion", "rocket_explode_default"]
SOUNDS_SMALL = ["rocket_explode_dirt", "rocket_explode_default", "clusterbomb_explode_default"]
NADES = ["projectile_m67fraggrenade", "projectile_m203grenade", "projectile_rpg7"]  # in the level's own fastfile

# weapon: (class, name)
GUNS = {
    "beretta": ("pistol", "M9"), "colt45": ("pistol", "M1911 .45"), "usp": ("pistol", "USP .45"),
    "deserteagle": ("pistol", "Desert Eagle"),
    "mp5": ("smg", "MP5"), "uzi": ("smg", "Mini-Uzi"),
    "skorpion": ("smg", "Skorpion"), "ak74u": ("smg", "AK-74u"), "p90": ("smg", "P90"),
    "winchester1200": ("shotgun", "W1200"), "m1014": ("shotgun", "M1014"),
    "ak47": ("ar", "AK-47"), "g36c": ("ar", "G36C"), "g3": ("ar", "G3"), "m4_grunt": ("ar", "M4 Carbine"),
    "m16_basic": ("ar", "M16A4"),
    "dragunov": ("sniper", "Dragunov"), "m40a3": ("sniper", "M40A3"), "remington700": ("sniper", "R700"), "barrett": ("sniper", "Barrett .50cal"),
    "m14_scoped": ("sniper", "M14 Scoped"), "m14_scoped_woodland": ("sniper", "M14 Scoped"),
    "saw": ("lmg", "M249 SAW"), "rpd": ("lmg", "RPD"), "m60e4": ("lmg", "M60E4"),
}
CLASS_ORDER = ["pistol", "smg", "shotgun", "ar", "sniper", "lmg"]
CLASS_TITLE = {"pistol": "Pistols", "smg": "SMGs", "shotgun": "Shotguns", "ar": "Assault Rifles", "sniper": "Sniper Rifles", "lmg": "LMGs"}
# MW3's weapon upgrades as CoD4's weapon variants (one attachment per gun, as CoD4 allows): the base gun's SP variant where the
# SP zones have it, else CoD4 multiplayer's (common_mp.ff). Prices and ranks: MW3 survival_armories.csv (MW3 sells no silencer).
ATTACHMENTS = [("reflex", "Red Dot Sight", 750, 6), ("silencer", "Silencer", 1000, 10), ("grip", "Grip", 1250, 18), ("gl", "Grenade Launcher", 1500, 27),
               ("acog", "ACOG Scope", 1250, 29)]
MP_STEM = {"beretta": "beretta", "colt45": "colt45", "usp": "usp", "mp5": "mp5", "uzi": "uzi", "skorpion": "skorpion", "ak74u": "ak74u", "p90": "p90",
           "winchester1200": "winchester1200", "m1014": "m1014", "ak47": "ak47", "g36c": "g36c", "g3": "g3", "m4_grunt": "m4", "m16_basic": "m16",
           "dragunov": "dragunov", "remington700": "remington700", "m40a3": "m40a3", "barrett": "barrett", "saw": "saw", "rpd": "rpd", "m60e4": "m60e4"}
SP_VARIANT = {("usp", "silencer"): "usp_silencer", ("mp5", "silencer"): "mp5_silencer", ("uzi", "silencer"): "uzi_sd", ("p90", "silencer"): "p90_silencer",
              ("m4_grunt", "silencer"): "m4_silencer", ("m4_grunt", "gl"): "m4_grenadier", ("ak47", "gl"): "ak47_grenadier", ("m16_basic", "gl"): "m16_grenadier",
              ("g36c", "gl"): "g36c_grenadier"}


def attachment_weapon(base, att, weapons):
    """The weapon that is <base> with <att>, if this level has it."""
    sp = SP_VARIANT.get((base, att))
    if sp and sp in weapons: return sp
    mp = "%s_%s_mp" % (MP_STEM.get(base, ""), att)
    return mp if mp in weapons else None
CLASS_PRICE = {"pistol": 250, "smg": 2000, "shotgun": 2000, "ar": 3000, "sniper": 2000, "lmg": 7000}   # MW3 survival_armories.csv
CLASS_RANK = {"pistol": 0, "smg": 1, "shotgun": 2, "ar": 3, "sniper": 5, "lmg": 8}                   # first of the class; +3 each next one

def zone(m): return zlib.decompressobj().decompress(open(os.path.join(ZONE, m + ".ff"), "rb").read()[12:])
def entities(z):
    i = z.find(b'"classname" "worldspawn"')
    text = z[z.rfind(b"{", 0, i):z.find(b"\0", i)].decode("latin1")
    return [dict(re.findall(r'"([^"]*)" "([^"]*)"', b)) for b in re.findall(r"\{([^{}]*)\}", text)]
def vec(s): return tuple(float(x) for x in s.split())
def has(z, name): return re.search(rb"[\x00\xff]" + re.escape(name.lower().encode()) + rb"\x00", z, re.I) is not None
def gv(p): return "( %g, %g, %g )" % tuple(round(x) for x in p)

def load(zone_name, name): return open(os.path.join(ROOT, "dump", zone_name, "maps", name), encoding="latin1").read().replace("\r", "")
def save(folder, name, text):
    path = os.path.join(ROOT, "survival", folder, "maps", name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w", encoding="latin1", newline="\n").write(text)
def body(text, name):
    m = re.search(r"^%s\s*\([^\n]*\)[^\n{]*\n?\s*\{" % re.escape(name), text, re.M)
    if not m: raise SystemExit("no function " + name)
    depth, i = 1, m.end()
    while depth: depth += {"{": 1, "}": -1}.get(text[i], 0); i += 1
    return m.start(), m.end(), i - 1
def sub(text, name, pattern, new):
    _, a, b = body(text, name)
    out, n = re.subn(pattern, lambda m: new, text[a:b])
    if not n: raise SystemExit("%s: no %s" % (name, pattern))
    return text[:a] + out + text[b:]

# What of the mission's main() a Survival level keeps: vehicles, effects, art, animations, ambience, the minimap.
KEEP = [r"maps\\_(?!load::main|mortar|breach|stealth|radiation|hud::|interactive|drone)\w+::(main|init)\(.*\);",
        r"(maps\\_vehicle::)?build_aianims\(.*\);", r"maps\\_load::set_player_viewhand_model\(.*\);", r"maps\\(createart|createfx)\\\w+::main\(\);",
        r"maps\\%s_(fx|anim)::\w+\(\);", r"maps\\_compass::setupMiniMap\(.*\);", r"animscripts\\dog_init::initDogAnimations\(\);",
        r"level\.weaponClipModels(\[\s*\d+\s*\])?\s*=.*;", r"precache\w+\(.*\);", r"setsaveddvar\(\s*\"(?!compassObjective|turretScope)\w+\"\s*,\s*(\"[^\"]*\"|[\d.\-]+)\s*\);", r"setExpFog\s*\(.*\);",
        r"level\.fogvalue\[.*;", r"level\.\w+\s*=\s*(true|false|-?[\d.]+|\"[^\"]*\")\s*;", r"createthreatbiasgroup\(.*\);", r"(initPrecache|precacheLevelStuff)\(\);"]
AMB = r"maps\\%s_amb::main\(\);"

def survival_main(m, src):
    start, a, b = body(src, "main")
    lines = [l.strip() for l in src[a:b].split("\n")]
    keep, pre, post, after = [k.replace("%s", m) for k in KEEP], [], [], False
    for line in lines:
        l = re.sub(r"^(level\s+)?thread\s+", "", line)
        if re.match(r"maps\\_load::main\(", l): after = True; continue
        if re.match(AMB % m, l): post.append("level thread " + l); continue
        if any(re.match(k, l, re.I) for k in keep):
            (post if after else pre).append(line)
    return pre, post

def pick_starts(center, nodes):
    # the best-connected nodes near the arena centre; the game takes the first one under open sky
    def best(lo, hi): return [n for s, n in sorted(((sum(1 for o in nodes if math.dist(o, n) < 400) - math.dist(n, center) / 100, n) for n in nodes if lo < math.dist(n, center) <= hi), reverse=True)]
    return spread(best(-1, 900) + best(900, 1500), 150, 24)   # the arena's own first, then the ring around it

def spread(points, gap, most, near=None):
    out = []
    for p in sorted(points, key=lambda p: math.dist(p, near) if near else 0):
        if all(math.dist(p, o) >= gap for o in out): out.append(p)
        if len(out) >= most: break
    return out

def level_weapons(m):
    for line in open(os.path.join(ROOT, "tools", "survival_weapons.txt")):
        w = line.split()
        if w and w[0] == m: return w[1:]
    raise SystemExit("no weapons for %s in tools/survival_weapons.txt: run test_weapons there" % m)

def shop(m, weapons, ents):
    rows = [[], [], []]
    per = {c: [] for c in CLASS_ORDER}
    for w in GUNS: # in the order of GUNS: the plain gun of a kind first
        if w in weapons and not any(GUNS[w][1] == GUNS[o][1] for o in per[GUNS[w][0]]): per[GUNS[w][0]].append(w)
    for c in CLASS_ORDER:
        for i, w in enumerate(per[c]):
            rows[0].append("weapon|%s|%s|%d|%d|%s" % (w, GUNS[w][1], CLASS_PRICE[c], min(49, CLASS_RANK[c] + 3 * i), CLASS_TITLE[c]))
    for c in CLASS_ORDER:   # the upgrades: "attach|<variant>|<attachment>|cost|rank|<base>"
        for w in per[c]:
            for att, label, cost, rank in ATTACHMENTS:
                v = attachment_weapon(w, att, weapons)
                if v: rows[0].append("attach|%s|%s|%d|%d|%s" % (v, label, cost, rank, w))
    rows[1].append("ammo|ammo|Ammo refill|750|0")
    if "fraggrenade" in weapons: rows[1].append("grenade|fraggrenade|Frag grenades|750|0")
    if "flash_grenade" in weapons: rows[1].append("grenade|flash_grenade|Flashbangs|1000|0")
    if "smoke_grenade_american" in weapons: rows[1].append("grenade|smoke_grenade_american|Smoke grenades|500|0")
    if "claymore" in weapons: rows[1].append("claymore|claymore|Claymores|1000|1")
    if "c4" in weapons: rows[1].append("c4|c4|C4|1500|2")
    rpg = "rpg_player" if "rpg_player" in weapons else "rpg" if "rpg" in weapons else None
    if rpg: rows[1].append("weapon|%s|RPG-7|2000|4" % rpg)
    if "javelin" in weapons: rows[1].append("weapon|javelin|Javelin|4000|12")
    rows[1].append("armor|armor|Body armor|2000|9")
    rows[1].append("revive|revive|Self-revive|4000|11")   # MW3 laststand: 4000, rank 12, one at a time
    rows[2].append("airstrike|airstrike|Airstrike|2500|0")
    if any(re.match(r"actor_ally_(?!hero|pilot|vip).*_(ar|smg|lmg)_", d.get("classname", ""), re.I) for d in ents):
        rows[2].append("squad|squad|Friendly squad|3000|13")
    pistol = next((w for w in ["beretta", "colt45", "usp", "deserteagle", "usp_silencer"] if w in weapons), per["pistol"][0] if per["pistol"] else "beretta")
    return rows, pistol

HELIS = ["mi28", "hind", "mi17"]   # enemy helicopters, the gunship first; cobra and blackhawk are American

def heli_vehicle(lines, ents):
    # a helicopter the level script sets up (maps\_<type>::main( model )) and the map places, as (model, vehicletype)
    for kind in HELIS:
        for l in lines:
            m = re.match(r'maps\\_%s::main\(\s*"([^"]+)"' % kind, l.strip())
            if m and any(d.get("vehicletype") == kind for d in ents): return m.group(1), kind
    return None

def build(m):
    tier, title, center = MAPS[m]
    z = zone(m)
    ents = entities(z)
    nodes = [vec(d["origin"]) for d in ents if re.match(r"node_(pathnode|cover|concealment)", d.get("classname", "")) and "origin" in d and "targetname" not in d]
    axis = [vec(d["origin"]) for d in ents if d.get("classname", "").startswith("actor_enemy") and "origin" in d]
    starts = pick_starts(center, nodes)
    start = starts[0]
    # spawn points: path nodes near the mission's own enemy spawners, then any node, 900+ from the start, spread out
    near_spawners = [n for n in nodes if math.dist(n, center) < PLAY_RADIUS and math.dist(n, start) > 900 and any(math.dist(n, a) < 500 for a in axis)]
    spawns = spread(near_spawners, 300, 70)
    others = [n for n in nodes if math.dist(n, center) < PLAY_RADIUS and math.dist(n, start) > 900]
    spawns += [p for p in spread(others, 450, 140) if all(math.dist(p, s) >= 300 for s in spawns)][:120 - len(spawns)]
    # armories: near the start, 700+ apart, on open ground
    open_nodes = [n for n in nodes if re.match(r"", "") and math.dist(n, start) > 300 and math.dist(n, start) < 1600 and abs(n[2] - start[2]) < 200 and sum(1 for o in nodes if math.dist(o, n) < 300) >= 4]
    armories = spread(open_nodes, 700, 3, start)
    if len(armories) < 3: raise SystemExit("%s: %d armory spots" % (m, len(armories)))
    far = [s for s in spawns]
    look = (sum(p[0] for p in far) / len(far) - start[0], sum(p[1] for p in far) / len(far) - start[1])
    yaw = math.degrees(math.atan2(look[1], look[0]))
    weapons = level_weapons(m)
    rows, pistol = shop(m, weapons, ents)
    crate = next((c for c in CRATES if has(z, c)), "com_plasticcase_beige_big")
    fx = next((f for f in FX if has(z, f)), None)
    fx_small = next((f for f in FX_SMALL if has(z, f)), fx)
    sound = next((s for s in SOUNDS if has(z, s)), None)
    sound_small = next((s for s in SOUNDS_SMALL if has(z, s)), sound)
    if not (fx and sound and has(z, crate)): raise SystemExit("%s: no fx, sound or crate model in the fastfile" % m)
    nade = next((n for n in NADES if has(z, n)), crate)
    if not has(z, nade): raise SystemExit(m + ": no grenade model")

    src = load(m, m + ".gsc")
    pre, post = survival_main(m, src)
    night = any("_nightvision::main" in l for l in pre + post)
    s0, a, b = body(src, "main")
    text = src[:s0] + "campaign_main" + src[s0 + 4:]
    cfg = ["cfg = spawnstruct();", "cfg.tier = %d;" % tier, 'cfg.title = "%s";' % title, "cfg.start = %s;" % gv(start), "cfg.yaw = %d;" % round(yaw),
           'cfg.crate = "%s";' % crate, 'cfg.fx = "%s";' % fx, 'cfg.fx_small = "%s";' % fx_small, 'cfg.boom_sound = "%s";' % sound, 'cfg.small_sound = "%s";' % sound_small, 'cfg.grenade_model = "%s";' % nade,
           'cfg.pistol = "%s";' % pistol, 'cfg.level_weapons = "%s";' % " ".join(weapons)]
    if night: cfg.append("cfg.night = true;")
    cfg.append("cfg.starts = [];")
    cfg += ["cfg.starts[ %d ] = %s;" % (i, gv(p)) for i, p in enumerate(starts)]
    heli = heli_vehicle(pre + post, ents)
    if heli: cfg += ['cfg.heli_model = "%s";' % heli[0], 'cfg.heli_type = "%s";' % heli[1]]
    cfg.append("cfg.spawns = [];")
    cfg += ["cfg.spawns[ %d ] = %s;" % (i, gv(p)) for i, p in enumerate(spawns)]
    cfg.append("cfg.armories = [];")
    cfg.append("cfg.armory_yaw = [];")
    for i, p in enumerate(armories):
        cfg.append("cfg.armories[ %d ] = %s;" % (i, gv(p)))
        cfg.append("cfg.armory_yaw[ %d ] = %d;" % (i, round(math.degrees(math.atan2(start[1] - p[1], start[0] - p[0]))) + 90))
    cfg.append("cfg.shop = [];")
    for i, r in enumerate(rows):
        cfg.append("cfg.shop[ %d ] = [];" % i)
        cfg += ['cfg.shop[ %d ][ %d ] = "%s";' % (i, j, row) for j, row in enumerate(r)]
    cfg.append("return cfg;")
    text += "\n// ---- Survival (tools/survival.py): only what the level needs to run, then maps\\_cod4mod_survival ----\nmain()\n{\n\t"
    text += "\n\t".join(pre + ["cfg = cod4mod_survival_config();", "maps\\_cod4mod_survival::preload( cfg );", "maps\\_load::main();"] + post + ["level thread maps\\_cod4mod_survival::start();"])
    text += "\n}\n\ncod4mod_survival_config()\n{\n\t" + "\n\t".join(cfg) + "\n}\n"
    save(m, m + ".gsc", text)
    print("%s: heli %s, %d start candidates" % (m, heli, len(starts)))
    print("%s: tier %d, start %s, %d spawn points, armories %s, %d/%d/%d items, pistol %s, crate %s, fx %s, night %s, kept %d+%d lines"
          % (m, tier, gv(start), len(spawns), [gv(p) for p in armories], len(rows[0]), len(rows[1]), len(rows[2]), pistol, crate, fx, night, len(pre), len(post)))

def common():
    t = load("common", "_introscreen.gsc")
    t = sub(t, "main", r"switch \( level\.script \)", "maps\\_cod4mod_survival::intro();\n\treturn;\n\tswitch ( level.script )")
    save("common", "_introscreen.gsc", t)
    a = load("common", "_autosave.gsc")
    for name in ("beginningOfLevelSave", "try_to_autosave_now", "tryAutoSave"):
        _, s, _ = body(a, name)
        a = a[:s] + "\n\tif ( isdefined( level.script ) )\n\t\treturn false;" + a[s:]
    save("common", "_autosave.gsc", a)

if __name__ == "__main__":
    common()
    for m in sys.argv[1:] or MAPS: build(m)
