"""Builds the enemy-mode scripts: the game's own scripts (unpack.py's dump) with level.player replaced by the
AI hero, plus src/gsc/_cod4mod_enemy.gsc. Output: enemy/<map>/maps/*.gsc. Every edit must match, or this stops."""
import os, re
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
E = r"maps\_cod4mod_enemy::"

def load(zone, name): return open(os.path.join(ROOT, "dump", zone, "maps", name), encoding="latin1").read().replace("\r", "")
def save(level, name, text):
    path = os.path.join(ROOT, "enemy", level, "maps", name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w", encoding="latin1", newline="\n").write(text)

def body(text, name):
    m = re.search(r"^%s\s*\([^\n]*\)[^\n{]*\n?\s*\{" % re.escape(name), text, re.M)
    if not m: raise SystemExit("no function " + name)
    depth, i = 1, m.end()
    while depth: depth += {"{": 1, "}": -1}.get(text[i], 0); i += 1
    return m.end(), i - 1
def hero(text, keep):
    """level.player becomes level.hero, except in the functions named."""
    for k in keep:
        a, b = body(text, k)
        text = text[:a] + text[a:b].replace("level.player", "level.PLAYER") + text[b:]
    return re.sub(r"\blevel\.player\b", "level.hero", text).replace("level.PLAYER", "level.player")
def replace(text, name, new):
    a, b = body(text, name)
    return text[:a] + "\n\t" + new + "\n" + text[b:]
def first(text, name, new):
    a, _ = body(text, name)
    return text[:a] + "\n\t" + new + text[a:]
def sub(text, name, pattern, new):
    a, b = body(text, name)
    out, n = re.subn(pattern, lambda m: new, text[a:b])
    if not n: raise SystemExit("%s: no %s" % (name, pattern))
    return text[:a] + out + text[b:]

def scoutsniper():
    s = hero(load("scoutsniper", "scoutsniper.gsc"), ["intro_main", "giveweapons"])
    s = sub(s, "intro_main", r"level\.player disableweapons\(\);", "")
    s = sub(s, "intro_main", r"delaythread\([^;]*set_blur[^;]*;", "")
    s = sub(s, "intro_main", r"reference thread anim_first_frame_solo\([^;]*;", "")
    s = sub(s, "intro_main", r"randomfloatrange\( 3, 7 \)", "1.5")
    s = sub(s, "intro_runup", r"ref thread anim_single_solo\([^;]*;", "")
    s = sub(s, "intro_runup", r"wait length - \.2;", "wait 1;")
    s = sub(s, "intro_runup", r'getent\( "price_intro_path", "targetname" \);', 'self ' + E + 'join_path( getent( "price_intro_path", "targetname" ) );')
    s = sub(s, "intro_main", r"wait 13\.5;", "wait 3;")
    # These keep the original player from running ahead; the soldiers come the other way.
    s = replace(s, "intro_handle_leave_area_clip", 'clip = getent( "intro_leave_area_clip", "targetname" );\n\tclip geo_off();')
    s = replace(s, "intro_handle_last_patrol_clip", 'clip = getent( "intro_last_patrol_clip", "targetname" );\n\tclip connectpaths();\n\tclip geo_off();')
    s = sub(s, "church_lookout_death", r"corpse delete\(\);", "if ( isdefined( corpse ) )\n\t\tcorpse delete();")
    s = replace(s, "giveweapons", "")
    s = replace(s, "church_sneakup_dialogue_help", "")
    s = replace(s, "objective_main", "")
    s = replace(s, "level_complete", 'flag_wait( "level_complete" );\n\t' + E + "hero_escaped();")
    s = replace(s, "field_handle_price_spotted", "")
    s = replace(s, "field_endmission", "")
    s = replace(s, "initPlayer", "")
    s = sub(s, "start_common", r"initPlayer\(\);", E + 'init( getent( "price", "script_noteworthy" ) );')
    s = sub(s, "initLevel", r"thread player_grenade_check\(\);", "")
    s = sub(s, "initLevel", r"hint_setup\(\);", "")
    s = sub(s, "dogs_eater_death", r"level\.price stop_magic_bullet_shield\(\);", "")
    # What the player is asked to shoot.
    s = first(s, "intro_sneakup_patrollers_kill_dialogue", E + 'order( "patrollers", "script_noteworthy", 1, 5 );')
    s = first(s, "church_sneakup_dialogue_nag", E + 'order( "church_lookout", "script_noteworthy", 0, 5 );')
    s = first(s, "church_sneakup_dialogue_nag2", 'level.hero thread church_order_patroller();')
    s = sub(s, "pond_betterview", r'level function_stack\(\s*::radio_dialogue, "scoutsniper_mcm_yourcall2" \);', 'level function_stack( ::radio_dialogue, "scoutsniper_mcm_yourcall2" );\n\t' + E + 'order( "pond_patrol", "script_noteworthy", 1, 6 );')
    s = sub(s, "dash_sniper", r'level function_stack\(\s*::radio_dialogue, "scoutsniper_mcm_giveaway" \);', 'level function_stack( ::radio_dialogue, "scoutsniper_mcm_giveaway" );\n\t' + E + 'order( "dash_sniper", "order_name", 0, 4 );')
    s = sub(s, "dash_crawl", r"self thread crawl_path\( node \);", "self thread crawl_path( node );\n\t" + E + "crawl( node );")
    s = first(s, "dash_last", 'flag_set( "dash_hero_up" );')
    s = sub(s, "main", r'flag_init\( "initial_setup_done" \);', 'flag_init( "initial_setup_done" );\n\tflag_init( "dash_hero_up" );')
    s += '''
church_order_patroller()
{
	self endon( "death" );
	flag_wait( "church_lookout_dead" );
	maps\\_cod4mod_enemy::order( "church_smoker", "script_noteworthy", 0, 4 );
}
'''
    s = sub(s, "graveyard_hind_spot_enemy", r"level\.hero getVelocity\(\)", "level.hero " + E + "velocity()")
    # What only the player heard or felt: MacMillan's radio, the music, the memories, the radiation, the intro.
    s = sub(s, "center_main", r'level\.hero playsound\( "playground_memory" \);', "")
    s = s.replace("thread maps\\_radiation::main();", 'flag_init( "_radiation_poisoning" );\n\tlevel.radiation_ratepercent = 0;')
    if "_radiation::main" in s: raise SystemExit("radiation")
    save("scoutsniper", "scoutsniper.gsc", s)
    u = load("common", "_utility.gsc")
    u = replace(u, "radio_dialogue", "wait 2.2;")
    save("scoutsniper", "_utility.gsc", u)
    n = load("common", "_introscreen.gsc")
    n = replace(n, "scoutsniper_intro", E + "intro();")
    save("scoutsniper", "_introscreen.gsc", n)

    c = hero(load("scoutsniper", "scoutsniper_code.gsc"), ["graveyard_church_breakable", "fake_radiation", "player_grenade_check", "player_grenade_check2", "player_prone_DOF", "setDefaultdepthoffield", "setPronedepthoffield", "graveyard_hind_stinger_flares_fire_burst", "player_noprone_water", "keyHint", "pronehint", "printhint2"])
    # Other ways round, and hiding from the player's soldier.
    c = sub(c, "follow_path", r"self \[\[ gotofunc \]\]\( node \);", "self.on_path = true;\n\t\tself " + E + "detour( node );\n\t\tself [[ gotofunc ]]( node );")
    c = sub(c, "follow_path", r'self notify\( "path_end_reached" \);', 'self.on_path = undefined;\n\tself notify( "path_end_reached" );')
    c = replace(c, "teleport_player", '''if ( !isdefined( name ) )
		name = level.start_point;
	nodes = getentarray( "start_point", "targetname" );
	for ( i = 0; i < nodes.size; i++ )
	{
		if ( nodes[ i ].script_noteworthy != name )
			continue;
		level.hero_spot = nodes[ i ].origin;
		level.hero_angles = nodes[ i ].angles;
		return;
	}''')
    c = sub(c, "teleport_actor", r"level\.hero setorigin\([^;]*;", "")
    c = sub(c, "vehicle_get_target", r"eTarget = maps[^;]*;", "eTarget = undefined;\n\tif ( isalive( level.hero ) && distance( level.hero.origin, self.origin ) < level.bmpCannonRange )\n\t\teTarget = level.hero;")
    c = replace(c, "dash_sniper_player_weapon_check", "return false;")
    c = replace(c, "dash_handle_price_stop_bullet_shield", "")
    c = sub(c, "field_waittill_player_passed_guards", r"vec2 = vectornormalize", "if ( isdefined( ai[ i ].is_proxy ) )\n\t\t\t\tcontinue;\n\t\t\tvec2 = vectornormalize")
    c = replace(c, "music_loop_proc", "")
    c = replace(c, "music_play", 'level notify( "music_loop" );')
    c = replace(c, "fake_radiation", "")
    c = replace(c, "try_save", "")
    c = replace(c, "price_death", "")
    c = replace(c, "price_left_behind", "")
    c = sub(c, "pond_inposition_takeshot", r'self ent_flag_set\( "pond_in_position" \);', 'self ent_flag_set( "pond_in_position" );\n\t' + E + 'order( "pond_throwers", "script_noteworthy", 1, 3 );')
    c = first(c, "dash_sniper_death", 'self.order_name = "dash_sniper";')
    c = sub(c, "dash_sniper_death", r"self dodamage\( self\.health \+ 100, other\.origin \);", "self dodamage( self.health + 100, self.origin );")
    save("scoutsniper", "scoutsniper_code.gsc", c)

    l = hero(load("common", "_stealth_logic.gsc"), ["friendly_getstance_player"])
    l = sub(l, "friendly_logic", r"self\.maxVisibleDist = self friendly_compute_score\(\);", "self.maxVisibleDist = self friendly_compute_score();\n\t\tif ( self == level.hero )\n\t\t\tself.maxVisibleDist = self.maxVisibleDist * 0.4;")
    save("scoutsniper", "_stealth_logic.gsc", l)
    b = hero(load("common", "_stealth_behavior.gsc"), [])
    b, n = re.subn(r'getaiarray\( "allies" \)', "make_array( level.price )", b)
    if n < 3: raise SystemExit("stealth_behavior: allies")
    b = sub(b, "friendly_stance_handler_check_mightbeseen", r"return stances;", "if ( isdefined( self.watched ) )\n\t{\n\t\tstances[ self._stealth.logic.stance ] = 1;\n\t\tstances[ self._stealth.behavior.stance_up ] = 1;\n\t}\n\treturn stances;")
    save("scoutsniper", "_stealth_behavior.gsc", b)
    a = load("common", "_autosave.gsc")
    for name in ("beginningOfLevelSave", "try_to_autosave_now", "tryAutoSave"):
        a = first(a, name, "if ( isdefined( level.script ) )\n\t\treturn false;")
    save("scoutsniper", "_autosave.gsc", a)
    save("scoutsniper", "_cod4mod_enemy.gsc", open(os.path.join(ROOT, "src", "gsc", "_cod4mod_enemy.gsc")).read())
scoutsniper()

if os.environ.get("VIDEO"): # for a recording: the soldier plays himself (src/record.cpp); not for the installed game
    e = open(os.path.join(ROOT, "enemy", "scoutsniper", "maps", "_cod4mod_enemy.gsc"), encoding="latin1").read()
    e = e.replace("thread test_log();", "thread test_log();\n\tthread video_bot();", 1) + open(os.path.join(ROOT, "src", "gsc", "video_bot.gsc")).read()
    save("scoutsniper", "_cod4mod_enemy.gsc", e)

# ---- The other missions: src/gsc/missions.gsc replaces the sniper team with a hero that goes from objective to objective.
MISSIONS = { # map: (start point, title)
    "cargoship": ("hallways", "Bering Strait. The crew. Intruders have boarded the ship."),
    "blackout": ("", "Northern Azerbaijan. Al-Asad's allies. An informant's rescuers are on their way."),
    "armada": ("landed", "Al-Asad's men. The Americans have landed."),
    "bog_a": ("", "Al-Asad's men. A tank is stuck in the bog. Nobody reaches it."),
    "hunted": ("path", "Western Russia. The crew of the crashed helicopter is on the run."),
    "bog_b": ("", "Al-Asad's men. The tank is moving. Stop its escort."),
    "village_assault": ("", "Northern Azerbaijan. They have come for Al-Asad."),
    "sniperescape": ("run", "Pripyat. The snipers are fleeing the hotel."),
    "village_defend": ("", "Northern Azerbaijan. Take the village back."),
    "ambush": ("", "Southern Russia. The checkpoint is under attack."),
    "icbm": ("", "Altay Mountains. Paratroopers around the launch site."),
    "launchfacility_a": ("", "Altay Mountains. Keep them out of the launch facility."),
    "launchfacility_b": ("", "Altay Mountains. They are inside the launch facility."),
    "airplane": ("", "Flight 15. Intruders in the cabin."),
}
NONE = """playerlinkto playerlinktodelta playerlinktoabsolute playerlinktoblend freezecontrols disableweapons enableweapons giveweapon givemaxammo
givestartammo takeweapon takeallweapons switchtoweapon switchtooffhand setoffhandsecondaryclass setactionslot setweaponammoclip setweaponammostock
hasweapon attackbuttonpressed adsbuttonpressed meleebuttonpressed fragbuttonpressed usebuttonpressed secondaryoffhandbuttonpressed buttonpressed
setstance allowstand allowcrouch allowprone allowads allowjump allowlean allowsprint setvelocity isfiring isthrowinggrenade isreloading isswitchingweapon
ismeleeing shellshock stopshellshock viewkick setviewmodel setviewkickscale enableinvulnerability disableinvulnerability enablehealthshield
playlocalsound stoplocalsound openmenu closemenu openpopupmenu setmovespeedscale setclientdvar setdepthoffield setdofall playrumbleonentity
stoprumble playersetgroundreferenceent setnormalhealth beginlocationselection setautopickup anyammoforweaponmodes setblurforplayer
playrumblelooponentity stopallrumbles viewmodel lerpviewangleclamp setexpfog isonladder worldpointinreticle_circle isads
setrocketdamage finishplayerdamage weaponlockstart weaponlockfinalize weaponlockfree weaponlocktargettooclose weaponlocknoclearance
setspreadoverride resetspreadoverride setfriendlychain nightvisionforceoff notifyoncommand islookingat hideviewmodel showviewmodel
enableturretdismount disableturretdismount forceviewmodelanimation dontinterpolate setreverb playersetexpfog setoffhandprimaryclass allowspectateteam cloneplayer dropitem playertakedamage""".split()
ZERO = "getcurrentweaponclipammo getfractionmaxammo playerads getammocount getweaponammoclip getweaponammostock".split()
CALLS = {n: "p_none" for n in NONE}
CALLS.update({n: "p_zero" for n in ZERO})
CALLS.update(getplayerangles="p_angles", getstance="p_stance", getcurrentweapon="p_weapon", getcurrentoffhand="p_weapon", getcurrentprimaryweapon="p_weapon",
    getweaponslist="p_weapons", getweaponslistprimaries="p_weapons", setorigin="p_setorigin", setplayerangles="p_setangles", getvelocity="velocity", getplayerviewheight="p_height")
OBJECTIVES = dict(objective_add="o_add", objective_position="o_position", objective_additionalposition="o_additional", objective_state="o_none",
    objective_current="o_none", objective_additionalcurrent="o_none", objective_string="o_none", objective_string_nomessage="o_none", objective_icon="o_none",
    objective_ring="o_none", objective_delete="o_none")

def as_hero(text):
    text = re.sub(r"\blevel\.player\b(?!\s*=[^=])", "level.hero", text)
    text = re.sub(r"(?i)\blevel\.hero\.MoveSpeedScale\b", "level.hero_movescale", text) # not a field an actor keeps
    text = re.sub(r"level\.hero\.(angles|origin)\s*=([^=][^;]*);", lambda m: "level.hero " + E + {"angles": "p_setangles(", "origin": "p_setorigin("}[m[1]] + m[2] + ");", text)
    text = re.sub(r"level\.hero\s+(thread\s+)?(maps\\_stealth_logic::)?stealth_ai(_logic)?\([^;]*;", lambda m: "level thread " + E + "stealth_player();", text)
    text = re.sub(r"(?i)(?<=[\w\])])(\s+)(%s)(\s*\()" % "|".join(sorted(CALLS, key=len, reverse=True)),
        lambda m: " " + E + CALLS[m[2].lower()] + m[3], text)
    text = re.sub(r"(?i)(?<![\w:\\])(%s)(\s*\()" % "|".join(sorted(OBJECTIVES, key=len, reverse=True)), lambda m: E + OBJECTIVES[m[1].lower()] + m[2], text)
    return text
def optional(text, name, new):
    return replace(text, name, new) if re.search(r"^%s\s*\(" % name, text, re.M) else text
def drop(text, name):
    a, b = body(text, name)
    start = text.rindex("\n" + name, 0, a)
    return text[:start] + text[b + 1:]

def mission(level, start, title):
    folder = os.path.join(ROOT, "dump", level, "maps")
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".gsc") or re.search(r"_(anim|fx|amb)\.gsc$", name): continue
        t = as_hero(load(level, name))
        t = t.replace('missionsuccess(', E + 'p_none(')
        if start: t = re.sub(r'(?i)getdvar\(\s*"start"\s*\)', '"%s"' % start, t)
        if name == level + ".gsc": t = first(t, "main", "level.hero = level.player;")
        if name == "mo_fastrope.gsc": t = t.replace("if(spawn_failed(guy))", "if ( isdefined( level.spawning_hero ) || spawn_failed( guy ) )")
        save(level, name, t)
    for name in ("_utility", "_load", "_colors", "_spawner", "_vehicle", "_anim", "_autosave", "_introscreen", "_endmission", "_quotes", "_loadout"):
        path = os.path.join(ROOT, "dump", "common", "maps", name + ".gsc")
        t = open(path, encoding="latin1").read().replace("\r", "")
        if name == "_autosave":
            for f in ("beginningOfLevelSave", "try_to_autosave_now", "tryAutoSave"): t = first(t, f, "if ( isdefined( level.script ) )\n\t\treturn false;")
        elif name == "_introscreen":
            t = sub(t, "main", r"switch \( level\.script \)", E + 'title( "%s" );\n\treturn;\n\tswitch ( level.script )' % title)
        elif name == "_endmission": t = replace(t, "_nextmission", E + "mission_over();")
        elif name in ("_quotes", "_loadout"): continue
        else: t = as_hero(t)
        if name == "_utility":
            t = optional(t, "radio_dialogue", "wait 2;")
            t = optional(t, "radio_dialogue_queue", "wait 2;")
            t = optional(t, "missionFailedWrapper", E + "mission_failed();")
            t = optional(t, "missionfailedwrapper", E + "mission_failed();")
            t = optional(t, "musicPlayWrapper", "")
        if name == "_load":
            t = re.sub(r'(level\.player = getent\( "player", "classname" \);)', lambda m: m[1] + "\n\tlevel.player.a = spawnstruct();\n\t" + E + "begin();", t, count=1)
            t = t.replace("level.hero.a = spawnStruct();", 'level.hero.a.movement = "stop";', 1)
            if start: t = sub(t, "handle_starts", r'start = tolower\( getdvar\( "start" \) \);', 'start = "%s";' % start)
        save(level, name + ".gsc", t)
    e = open(os.path.join(ROOT, "src", "gsc", "_cod4mod_enemy.gsc")).read()
    for f in """init start spawn_hero sniper_down price_life price_regen price_gun hero_death hero_think wanted_stance hero_cover price_hides no_detours detour
            probe_route random_start join_path lone_sniper order order_thread crawl crawl_thread crawl_end radio battlechatter_soldiers say intro""".split():
        e = drop(e, f)
    e = e.replace('issubstr( found[ i ].targetname, "radiation" )', '( issubstr( found[ i ].targetname, "radiation" ) || issubstr( found[ i ].targetname, "ambient" ) )')
    e = sub(e, "hero_hits", r"self\.hp -= loss;", "self.hp -= loss;\n\t\tif ( !by_player )\n\t\t\tself.hp = max( self.hp, 20 );")
    e = replace(e, "first_spot", "return spot;")
    e = sub(e, "soldier_loop", r'while \( !isdefined\( level\.price \) \)\s*wait 0\.05;\s*flag_wait\( "initial_setup_done" \);', "wait 2;")
    e = sub(e, "soldier_loop", r'if \( level\.start_point == "default" \)\s*wait 6\.5;', "")
    e = sub(e, "objective", r'flag_wait\( "initial_setup_done" \);', "")
    e = e.replace("Find and kill both enemy snipers.", "Find and kill the enemy with the marker.").replace("The snipers moved on", "The battle has moved on")
    e = sub(e, "alert", r'flag_set\( "_stealth_spotted" \);', 'if ( !spotted() )\n\t\tflag_set( "_stealth_spotted" );')
    e = sub(e, "live", r"behind > 20 && !flag\( \"_stealth_spotted\" \)", "behind > 20")
    e = sub(e, "test_log", r"if \( hero_alive\(\) && isdefined\( level\.price \) \)\s*log_line\([^;]*;", '''if ( hero_alive() )
				log_line( "t " + ( gettime() / 1000 ) + " hero " + level.hero.origin + " hp " + int( level.hero.hp ) + " goal " + goal_text() + " axis " + getaiarray( "axis" ).size + " allies " + getaiarray( "allies" ).size + " me " + level.player.origin + " active " + isdefined( level.soldier_active ) + " start " + level.start_point );''')
    e = e.replace('flag( "_stealth_spotted" )', "spotted()").replace("level.price", "level.partner").replace("thread radio();", "")
    e += open(os.path.join(ROOT, "src", "gsc", "missions.gsc")).read()
    if not any("_stealth_logic" in load(level, n) for n in os.listdir(folder) if n.endswith(".gsc")): e = drop(e, "stealth_player")
    save(level, "_cod4mod_enemy.gsc", e)
for level, (start, title) in MISSIONS.items(): mission(level, start, title)
print("ok")
