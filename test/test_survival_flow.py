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


class Flow(unittest.TestCase):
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
        self.assertIn('playlocalsound( "mp_level_up" )', body(main, "wave_reward"))
        hw = body(main, "armor_think")
        self.assertIn("MOD_GRENADE_SPLASH", hw)
        self.assertIn("attacker == self", hw)
        self.assertIn("amount >= 150", hw)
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
        self.assertIn("lastShootTime < 1500", mm)
        self.assertIn("dist < 1600", mm)
        self.assertIn("ai.size <= 6", mm)

    def test_armory_ui_and_icon_aspect(self):
        self.assertIn("iconRatio(", menu_cpp)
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
