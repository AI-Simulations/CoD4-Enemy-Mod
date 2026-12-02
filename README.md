# cod4-mod: play Call of Duty 4 (single player 1.7) as the enemy

Video: [All Ghillied Up, but you are the enemy](https://youtu.be/En0WvR7tg8U)

**Install:** download the release zip, copy `d3d9.dll` and the `enemy` folder into the game folder (next to iw3sp.exe). Remove both to uninstall.

Mission Select > mission > "Play as: Enemy" in the difficulty window.

- **All Ghillied Up** (scoutsniper): the full version, described below.
- With the AI playing the mission's hero against you: Crew Expendable (cargoship), Blackout, Charlie Don't Surf (armada), The Bog (bog_a),
  Hunted, War Pig (bog_b), Safehouse (village_assault), Heat (village_defend), The Sins of the Father (ambush), One Shot, One Kill (sniperescape),
  Ultimatum (icbm), All In (launchfacility_a), No Fighting in the War Room (launchfacility_b), Mile High Club (airplane).
  The hero follows the mission's objectives with his squad; you take over enemy soldiers one after another and win when he dies.
  He wins if the mission ends or he holds an objective for 5 minutes. Not included: The Coup, Death from Above, Shock and Awe,
  Aftermath, Game Over (vehicle or scripted missions) and the training level.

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
