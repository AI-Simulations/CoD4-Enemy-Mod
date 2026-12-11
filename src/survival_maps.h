// Survival levels on the main menu (written by tools/port_mp_map.py).
#pragma once
struct SurvivalMap { const char* map; const char* title; int tier; };
constexpr SurvivalMap kSurvivalMaps[] = {
    {"surv_showdown", "Showdown", 1},
    {"surv_crash", "Crash", 1},
    {"surv_vacant", "Vacant", 1},
    {"surv_cargoship", "Wet Work", 1},
    {"surv_carentan", "Chinatown", 2},
    {"surv_backlot", "Backlot", 2},
    {"surv_bog", "Bog", 2},
    {"surv_citystreets", "District", 2},
    {"surv_broadcast", "Broadcast", 3},
    {"surv_convoy", "Ambush", 3},
    {"surv_crossfire", "Crossfire", 3},
    {"surv_strike", "Strike", 3},
    {"surv_bloc", "Bloc", 4},
    {"surv_countdown", "Countdown", 4},
    {"surv_farm", "Downpour", 4},
    {"surv_overgrown", "Overgrown", 4},
};
