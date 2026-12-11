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
    // CoD4's game messages (pickups, "Not enough ammo") are drawn top left, where the minimap is: below it in Survival
    if (ui::Menu* msg = static_cast<ui::Menu*>(gameAsset(21, "gamemessages")))
        if (msg->window.name && !strcmp(msg->window.name, "gamemessages")) msg->window.rect.y = on ? 150.0f : 10.0f;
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
    // the armories by type: dark contrast backing tiles (24..26) then MW3-tinted icons (27..29), plus enemies (0..23) and helis (30..32)
    for (const Marker& k : {Marker{"white", 4, 4, 1, 0.15f, 0.1f, 24},
             Marker{"white", 19, 12, 0.05f, 0.07f, 0.10f, 1}, Marker{"white", 15, 15, 0.05f, 0.07f, 0.10f, 1}, Marker{"white", 15, 15, 0.05f, 0.07f, 0.10f, 1},
             Marker{"surv_mm_weapons", 16, 8, 1.0f, 0.86f, 0.30f, 1}, Marker{"surv_mm_equipment", 11, 11, 0.45f, 1.0f, 0.55f, 1},
             Marker{"compass_objpoint_airstrike", 12, 12, 0.45f, 0.82f, 1.0f, 1}, Marker{"compass_objpoint_helicopter", 16, 16, 1, 1, 1, 3}}) {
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
    if (patched) { const unsigned open = m->window.dynamicFlags; const int cursor = m->cursorItem; *m = endScreen->saved; m->window.dynamicFlags = open, m->cursorItem = cursor; } // still open or not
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

// ---- Survival armory: MW3's buy menu with the mouse (the pause menu's mode 3) ----
// The script sends the rows ("armrow <i> name^cost^state^icon^description") and then the header ("armory <a>|<cash>|<title>|
// <result line>|<rows>"), opens the pause menu and buys what is clicked: a row's action sets cod4mod_surv_buy to its number,
// Back, Esc or closing set it to "close". The highlighted row (mouse or arrows) fills the panel on the right: picture, name,
// description, price. Rows the player cannot buy yet are grey.
struct ArmoryRow { std::string name, cost, state, icon, desc; };
struct Armory {
    std::deque<ui::Item> own;
    std::vector<ui::Item*> list, rows, costs, tabs;
    std::string tabKey; // the tab names the items were built for
    std::deque<std::string> text;    // the strings the items point at
    std::deque<std::string> actions; // the rows' actions (kept while the items live)
    std::vector<ArmoryRow> data;
    ui::Item *title = nullptr, *cash = nullptr, *info = nullptr, *pic = nullptr, *picName = nullptr, *picDesc = nullptr, *picCost = nullptr;
    int shown = -2;
};
static Armory armory;
static const char* keep(const std::string& s) { armory.text.push_back(s); return armory.text.back().c_str(); }
void survivalArmoryRow(const char* s) {
    int i = atoi(s);
    const char* p = strchr(s, ' ');
    if (i < 0 || i > 40 || !p) return;
    std::vector<std::string> f;
    std::string cur;
    for (++p; ; ++p) {
        if (!*p || *p == '^') { f.push_back(cur); cur.clear(); if (!*p) break; }
        else cur += *p;
    }
    f.resize(5);
    if (static_cast<int>(armory.data.size()) <= i) armory.data.resize(i + 1);
    armory.data[i] = {f[0], f[1], f[2], f[3], f[4]};
}
static ui::Item* armoryItem(const ui::Item* like, float x, float y, float w, float h, const char* text, float scale, int align) {
    armory.own.push_back(*like);
    ui::Item* i = &armory.own.back();
    i->window.name = "";
    i->visible.count = 0;
    i->window.rect = i->window.rectClient = {x, y, w, h, 2, 0}; // from the screen's middle, as the end screen's buttons
    i->text = text;
    i->textScale = scale;
    i->textAlign = align, i->textAlignX = align == 10 ? -6.0f : align == 8 ? 6.0f : 0, i->textAlignY = 0;
    i->action = i->onFocus = i->leaveFocus = i->mouseEnter = i->mouseExit = nullptr;
    armory.list.push_back(i);
    return i;
}
void survivalArmory(const char* s) {
    ui::Menu* m = static_cast<ui::Menu*>(gameAsset(21, "pausedmenu"));
    if (!m) return;
    if (!endScreen || endScreen->menu != m) survivalEndMenu(1); // patched (and saved) as Survival's pause menu first, once:
    if (!endScreen || endScreen->menu != m) return;              // again would restore the open menu's state and hide it
    std::vector<std::string> f;
    std::string cur;
    for (; ; ++s) {
        if (!*s || *s == '|') { f.push_back(cur); cur.clear(); if (!*s) break; }
        else cur += *s;
    }
    f.resize(7); // a|cash|title|result|rows|tabs (name^name^...)|active tab
    const int count = (std::min)(atoi(f[4].c_str()), static_cast<int>(armory.data.size()));
    std::vector<std::string> tabNames;
    if (!f[5].empty()) {
        std::string t;
        for (const char* c = f[5].c_str(); ; ++c) {
            if (!*c || *c == '^') { tabNames.push_back(t); t.clear(); if (!*c) break; }
            else t += *c;
        }
    }
    const int activeTab = atoi(f[6].c_str());
    const bool rebuild = static_cast<int>(armory.rows.size()) != count || !armory.title || armory.title->text != armory.text.front().c_str() || f[2] != armory.text.front() ||
                         f[5] != armory.tabKey;
    static ui::Item decoT, pressT; // the "Paused" caption (a decoration) and Resume Game (a button), copied before the menu shows ours
    if (m->items != armory.list.data() || armory.list.empty()) decoT = *m->items[0], pressT = *m->items[2];
    const ui::Item* deco = &decoT;
    const ui::Item* press = &pressT;
    if (rebuild) {
        armory.own.clear(), armory.list.clear(), armory.rows.clear(), armory.costs.clear(), armory.tabs.clear(), armory.text.clear(), armory.actions.clear();
        armory.tabKey = f[5];
        keep(f[2]);
        ui::Item* back = armoryItem(deco, -310, 56, 620, 372, "", 0.3f, 8);
        back->window.style = 1;
        back->window.backColor[0] = 0.04f, back->window.backColor[1] = 0.05f, back->window.backColor[2] = 0.07f, back->window.backColor[3] = 0.90f;
        armory.title = armoryItem(deco, -310, 56, 620, 30, armory.text.front().c_str(), 0.42f, 8);
        armory.title->window.style = 1;
        armory.title->window.backColor[0] = 0.11f, armory.title->window.backColor[1] = 0.13f, armory.title->window.backColor[2] = 0.17f, armory.title->window.backColor[3] = 0.96f;
        ui::Item* accent = armoryItem(deco, -310, 86, 620, 2, "", 0.1f, 8);
        accent->window.style = 1;
        accent->window.backColor[0] = 0.85f, accent->window.backColor[1] = 0.65f, accent->window.backColor[2] = 0.2f, accent->window.backColor[3] = 0.95f;
        armory.cash = armoryItem(deco, 110, 56, 200, 30, "", 0.38f, 10);
        armory.cash->window.foreColor[0] = 0.55f, armory.cash->window.foreColor[1] = 1.0f, armory.cash->window.foreColor[2] = 0.55f, armory.cash->window.foreColor[3] = 1.0f;
        const float top = tabNames.empty() ? 94.0f : 118.0f;
        const int perCol = tabNames.empty() ? 13 : 12;
        for (int r = 0; r < count; ++r) {
            const float x = -302.0f + (r / perCol) * 194, y = top + (r % perCol) * 22;
            ui::Item* row = armoryItem(press, x, y, 188, 20, "", 0.28f, 8);
            row->window.style = 1;
            row->window.backColor[0] = row->window.backColor[1] = row->window.backColor[2] = 0.2f, row->window.backColor[3] = 0.6f;
            armory.actions.push_back("\"play\" \"mouse_click\" ; \"execnow\" \"set cod4mod_surv_buy " + std::to_string(r) + "\" ; ");
            row->action = armory.actions.back().c_str();
            armory.rows.push_back(row);
            armory.costs.push_back(armoryItem(deco, x, y, 188, 20, "", 0.26f, 10));
        }
        // MW3's weapon armory: a tab per weapon class and the upgrades of the gun in hand (after the rows: the keys start on the first row)
        const float tabW = tabNames.empty() ? 0 : (std::min)(110.0f, 604.0f / tabNames.size());
        for (size_t t = 0; t < tabNames.size(); ++t) {
            ui::Item* tab = armoryItem(press, -302.0f + t * tabW, 92, tabW - 4, 20, keep(tabNames[t]), 0.25f, 9);
            tab->window.style = 1;
            armory.actions.push_back("\"play\" \"mouse_click\" ; \"execnow\" \"set cod4mod_surv_buy t" + std::to_string(t) + "\" ; ");
            tab->action = armory.actions.back().c_str();
            armory.tabs.push_back(tab);
        }
        ui::Item* panel = armoryItem(deco, 92, top, 212, 386 - top, "", 0.3f, 8);
        panel->window.style = 1;
        panel->window.backColor[0] = 0.09f, panel->window.backColor[1] = 0.10f, panel->window.backColor[2] = 0.13f, panel->window.backColor[3] = 0.88f;
        ui::Item* picBox = armoryItem(deco, 100, top + 8, 196, 92, "", 0.3f, 8);
        picBox->window.style = 1;
        picBox->window.backColor[0] = 0.05f, picBox->window.backColor[1] = 0.06f, picBox->window.backColor[2] = 0.08f, picBox->window.backColor[3] = 0.92f;
        armory.pic = armoryItem(deco, 102, top + 10, 192, 88, "", 0.3f, 8);
        armory.pic->window.style = 3; // the item's picture
        armory.pic->window.background = nullptr;
        armory.pic->window.rect.w = armory.pic->window.rectClient.w = 0; // nothing until a row is highlighted
        for (float& c : armory.pic->window.foreColor) c = 1;
        armory.picName = armoryItem(deco, 96, top + 108, 204, 24, "", 0.36f, 9);
        armory.picDesc = armoryItem(deco, 96, top + 136, 204, 42, "", 0.25f, 9);
        armory.picCost = armoryItem(deco, 96, top + 184, 204, 24, "", 0.34f, 9);
        armory.info = armoryItem(deco, -310, 398, 400, 24, "", 0.3f, 8);
        ui::Item* backButton = armoryItem(press, 200, 396, 104, 26, "Back", 0.34f, 9);
        backButton->window.style = 1;
        backButton->window.backColor[0] = backButton->window.backColor[1] = backButton->window.backColor[2] = 0.2f, backButton->window.backColor[3] = 0.8f;
        backButton->action = "\"play\" \"mouse_click\" ; \"close\" \"pausedmenu\" ; ";
        for (ui::Item* i : armory.list) i->parent = m;
        armory.shown = -2;
    }
    for (size_t t = 0; t < armory.tabs.size(); ++t) { // the open tab amber, the others grey
        float* b = armory.tabs[t]->window.backColor;
        const bool on = static_cast<int>(t) == activeTab;
        b[0] = on ? 0.75f : 0.22f, b[1] = on ? 0.6f : 0.22f, b[2] = on ? 0.2f : 0.22f, b[3] = 0.85f;
    }
    if (count == 0) armory.pic->window.background = nullptr, armory.pic->window.rect.w = armory.pic->window.rectClient.w = 0, armory.picName->text = armory.picDesc->text = armory.picCost->text = "";
    armory.cash->text = keep("$" + f[1]);
    armory.info->text = keep(f[3]);
    for (int r = 0; r < count; ++r) {
        const ArmoryRow& d = armory.data[r];
        armory.rows[r]->text = keep(d.name);
        armory.costs[r]->text = keep(d.state.empty() ? "$" + d.cost : d.state == "AMMO" || d.state == "OWNED" ? d.state + "  $" + d.cost : d.state);
        const bool can = d.state.empty() || d.state == "AMMO" || d.state == "OWNED";
        for (ui::Item* i : {armory.rows[r], armory.costs[r]}) {
            i->window.foreColor[0] = i->window.foreColor[1] = i->window.foreColor[2] = can ? 1.0f : 0.5f, i->window.foreColor[3] = 1;
            if (i == armory.costs[r] && can) i->window.foreColor[0] = 0.55f, i->window.foreColor[2] = 0.55f; // prices in money green
        }
    }
    armory.shown = -2; // the panel again
    if (armory.text.size() > 4000) armory.text.erase(armory.text.begin() + 1, armory.text.begin() + 1000); // old texts nothing shows
    m->items = armory.list.data();
    m->itemCount = static_cast<int>(armory.list.size());
    if (m->cursorItem >= m->itemCount) m->cursorItem = 0;
    m->onOpen = "\"focusfirst\" ; ";
    m->onClose = "\"execnow\" \"set cod4mod_surv_buy close\" ; ";
    m->onEsc = "\"close\" \"pausedmenu\" ; ";
}
// Exact native aspect ratio and dimensions of a CoD4 Material's first GfxImage (iw3sp 1.7: Material+68 -> TextureDef*, TextureDef+8 -> GfxImage*, GfxImage+24/26 -> width/height).
static float materialAspect(void* mat, int& outW, int& outH) {
    outW = 128, outH = 64;
    if (!mat || IsBadReadPtr(mat, 72)) return 1.0f;
    const char* m = static_cast<const char*>(mat);
    const char* tex = *reinterpret_cast<const char* const*>(m + 68);
    if (!tex || IsBadReadPtr(tex, 12)) return 1.0f;
    const char* img = *reinterpret_cast<const char* const*>(tex + 8);
    if (!img || IsBadReadPtr(img, 36)) return 1.0f;
    const int w = *reinterpret_cast<const unsigned short*>(img + 24);
    const int h = *reinterpret_cast<const unsigned short*>(img + 26);
    if (w <= 0 || h <= 0) return 1.0f;
    outW = w, outH = h;
    return static_cast<float>(w) / static_cast<float>(h);
}

// per frame: the highlighted row fills the panel
static void armoryFrame() {
    if (!endScreen || !endScreen->menu || endScreen->menu->items != armory.list.data() || armory.rows.empty()) return;
    int focus = -1;
    for (size_t r = 0; r < armory.rows.size(); ++r) {
        float* back = armory.rows[r]->window.backColor;
        const bool on = (armory.rows[r]->window.dynamicFlags & 2) != 0; // WINDOW_HASFOCUS: the mouse or the arrow keys
        if (on) focus = static_cast<int>(r);
        back[0] = on ? 0.78f : 0.14f, back[1] = on ? 0.58f : 0.16f, back[2] = on ? 0.16f : 0.20f, back[3] = on ? 0.78f : 0.65f; // MW3's amber bar
    }
    if (focus < 0 || focus == armory.shown || focus >= static_cast<int>(armory.data.size())) return;
    armory.shown = focus;
    const ArmoryRow& d = armory.data[focus];
    armory.pic->window.background = d.icon.empty() ? nullptr : material(d.icon.c_str());
    if (armory.pic->window.background) {
        const int sw = *reinterpret_cast<const int*>(0x720080), sh = *reinterpret_cast<const int*>(0x720084);
        float ws = (sw > 0 && sh > 0) ? (4.0f / 3.0f) / (static_cast<float>(sw) / static_cast<float>(sh)) : 1.0f;
        if (ws < 0.5f) ws = 0.5f; else if (ws > 1.2f) ws = 1.2f;
        int texW = 128, texH = 64;
        const float nativeRatio = materialAspect(armory.pic->window.background, texW, texH);
        const float boxX = 102.0f, boxY = (armory.tabs.empty() ? 94.0f : 118.0f) + 10.0f, boxW = 192.0f, boxH = 88.0f;
        const float maxW = (std::min)(156.0f, static_cast<float>(texW) * 1.75f * ws);
        const float maxH = (std::min)(74.0f, static_cast<float>(texH) * 1.75f);
        const float ratio = nativeRatio * ws;
        float w = maxW, h = w / ratio;
        if (h > maxH) { h = maxH; w = h * ratio; }
        const float x = boxX + (boxW - w) * 0.5f, y = boxY + (boxH - h) * 0.5f;
        armory.pic->window.rect.x = armory.pic->window.rectClient.x = x;
        armory.pic->window.rect.y = armory.pic->window.rectClient.y = y;
        armory.pic->window.rect.w = armory.pic->window.rectClient.w = w;
        armory.pic->window.rect.h = armory.pic->window.rectClient.h = h;
    } else {
        armory.pic->window.rect.w = armory.pic->window.rectClient.w = 0.0f;
    }
    armory.picName->text = keep(d.name);
    armory.picDesc->text = keep(d.desc);
    const bool can = d.state.empty() || d.state == "AMMO" || d.state == "OWNED";
    armory.picCost->text = keep(can ? "$" + d.cost : d.state);
    armory.picCost->window.foreColor[0] = can ? 0.55f : 0.65f;
    armory.picCost->window.foreColor[1] = can ? 1.0f : 0.65f;
    armory.picCost->window.foreColor[2] = can ? 0.55f : 0.65f;
    armory.picCost->window.foreColor[3] = 1.0f;
}

// "mm <kind> <x> <y> ...": the minimap's markers from the script, x and y in pixels from the map's middle (the player).
// Kinds: d an enemy dot, a0 a1 a2 the armories, h a helicopter. The ones not named hide.
// "mmw <kind> <x> <y> ...": the same markers by world position; survivalFrame places them every frame from the current view
// (cg.refdef: vieworg 0x720090, viewaxis 0x72009C), so they follow each turn and step at once. The script names them 10
// times a second, which is often enough for what moves on its own (enemies, helicopters).
struct WorldMark { int at; float x, y; };
static WorldMark worldBuf[2][33];
static int worldCountBuf[2] = {-1, -1};
static volatile LONG worldIdx;
static void placeMarker(int at, float x, float y) {
    ui::Window& w = compass->markers[at]->window;
    w.rect.x = w.rectClient.x = 57 + x - w.rect.w / 2; // the map part is 102 x 102 at 6, 18 in the menu
    w.rect.y = w.rectClient.y = 69 + y - w.rect.h / 2;
}
#ifdef COD4MOD_TEST
static int turnFrames = -1;
static DWORD turnTime;
static float turnX, turnY;
void survivalTurnMark() {
    if (!compass || compass->markers.size() != 33) return;
    turnX = compass->markers[29]->window.rect.x, turnY = compass->markers[29]->window.rect.y, turnTime = GetTickCount(), turnFrames = 0;
}
#endif
void survivalFrame() {
    armoryFrame();
    const float* org = reinterpret_cast<const float*>(0x720090);  // cg.refdef.vieworg
    const float* axis = reinterpret_cast<const float*>(0x72009C); // cg.refdef.viewaxis[0], forward
    if (!compass || compass->markers.size() != 33) return;
    const float flat = sqrtf(axis[0] * axis[0] + axis[1] * axis[1]);
#ifdef COD4MOD_TEST
    if (turnFrames >= 0) { // test: frames and ms from the script's turn ("mmturn") until armory 2's marker moves
        static float viewX, viewY;
        static int viewFrame;
        if (turnFrames == 0) viewX = axis[0], viewY = axis[1], viewFrame = -1;
        else if (viewFrame < 0 && axis[0] * viewX + axis[1] * viewY < 0.7f) viewFrame = turnFrames; // the view itself turned
        const ui::Window& a2 = compass->markers[29]->window;
        if (fabsf(a2.rect.x - turnX) > 4 || fabsf(a2.rect.y - turnY) > 4) {
            modLog("[test] minimap followed the turn after " + std::to_string(turnFrames) + " frames, " + std::to_string(GetTickCount() - turnTime) +
                   " ms; the view turned at frame " + std::to_string(viewFrame) + "\n");
            turnFrames = -1;
        } else if (++turnFrames > 300) modLog("[test] minimap did not follow the turn\n"), turnFrames = -1;
    }
#endif
    const LONG cur = worldIdx;
    const int n = worldCountBuf[cur];
    if (n < 0 || flat < 0.01f) return;
    static const char* range = nullptr; // compassMaxRange's dvar_t (value at +0xC), found once by name (Dvar_FindVar)
    if (!range) range = reinterpret_cast<const char* (*)(const char*)>(0x587B00)("compassMaxRange");
    const float r = range && *reinterpret_cast<const float*>(range + 0xC) > 0 ? *reinterpret_cast<const float*>(range + 0xC) : 3500;
    const float fx = axis[0] / flat, fy = axis[1] / flat, scale = 102.0f / r;
    for (ui::Item* i : compass->markers) i->window.rect.x = i->window.rectClient.x = -1000;
    for (int k = 0; k < n; ++k) {
        const WorldMark& m = worldBuf[cur][k];
        const float dx = m.x - org[0], dy = m.y - org[1];
        float x = (dx * fy - dy * fx) * scale, y = -(dx * fx + dy * fy) * scale;
        const float edge = fmaxf(fabsf(x), fabsf(y));
        if (edge > 47)
            x = x * 47 / edge, y = y * 47 / edge; // all markers (including far remaining enemies) stay clamped to the edge
        placeMarker(m.at, x, y);
        if (m.at >= 27 && m.at <= 29) placeMarker(m.at - 3, x, y); // dark backing tile behind each armory icon
    }
#ifdef COD4MOD_TEST
    static DWORD lastLog;
    if (GetTickCount() - lastLog > 2000) {
        lastLog = GetTickCount();
        std::string s = "[test] minimap r " + std::to_string(r) + " marks " + std::to_string(n) + ":";
        for (int k = 0; k < n; ++k) {
            const ui::Window& w = compass->markers[worldBuf[cur][k].at]->window;
            s += " " + std::to_string(worldBuf[cur][k].at) + "@" + std::to_string(static_cast<int>(w.rect.x)) + "," + std::to_string(static_cast<int>(w.rect.y)) +
                 (w.background ? "" : "(no material)");
        }
        modLog(s + "\n");
    }
#endif
}
void survivalMarkers(const char* s) {
    if (!compass || compass->markers.size() != 33) return;
    if (!strncmp(s, "mmw", 3)) {
        const LONG next = 1 - worldIdx;
        int dots = 0, helis = 0, n = 0, used;
        char kind[4];
        float x, y;
        for (s += 3; n < 30 && sscanf_s(s, " %3s %f %f%n", kind, static_cast<unsigned>(sizeof kind), &x, &y, &used) == 3; s += used) {
            int at = -1;
            if (kind[0] == 'd' && dots < 24) at = dots++;
            else if (kind[0] == 'a' && kind[1] >= '0' && kind[1] <= '2') at = 27 + kind[1] - '0';
            else if (kind[0] == 'h' && helis < 3) at = 30 + helis++;
            if (at >= 0) worldBuf[next][n++] = {at, x, y};
        }
        worldCountBuf[next] = n;
        InterlockedExchange(&worldIdx, next);
        return;
    }
    worldCountBuf[worldIdx] = -1;
    for (ui::Item* i : compass->markers) i->window.rect.x = i->window.rectClient.x = -1000;
    int dots = 0, helis = 0;
    char kind[4];
    float x, y;
    int used;
    for (s += 2; sscanf_s(s, " %3s %f %f%n", kind, static_cast<unsigned>(sizeof kind), &x, &y, &used) == 3; s += used) {
        int at = -1;
        if (kind[0] == 'd' && dots < 24) at = dots++;
        else if (kind[0] == 'a' && kind[1] >= '0' && kind[1] <= '2') at = 27 + kind[1] - '0';
        else if (kind[0] == 'h' && helis < 3) at = 30 + helis++;
        if (at < 0) continue;
        placeMarker(at, x, y);
        if (at >= 27 && at <= 29) placeMarker(at - 3, x, y);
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
