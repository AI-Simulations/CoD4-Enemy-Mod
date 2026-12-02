// Adds "Play as" to the mission select's difficulty window, for the missions that have an enemy mode.
#include <windows.h>
#include <cstring>
#include <deque>
#include <vector>
#include "MinHook.h"
#include "menu.h"
#include "mod.h"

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
void show(ui::Menu* m) {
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
    text(add(p, m->items[kRows], kRow), "Play as: Player", "0 ");
    text(add(p, m->items[kRows], kRow), "Play as: Enemy", "1 ");
    ui::Item* b = add(p, m->items[kRows], kRow);
    b->window.name = "cod4mod_role";
    b->textExp = {};
    b->text = "";
    b->dvarTest = b->enableDvar = nullptr;
    b->dvarFlags = 0;
    b->action = "\"play\" \"mouse_click\" ; \"execnow\" \"toggle cod4mod_enemy 0 1\" ; ";
    b->onFocus = "\"play\" \"mouse_submenu_over\" ; \"setLocalVarInt\" \"ui_highlight\" 0 ; \"show\" \"cod4mod_focus\" ; ";
    b->leaveFocus = "\"hide\" \"cod4mod_focus\" ; ";
    ui::Item* d = add(p, m->items[7], 0);
    d->rectY = m->items[7]->rectY;
    d->window.name = "cod4mod_focus";
    d->visible = {};
    d->textExp = {};
    d->text = "Enemy: hunt the player. When your soldier dies, another takes over.";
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

void __cdecl open(void* dc, ui::Menu* menu) {
    const char* name = menu && menu->window.name ? menu->window.name : "";
    if (!strcmp(name, "popmenu_difficulty")) {
        if (panel && menu->items == panel->list.data()) restore(menu); // a zone that loads again brings it back unpatched
        addText("set cod4mod_enemy 0");
        if (hasEnemyMode(gameDvar("ui_load_level")) && expected(menu)) show(menu);
    } else if (!strcmp(name, "main_text")) addText("set cod4mod_enemy 0;set mis_01 20;set cheat_points 30"); // every mission, arcade mode and cheat
    openOriginal(dc, menu);
}
} // namespace

void installMenu() {
    if (MH_CreateHook(reinterpret_cast<void*>(0x56D530), reinterpret_cast<void*>(open), reinterpret_cast<void**>(&openOriginal)) == MH_OK)
        MH_EnableHook(reinterpret_cast<void*>(0x56D530));
}
