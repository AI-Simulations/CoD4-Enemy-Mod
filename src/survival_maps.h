// Survival levels on the main menu (written by tools/port_mp_map.py).
#pragma once
struct SurvivalMap { const char* map; const char* title; int tier; const char* place; };
constexpr SurvivalMap kSurvivalMaps[] = {
    {"surv_showdown", "Showdown", 1, "Middle East. A walled town square with a market and a long open centre."},
    {"surv_crash", "Crash", 1, "Middle East. City blocks around a downed Cobra helicopter."},
    {"surv_vacant", "Vacant", 1, "Russia. An abandoned office building and its yard."},
    {"surv_cargoship", "Wet Work", 1, "Bering Strait. The deck of a cargo ship in a storm at night."},
    {"surv_carentan", "Chinatown", 2, "Chinatown. Narrow streets and shops under lanterns at night."},
    {"surv_backlot", "Backlot", 2, "Middle East. A construction site in a bombed-out city."},
    {"surv_bog", "Bog", 2, "Middle East. Container yards and a swamp at night."},
    {"surv_citystreets", "District", 2, "Middle East. A crowded market district of alleys and rooftops."},
    {"surv_broadcast", "Broadcast", 3, "Middle East. A television station with studios and offices."},
    {"surv_convoy", "Ambush", 3, "Middle East. A desert town where a convoy was ambushed."},
    {"surv_crossfire", "Crossfire", 3, "Middle East. A hillside street with houses on both sides."},
    {"surv_strike", "Strike", 3, "Middle East. A town square with a statue and side streets."},
    {"surv_bloc", "Bloc", 4, "Pripyat. Two abandoned apartment blocks across a courtyard."},
    {"surv_countdown", "Countdown", 4, "Russia. A missile launch site in a forest clearing."},
    {"surv_farm", "Downpour", 4, "Russia. A farm and its barns in a downpour."},
    {"surv_overgrown", "Overgrown", 4, "Russia. An overgrown farm valley with a stream."},
};
