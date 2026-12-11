// Adds a "Mode" row (Campaign / Play as the enemy) to the mission select's difficulty window, for the missions that have
// an enemy mode (enemy\<map>); the row cycles dvar cod4mod_enemy through 0 / 1. Adds a SURVIVAL entry to the main menu
// that lists the Survival levels (survival_maps.h, written by tools/port_mp_map.py) and starts them with cod4mod_enemy 2.
#include <windows.h>
#include <algorithm>
#include <cstring>
#include <deque>
#include <string>
#include <vector>
#include "MinHook.h"
#include "menu.h"
#include "mod.h"
#include "survival_maps.h"

namespace {
constexpr float kRow = 24;
constexpr int kRows = 28; // the last difficulty button; its four background items come before it
constexpr unsigned kVisible = 4, kDecoration = 0x100000;
constexpr int kShowIfDvar = 4;

struct Panel {
    ui::Item** items = nullptr;
    int count = 0;
    ui::Rect warning{};
    ui::Statement warningY{};
    std::vector<ui::Item*> list;
    std::deque<ui::Item> own;
    std::string action, about;
};
Panel* panel; // never freed: the game may still hold the menu it belongs to
void (*openOriginal)(void*, ui::Menu*);

ui::Item* add(Panel& p, const ui::Item* like, float dy) {
    p.own.push_back(*like);
    ui::Item* i = &p.own.back();
    i->window.rect.y += dy;
    i->window.rectClient.y += dy;
    i->rectY = {};
    p.list.push_back(i);
    return i;
}
void grow(ui::Menu* m, float h) {
    m->window.rect.h += h;
    for (const int n : {1, 3}) m->items[n]->window.rect.h += h, m->items[n]->window.rectClient.h += h;
}
bool expected(const ui::Menu* m) {
    if (m->itemCount != 30) return false;
    const ui::Item* last = m->items[kRows];
    return last->type == 1 && last->window.rect.y == 22 && m->items[29]->window.name && !strcmp(m->items[29]->window.name, "warning_checkpoint_reset");
}
void text(ui::Item* i, const char* s, const char* value) {
    i->window.name = "";
    i->window.staticFlags |= kDecoration;
    i->action = i->onFocus = i->leaveFocus = nullptr;
    i->textExp = {};
    i->text = s;
    i->dvarTest = "cod4mod_enemy";
    i->enableDvar = value;
    i->dvarFlags = kShowIfDvar;
}
void show(ui::Menu* m, bool enemy) {
    panel = new Panel;
    Panel& p = *panel;
    p.items = m->items;
    p.count = m->itemCount;
    grow(m, kRow);
    ui::Item* warning = m->items[29];
    p.warning = warning->window.rect;
    p.warningY = warning->rectY;
    for (int n = 0; n < m->itemCount; ++n) p.list.push_back(m->items[n]);
    warning->rectY = {};
    warning->window.rect.y = 76;
    warning->window.rectClient.y = 76 + 94;
    for (int n = kRows - 4; n < kRows; ++n) {
        ui::Item* i = add(p, m->items[n], kRow);
        if (n < kRows - 2) continue;
        i->window.name = "cod4mod_focus";
        i->visible = {};
        i->window.dynamicFlags &= ~kVisible;
    }
    text(add(p, m->items[kRows], kRow), "Mode: Campaign", "0 ");
    text(add(p, m->items[kRows], kRow), "Mode: Play as the enemy", "1 ");
    p.action = "\"play\" \"mouse_click\" ; \"execnow\" \"toggle cod4mod_enemy 0 1\" ; ";
    p.about = "Enemy: hunt the player. When your soldier dies, another takes over.";
    ui::Item* b = add(p, m->items[kRows], kRow);
    b->window.name = "cod4mod_role";
    b->textExp = {};
    b->text = "";
    b->dvarTest = b->enableDvar = nullptr;
    b->dvarFlags = 0;
    b->action = p.action.c_str();
    b->onFocus = "\"play\" \"mouse_submenu_over\" ; \"setLocalVarInt\" \"ui_highlight\" 0 ; \"show\" \"cod4mod_focus\" ; ";
    b->leaveFocus = "\"hide\" \"cod4mod_focus\" ; ";
    ui::Item* d = add(p, m->items[7], 0);
    d->rectY = m->items[7]->rectY;
    d->window.name = "cod4mod_focus";
    d->visible = {};
    d->textExp = {};
    d->text = p.about.c_str();
    d->window.dynamicFlags &= ~kVisible;
    for (ui::Item& i : p.own) i.parent = m;
    m->items = p.list.data();
    m->itemCount = static_cast<int>(p.list.size());
}
void restore(ui::Menu* m) {
    m->items = panel->items;
    m->itemCount = panel->count;
    grow(m, -kRow);
    ui::Item* warning = m->items[29];
    warning->window.rectClient.y += panel->warning.y - warning->window.rect.y;
    warning->window.rect = panel->warning;
    warning->rectY = panel->warningY;
}

// ---- main menu: SURVIVAL and its map list (MW3 style: four tiers of four, rank needed per tier, best wave per map) ----
constexpr int kTierRank[4] = {1, 7, 14, 24}; // shown rank (1-based) that opens the tier
constexpr int kRankXp[50] = {0, 7200, 14700, 22500, 30600, 39000, 47800, 57000, 66600, 76600, 87100, 98100, 110400, 124000, 138900, 155100,
    172700, 191700, 212200, 234200, 257700, 283200, 310700, 340300, 371900, 405500, 441100, 479200, 519800, 562900, 608500, 656600, 707200,
    760800, 817400, 877000, 939600, 1005200, 1074300, 1146900, 1223000, 1302600, 1385700, 1472300, 1562400, 1656000, 1753100, 1853700,
    1957800, 2065400}; // survival/common/maps/_cod4mod_survival_tables.gsc rank_xp()
struct MainPanel {
    ui::Menu* menu = nullptr;
    ui::Item** items = nullptr;
    int count = 0;
    std::vector<ui::Item*> list;
    std::deque<ui::Item> own;
    std::deque<std::string> text;
    std::vector<ui::Item*> maps; // one per kSurvivalMaps entry
    std::string onOpen;
};
MainPanel* mainPanel; // never freed, like panel
int survivalRank() {
    const int xp = atoi(gameDvar("cod4mod_surv_xp").c_str());
    int rank = 0;
    for (int r = 0; r < 50; ++r)
        if (xp >= kRankXp[r]) rank = r;
    return rank + 1;
}
ui::Item* clone(MainPanel& p, const ui::Item* like, float x, float y, float w) {
    p.own.push_back(*like);
    ui::Item* i = &p.own.back();
    i->window.rect.x = i->window.rectClient.x = x;
    i->window.rect.y = i->window.rectClient.y = y;
    i->window.rect.w = i->window.rectClient.w = w;
    i->rectX = i->rectY = i->rectW = {};
    i->textExp = {};
    p.list.push_back(i);
    return i;
}
void listItem(ui::Item* i, const char* s, bool button) {
    i->window.name = "";
    i->visible = {};
    i->window.dynamicFlags |= kVisible;
    i->text = s;
    i->dvarTest = "cod4mod_surv_list";
    i->enableDvar = "1 ";
    i->dvarFlags = kShowIfDvar;
    i->textAlign = 8; // left, middle
    i->textAlignX = 8;
    i->onFocus = button ? "\"play\" \"mouse_over\" ; " : nullptr;
    i->leaveFocus = nullptr;
    if (!button) {
        i->window.staticFlags |= kDecoration;
        i->action = nullptr;
    }
}
// Map rows: name and best wave, or the rank still needed; only an open map starts.
void refreshSurvival(MainPanel& p) {
    const int rank = survivalRank();
    for (size_t k = 0; k < p.maps.size(); ++k) {
        const SurvivalMap& s = kSurvivalMaps[k];
        ui::Item* i = p.maps[k];
        std::string& label = p.text[k];
        const bool open = rank >= kTierRank[s.tier - 1];
        const int best = atoi(gameDvar((std::string("cod4mod_surv_best_") + s.map).c_str()).c_str());
        label = std::string(s.title) + (open ? (best ? "   best wave " + std::to_string(best) : std::string()) : "   rank " + std::to_string(kTierRank[s.tier - 1]));
        i->text = label.c_str();
        if (open) {
            i->window.staticFlags &= ~kDecoration;
            i->window.foreColor[0] = i->window.foreColor[1] = i->window.foreColor[2] = 0.9f;
        } else {
            i->window.staticFlags |= kDecoration;
            i->window.foreColor[0] = i->window.foreColor[1] = i->window.foreColor[2] = 0.45f;
        }
    }
}
const ui::Item* findButton(ui::Menu* m, const char* action) {
    for (int n = 0; n < m->itemCount; ++n)
        if (m->items[n]->type == 1 && m->items[n]->action && strstr(m->items[n]->action, action)) return m->items[n];
    return nullptr;
}
void survivalMenu(ui::Menu* m) {
    if (mainPanel && mainPanel->menu == m && m->items == mainPanel->list.data()) { refreshSurvival(*mainPanel); return; }
    const ui::Item* mission = findButton(m, "levels");
    if (!mission) return;
    MainPanel& p = *(mainPanel = new MainPanel);
    p.menu = m;
    p.items = m->items;
    p.count = m->itemCount;
    const float y = mission->window.rect.y + kRow;
    for (int n = 0; n < m->itemCount; ++n) {
        ui::Item* i = m->items[n];
        if (i->window.rect.y >= y - 0.5f && i->window.rect.y < 420) i->window.rect.y += kRow, i->window.rectClient.y += kRow; // room for SURVIVAL
        p.list.push_back(i);
    }
    int parts = 0; // the row's backgrounds (first two) and focus highlight (next two), as Mission Select's
    for (int n = 0; n < p.count && parts < 4; ++n) {
        const ui::Item* i = m->items[n];
        if (i->type == 1 || i->window.rect.y != mission->window.rect.y || i->window.rect.h != mission->window.rect.h || i->window.name && *i->window.name) continue;
        p.own.push_back(*i);
        ui::Item* c = &p.own.back();
        c->window.rect.y = c->window.rectClient.y = y;
        if (parts++ >= 2) {
            c->visible = {};
            c->window.dynamicFlags |= kVisible;
            c->dvarTest = "cod4mod_surv_hl";
            c->enableDvar = "1 ";
            c->dvarFlags = kShowIfDvar;
        }
        p.list.push_back(c);
    }
    ui::Item* b = clone(p, mission, mission->window.rect.x, y, mission->window.rect.w);
    b->window.name = "cod4mod_survival";
    b->text = "SURVIVAL";
    b->onFocus = "\"play\" \"mouse_over\" ; \"setLocalVarInt\" \"ui_highlight\" 0 ; \"execnow\" \"set cod4mod_surv_hl 1\" ; ";
    b->leaveFocus = "\"execnow\" \"set cod4mod_surv_hl 0\" ; ";
    b->action = "\"play\" \"mouse_click\" ; \"setLocalVarBool\" \"ui_hideBack\" 1 ; \"execnow\" \"set cod4mod_surv_list 1;set cod4mod_surv_hl 0\" ; ";
    { // keyboard focus follows the item order: the new row goes right after Mission Select
        const size_t added = p.list.size() - p.count;
        std::vector<ui::Item*> row(p.list.end() - added, p.list.end());
        p.list.resize(p.count);
        p.list.insert(std::find(p.list.begin(), p.list.end(), mission) + 1, row.begin(), row.end());
    }
    // the list: two columns of two tiers
    p.text.resize(sizeof kSurvivalMaps / sizeof *kSurvivalMaps + 8);
    ui::Item* title = clone(p, mission, 20, 70, 600);
    listItem(title, "SURVIVAL", false);
    title->textScale = 0.55f;
    for (int t = 0; t < 4; ++t) {
        const float x = t < 2 ? 20.0f : 330.0f, top = 110.0f + (t % 2) * 6 * 22.0f;
        std::string& h = p.text[sizeof kSurvivalMaps / sizeof *kSurvivalMaps + t];
        h = "TIER " + std::to_string(t + 1) + (t ? "  (rank " + std::to_string(kTierRank[t]) + ")" : std::string());
        ui::Item* head = clone(p, mission, x, top, 290);
        listItem(head, h.c_str(), false);
        head->window.foreColor[0] = 1.0f, head->window.foreColor[1] = 0.85f, head->window.foreColor[2] = 0.3f;
        int row = 0;
        for (size_t k = 0; k < sizeof kSurvivalMaps / sizeof *kSurvivalMaps; ++k) {
            const SurvivalMap& s = kSurvivalMaps[k];
            if (s.tier != t + 1) continue;
            ui::Item* i = clone(p, mission, x + 12, top + 22.0f * ++row, 278);
            listItem(i, s.title, true);
            static std::deque<std::string> actions;
            actions.push_back(std::string("\"play\" \"mouse_click\" ; \"setLocalVarBool\" \"ui_hideBack\" 0 ; \"exec\" \"set cod4mod_surv_list 0;set cod4mod_enemy 2;set g_gameskill 1;devmap ") + s.map + "\" ; ");
            i->action = actions.back().c_str();
            p.maps.push_back(i);
        }
    }
    ui::Item* back = clone(p, mission, 20, 410, 200);
    listItem(back, "Back", true);
    back->action = "\"play\" \"mouse_click\" ; \"setLocalVarBool\" \"ui_hideBack\" 0 ; \"execnow\" \"set cod4mod_surv_list 0\" ; ";
    for (ui::Item& i : p.own) i.parent = m;
    p.onOpen = std::string("\"setLocalVarBool\" \"ui_hideBack\" 0 ; ") + (m->onOpen ? m->onOpen : "");
    m->onOpen = p.onOpen.c_str();
    refreshSurvival(p);
    m->items = p.list.data();
    m->itemCount = static_cast<int>(p.list.size());
}

void __cdecl open(void* dc, ui::Menu* menu) {
    const char* name = menu && menu->window.name ? menu->window.name : "";
    if (!strcmp(name, "popmenu_difficulty")) {
        if (panel && menu->items == panel->list.data()) restore(menu); // a zone that loads again brings it back unpatched
        addText("set cod4mod_enemy 0");
        const std::string map = gameDvar("ui_load_level");
        if (hasMode("enemy", map) && expected(menu)) show(menu, true);
    } else if (!strcmp(name, "main_text")) {
        addText("set cod4mod_enemy 0;set cod4mod_surv_list 0;set cod4mod_surv_hl 0;set mis_01 20;set cheat_points 30"); // every mission, arcade mode and cheat
        survivalMenu(menu);
    }
    openOriginal(dc, menu);
}
} // namespace

void installMenu() {
    if (MH_CreateHook(reinterpret_cast<void*>(0x56D530), reinterpret_cast<void*>(open), reinterpret_cast<void**>(&openOriginal)) == MH_OK)
        MH_EnableHook(reinterpret_cast<void*>(0x56D530));
}
