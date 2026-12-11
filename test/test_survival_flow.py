"""Offline regression checks for the shipped Survival scripts. Run with python -B test/test_survival_flow.py."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def body(script, function):
    match = re.search(r"^" + function + r"\(.*?^}", script, re.M | re.S)
    assert match, function
    return match[0]


base = ROOT / "survival/common/maps"
main = (base / "_cod4mod_survival.gsc").read_text()
ai = (base / "_cod4mod_survival_ai.gsc").read_text()
tables = (base / "_cod4mod_survival_tables.gsc").read_text()
armory = (base / "_cod4mod_survival_armory.gsc").read_text()
menu_cpp = (ROOT / "src/menu.cpp").read_text()
mod_cpp = (ROOT / "src/mod.cpp").read_text()
load_cpp = (ROOT / "src/loadscreen.cpp").read_text()


class Flow(unittest.TestCase):
    def test_wave_sound_mw3_perk_ranks_cooked_nade_and_gameover_audio(self):
        wr = body(main, "wave_reward")
        self.assertNotIn("mp_level_up", wr)
        self.assertIn('playlocalsound( "ui_pulse_text_delete" )', wr)
        go = body(main, "game_over")
        self.assertNotIn("mp_level_up", go)
        self.assertIn("musicstop(", go)
        self.assertIn("ambientstop(", go)
        self.assertIn("h delete();", body(ai, "stop_all"))
        hw = body(main, "armor_think")
        self.assertIn("isthrowinggrenade()", hw)
        self.assertIn("MOD_EXPLOSIVE", hw)
        self.assertIn("amount >= 85", hw)
        self.assertIn("is_self_expl", hw)
        pre = body(armory, "preload")
        self.assertIn('"Auto-Sentry Turret", 3000, 16,', pre)
        self.assertIn('"Perk: Steady Aim", 3000, 7, "rank_1stlt1"', pre)
        self.assertIn('"Perk: Stopping Power", 4000, 21,', pre)
        self.assertIn('"Perk: Extreme Conditioning", 4000, 35,', pre)
        self.assertIn('"Perk: Sleight of Hand", 5000, 49,', pre)

    def test_heli_tankier_crash_delete_and_clean_death_drops(self):
        hd = body(ai, "heli_damage")
        self.assertIn("5250", hd)
        self.assertIn("self.surv_dead = true;", hd)
        self.assertIn("self thread heli_crash();", hd)
        hc = body(ai, "heli_crash")
        self.assertIn("setyawspeed(", hc)
        self.assertIn("setvehgoalpos(", hc)
        self.assertIn("self delete();", hc)
        self.assertIn("gp25", body(ai, "setup_enemy"))
        self.assertIn("clean_bad_drops(", body(ai, "enemy_death"))
        self.assertIn("surv_dead", body(main, "minimap_dots"))

    def test_all_enemies_minimap_weapon_submenu_and_true_icon_aspect(self):
        self.assertNotIn("if (m.at < 24) continue;", menu_cpp)
        mm = body(main, "minimap_dots")
        self.assertIn('s += minimap_world( "d", e.origin );', mm)
        self.assertNotIn("surv_mm_seen", mm)
        self.assertIn("weapon_submenu(", armory)
        om = body(armory, "open_menu")
        self.assertIn("sub_weapon", om)
        self.assertIn("sub_back", om)
        self.assertIn("p owned_version( it.base )", body(armory, "attach"))
        self.assertNotIn("surv_way_", body(armory, "preload"))
        self.assertIn("materialAspect(", menu_cpp)

    def test_mw3_armory_icons_no_jitter_high_contrast(self):
        self.assertIn("labelBuf[2]", load_cpp)
        self.assertIn("labelIdx", load_cpp)
        self.assertIn("> 1500", load_cpp)
        self.assertIn("surv_mm_weapons", load_cpp)
        self.assertIn("worldBuf[2]", menu_cpp)
        self.assertIn("worldIdx", menu_cpp)
        self.assertIn("0.05f, 0.07f, 0.10f", menu_cpp)
        self.assertIn("way.alpha = 0;", body(armory, "init"))
        self.assertIn("c.surv_way_show", body(armory, "markers"))
        self.assertIn("c.surv_way_show", body(main, "last_enemies"))

    def test_intro_unfreezes_on_fade_start(self):
        f = body(main, "intro")
        self.assertLess(f.index("black fadeovertime( 1.5 );"), f.index("freezecontrols( false )"))
        self.assertLess(f.index("freezecontrols( false )"), f.index("wait 1.35;"))

    def test_iw3sp_valid_builtins(self):
        self.assertNotIn("setperk", armory)
        self.assertNotIn("setslowmotion", main)
        self.assertNotIn('setdvar( "timescale"', main)
        self.assertNotIn('setdvar( "player_sprintTime"', armory)
        self.assertNotIn("connectpaths()", body(main, "remove_mission_triggers"))

    def test_invisible_walls_grenade_sight_revive_endgame(self):
        rm = body(main, "remove_mission_triggers")
        self.assertIn("script_gameobjectname", rm)
        self.assertIn("b notsolid();", rm)
        self.assertIn("surv_station_clip", rm)
        self.assertIn('playlocalsound( "ui_pulse_text_delete" )', body(main, "wave_reward"))
        hw = body(main, "armor_think")
        self.assertIn("MOD_GRENADE_SPLASH", hw)
        self.assertIn("attacker == self", hw)
        self.assertIn("amount >= 85", hw)
        self.assertIn("amount / 180.0", hw)
        ls = body(main, "last_stand")
        self.assertIn("wait 0.8;", ls)
        go = body(main, "game_over")
        self.assertIn("fadeovertime(", go)
        self.assertIn("playlocalsound(", go)
        self.assertIn("self.ignoresuppression = true;", body(ai, "setup_enemy"))
        self.assertIn("self.suppressionwait = 0;", body(ai, "setup_enemy"))
        self.assertIn("self.dontevershoot", body(ai, "sight_fire_guard"))
        self.assertIn("cansee( level.player )", body(ai, "sight_fire_guard"))
        self.assertIn('level.hud[ "streak" ]', body(main, "hud_update"))

    def test_minimap_static_and_reliable_enemies(self):
        self.assertIn("scale = 102.0f / r", menu_cpp)
        self.assertNotIn("scale = 51 / r", menu_cpp)
        mm = body(main, "minimap_dots")
        self.assertIn('s += minimap_world( "d", e.origin );', mm)

    def test_armory_ui_and_icon_aspect(self):
        self.assertIn("materialAspect(", menu_cpp)
        self.assertIn("0x720080", menu_cpp)
        self.assertIn("boxX", menu_cpp)

    def test_air_perks_equipment_and_mw3_streaks(self):
        self.assertIn("cod4mod_surv_streak 1", mod_cpp)
        preload = body(armory, "preload")
        for key in ("sentry", "heavy_armor", "predator", "chopper_support", "perk_fastreload", "perk_bulletdamage", "perk_armorvest"):
            self.assertIn(key, preload, key)
        self.assertIn("p.surv_streak =", body(armory, "buy"))
        self.assertIn("cod4mod_surv_streak", body(armory, "streak_monitor"))
        self.assertIn("meleebuttonpressed()", body(armory, "mark_target"))

    def test_countdown_sounds_and_resistance(self):
        inter = body(main, "intermission")
        self.assertIn("secs <= 5", inter)
        self.assertIn('playlocalsound( "ui_pulse_text_type" )', inter)
        self.assertIn('t[ "jug_regular" ] = ai_type( 2400,', tables)
        self.assertIn("* 4", body(ai, "ai_health"))
        self.assertIn("mw3_class_scale(", body(ai, "enemy_hits"))
        self.assertIn("surv_boost_time", body(ai, "enemy_hits"))
        self.assertIn("surv_boost_time", body(ai, "enemy_death"))

    def test_repeat(self):
        f = body(ai, "wave_get")
        self.assertIn("num - level.surv_last_table_wave", f)
        self.assertIn("( level.surv_repeated - 1 ) % level.surv_repeat.size", f)
        self.assertNotIn("surv_repeat_index", ai)

    def test_clear_before_animation(self):
        f = body(main, "waves")
        self.assertLess(f.index("save_progress()"), f.index("wave_reward( wave )"))
        self.assertLess(body(main, "wave_reward").index("give_xp("), body(main, "wave_reward").index("wait "))

    def test_tiers_and_banners(self):
        self.assertIn("tier == 4", body(main, "loadout"))
        self.assertIn("tier <= 2", body(main, "loadout"))
        self.assertIn("bosses_ai.size", body(main, "wave_line"))
        self.assertIn("bosses_nonai.size", body(main, "wave_line"))

    def test_reinforcement(self):
        self.assertIn("surv_leader_lost", body(ai, "wave_pacer"))
        self.assertIn("surv_leader_lost", body(ai, "enemy_death"))
        self.assertIn("surv_pending", body(ai, "wave_pacer"))
        self.assertIn("surv_queued", body(ai, "wave_wait"))


if __name__ == "__main__":
    unittest.main()
