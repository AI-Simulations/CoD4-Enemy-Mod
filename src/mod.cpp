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
    addText(survival ? "set bg_viewKickScale 0.05;set bg_viewKickMax 20;set bg_viewKickMin 1;set bg_viewKickRandom 0.1;set hud_fade_compass 0"
                     : "reset bg_viewKickScale;reset bg_viewKickMax;reset bg_viewKickMin;reset bg_viewKickRandom;reset hud_fade_compass");
}

RawFile* __cdecl findScript(int type, const char* name) {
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
    __try { // the scan probes memory that the zone loader may still be changing
        for (int at = 0; at < 0x800; at += 4) {
            const char* const* m = *reinterpret_cast<const char* const* const*>(def + at);
            if (!m || IsBadReadPtr(m, 4) || IsBadReadPtr(*m, 9)) continue;
            if (!strncmp(*m, "hud_icon", 8) && !IsBadStringPtrA(*m, 64)) return *m;
        }
    } __except (EXCEPTION_EXECUTE_HANDLER) {}
    return "";
}
void command(int* e, const char* what) {
    const int sentient = field(e, kSentient);
    if (!strcmp(what, "axis") || !strcmp(what, "allies")) {
        if (sentient) *reinterpret_cast<int*>(sentient + 4) = *what == 'a' && what[1] == 'x' ? kAxis : kAllies;
    } else if (!strcmp(what, "keep_alive")) field(e, kFlags) |= 2; // no damage takes the last point of health
    else if (!strcmp(what, "mortal")) field(e, kFlags) &= ~2;
}
// Both logstring builtins are empty in the game: a function that logs, and a method that runs a command.
void __cdecl logFunction() {
    const char* s = scriptString(0);
    if (!strncmp(s, "cmd:", 4)) addText(s + 4);
    else if (!strcmp(s, "crosshair")) redCrosshair(false);
    else if (!strcmp(s, "surv_loaded")) levelStarted();
    else if (!strcmp(s, "endmenu")) survivalEndMenu(2); // the end screen's buttons
    else if (!strncmp(s, "mm", 2) && (!s[2] || s[2] == ' ')) survivalMarkers(s); // the minimap's markers, 10 times a second
    else if (!strncmp(s, "icon ", 5)) returnString(weaponIcon(s + 5)); // name = logstring( "icon " + weapon );
#ifdef COD4MOD_TEST
    else if (!strncmp(s, "bot ", 4)) botCommand(s);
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
