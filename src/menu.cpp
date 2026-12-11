// Adds a "Mode" row (Campaign / Play as the enemy) to the mission select's difficulty window, for the missions that have
// an enemy mode (enemy\<map>); the row cycles dvar cod4mod_enemy through 0 / 1. Adds a Survival entry to the main menu
// with a map screen for the Survival levels (survival_maps.h, written by tools/port_mp_map.py); they start with cod4mod_enemy 2.
#include <windows.h>
#include <algorithm>
#include <cstring>
#include <deque>
#include <string>
#include <vector>
#include "MinHook.h"
#include "menu.h"
#include "mod.h"
#include "survival_info.h"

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

// ---- main menu: Survival and its map screen, MW3 style: the maps as pictures in four tiers (a tier opens at a rank),
// the highlighted map's details (picture, tier, difficulty, best wave, where it is, what comes), the player's rank and XP.
// Pictures and rank insignia come from survival\zone\mod.ff (tools/port_mp_map.py ui), which the game loads as its mod zone.
constexpr int kMaterial = 4;
constexpr float kTileW = 86, kTileH = 48, kGap = 8, kGridX = 30, kGridY = 78, kTierH = 82, kPanelX = 412, kPanelW = 200;
struct MapItems { ui::Item *picture, *lock, *button, *tierLine, *best, *status; };
struct MainPanel {
    ui::Menu* menu = nullptr;
    ui::Item** items = nullptr;
    int count = 0;
    std::vector<ui::Item*> list;
    std::deque<ui::Item> own;
    std::deque<std::string> text;
    std::vector<MapItems> maps; // one per kSurvivalMaps entry
    ui::Item *tierHead[4]{}, *rankIcon = nullptr, *rankName = nullptr, *xpFill = nullptr, *xpText = nullptr, *next = nullptr;
    std::string onOpen;
};
MainPanel* mainPanel; // never freed, like panel
void* material(const char* name) { // nullptr when mod.ff is missing (the game would give its default material)
    void* m = gameAsset(kMaterial, name);
    return m && *static_cast<const char**>(m) && !strcmp(*static_cast<const char**>(m), name) ? m : nullptr;
}
const char* keep(MainPanel& p, const std::string& s) { p.text.push_back(s); return p.text.back().c_str(); }
// an item of the screen: a copy of Mission Select's button, shown while cod4mod_surv_list (or dvar test) matches
ui::Item* clone(MainPanel& p, const ui::Item* like, float x, float y, float w, float h = 22) {
    p.own.push_back(*like);
    ui::Item* i = &p.own.back();
    i->window.rect = i->window.rectClient = {x, y, w, h, 0, 0};
    i->rectX = i->rectY = i->rectW = i->rectH = i->textExp = i->material = i->visible = {};
    i->window.name = "";
    i->window.dynamicFlags |= kVisible;
    i->window.border = 0;
    i->window.style = 0;
    i->window.background = nullptr;
    i->text = "";
    i->dvarTest = "cod4mod_surv_list";
    i->enableDvar = "1 ";
    i->dvarFlags = kShowIfDvar;
    i->onFocus = i->leaveFocus = i->action = nullptr;
    p.list.push_back(i);
    return i;
}
ui::Item* label(MainPanel& p, const ui::Item* like, float x, float y, float w, const char* s, float scale, float r, float g, float b, int align = 8) {
    ui::Item* i = clone(p, like, x, y, w, scale * 48);
    i->window.staticFlags |= kDecoration;
    i->text = s;
    i->textScale = scale;
    i->textAlign = align; // 8 left, 9 centre, 10 right (all middle)
    i->textAlignX = 0;
    i->textStyle = 3; // shadowed
    i->window.foreColor[0] = r, i->window.foreColor[1] = g, i->window.foreColor[2] = b, i->window.foreColor[3] = 1;
    return i;
}
ui::Item* box(MainPanel& p, const ui::Item* like, float x, float y, float w, float h, float r, float g, float b, float a) {
    ui::Item* i = clone(p, like, x, y, w, h);
    i->window.staticFlags |= kDecoration;
    i->window.style = 1; // filled
    i->window.backColor[0] = r, i->window.backColor[1] = g, i->window.backColor[2] = b, i->window.backColor[3] = a;
    return i;
}
ui::Item* picture(MainPanel& p, const ui::Item* like, float x, float y, float w, float h, void* m) {
    ui::Item* i = clone(p, like, x, y, w, h);
    i->window.staticFlags |= kDecoration;
    i->window.style = 3; // shader
    i->window.background = m;
    for (float& c : i->window.foreColor) c = 1;
    if (!m) i->window.style = 1, i->window.backColor[3] = 0.4f; // no mod.ff: a dark box
    return i;
}
void onlyFor(ui::Item* i, const char* dvar, const char* value) { i->dvarTest = dvar, i->enableDvar = value; }
// lines of at most n characters
std::vector<std::string> wrap(const std::string& s, size_t n) {
    std::vector<std::string> lines(1);
    size_t at = 0;
    while (at < s.size()) {
        size_t sp = s.find(' ', at);
        if (sp == std::string::npos) sp = s.size();
        const std::string word = s.substr(at, sp - at);
        if (!lines.back().empty() && lines.back().size() + 1 + word.size() > n) lines.emplace_back();
        lines.back() += (lines.back().empty() ? "" : " ") + word;
        at = sp + 1;
    }
    return lines;
}
int survivalXp() { return atoi(gameDvar("cod4mod_surv_xp").c_str()); }
void setColor(ui::Item* i, float r, float g, float b, float a = 1) { i->window.foreColor[0] = r, i->window.foreColor[1] = g, i->window.foreColor[2] = b, i->window.foreColor[3] = a; }

// What depends on the profile: open tiers, best waves, rank and XP.
void refreshSurvival(MainPanel& p) {
    const int xp = survivalXp(), rank = rankOfXp(xp), shown = rank + 1;
    for (int t = 0; t < 4; ++t) {
        const bool open = shown >= kTierRank[t];
        p.tierHead[t]->text = keep(p, "Tier " + std::to_string(t + 1) + "   " + kTierDifficulty[t] + (open ? std::string() : "   -   opens at rank " + std::to_string(kTierRank[t])));
        open ? setColor(p.tierHead[t], 1, 0.82f, 0.35f) : setColor(p.tierHead[t], 0.6f, 0.6f, 0.6f);
    }
    for (int k = 0; k < kSurvivalMapCount; ++k) {
        const SurvivalMap& s = kSurvivalMaps[k];
        MapItems& m = p.maps[k];
        const bool open = shown >= kTierRank[s.tier - 1];
        const int best = atoi(gameDvar((std::string("cod4mod_surv_best_") + s.map).c_str()).c_str());
        const float shade = open ? 1.0f : 0.3f;
        setColor(m.picture, shade, shade, shade);
        m.lock->text = open ? "" : keep(p, "Rank " + std::to_string(kTierRank[s.tier - 1]));
        m.best->text = keep(p, best ? "Best wave " + std::to_string(best) : std::string("No waves yet"));
        if (open) {
            m.status->text = "Press ENTER or click to deploy";
            setColor(m.status, 0.55f, 1, 0.55f);
            m.button->action = keep(p, std::string("\"play\" \"mouse_click\" ; \"setLocalVarBool\" \"ui_hideBack\" 0 ; \"exec\" \"set cod4mod_surv_list 0;set cod4mod_surv_sel -1;set cod4mod_enemy 2;set g_gameskill 1;devmap ") + s.map + "\" ; ");
        } else {
            m.status->text = keep(p, "Locked: reach rank " + std::to_string(kTierRank[s.tier - 1]) + " (" + rankName(kTierRank[s.tier - 1] - 1) + ")");
            setColor(m.status, 1, 0.45f, 0.4f);
            m.button->action = "\"play\" \"mouse_click\" ; ";
        }
    }
    p.rankIcon->window.background = material(kRankIcon[rankGroup(rank)]);
    p.rankIcon->window.style = p.rankIcon->window.background ? 3 : 0;
    p.rankName->text = keep(p, "Rank " + std::to_string(shown) + "   " + rankName(rank));
    const bool top = rank + 1 >= 50;
    const int low = kRankXp[rank], high = top ? low : kRankXp[rank + 1];
    const float frac = top ? 1.0f : static_cast<float>(xp - low) / (high - low);
    p.xpFill->window.rect.w = p.xpFill->window.rectClient.w = (std::max)(1.0f, 150 * (std::min)(1.0f, frac));
    p.xpText->text = keep(p, top ? "XP " + std::to_string(xp) + "   (highest rank)" : "XP " + std::to_string(xp) + " / " + std::to_string(high));
    int nextTier = -1;
    for (int t = 0; t < 4 && nextTier < 0; ++t)
        if (shown < kTierRank[t]) nextTier = t;
    p.next->text = nextTier < 0 ? "Every tier is open" : keep(p, "Next unlock: Tier " + std::to_string(nextTier + 1) + " at rank " + std::to_string(kTierRank[nextTier]));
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
        if (i->window.rect.y >= y - 0.5f && i->window.rect.y < 420) i->window.rect.y += kRow, i->window.rectClient.y += kRow; // room for Survival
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
    p.own.push_back(*mission);
    ui::Item* b = &p.own.back();
    p.list.push_back(b);
    b->window.rect.y = b->window.rectClient.y = y;
    b->rectY = {};
    b->textExp = {};
    b->window.name = "cod4mod_survival";
    b->text = "Survival";
    b->onFocus = "\"play\" \"mouse_over\" ; \"setLocalVarInt\" \"ui_highlight\" 0 ; \"execnow\" \"set cod4mod_surv_hl 1\" ; ";
    b->leaveFocus = "\"execnow\" \"set cod4mod_surv_hl 0\" ; ";
    b->action = "\"play\" \"mouse_click\" ; \"setLocalVarBool\" \"ui_hideBack\" 1 ; \"execnow\" \"set cod4mod_surv_list 1;set cod4mod_surv_hl 0;set cod4mod_surv_sel 0\" ; ";
    { // keyboard focus follows the item order: the new row goes right after Mission Select
        const size_t added = p.list.size() - p.count;
        std::vector<ui::Item*> row(p.list.end() - added, p.list.end());
        p.list.resize(p.count);
        p.list.insert(std::find(p.list.begin(), p.list.end(), mission) + 1, row.begin(), row.end());
    }

    // the screen: a dark backdrop over the main menu art, the title, the tiers of map pictures
    box(p, mission, -107, 0, 854, 480, 0.02f, 0.02f, 0.025f, 0.92f);
    box(p, mission, -107, 0, 854, 58, 0, 0, 0, 0.6f);
    label(p, mission, kGridX, 30, 300, "Survival", 0.55f, 1, 0.82f, 0.35f);
    label(p, mission, kGridX + 110, 32, 470, "Hold out against endless waves. Earn XP to open the next tier.", 0.25f, 0.78f, 0.78f, 0.78f);
    for (int t = 0; t < 4; ++t) p.tierHead[t] = label(p, mission, kGridX, kGridY + t * kTierH + 5, 370, "", 0.26f, 1, 0.82f, 0.35f);
    int column[4]{};
    p.maps.resize(kSurvivalMapCount);
    std::vector<ui::Item*> buttons;
    for (int k = 0; k < kSurvivalMapCount; ++k) {
        const SurvivalMap& s = kSurvivalMaps[k];
        const int t = s.tier - 1, c = column[t]++;
        const float x = kGridX + c * (kTileW + kGap), top = kGridY + t * kTierH + 16;
        const std::string key = std::to_string(k) + " ";
        const char* image = keep(p, std::string("loadscreen_mp_") + (s.map + 5));
        MapItems& mi = p.maps[k];
        mi.picture = picture(p, mission, x, top, kTileW, kTileH, material(image));
        box(p, mission, x, top + kTileH, kTileW, 15, 0, 0, 0, 0.75f);
        label(p, mission, x, top + kTileH + 1, kTileW, s.title, 0.25f, 0.95f, 0.95f, 0.95f, 9);
        mi.lock = label(p, mission, x, top + kTileH / 2 - 6, kTileW, "", 0.26f, 1, 0.45f, 0.4f, 9);
        ui::Item* frame = clone(p, mission, x - 2, top - 2, kTileW + 4, kTileH + 19);
        frame->window.staticFlags |= kDecoration;
        frame->window.border = 1;
        frame->window.borderSize = 2;
        frame->window.borderColor[0] = 1, frame->window.borderColor[1] = 0.82f, frame->window.borderColor[2] = 0.35f, frame->window.borderColor[3] = 1;
        onlyFor(frame, "cod4mod_surv_sel", keep(p, key));
        mi.button = clone(p, mission, x, top, kTileW, kTileH + 15);
        mi.button->onFocus = keep(p, "\"play\" \"mouse_over\" ; \"execnow\" \"set cod4mod_surv_sel " + std::to_string(k) + "\" ; ");
        buttons.push_back(mi.button);
        // details of this map, shown while it is highlighted
        const char* only = keep(p, key);
        const float px = kPanelX;
        onlyFor(picture(p, mission, px, kGridY, kPanelW, 100, material(image)), "cod4mod_surv_sel", only);
        onlyFor(label(p, mission, px, kGridY + 106, kPanelW, s.title, 0.42f, 1, 1, 1), "cod4mod_surv_sel", only);
        mi.tierLine = label(p, mission, px, kGridY + 129, kPanelW, keep(p, "Tier " + std::to_string(s.tier) + "   " + kTierDifficulty[t]), 0.27f, 1, 0.82f, 0.35f);
        onlyFor(mi.tierLine, "cod4mod_surv_sel", only);
        mi.best = label(p, mission, px + kPanelW, kGridY + 129, 0, "", 0.27f, 0.9f, 0.9f, 0.9f, 10);
        onlyFor(mi.best, "cod4mod_surv_sel", only);
        float ly = kGridY + 147;
        for (const std::string& line : wrap(s.place, 34)) onlyFor(label(p, mission, px, ly, kPanelW, keep(p, line), 0.25f, 0.92f, 0.92f, 0.92f), "cod4mod_surv_sel", only), ly += 13;
        ly += 4;
        for (const std::string& line : wrap(std::string("Enemies: ") + kTierEnemies[t], 34)) onlyFor(label(p, mission, px, ly, kPanelW, keep(p, line), 0.25f, 1, 0.65f, 0.52f), "cod4mod_surv_sel", only), ly += 13;
        mi.status = label(p, mission, px, ly + 5, kPanelW, "", 0.25f, 1, 1, 1);
        onlyFor(mi.status, "cod4mod_surv_sel", only);
    }
    // the player's rank: insignia, name, XP bar, next unlock
    const float ry = 368;
    box(p, mission, kPanelX - 6, ry - 6, kPanelW + 12, 62, 1, 1, 1, 0.06f);
    p.rankIcon = picture(p, mission, kPanelX, ry, 36, 36, nullptr);
    p.rankName = label(p, mission, kPanelX + 44, ry - 1, 160, "", 0.3f, 1, 1, 1);
    box(p, mission, kPanelX + 44, ry + 16, 150, 6, 0, 0, 0, 0.8f);
    p.xpFill = box(p, mission, kPanelX + 44, ry + 16, 1, 6, 1, 0.82f, 0.35f, 1);
    p.xpText = label(p, mission, kPanelX + 44, ry + 25, 160, "", 0.23f, 0.85f, 0.85f, 0.85f);
    p.next = label(p, mission, kPanelX, ry + 40, kPanelW, "", 0.24f, 0.55f, 1, 0.55f);
    ui::Item* back = clone(p, mission, kGridX, 420, 120);
    back->text = "Back";
    back->textAlign = 8;
    back->textAlignX = 0;
    back->onFocus = "\"play\" \"mouse_over\" ; \"execnow\" \"set cod4mod_surv_sel -1\" ; "; // no map lit: Enter now means Back
    back->action = "\"play\" \"mouse_click\" ; \"setLocalVarBool\" \"ui_hideBack\" 0 ; \"execnow\" \"set cod4mod_surv_list 0;set cod4mod_surv_sel -1\" ; ";
    label(p, mission, kGridX + 100, 420, 300, "Arrows or mouse: choose     Enter: deploy     Esc: back", 0.24f, 0.65f, 0.65f, 0.65f);
    // the keyboard goes through the buttons in item order (map order, then Back): the cursor skips decorations
    for (ui::Item& i : p.own) i.parent = m;
    p.onOpen = std::string("\"setLocalVarBool\" \"ui_hideBack\" 0 ; ") + (m->onOpen ? m->onOpen : "");
    m->onOpen = p.onOpen.c_str();
    m->onEsc = "\"setLocalVarBool\" \"ui_hideBack\" 0 ; \"execnow\" \"set cod4mod_surv_list 0;set cod4mod_surv_sel -1\" ; ";
    refreshSurvival(p);
    m->items = p.list.data();
    m->itemCount = static_cast<int>(p.list.size());
}

// ---- Survival HUD: CoD4 multiplayer's minimap in the top left corner instead of single player's compass strip ----
// The same owner-drawn parts as multiplayer's compass menu (ui_mp/compass_old.menu): frame, tickertape, map (the level's
// setMiniMap material), objectives (the armories), friendlies, enemies, helicopters, planes, the player.
struct Compass {
    ui::Menu* menu = nullptr;
    ui::Item** items = nullptr;
    int count = 0;
    ui::Rect rect{};
    std::vector<ui::Item*> list;
    std::deque<ui::Item> own;
    std::vector<ui::Item*> markers; // 24 enemy dots, 3 armories, 3 helicopters (survivalMarkers places them)
};
Compass* compass; // never freed: the menu keeps pointing at its items
} // namespace
void survivalCompass(bool on) {
    ui::Menu* m = static_cast<ui::Menu*>(gameAsset(21, "compass"));
    if (!m || !m->window.name || strcmp(m->window.name, "compass") || m->itemCount < 1) return;
    const bool patched = compass && compass->menu == m && m->items == compass->list.data();
    if (!on) {
        if (patched) m->items = compass->items, m->itemCount = compass->count, m->window.rect = compass->rect;
        return;
    }
    if (patched) return;
    compass = new Compass;
    Compass& c = *compass;
    c.menu = m, c.items = m->items, c.count = m->itemCount, c.rect = m->window.rect;
    const ui::Item* like = m->items[0]; // TickerBorder: an owner-drawn decoration
    struct Part { float x, y, w, h; int draw; const char* material; };
    // the frame is stretched to hold the heading strip inside it, over the map; SP's objective, enemy and vehicle layers are
    // left out (objectives bring distance labels; the markers below show enemies, armories and helicopters)
    for (const Part& part : {Part{-8, -4, 125, 143, 151, "minimap_background"}, Part{6, 3, 102, 14, 151, "minimap_tickertape_background"},
             Part{6, 6, 102, 9, 145, "minimap_tickertape"}, Part{6, 18, 102, 102, 159, "compass_map_default"},
             Part{6, 18, 102, 102, 150, "compassping_player"}}) {
        void* mat = part.material ? material(part.material) : nullptr;
        if (part.material && !mat) continue;
        c.own.push_back(*like);
        ui::Item* i = &c.own.back();
        i->window.rect = i->window.rectClient = {part.x, part.y, part.w, part.h, 0, 0};
        i->window.ownerDraw = part.draw;
        i->window.background = mat;
        i->window.name = "";
        for (float& f : i->window.foreColor) f = 1;
        c.list.push_back(i);
    }
    // the markers go under the player's arrow: the script's HUD elements would be drawn under the minimap
    ui::Item* player = c.list.back();
    c.list.pop_back();
    struct Marker { const char* material; float w, h, r, g, b; int count; };
    // the armories by type: weapons (a rifle), equipment (a grenade), air support (a jet)
    for (const Marker& k : {Marker{"white", 4, 4, 1, 0.15f, 0.1f, 24}, Marker{"surv_mm_weapons", 18, 9, 1, 1, 1, 1}, Marker{"surv_mm_equipment", 11, 11, 1, 1, 1, 1},
             Marker{"compass_objpoint_airstrike", 13, 13, 1, 1, 1, 1}, Marker{"compass_objpoint_helicopter", 16, 16, 1, 1, 1, 3}}) {
        void* mat = material(k.material);
        for (int n = 0; n < k.count; ++n) {
            c.own.push_back(*like);
            ui::Item* i = &c.own.back();
            i->window.ownerDraw = 151; // the compass back: paints the item's material (the HUD paints owner-drawn items only)
            i->window.background = mat;
            i->window.rect = i->window.rectClient = {-1000, 0, k.w, k.h, 0, 0};
            i->window.name = "";
            i->window.foreColor[0] = k.r, i->window.foreColor[1] = k.g, i->window.foreColor[2] = k.b, i->window.foreColor[3] = 1;
            c.list.push_back(i);
            c.markers.push_back(i);
        }
    }
    c.list.push_back(player);
    m->window.rect = {4, 4, 125, 125, 1, 1}; // top left, as in multiplayer
    m->items = c.list.data();
    m->itemCount = static_cast<int>(c.list.size());
    modLog("[mod] survival minimap: " + std::to_string(c.list.size()) + " parts\n");
}
// ---- Survival pause menu and end screen ----
// In Survival the pause menu's Restart Level and Save and Quit become Restart Survival and Quit to Main Menu. At the end
// of a run the script asks for the end screen ("endmenu"): the pause menu gets MW3's two buttons under the run summary
// instead, Play Again and Main Menu, and the script opens it (mouse, arrows and Enter work, Esc is Main Menu). Restart
// and Play Again run cod4mod_surv_again ("devmap <level>", set by the script). Every level start puts it back as it was.
struct EndScreen {
    ui::Menu* menu = nullptr;
    ui::Menu saved{};
    std::vector<ui::Item*> pause, end;
    std::deque<ui::Item> own;
};
EndScreen* endScreen; // never freed, as the compass
static const char* againAction = "\"play\" \"mouse_click\" ; \"close\" \"pausedmenu\" ; \"exec\" \"vstr cod4mod_surv_again\" ; ";
static const char* quitAction = "\"play\" \"mouse_click\" ; \"close\" \"pausedmenu\" ; \"exec\" \"disconnect\" ; ";
static ui::Item* button(EndScreen& e, const ui::Item* like, const char* text, const char* action) {
    e.own.push_back(*like);
    ui::Item* i = &e.own.back();
    i->window.name = "";
    i->visible.count = 0; // always shown
    i->text = text;
    i->action = action;
    return i;
}
void survivalEndMenu(int mode) {
    ui::Menu* m = static_cast<ui::Menu*>(gameAsset(21, "pausedmenu"));
    if (!m) return;
    if ((!m->window.name || strcmp(m->window.name, "pausedmenu") || m->itemCount != 11) && !(endScreen && endScreen->menu == m)) return;
    const bool patched = endScreen && endScreen->menu == m;
    if (patched && mode == 1 && m->items == endScreen->pause.data()) return; // already (each level start asks)
    if (patched) *m = endScreen->saved;
    if (!mode) {
        if (endScreen) endScreen->menu = nullptr;
        return;
    }
    if (!patched) {
        if (!endScreen) endScreen = new EndScreen;
        EndScreen& e = *endScreen;
        e.menu = m, e.saved = *m;
        e.pause.clear(), e.end.clear(), e.own.clear();
        // pause: the caption, Resume Game, Controls, Options, then the two Survival rows where Restart Level and Save and Quit were
        for (int k : {0, 2, 4, 5}) e.pause.push_back(m->items[k]);
        ui::Item* restart = button(e, m->items[6], "Restart Survival", againAction);
        ui::Item* quit = button(e, m->items[6], "Quit to Main Menu", quitAction);
        quit->window.rect.y = quit->window.rectClient.y = m->items[8]->window.rect.y;
        e.pause.push_back(restart), e.pause.push_back(quit);
        float y = 392;
        for (const char* text : {"Play Again", "Main Menu"}) {
            ui::Item* i = button(e, m->items[2], text, text[0] == 'P' ? againAction : quitAction);
            i->window.rect = i->window.rectClient = {-90, y, 180, 24, 2, 0}; // centred, under the summary
            i->window.style = 1; // a dark bar behind each button
            i->window.backColor[0] = i->window.backColor[1] = i->window.backColor[2] = 0, i->window.backColor[3] = 0.6f;
            i->textAlign = 9, i->textAlignX = 0, i->textAlignY = 0, i->textScale = 0.45f;
            e.end.push_back(i);
            y += 30;
        }
    }
    EndScreen& e = *endScreen;
    std::vector<ui::Item*>& list = mode == 2 ? e.end : e.pause;
    m->items = list.data();
    m->itemCount = static_cast<int>(list.size());
    if (mode == 2) {
        m->onOpen = "\"focusfirst\" ; ";
        m->onClose = "";
        m->onEsc = quitAction;
    }
    modLog(mode == 2 ? "[mod] survival end menu ready\n" : "[mod] survival pause menu\n");
}

// "mm <kind> <x> <y> ...": the minimap's markers from the script, x and y in pixels from the map's middle (the player).
// Kinds: d an enemy dot, a0 a1 a2 the armories, h a helicopter. The ones not named hide.
void survivalMarkers(const char* s) {
    if (!compass || compass->markers.size() != 30) return;
    for (ui::Item* i : compass->markers) i->window.rect.x = i->window.rectClient.x = -1000;
    int dots = 0, helis = 0;
    char kind[4];
    float x, y;
    int used;
    for (s += 2; sscanf_s(s, " %3s %f %f%n", kind, static_cast<unsigned>(sizeof kind), &x, &y, &used) == 3; s += used) {
        int at = -1;
        if (kind[0] == 'd' && dots < 24) at = dots++;
        else if (kind[0] == 'a' && kind[1] >= '0' && kind[1] <= '2') at = 24 + kind[1] - '0';
        else if (kind[0] == 'h' && helis < 3) at = 27 + helis++;
        if (at < 0) continue;
        ui::Window& w = compass->markers[at]->window;
        w.rect.x = w.rectClient.x = 57 + x - w.rect.w / 2; // the map part is 102 x 102 at 6, 18 in the menu
        w.rect.y = w.rectClient.y = 69 + y - w.rect.h / 2;
    }
}
namespace {

void __cdecl open(void* dc, ui::Menu* menu) {
    const char* name = menu && menu->window.name ? menu->window.name : "";
    if (!strcmp(name, "popmenu_difficulty")) {
        if (panel && menu->items == panel->list.data()) restore(menu); // a zone that loads again brings it back unpatched
        addText("set cod4mod_enemy 0");
        const std::string map = gameDvar("ui_load_level");
        if (hasMode("enemy", map) && expected(menu)) show(menu, true);
    } else if (!strcmp(name, "main_text")) {
        addText("set cod4mod_enemy 0;set cod4mod_surv_list 0;set cod4mod_surv_hl 0;set cod4mod_surv_sel -1;set mis_01 20;set cheat_points 30"); // every mission, arcade mode and cheat
        loadScreenAssets(); // pictures and fonts of the Survival loading screen (the mod zone is loaded by now)
        survivalMenu(menu);
    }
    openOriginal(dc, menu);
}
} // namespace

void installMenu() {
    if (MH_CreateHook(reinterpret_cast<void*>(0x56D530), reinterpret_cast<void*>(open), reinterpret_cast<void**>(&openOriginal)) == MH_OK)
        MH_EnableHook(reinterpret_cast<void*>(0x56D530));
}
