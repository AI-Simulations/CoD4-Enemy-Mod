// Call of Duty 4 single player 1.7: "play as the enemy". Loaded as d3d9.dll by iw3sp.exe.
//  - feeds the game patched scripts from <game>\enemy\<map>\ while dvar cod4mod_enemy is 1
//  - gives those scripts what the engine does not offer (see command())
//  - adds the "Play as" row to the mission select's difficulty window (menu.cpp)
#include <windows.h>
#include <cstdio>
#include <cstring>
#include <map>
#include <string>
#include "MinHook.h"
#include "mod.h"

#ifdef COD4MOD_TEST
void botCommand(const char*); double recordTime();
#endif
void deviceCreated(void* d3d);
void zoneOpened(const char* name, HANDLE file);
void levelStarted();

namespace {
constexpr unsigned kEntities = 0xC81418, kEntitySize = 0x274, kFlags = 0x130, kSentient = 0x108, kHandlers = 0x6DE8F0, kHandlerSize = 0x2C;
constexpr int kRawFile = 0x1F, kTriggerMultiple = 4, kAxis = 1, kAllies = 2;
struct RawFile { const char* name; int len; const char* buffer; };
struct Dvar { const char *name, *description; unsigned short flags; unsigned char type; bool modified; union { bool enabled; int integer; const char* string; } current; };
const auto findDvar = reinterpret_cast<Dvar* (*)(const char*)>(0x587B00);
const auto findAsset = reinterpret_cast<RawFile* (*)(int, const char*)>(0x45AD10);

std::string gameDir;
std::map<std::string, std::string> loaded; // script text: the game keeps pointing at it

int dvarInt(const char* name) {
    const Dvar* d = findDvar(name);
    return !d ? 0 : d->type == 7 ? atoi(d->current.string) : d->type == 0 ? d->current.enabled : d->current.integer;
}
std::string dvarString(const char* name) {
    const Dvar* d = findDvar(name);
    return d && d->type == 7 && d->current.string ? d->current.string : "";
}
int* entity(unsigned n) { return reinterpret_cast<int*>(kEntities + n * kEntitySize); }
int& field(int* e, unsigned offset) { return *reinterpret_cast<int*>(reinterpret_cast<char*>(e) + offset); }

// The crosshair turns red over an enemy: it would give the hidden snipers away.
void redCrosshair(bool on) {
    if (Dvar* d = findDvar("cg_crosshairEnemyColor")) d->current.enabled = on;
}

// The console's cheats (god, notarget, give all...) work in every mission, however it was started or loaded.
void allowCheats() {
    if (Dvar* d = findDvar("sv_cheats")) d->current.enabled = true;
}

// cod4mod_enemy: 0 campaign, 1 play as the enemy (scripts from enemy\<map>\), 2 Survival (survival\<map>\, then survival\common\).
FILE* modScript(const char* name, std::string& path) {
    const int mode = dvarInt("cod4mod_enemy");
    if (mode != 1 && mode != 2) return nullptr;
    const std::string root = gameDir + (mode == 1 ? "enemy\\" : "survival\\");
    FILE* f = nullptr;
    for (const std::string& folder : {dvarString("mapname"), std::string(mode == 2 ? "common" : "")}) {
        if (folder.empty()) continue;
        path = root + folder + "\\" + name;
        if (!fopen_s(&f, path.c_str(), "rb")) return f;
    }
    return nullptr;
}

// Survival's settings, back to the defaults outside it. Being hit kicks the view much less (MW3 lowers bg_viewKickScale for
// it too).
void viewKick(bool survival) {
    static int now = -1;
    if (now == static_cast<int>(survival)) return;
    now = survival;
    // the minimap stays up (multiplayer's never fades)
    addText(survival ? "set bg_viewKickScale 0.05;set bg_viewKickMax 20;set bg_viewKickMin 1;set bg_viewKickRandom 0.1;set hud_fade_compass 0;set player_sprintTime 12.8"
                     : "reset bg_viewKickScale;reset bg_viewKickMax;reset bg_viewKickMin;reset bg_viewKickRandom;reset hud_fade_compass;reset player_meleeDamageMultiplier;reset player_sprintTime;reset compassMaxRange");
}

// F5 starts the next wave in Survival (MW3's ready-up key on PC; the MW2 port's too): read from the game window's messages,
// so the player's own key bindings stay as they are. In Survival the key goes no further (CoD4 may have it bound).
namespace readyKey {
WNDPROC original;
LRESULT CALLBACK proc(HWND w, UINT msg, WPARAM wp, LPARAM lp) {
    if ((msg == WM_KEYDOWN || msg == WM_KEYUP) && dvarInt("cod4mod_enemy") == 2) {
        if (wp == VK_F5) {
            if (msg == WM_KEYDOWN && !(lp & 0x40000000)) addText("set cod4mod_surv_ready 1"); // not on auto-repeat
            return 0;
        }
        if (wp == '6') {
            if (msg == WM_KEYDOWN && !(lp & 0x40000000)) addText("set cod4mod_surv_streak 1"); // MW3-style air support key
            return 0;
        }
    }
    return CallWindowProcA(original, w, msg, wp, lp);
}
void install() {
    const HWND w = *reinterpret_cast<HWND*>(0x13E3FDC);
    if (!w || reinterpret_cast<WNDPROC>(GetWindowLongPtrA(w, GWLP_WNDPROC)) == proc) return;
    original = reinterpret_cast<WNDPROC>(SetWindowLongPtrA(w, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(proc)));
}
} // namespace readyKey

// MW3's aim over sprint (Survival only): CoD4 ignores the aim key while the sprint key is held (the sprint runs on), MW3
// ends the sprint and aims, and sprints again when the aim ends with the key still down. The client's key states
// (kbutton_t: down[2], downtime +8, msec +0xC, active +0x10, wasPressed +0x11) feed the usercmd's buttons: while aiming,
// the sprint key reads as up. Wrapped through the console command list (0xF78A6C: next, name +4, function +0x10).
namespace aimRules {
char* const sprintKey = reinterpret_cast<char*>(0x8160EC); // +breath_sprint also presses 0x815FFC (hold breath: kept)
char* const adsKey = reinterpret_cast<char*>(0x815F84);    // +speed_throw
const volatile bool* const adsToggled = reinterpret_cast<bool*>(0x8686D2); // +toggleads_throw
void (*original[4])();
bool aiming() { return adsKey[0x10] || *adsToggled; }
void apply() {
    if (dvarInt("cod4mod_enemy") != 2) return;
    const bool down = *reinterpret_cast<int*>(sprintKey) || *reinterpret_cast<int*>(sprintKey + 4);
    if (aiming()) sprintKey[0x10] = sprintKey[0x11] = 0;
    else if (down) sprintKey[0x10] = 1;
}
template <int i> void __cdecl wrap() { original[i](); apply(); }
void install() {
    static bool done = false;
    if (done) return;
    static const char* names[4] = {"+speed_throw", "-speed_throw", "+toggleads_throw", "+breath_sprint"};
    static void (*wraps[4])() = {wrap<0>, wrap<1>, wrap<2>, wrap<3>};
    int found = 0;
    for (char* c = *reinterpret_cast<char**>(0xF78A6C); c; c = *reinterpret_cast<char**>(c))
        for (int i = 0; i < 4; ++i)
            if (!strcmp(*reinterpret_cast<const char**>(c + 4), names[i]) && !original[i]) {
                original[i] = *reinterpret_cast<void (**)()>(c + 0x10);
                *reinterpret_cast<void (**)()>(c + 0x10) = wraps[i];
                ++found;
            }
    done = found == 4;
    modLog("[mod] aim over sprint: " + std::to_string(found) + " of 4 key commands wrapped\n");
}
} // namespace aimRules

RawFile* __cdecl findScript(int type, const char* name) {
    aimRules::install();
    readyKey::install();
    allowCheats();
    redCrosshair(dvarInt("cod4mod_enemy") != 1);
    viewKick(dvarInt("cod4mod_enemy") == 2);
    survivalCompass(dvarInt("cod4mod_enemy") == 2);
    survivalEndMenu(dvarInt("cod4mod_enemy") == 2 ? 1 : 0); // the pause menu as it was, or with Survival's rows
    if (dvarInt("cod4mod_enemy") == 2)
        if (Dvar* d = findDvar("g_gameskill")) d->current.integer = 1; // Survival is always played on Regular, as in MW3
    {
        std::string path;
        if (FILE* f = modScript(name, path)) {
            std::string text;
            char part[4096];
            while (const size_t n = fread(part, 1, sizeof part, f)) text.append(part, n);
            fclose(f);
            std::string& keep = loaded[name];
            keep = text;
            static std::map<std::string, RawFile> files;
            RawFile& r = files[name];
            r = {loaded.find(name)->first.c_str(), static_cast<int>(keep.size()), keep.c_str()};
            modLog("[mod] script " + std::string(name) + " from " + path + "\n");
            return &r;
        }
    }
    return findAsset(type, name);
}

// The enemy must not set off what waits for the player: the mission's triggers belong to the AI hero.
void (*touchMultiple)(int*, int*, int);
void __cdecl onTouchMultiple(int* trigger, int* other, int a) {
    if (other == entity(0)) {
        const int sentient = field(other, kSentient);
        if (sentient && *reinterpret_cast<int*>(sentient + 4) == kAxis) return;
    }
    touchMultiple(trigger, other, a);
}

// An enemy game stays out of the campaign's save files: the normal scripts could not continue it.
void* writeSave;
int __cdecl enemyGame() { return dvarInt("cod4mod_enemy") != 0; } // enemy or Survival
__declspec(naked) void onWriteSave() {
    __asm {
        pushad
        call enemyGame
        test eax, eax
        popad
        jnz skip
        jmp writeSave
    skip:
        ret
    }
}

// The loading film is told by the sniper: the enemy gets a black one.
void* (WINAPI* binkOpen)(const char*, unsigned);
void* WINAPI onBinkOpen(const char* path, unsigned flags) {
    if (path && (flags & 0x04800000) == 0) { // a Survival level's film: its loading screen starts now (the zone opens a moment later)
        const char* slash = (std::max)(strrchr(path, '\\'), strrchr(path, '/'));
        const std::string name = slash ? slash + 1 : path;
        const size_t load = name.rfind("_load.bik");
        if (!_strnicmp(name.c_str(), "surv_", 5) && load != std::string::npos) zoneOpened(name.substr(0, load).c_str(), nullptr);
    }
    if (path && !(flags & 0x04800000) && enemyGame()) {
        const std::string film = path;
        const size_t load = film.rfind("_load.bik");
        if (load != std::string::npos) {
            modLog("[mod] film " + film + "\n");
            return binkOpen((film.substr(0, film.find_last_of("\\/") + 1) + "black.bik").c_str(), flags);
        }
    }
    return binkOpen(path, flags);
}

const char* scriptString(int param) {
    unsigned id;
    __asm {
        mov eax, param
        mov ecx, 0x558440
        call ecx
        mov id, eax
    }
    return id ? *reinterpret_cast<const char**>(0xFDBBC4) + id * 12 + 4 : "";
}
// Hands a string back to the script as the builtin's return value (Scr_AddString takes it in esi).
void returnString(const char* s) {
    __asm {
        mov esi, s
        mov eax, 0x558D10
        call eax
    }
}
// The armory's item pictures: a weapon's HUD icon material ("hud_icon_..."), found among the WeaponDef's materials.
const char* weaponIcon(const char* weapon) {
    const int index = reinterpret_cast<int(__cdecl*)(const char*)>(0x5BEC90)(weapon);
    const char* def = index > 0 ? reinterpret_cast<const char**>(0x14227A8)[index] : nullptr;
    if (!def) return "";
    const char* any = ""; // grenades' icons are "hud_us_grenade" and the like: the first "hud_" material when no "hud_icon"
    __try { // the scan probes memory that the zone loader may still be changing
        for (int at = 0; at < 0x800; at += 4) {
            const char* const* m = *reinterpret_cast<const char* const* const*>(def + at);
            if (!m || IsBadReadPtr(m, 4) || IsBadReadPtr(*m, 9)) continue;
            if (IsBadStringPtrA(*m, 64)) continue;
            if (!strncmp(*m, "hud_icon", 8)) return *m;
            if (!*any && !strncmp(*m, "hud_", 4)) any = *m;
        }
    } __except (EXCEPTION_EXECUTE_HANDLER) {}
    return any;
}
void command(int* e, const char* what) {
    const int sentient = field(e, kSentient);
    if (!strcmp(what, "axis") || !strcmp(what, "allies")) {
        if (sentient) *reinterpret_cast<int*>(sentient + 4) = *what == 'a' && what[1] == 'x' ? kAxis : kAllies;
    } else if (!strcmp(what, "keep_alive")) field(e, kFlags) |= 2; // no damage takes the last point of health
    else if (!strcmp(what, "mortal")) field(e, kFlags) &= ~2;
}
// Survival's weapon feel, as the MW2 port's (tools/weapon_feel.py there): each gun takes MW3's class median (the iw5_*_mp
// weapons of MW3's common_survival.ff) where it is faster than CoD4's own - aim in and out, sprint in and out, raise, drop,
// quick raise and drop, reload, empty reload - and moves at least as fast as MW3's class (hip and aiming). The script names
// the level's guns ("feel <names>") at each Survival start; campaign levels load their own weapons fresh.
// WeaponDef offsets (iw3 x86, OAT's IW3_Assets.h): weapClass 304, inventoryType 316, iReloadTime 904, iReloadEmptyTime 912,
// iDropTime 932, iRaiseTime 936, quickDropTime 948, quickRaiseTime 952, sprintInTime 968, sprintOutTime 976,
// moveSpeedScale 1048, adsMoveSpeedScale 1052, overlayMaterial 1072, iAdsTransInTime 1156, iAdsTransOutTime 1160,
// fAdsViewKickPitchMin/Max 1792/1796, fHipViewKickPitchMin/Max 1864/1868. The view kick's pitch range also takes MW3's
// class median where it is lower: MW3's rifles kick from -20 to 60 (aiming), CoD4's from about 55 to 60, so they climb less.
void weaponFeel(const char* names) {
    struct Class { int adsIn, adsOut, sprintIn, sprintOut, reload, reloadEmpty, raise, drop, quickRaise, quickDrop; float move, adsMove; };
    // MW3 medians in ms: rifle, mg, smg, spread, pistol (weapClass 0-4)
    static const Class mw3[5] = {{300, 300, 230, 300, 2433, 3250, 750, 449, 750, 250, 1, 1}, {400, 400, 300, 300, 8060, 8659, 1029, 600, 750, 250, 1, 1},
                                 {200, 200, 230, 300, 2629, 3264, 779, 500, 550, 250, 1, 2}, {200, 200, 266, 300, 666, 758, 1037, 829, 750, 250, 1, 1},
                                 {150, 150, 250, 330, 1895, 2299, 550, 449, 250, 250, 1, 2}};
    static const unsigned at[10] = {1156, 1160, 968, 976, 904, 912, 936, 932, 952, 948};
    std::string list = names, name;
    for (size_t p = 0; p <= list.size(); ++p) {
        if (p < list.size() && list[p] != ' ') { name += list[p]; continue; }
        if (name.empty()) continue;
        char* w = static_cast<char*>(gameAsset(23, name.c_str()));
        const std::string n = name;
        name.clear();
        if (!w || IsBadReadPtr(w, 1200) || *reinterpret_cast<int*>(w + 316) != 0) continue; // primary guns only
        int c = *reinterpret_cast<int*>(w + 304);
        if (n.find("m60") != std::string::npos || n.find("saw") != std::string::npos || n.find("rpd") != std::string::npos) c = 1; // CoD4 files some LMGs as rifles
        if (c < 0 || c > 4 || n.rfind("dog", 0) == 0 || (c == 0 && *reinterpret_cast<void**>(w + 1072))) continue; // not a gun, or a scoped rifle (kept)
        const int* to = &mw3[c].adsIn;
        std::string log = "[mod] weapon feel " + n + ":";
        static const char* key[10] = {"adsIn", "adsOut", "sprintIn", "sprintOut", "reload", "reloadEmpty", "raise", "drop", "quickRaise", "quickDrop"};
        for (int k = 0; k < 10; ++k) {
            int& v = *reinterpret_cast<int*>(w + at[k]);
            if (to[k] < v) { log += std::string(" ") + key[k] + " " + std::to_string(v) + "->" + std::to_string(to[k]); v = to[k]; }
        }
        float& move = *reinterpret_cast<float*>(w + 1048);
        float& adsMove = *reinterpret_cast<float*>(w + 1052);
        if (move < mw3[c].move) { log += " move " + std::to_string(move).substr(0, 4) + "->" + std::to_string(mw3[c].move).substr(0, 4); move = mw3[c].move; }
        if (adsMove < mw3[c].adsMove) { log += " adsMove " + std::to_string(adsMove).substr(0, 4) + "->" + std::to_string(mw3[c].adsMove).substr(0, 4); adsMove = mw3[c].adsMove; }
        static const float kick[5][4] = {{-20, 60, -30, 50}, {-10, 50, -30, 60}, {-5, 65, -27.5f, 60}, {85, 95, 85, 95}, {42.5f, 62.5f, 42.5f, 62.5f}}; // ads min, max, hip min, max
        static const unsigned kickAt[4] = {1792, 1796, 1864, 1868};
        static const char* kickKey[4] = {"adsKickPitchMin", "adsKickPitchMax", "hipKickPitchMin", "hipKickPitchMax"};
        std::string kicks;
        for (int k = 0; k < 4; ++k) {
            float& v = *reinterpret_cast<float*>(w + kickAt[k]);
            if (kick[c][k] < v) { kicks += std::string(" ") + kickKey[k] + " " + std::to_string(static_cast<int>(v)) + "->" + std::to_string(static_cast<int>(kick[c][k])); v = kick[c][k]; }
        }
        log += kicks;
        modLog(log + "\n");
    }
}

// Both logstring builtins are empty in the game: a function that logs, and a method that runs a command.
void __cdecl logFunction() {
    const char* s = scriptString(0);
    if (!strncmp(s, "cmd:", 4)) addText(s + 4);
    else if (!strcmp(s, "crosshair")) redCrosshair(false);
    else if (!strcmp(s, "surv_loaded")) levelStarted();
    else if (!strncmp(s, "mml", 3)) survivalLabelPoints(s); // the 3D icons' distances, 20 times a second
    else if (!strcmp(s, "endmenu")) survivalEndMenu(2);
    else if (!strncmp(s, "armrow ", 7)) survivalArmoryRow(s + 7);
    else if (!strncmp(s, "armory ", 7)) survivalArmory(s + 7);
    else if (!strcmp(s, "armclose")) survivalEndMenu(1); // the pause menu as Survival's again // the end screen's buttons
    else if (!strncmp(s, "feel ", 5)) weaponFeel(s + 5); // Survival: MW3 weapon times
    else if (!strncmp(s, "mm", 2) && (!s[2] || s[2] == ' ' || (s[2] == 'w' && (!s[3] || s[3] == ' ')))) survivalMarkers(s); // the minimap's markers, 10 times a second
    else if (!strncmp(s, "icon ", 5)) returnString(weaponIcon(s + 5)); // name = logstring( "icon " + weapon );
#ifdef COD4MOD_TEST
    else if (!strncmp(s, "bot ", 4)) botCommand(s);
    else if (!strcmp(s, "mmturn")) survivalTurnMark();
    else if (recordTime() >= 0) modLog("@" + std::to_string(recordTime()) + " [gsc] " + std::string(s) + "\n");
#endif
    else modLog("[gsc] " + std::string(s) + "\n");
}
void __cdecl logMethod(unsigned ref) {
    if (!(ref >> 16)) command(entity(ref & 0xFFFF), scriptString(0));
}

void patch(unsigned address, const void* data, size_t size) {
    DWORD old;
    VirtualProtect(reinterpret_cast<void*>(address), size, PAGE_EXECUTE_READWRITE, &old);
    memcpy(reinterpret_cast<void*>(address), data, size);
    VirtualProtect(reinterpret_cast<void*>(address), size, old, &old);
}
void patchPointer(unsigned address, const void* value) { patch(address, &value, 4); }

// Survival levels (surv_<mp map>.ff, built by tools/port_mp_map.py) stay in survival\zone\: the game's zone folder is not touched.
// So does survival\zone\mod.ff (the menu and loading screen pictures): the game loads it as its "mod" zone, which it only
// looks for in <game>\<fs_game>\mod.ff; with no fs_game mod of its own, the game gets ours.
DWORD(WINAPI* fileAttributes)(LPCSTR) = GetFileAttributesA;
const char* fileName(const char* path) {
    const char* name = strrchr(path, '\\');
    const char* slash = strrchr(path, '/');
    if (slash && (!name || slash > name)) name = slash;
    return name ? name + 1 : path;
}
std::string survivalZone(const char* path) {
    if (!path) return {};
    const char* name = fileName(path);
    if (!_stricmp(name, "mod.ff") && fileAttributes(path) == INVALID_FILE_ATTRIBUTES) {
        const std::string ours = gameDir + "survival\\zone\\mod.ff";
        return fileAttributes(ours.c_str()) == INVALID_FILE_ATTRIBUTES ? std::string() : ours;
    }
    if (_strnicmp(name, "surv_", 5) || !strstr(path, "zone")) return {};
    const std::string redirected = gameDir + "survival\\zone\\" + name;
    return fileAttributes(redirected.c_str()) == INVALID_FILE_ATTRIBUTES ? std::string() : redirected;
}
HANDLE(WINAPI* createFile)(LPCSTR, DWORD, DWORD, LPSECURITY_ATTRIBUTES, DWORD, DWORD, HANDLE);
HANDLE WINAPI onCreateFile(LPCSTR path, DWORD access, DWORD share, LPSECURITY_ATTRIBUTES sa, DWORD disposition, DWORD flags, HANDLE templ) {
    const std::string to = survivalZone(path);
    const HANDLE h = createFile(to.empty() ? path : to.c_str(), access, share, sa, disposition, flags, templ);
    if (!to.empty() && !_strnicmp(fileName(to.c_str()), "surv_", 5)) zoneOpened(fileName(to.c_str()), h);
    return h;
}
bool (*modZoneOriginal)();
bool __cdecl modZone() { // "is there a mod.ff to load"
    return modZoneOriginal() || fileAttributes((gameDir + "survival\\zone\\mod.ff").c_str()) != INVALID_FILE_ATTRIBUTES;
}
DWORD WINAPI onFileAttributes(LPCSTR path) {
    const std::string to = survivalZone(path);
    return fileAttributes(to.empty() ? path : to.c_str());
}

bool supported() { // iw3sp.exe 1.7
    return reinterpret_cast<unsigned>(GetModuleHandleA(nullptr)) == 0x400000 && !IsBadReadPtr(reinterpret_cast<void*>(0x6A974A), 4) &&
        !strcmp(reinterpret_cast<const char*>(0x6A9630), "%s.gsc") && *reinterpret_cast<unsigned*>(kHandlers + kTriggerMultiple * kHandlerSize + 0xC) == 0x4EBF70;
}
void install() {
    char path[MAX_PATH];
    GetModuleFileNameA(nullptr, path, MAX_PATH);
    gameDir = path;
    gameDir.resize(gameDir.rfind('\\') + 1);
    const int call = reinterpret_cast<int>(findScript) - (0x54A653 + 5);
    patch(0x54A654, &call, 4);
    touchMultiple = *reinterpret_cast<decltype(touchMultiple)*>(kHandlers + kTriggerMultiple * kHandlerSize + 0xC);
    patchPointer(kHandlers + kTriggerMultiple * kHandlerSize + 0xC, onTouchMultiple);
    patchPointer(0x6DDD68 + 4, logFunction);
    patchPointer(0x680DA4 + 4, logMethod);
    MH_Initialize();
    MH_CreateHookApi(L"kernel32", "CreateFileA", reinterpret_cast<void*>(onCreateFile), reinterpret_cast<void**>(&createFile));
    MH_CreateHookApi(L"kernel32", "GetFileAttributesA", reinterpret_cast<void*>(onFileAttributes), reinterpret_cast<void**>(&fileAttributes));
    MH_EnableHook(MH_ALL_HOOKS);
    if (MH_CreateHook(reinterpret_cast<void*>(0x4FB6E0), reinterpret_cast<void*>(onWriteSave), &writeSave) == MH_OK) MH_EnableHook(reinterpret_cast<void*>(0x4FB6E0));
    if (MH_CreateHook(reinterpret_cast<void*>(0x45CC00), reinterpret_cast<void*>(modZone), reinterpret_cast<void**>(&modZoneOriginal)) == MH_OK) MH_EnableHook(reinterpret_cast<void*>(0x45CC00));
    const unsigned char ret = 0xC3; // quitting frees every console variable's text, and can loop forever there: Windows frees it anyway
    patch(0x587CE0, &ret, 1);
    binkOpen = *reinterpret_cast<decltype(binkOpen)*>(0x65D330);
    patchPointer(0x65D330, onBinkOpen);
    installMenu();
#ifdef COD4MOD_TEST
    installTestHooks();
#endif
}
} // namespace

void addText(const char* text) {
    static std::string line;
    line = std::string(text) + "\n";
    const char* s = line.c_str();
    __asm {
        mov eax, s
        xor ecx, ecx
        mov edx, 0x530320
        call edx
    }
}
bool hasMode(const char* folder, const std::string& map) { return !map.empty() && GetFileAttributesA((gameDir + folder + "\\" + map).c_str()) != INVALID_FILE_ATTRIBUTES; }
std::string gameDvar(const char* name) { return dvarString(name); }
void* gameAsset(int type, const char* name) { return findAsset(type, name); }
#ifndef COD4MOD_TEST
void modLog(const std::string&) {}
#endif

extern "C" void* WINAPI proxyDirect3DCreate9(UINT sdk) {
    static void* (WINAPI * real)(UINT) = [] {
        wchar_t path[MAX_PATH];
        const UINT n = GetSystemDirectoryW(path, MAX_PATH - 10);
        wcscpy_s(path + n, MAX_PATH - n, L"\\d3d9.dll");
#ifdef COD4MOD_TEST
        GetEnvironmentVariableW(L"COD4MOD_TEST_D3D9", path, MAX_PATH); // DXVK: no D3D9 on the hidden desktop
#endif
        const HMODULE lib = LoadLibraryW(path);
        return reinterpret_cast<void* (WINAPI*)(UINT)>(lib ? GetProcAddress(lib, "Direct3DCreate9") : nullptr);
    }();
    static const bool active = supported() && (install(), true);
    void* d3d = real ? real(sdk) : nullptr;
    if (active) deviceCreated(d3d);
    return d3d;
}
BOOL WINAPI DllMain(HINSTANCE module, DWORD reason, void*) {
    if (reason == DLL_PROCESS_ATTACH) DisableThreadLibraryCalls(module);
    return TRUE;
}
