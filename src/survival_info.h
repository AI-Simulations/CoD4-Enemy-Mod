// Survival facts shared by the main menu (menu.cpp) and the loading screen (loadscreen.cpp).
// Ranks and XP: survival/common/maps/_cod4mod_survival_tables.gsc (rank_xp, rank_name); tiers: tools/port_mp_map.py.
#pragma once
#include <string>
#include "survival_maps.h"

constexpr int kTierRank[4] = {1, 7, 14, 24}; // shown rank (1-based) that opens the tier
constexpr const char* kTierDifficulty[4] = {"Regular", "Hardened", "Veteran", "Insane"};
constexpr const char* kTierEnemies[4] = { // what the tier's wave table (MW3 tier_1..4) sends
    "Infantry squads, attack dogs from wave 3, a helicopter on wave 6, armored soldiers on wave 10.",
    "Infantry squads, attack dogs from wave 3, helicopters on wave 6, armored soldiers on wave 9.",
    "Tougher squads from the start, exploding dogs from wave 3, armor and a helicopter on wave 5.",
    "Hardened squads from the start, exploding dogs from wave 3, armor and a helicopter on wave 6."};
constexpr int kRankXp[50] = {0, 7200, 14700, 22500, 30600, 39000, 47800, 57000, 66600, 76600, 87100, 98100, 110400, 124000, 138900, 155100,
    172700, 191700, 212200, 234200, 257700, 283200, 310700, 340300, 371900, 405500, 441100, 479200, 519800, 562900, 608500, 656600, 707200,
    760800, 817400, 877000, 939600, 1005200, 1074300, 1146900, 1223000, 1302600, 1385700, 1472300, 1562400, 1656000, 1753100, 1853700,
    1957800, 2065400};
constexpr const char* kRankGroup[19] = {"Pfc.", "Cpl.", "Sgt.", "SSgt.", "SFC", "MSgt.", "1stSgt.", "SgtMaj.", "CSM", "2ndLt.", "1stLt.",
    "Capt.", "Maj.", "LtCol.", "Col.", "BGen.", "MajGen.", "LtGen.", "Gen."};
constexpr int kRankFirst[19] = {0, 3, 6, 9, 12, 15, 18, 21, 24, 27, 30, 33, 36, 39, 43, 46, 47, 48, 49};
// CoD4 multiplayer rank insignia (mod.ff, tools/port_mp_map.py RANK_ICONS) for each group
constexpr const char* kRankIcon[19] = {"rank_pfc1", "rank_cpl1", "rank_sgt1", "rank_ssgt1", "rank_gysgt1", "rank_msgt1", "rank_mgysgt1",
    "rank_mgysgt1", "rank_mgysgt1", "rank_2ndlt1", "rank_1stlt1", "rank_capt1", "rank_maj1", "rank_ltcol1", "rank_col1", "rank_bgen1",
    "rank_majgen1", "rank_ltgen1", "rank_gen1"};
constexpr int kSurvivalMapCount = sizeof kSurvivalMaps / sizeof *kSurvivalMaps;

inline int rankOfXp(int xp) { // 0-based
    int rank = 0;
    for (int r = 0; r < 50; ++r)
        if (xp >= kRankXp[r]) rank = r;
    return rank;
}
inline int rankGroup(int rank) {
    int g = 0;
    for (int i = 0; i < 19; ++i)
        if (rank >= kRankFirst[i]) g = i;
    return g;
}
inline std::string rankName(int rank) { // as rank_name() in the tables script
    const int g = rankGroup(rank), first = kRankFirst[g], last = g + 1 < 19 ? kRankFirst[g + 1] : 50;
    if (last - first <= 1) return kRankGroup[g];
    static const char* roman[4] = {"I", "II", "III", "IV"};
    return std::string(kRankGroup[g]) + " " + roman[rank - first];
}
inline const SurvivalMap* survivalMap(const char* map) {
    for (const SurvivalMap& s : kSurvivalMaps)
        if (map && !_stricmp(s.map, map)) return &s;
    return nullptr;
}
