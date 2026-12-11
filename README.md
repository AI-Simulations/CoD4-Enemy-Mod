# cod4-mod: play Call of Duty 4 (single player 1.7) as the enemy

Video: [All Ghillied Up, but you are the enemy](https://youtu.be/j3uNsRhLxpI)

**Install:** download the release zip, copy `d3d9.dll` and the `enemy` and `survival` folders into the game folder (next to iw3sp.exe). Remove them to uninstall.

Mission Select > mission > "Mode: Play as the enemy" in the difficulty window.

- **All Ghillied Up** (scoutsniper): the full version, described below.
- With the AI playing the mission's hero against you: Crew Expendable (cargoship), Blackout, Charlie Don't Surf (armada), The Bog (bog_a),
  Hunted, War Pig (bog_b), Safehouse (village_assault), Heat (village_defend), The Sins of the Father (ambush), One Shot, One Kill (sniperescape),
  Ultimatum (icbm), All In (launchfacility_a), No Fighting in the War Room (launchfacility_b), Mile High Club (airplane).
  The hero follows the mission's objectives with his squad; you take over enemy soldiers one after another and win when he dies.
  He wins if the mission ends or he holds an objective for 5 minutes. Not included: The Coup, Death from Above, Shock and Awe,
  Aftermath, Game Over (vehicle or scripted missions) and the training level.

## Survival (MW3 style)

Main menu > Survival: endless waves on 16 CoD4 multiplayer maps, in MW3's four tiers (a tier opens at rank 1 / 7 / 14 / 24).
Always at Regular difficulty. The Survival screen is MW3's map select in CoD4's look: a picture tile per map by tier (locked ones
dimmed with the rank that opens them), a details panel for the highlighted map (picture, tier, difficulty, best wave, place,
enemies, deploy or locked line) and a rank panel (insignia, rank, XP bar, next unlock). Mouse, arrows/gamepad, Enter, Esc/Back.
Deploying shows a loading screen drawn by the DLL over the game's (map picture, Survival, tier, name, place, enemies, progress of
the zone read), from the level's load film until the level starts.

- Tier 1: Showdown, Crash, Vacant, Wet Work (cargoship)
- Tier 2: Chinatown (carentan), Backlot, Bog, District (citystreets)
- Tier 3: Broadcast, Ambush (convoy), Crossfire, Strike
- Tier 4: Bloc, Countdown, Downpour (farm), Overgrown

Left out: Shipment (too small for AI waves), Crash Snow (same map as Crash), Killhouse (tiny), Creek and Pipeline (the generated
paths reach only part of them on foot: 116 of creek's 282 and 165 of pipeline's 237 MP spawn points; the rest is behind ladders
and climbs the AI does not use).

Waves follow MW3's tier tables (`survival/common/maps/_cod4mod_survival_tables.gsc`): OpFor infantry (easy to elite), dogs,
martyrdom soldiers (a live grenade on death), RPG soldiers, a juggernaut stand-in (LMG or shotgun soldier with 1000 health) and
Mi-28 attack helicopters that circle the player and fire bursts (killable by bullets and rockets, explosives count double, pays the
MW3 chopper reward). Waves past the table repeat its last waves and grow harder. The AI hunts the player; stragglers are moved closer
out of sight. Groups (squads of up to 3, specials two at a time, MW3's reinforcement squad) come one after another: the first two
at once, then one when there is room under the alive cap (8 + wave / 3 + tier - 1, at most 14) and 6 s have passed; the log
shows "wave N group g/G ... alive A cap C" and "wave N alive A left L" every 3 s. Wave 1 waits until the player moves or holds Use ("Move or hold USE to start").
The player has 400 health (4x MW3's base; damage counts 1:1, it regenerates as CoD4's) and 250 armor and starts with an M9 and frags. Kills, headshots and the wave bonus pay money and XP (1:1).
Damage feedback runs on the real health (engine health 400), so CoD4's red overlay, breathing and hit arcs show near death; below
30% health a pulsing low-health vignette adds to it. Armor breaking flashes the armor bar red with an "ARMOR BROKEN" note.
3D icons (hud elements with setwaypoint, effect materials surv_way_* built into mod.ff, seen through walls) mark the armories
(rifle, grenade, jet; grey while locked; no markers over the last enemies); no labels,
only the distance ("42 m") under each, drawn by the DLL every frame from the current view (IW3 waypoints cannot carry text).
XP and the 50 MW3 ranks are kept in `cod4mod_surv_xp` (config), the best wave per map in `cod4mod_surv_best_<map>`.
Between waves 30 s, or hold Use away from a crate to start the next wave sooner.
Three armories (crates, labelled on screen) open after waves 1, 2 and 3: weapons (CoD4's single-player guns in MW3's tabs:
Pistols, SMGs, Shotguns, Assault Rifles, Sniper Rifles, LMGs, base guns only, unlocked by rank, plus an Upgrades tab for the gun in
hand: Red Dot Sight $750, Silencer $1000, Grip $1250, Grenade Launcher $1500, ACOG Scope $1250 as MW3's survival_armories.csv
prices and ranks; each is CoD4's variant of that gun (SP's grenadier/silenced ones where a campaign zone has them, else CoD4
multiplayer's *_reflex/_silencer/_grip/_gl/_acog_mp from common_mp), one per gun as in CoD4: buying one swaps the gun with its
clip and reserve kept (port_mp_map.py links raw copies of the MP variants with their SP gun's maxAmmo, startAmmo, clipSize and
HUD pictures), the current one shows OWNED; an upgrade row shows its gun's picture, an empty panel none), equipment (ammo, grenades, flashbangs, smoke, claymores, C4, RPG-7,
Javelin, armor, self-revive) and air support (airstrike, friendly SAS squad).
Self-revive ($4000; tiers 1-3 start with one): a fatal hit (a dog's too: dogs bite for damage, never their scripted
instant kill) puts the player in last stand, prone with his pistol; a kill or the filled bar gets him up with his weapons back,
otherwise he bleeds out. Every last-stand HUD element goes on revive, bleed-out or the end of the run.
The start banner freezes the controls until it has faded (also after Play Again); only then can moving start wave 1. The
start hint has its own line under the wave counter; splashes (armory unlocks, promotions, waves) show one at a time from one
queue, below it.
A promotion shows MW3/MP's rank-up splash, queued with the other splashes: the new insignia scaling in, "PROMOTED", the rank
name, what it unlocks (map tier, armory items) and CoD4 multiplayer's mp_level_up sound (linked from localized_common_mp). The end summary counts only money and XP earned in play.
Hold Use at a crate to open its list: Fire next, Aim previous, Use buy, Melee or walking away closes.
Death shows a summary (performance: kills, headshots, accuracy, damage taken, time; rewards: money, XP, rank insignia and bar;
best wave); it opens at once with "Play Again" and "Main Menu" buttons (the DLL puts them in the pause menu; mouse, arrows/Enter, Esc = Main Menu). In Survival the pause menu's Restart Level and Save and Quit are Restart Survival and Quit to Main
Menu, and the Survival HUD hides while a menu is open.

HUD (MW3's layout, CoD4's fonts): CoD4 multiplayer's rotating minimap top left (the DLL rebuilds the SP compass menu from MP's
parts in Survival; red dots (dogs and helicopters too) for enemies that fired, are within 900 units or seen within 2500, kept 3 s,
drawn only inside the map (armory and helicopter icons stay on its edge when far), drawn as compass items), wave
and enemies top centre (one centred text each), armor bar, money, rank insignia and XP bar bottom left above CoD4's dpad slots
(GL, claymore, C4 icons and counts reach x 64 up to 138 px from the bottom), game messages below the minimap, self-revive by the ammo, kill money "+N" by the
crosshair, hit markers with their tick on every hit, wave start/end splashes and MW3's wave bonus list (time, wave, kills,
headshots, accuracy, damage taken). The minimap's markers are placed by the DLL every frame from the
current view (the script sends world positions, "mmw"): at most one frame behind the view (it was up to 3 frames / 109 ms).
F5 (read by the DLL, no rebinding) or holding Use starts the next wave in the intermission and the first at the start.
Prompts name the key bound to +activate ("[{+activate}]" in the text: the engine puts in the key, F by default). The wave
bonus table fills in under a second right of the wave-end splash, holds 3 s and fades.
Enemies see the player up to 2000 units (scoped rifles 3500; was 8192), hit at full accuracy up to 1000 units and down to
10 % at 2000, and close in from a 900-unit goal radius down to 256: at overgrown/countdown sightings past 2000 went from
23 to 0 per wave run (test: `+set cod4mod_surv_shotlog 1` logs "engaged <distance>" twice a second per enemy in sight).
Being hit kicks the view far less (bg_viewKickScale 0.05, as MW3 lowers it); the DLL restores the defaults outside Survival.
Health and damage follow MW3 Special Ops on Regular (solo): 400 health, damage x 100/350 (player_damageMultiplier), melee x 0.5,
health back to full 2 s after the last hit (4.5 s after falling to 2 % or less); the first hit that would kill leaves the
player at 2 health, unable to die for 3 s (again after a full recovery). Armor (250) takes a whole hit before health does.
AI bullets deal MW3's damage for the matching weapon (e.g. AK-47 49 to 25 over 1250-1800 units, MP5 42 to 20 over 600-800),
x 100/350; each extra enemy aiming at the player cuts their accuracy x 0.6 (MW3's attacker count rule, up to 3); shotgun
enemies lose accuracy past 350 units. Test: wave-1 fire broke the armor in 22 hits (about 11 each) and killed in 34 more.
Survival plays with MW3's feel: each gun takes MW3's class median (the iw5 guns) where it is faster than CoD4's (aim in/out,
sprint in/out, raise, drop, quick raise/drop, reload), at least MW3's move speeds, and MW3's lower vertical view kick (the
DLL's weaponFeel logs every change); the sprint lasts 12.8 s (player_sprintTime, CoD4 4); aiming (held or toggled) ends a
sprint and the sprint picks up again when the aim ends with the key still down (CoD4 runs on and ignores the aim).
The armories are MW3-style stations: the map's own MP headquarters radio case with its clip brushes (the level keeps three sets,
moved under each station and disconnectpaths'd, so the case is solid to the player and the AI keeps valid paths), a laptop
on the equipment and air support cases, and what each sells on top (rifles, a claymore and C4, a radio). The buy list is a
menu like MW3's (the DLL builds it in the pause menu; the Weapon Armory with class tabs and Upgrades, clicked or reached with
the arrows): mouse hover highlights a row and fills the panel (picture, name, description, price), click or Enter buys, arrows move, Back or Esc closes. Each has a 3D icon and a minimap icon, spread
over the map as in MW3: the Weapon Armory a short run from the start, the other two on open ground in other areas, 700+
units apart (`tools/port_mp_map.py --gsc all` regenerates only the level scripts). The minimap uses each MP map's own scale
(its compassmaxrange, 1400-2200, read by the DLL through Dvar_FindVar; the DLL resets it outside Survival).
The loading screen draws MP's 1024x1024 loadscreen picture as the 4:3 art it is (cropped to fill, linear filtering).
Test command `set cod4mod_surv_cmd hurt N` / `move N` (test DLL) log health / ground speed traces.

How the multiplayer maps become single-player levels (`tools/port_mp_map.py`):

- Each level is a fastfile `survival/zone/surv_<map>.ff` built with OpenAssetTools' Linker from the MP map's own zone: its
  clip map, com/gfx world and entities are copied under the SP name, and a single-player `gameworldsp` (path nodes) is created.
  The DLL loads `surv_*` fastfiles from `survival\zone` and the level script from `survival\surv_<map>\maps`.
- Path nodes: the map's collision (brushes, terrain, static models; solid, player, monster and AI clip) is read from the clip map;
  a grid flood fill from the MP spawn points places a node every 64 units where a standing AI fits, links neighbours it can walk
  between (steps up to 18 units, slopes, headroom), lifts nodes clear of sloped floors, adds traverses between nearby
  unlinked nodes (common's wall_over_40 / wall_hop over low walls, jumpdown_40/56/96 off ledges, stepup_52 onto them)
  and keeps the largest connected area. Ladders are not used by the AI.
- The player starts near the middle of the team deathmatch spawns; 120 AI spawn points come from MP spawns and far nodes;
  three armories go near the start. MP-only entities (gametype objects, MP weapons) are removed; destructible cars get their
  SP model sets where an SP zone has them.
- Soldiers, dogs, weapons, sounds, the Mi-28 and FX come from SP zones (village_assault, launchfacility_a, airplane, bog_b, ambush,
  jeepride; launchfacility_b for the G36C grenadier) and `common`/`common_mp` for MP techsets and the attachment variants.

Rebuild: clone OpenAssetTools v0.34.1 into `tools/oat-src` (not tracked), `git apply ../oat-src.patch` there (this project's IW3
map-port additions in `src/ObjLoading/Game/IW3/ObjLoaderIW3.cpp`), copy `tools/oat_build_linker.bat` to `tools/oat-src/build_linker.bat`
and run it (Visual Studio 2022, 32-bit), then
`python -B tools/port_mp_map.py all` (or one map: `python -B tools/port_mp_map.py backlot`; only the menu zone: `ui`). It also writes
`src/survival_maps.h` (the menu's map list); rebuild the DLL after changing the tiers. Work files go to `mp_port/`
(node caches per map in `mp_port/dump/<mp map>/nodes.pkl`). `survival/zone/mod.ff` holds the menu, loading screen and HUD
materials (map pictures, minimaps, rank insignia, minimap icons; their images stream from the game's own iwd files); the DLL
loads it as the game's mod zone. Maps whose vision file is not in SP's common zone (Broadcast, Chinatown) get it from the MP zone.

- Test aids: `cod4mod_surv_fast 1` (8 s intermission), `cod4mod_surv_open 1` (all armories open),
  `cod4mod_surv_cmd` go, ready, killall, near, god, die, cash N, xp N, wave N, warp N (to armory N), buy N, close, mark, ctrace (station collision), cdist, killbut N, dropgun W, face, turn,
  revives N, lookheli (aim at a helicopter), shootheli (kill one), aim / aimoff (the view follows the nearest enemy in sight). Test cash/xp is not counted in the summary.
  The test DLL's `test_mouse x y [1]` moves the game's cursor to x y of the 640x480 menu space (1: and clicks); it gives the hidden
  game its own cursor (GetCursorPos/SetCursorPos) and makes its window the foreground one, which the mouse polling needs.
  The log line "surv t ..." every 10 s gives the nearest enemy and the compass sector of each enemy within 700 units.
- `tools/survival.py` holds the shop table (`shop()`) and writes the shared `_introscreen.gsc`/`_autosave.gsc` patches;
  the core is `survival/common/maps/_cod4mod_survival*.gsc`.

## Enemy mode details and development

All Ghillied Up: Kill both snipers (Price and MacMillan, AI) to win; a dead soldier is replaced by another; you lose if they reach the hotel.
The player's soldier dies from one bullet in the head or body (soldier_health) and first starts at the church road, 6000+ units away.
Their start, parts of their route and your first soldier are random. The survivor of the two takes the other's place in the scripts
(level.hero / level.price); without MacMillan the hero hides and moves on his own (lone_sniper).
The mod also unlocks every mission, arcade mode and all cheats each time the main menu opens, and turns on sv_cheats in every mission
(console: god, notarget, noclip, give all; the level only holds its own weapons).

- `src/` the d3d9.dll proxy (script loader, triggers, save protection, menu row); `src/gsc/` the AI hero and the player's soldiers.
- `tools/patch.py` builds `enemy/<map>/maps/*.gsc` from the game's scripts in `dump/`. A folder in `enemy` makes the menu row appear.
- `build.bat [test]`; install `build/d3d9.dll` and `enemy/` into the game folder; delete both to remove the mod.
- `test/batch.py <list.json>` runs several plans under the shared GPU lock. A plan with `"record": 1` films the run (1080p60, game sound) with `src/record.cpp`; `tools/edit.py` cuts the takes into the video, `tools/upload.py` uploads it.
- `test/run.py` plays the plan in `test/plan.json` hidden and muted. `cod4mod_test` 1 logs, 2 also aims the player at the hero, 3 at MacMillan.
  Scripts cannot teleport an AI the player can see (the engine refuses silently).
  Set `cod4mod_enemy 1` in the same command line as `spdevmap scoutsniper`: the main menu resets it.
  `developer 1` shows script errors.
- The mod skips the game's dvar cleanup at quit (0x587CE0): it could loop forever and leave a windowless iw3sp.exe.
- The engine's in-game saves are not written to disk in enemy mode.
