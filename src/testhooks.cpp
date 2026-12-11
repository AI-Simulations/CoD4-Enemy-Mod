// Test build only: runs commands from <dir>\cmd.txt, logs console text to <dir>\log.txt, takes screenshots.
#ifdef COD4MOD_TEST
#include <windows.h>
#include <cmath>
#include <cstdio>
#include <share.h>
#include <string>
#include <d3d9.h>
#include "MinHook.h"
#include "menu.h"
#include "mod.h"
void recordFrame(IDirect3DDevice9*); void recordCommand(const char*); void installRecorder(const std::string&); double recordTime();
static std::string dir;
static volatile LONG shots, taken, menus;
static HWND gameWindow;
void modLog(const std::string& line) {
    if (dir.empty()) return;
    if (FILE* f = _fsopen((dir + "\\log.txt").c_str(), "ab", _SH_DENYNO)) { fputs(line.c_str(), f); fclose(f); }
}
static void (__cdecl* printOriginal)(int, const char*, int);
static void __cdecl onPrint(int channel, const char* text, int error) {
    if (text) { if (recordTime() >= 0 && !strncmp(text, "[gsc]", 5)) modLog("@" + std::to_string(recordTime()) + " "); modLog(text); }
    printOriginal(channel, text, error);
}
static const char* t(const char* s) { return s ? s : ""; }
static void putRect(FILE* f, const ui::Rect& r) { fprintf(f, " (%g %g %g %g a%d,%d)", r.x, r.y, r.w, r.h, r.horzAlign, r.vertAlign); }
static void dumpMenus() {
    FILE* f = nullptr;
    if (fopen_s(&f, (dir + "\\menus.txt").c_str(), "wb")) return;
    const int n = *reinterpret_cast<int*>(0x1290F50 + 0xA30);
    for (int i = 0; i < n; ++i) {
        const ui::Menu* m = reinterpret_cast<ui::Menu**>(0x1290F50 + 0x30)[i];
        fprintf(f, "MENU %s items %d full %d", t(m->window.name), m->itemCount, m->fullScreen); putRect(f, m->window.rect);
        fprintf(f, " open{%s} close{%s} esc{%s}\n", t(m->onOpen), t(m->onClose), t(m->onEsc));
        for (int k = 0; k < m->itemCount; ++k) {
            const ui::Item* it = m->items[k];
            fprintf(f, "  %d '%s' group '%s' type %d text '%s' dvar '%s' test '%s' enable '%s'/%d st %x dyn %x style %d font %d align %d ta %d tx %g ty %g scale %g tstyle %d flags %x col %g,%g,%g,%g back %g,%g,%g,%g bg %s", k, t(it->window.name), t(it->window.group), it->type, t(it->text), t(it->dvar), t(it->dvarTest), t(it->enableDvar), it->dvarFlags,
                it->window.staticFlags, it->window.dynamicFlags, it->window.style, it->font, it->alignment, it->textAlign, it->textAlignX, it->textAlignY, it->textScale, it->textStyle, it->itemFlags, it->window.foreColor[0], it->window.foreColor[1], it->window.foreColor[2], it->window.foreColor[3], it->window.backColor[0], it->window.backColor[1], it->window.backColor[2], it->window.backColor[3], it->window.background ? t(*static_cast<const char**>(it->window.background)) : "");
            putRect(f, it->window.rect); putRect(f, it->window.rectClient);
            fprintf(f, " exp v%d t%d m%d x%d y%d w%d h%d a%d action{%s} focus{%s} leave{%s}\n", it->visible.count, it->textExp.count, it->material.count, it->rectX.count, it->rectY.count, it->rectW.count, it->rectH.count, it->foreColorA.count, t(it->action), t(it->onFocus), t(it->leaveFocus));
        }
    }
    fclose(f);
}
static void shoot(IDirect3DDevice9* d) {
    IDirect3DSurface9 *back = nullptr, *copy = nullptr, *plain = nullptr; D3DSURFACE_DESC s{}; D3DLOCKED_RECT r{};
    if (FAILED(d->GetBackBuffer(0, 0, D3DBACKBUFFER_TYPE_MONO, &back))) return;
    back->GetDesc(&s);
    if (SUCCEEDED(d->CreateRenderTarget(s.Width, s.Height, s.Format, D3DMULTISAMPLE_NONE, 0, FALSE, &copy, nullptr)) && SUCCEEDED(d->StretchRect(back, nullptr, copy, nullptr, D3DTEXF_NONE)) &&
        SUCCEEDED(d->CreateOffscreenPlainSurface(s.Width, s.Height, s.Format, D3DPOOL_SYSTEMMEM, &plain, nullptr)) && SUCCEEDED(d->GetRenderTargetData(copy, plain)) && SUCCEEDED(plain->LockRect(&r, nullptr, D3DLOCK_READONLY))) {
        char path[MAX_PATH]; sprintf_s(path, "%s\\shot%02ld.bmp", dir.c_str(), InterlockedIncrement(&taken));
        FILE* f = nullptr;
        if (!fopen_s(&f, path, "wb")) {
            BITMAPINFOHEADER i{sizeof i, (LONG)s.Width, -(LONG)s.Height, 1, 32, BI_RGB};
            BITMAPFILEHEADER h{0x4D42, (DWORD)(54 + s.Width * s.Height * 4), 0, 0, 54};
            fwrite(&h, 14, 1, f); fwrite(&i, 40, 1, f);
            for (UINT y = 0; y < s.Height; ++y) fwrite(static_cast<char*>(r.pBits) + y * r.Pitch, 4, s.Width, f);
            fclose(f);
        }
        plain->UnlockRect();
    }
    if (plain) plain->Release(); if (copy) copy->Release(); back->Release();
}
void testFrame(IDirect3DDevice9* d) { // loadscreen.cpp calls it before each Present
    recordFrame(d);
    if (InterlockedExchange(&shots, 0)) shoot(d);
    if (InterlockedExchange(&menus, 0)) dumpMenus();
}
void testWindow(HWND w) { gameWindow = w; }
static BOOL WINAPI noCursorPos(int x, int y);
extern volatile LONG mouseTest;
static DWORD WINAPI worker(void*) {
    for (;; Sleep(50)) {
        const std::string path = dir + "\\cmd.txt";
        FILE* f = nullptr;
        if (fopen_s(&f, path.c_str(), "rb")) continue;
        char text[4096]{};
        fread(text, 1, sizeof text - 1, f);
        fclose(f);
        DeleteFileA(path.c_str());
        if (!strncmp(text, "test_rec", 8)) recordCommand(text);
        else if (!strncmp(text, "test_skill", 10)) { char* v = reinterpret_cast<char* (*)(const char*)>(0x587B00)("g_gameskill"); if (v) *reinterpret_cast<int*>(v + 0xC) = atoi(text + 10); }
        else if (!strncmp(text, "test_shot", 9)) InterlockedExchange(&shots, 1);
        else if (!strncmp(text, "test_weapons", 12)) { // the level's weapons; * = the player has it
            const int n = *reinterpret_cast<int*>(0x1E20A04);
            const char* ps = *reinterpret_cast<char**>(0xC81418 + 0x100);
            std::string s = "[weapons] of " + std::to_string(n) + ":";
            for (int i = 1; i <= n; ++i) {
                const char** w = reinterpret_cast<const char***>(0x14227A8)[i];
                const bool has = ps && reinterpret_cast<const unsigned*>(ps + 0x534)[i >> 5] >> (i & 31) & 1;
                s += std::string(" ") + (has ? "*" : "") + (w && w[0] ? w[0] : "?");
            }
            modLog(s + "\n");
        } else if (!strncmp(text, "test_menus", 10)) InterlockedExchange(&menus, 1);
        else if (!strncmp(text, "test_mouse", 10)) { // "test_mouse x y [click]": the cursor to x y of the 640 x 480 menu space, a left click
            float x = 0, y = 0; int click = 0; sscanf_s(text + 10, "%f %f %d", &x, &y, &click);
            RECT rc{}; GetClientRect(gameWindow, &rc);
            POINT at{LONG(x * rc.right / 640), LONG(y * rc.bottom / 480)}, screen = at;
            ClientToScreen(gameWindow, &screen);
            noCursorPos(screen.x, screen.y);
            InterlockedExchange(&mouseTest, 1);
            PostMessageA(gameWindow, WM_MOUSEMOVE, 0, MAKELPARAM(at.x, at.y));
            Sleep(150);
            const float* ui = reinterpret_cast<const float*>(0x1290F50 + 0x10); // the menus' cursor (UiContext, before the menu list at +0x30)
            modLog("[test] mouse " + std::to_string(int(x)) + "," + std::to_string(int(y)) + " menu cursor " + std::to_string(int(ui[0])) + "," + std::to_string(int(ui[1])) + "\n");
            if (click) { PostMessageA(gameWindow, WM_LBUTTONDOWN, MK_LBUTTON, MAKELPARAM(at.x, at.y)); Sleep(60); PostMessageA(gameWindow, WM_LBUTTONUP, 0, MAKELPARAM(at.x, at.y)); }
        }
        else if (!strncmp(text, "test_scan", 9)) { // test_scan x y: where the game keeps a position (two floats in a row, within 2 units)
            float x = 0, y = 0; sscanf_s(text + 9, "%f %f", &x, &y); std::string s = "[test] scan";
            for (DWORD a = 0x6C0000; a < 0x1400000; a += 4) {
                if (IsBadReadPtr(reinterpret_cast<void*>(a), 8)) { a = (a | 0xFFF); continue; }
                const float* f = reinterpret_cast<const float*>(a);
                if (fabsf(f[0] - x) < 2 && fabsf(f[1] - y) < 2) { char b[64]; sprintf_s(b, " %08lx(%.1f)", a, f[2]); s += b; }
            }
            modLog(s + "\n");
        }
        else if (!strncmp(text, "test_key", 8)) { int vk = 0, scan = 0; sscanf_s(text + 8, "%d %d", &vk, &scan); PostMessageA(gameWindow, WM_KEYDOWN, vk, 1 | scan << 16); Sleep(60); PostMessageA(gameWindow, WM_KEYUP, vk, 1 | scan << 16 | 3 << 30); }
        else addText(text);
    }
}
static LONG WINAPI onCrash(EXCEPTION_POINTERS* e) {
    if (e->ExceptionRecord->ExceptionCode == 0xC0000005) {
        const CONTEXT* c = e->ContextRecord; char mod[MAX_PATH]{}, line[700]; HMODULE m = nullptr;
        GetModuleHandleExA(6, reinterpret_cast<const char*>(c->Eip), &m); GetModuleFileNameA(m, mod, MAX_PATH);
        if (m == GetModuleHandleA("kernel32") || m == GetModuleHandleA("kernelbase")) return EXCEPTION_CONTINUE_SEARCH; // IsBadReadPtr probes
        sprintf_s(line, "[crash] eip %08lx (+%lx) %s access %08lx eax %08lx ecx %08lx esi %08lx edi %08lx\n", c->Eip, c->Eip - reinterpret_cast<DWORD>(m), mod, (DWORD)e->ExceptionRecord->ExceptionInformation[1], c->Eax, c->Ecx, c->Esi, c->Edi);
        modLog(line);
        const DWORD* sp = reinterpret_cast<const DWORD*>(c->Esp); std::string s;
        for (int i = 0, n = 0; i < 400 && n < 20 && !IsBadReadPtr(sp + i, 4); ++i)
            if (sp[i] >= 0x401000 && sp[i] < 0x65D000 && *reinterpret_cast<const BYTE*>(sp[i] - 5) == 0xE8) { char b[16]; sprintf_s(b, " %lx", sp[i]); s += b; ++n; }
        modLog(s + "\n");
    }
    return EXCEPTION_CONTINUE_SEARCH;
}
// A game on the hidden desktop must not confine or move the user's real cursor: it gets a cursor of its own, which
// SetCursorPos and test_mouse move and GetCursorPos reads (the real one until the first move).
static POINT cursor; static volatile LONG ownCursor;
static BOOL WINAPI noClip(const RECT*) { return TRUE; }
static BOOL WINAPI noCursorPos(int x, int y) { cursor = {x, y}; InterlockedExchange(&ownCursor, 1); return TRUE; }
static BOOL (WINAPI* getCursorOriginal)(POINT*);
static BOOL WINAPI onGetCursorPos(POINT* p) { if (!ownCursor) return getCursorOriginal(p); if (!p) return FALSE; *p = cursor; return TRUE; }
// The game reads the mouse only while its window is the foreground one, which on the hidden desktop it never is: after
// the first test_mouse it is.
volatile LONG mouseTest;
static HWND (WINAPI* foregroundOriginal)();
static HWND WINAPI onForeground() { return mouseTest && gameWindow ? gameWindow : foregroundOriginal(); }
static int WINAPI onMessageBox(HWND, const char* text, const char* title, UINT) {
    modLog(std::string("[box] ") + t(title) + ": " + t(text) + "\n");
    return IDNO;
}
void installTestHooks() {
    char buf[MAX_PATH];
    if (!GetEnvironmentVariableA("COD4MOD_TEST_DIR", buf, MAX_PATH)) return;
    dir = buf;
    MH_CreateHook(reinterpret_cast<void*>(0x532CF0), reinterpret_cast<void*>(onPrint), reinterpret_cast<void**>(&printOriginal));
    MH_EnableHook(reinterpret_cast<void*>(0x532CF0));
    void* box = reinterpret_cast<void*>(GetProcAddress(GetModuleHandleA("user32"), "MessageBoxA"));
    static void* boxOriginal; MH_CreateHook(box, reinterpret_cast<void*>(onMessageBox), &boxOriginal); MH_EnableHook(box);
    static void *clipOriginal, *posOriginal;
    void* clip = reinterpret_cast<void*>(GetProcAddress(GetModuleHandleA("user32"), "ClipCursor"));
    void* pos = reinterpret_cast<void*>(GetProcAddress(GetModuleHandleA("user32"), "SetCursorPos"));
    MH_CreateHook(clip, reinterpret_cast<void*>(noClip), &clipOriginal); MH_EnableHook(clip);
    MH_CreateHook(pos, reinterpret_cast<void*>(noCursorPos), &posOriginal); MH_EnableHook(pos);
    void* get = reinterpret_cast<void*>(GetProcAddress(GetModuleHandleA("user32"), "GetCursorPos"));
    MH_CreateHook(get, reinterpret_cast<void*>(onGetCursorPos), reinterpret_cast<void**>(&getCursorOriginal)); MH_EnableHook(get);
    void* fg = reinterpret_cast<void*>(GetProcAddress(GetModuleHandleA("user32"), "GetForegroundWindow"));
    MH_CreateHook(fg, reinterpret_cast<void*>(onForeground), reinterpret_cast<void**>(&foregroundOriginal)); MH_EnableHook(fg);
    AddVectoredExceptionHandler(0, onCrash);
    installRecorder(dir);
    modLog("[test] hooks installed\n");
    CloseHandle(CreateThread(nullptr, 0, worker, nullptr, 0, nullptr));
}
#endif
