// The Survival loading screen (MW3 style: the map's picture, its name, tier, what to expect, load progress), drawn with
// Direct3D over the black load film while a survival\zone\surv_<map>.ff loads. Also owns the device's Present hook
// (the test build takes its screenshots there, after the loading screen is drawn).
#include <windows.h>
#include <d3d9.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <string>
#include <utility>
#include "MinHook.h"
#include "mod.h"
#include "survival_info.h"

#ifdef COD4MOD_TEST
void testFrame(IDirect3DDevice9*);
void testWindow(HWND);
#endif

namespace {
// The game's assets, as far as the drawing needs them (iw3sp 1.7)
struct GfxImage { int mapType; IDirect3DTexture9* texture; char picmip[2]; bool noPicmip; char semantic, track, pad[3]; int cardMemory[2]; unsigned short width, height, depth; char category; bool delayLoad; const char* name; }; // SP: two card sizes
struct TextureDef { unsigned nameHash; char nameStart, nameEnd, samplerState, semantic; GfxImage* image; };
struct Material { const char* name; char rest[60]; void* techniqueSet; TextureDef* textures; };
struct Glyph { unsigned short letter; signed char x0, y0; unsigned char dx, width, height, pad; float s0, t0, s1, t1; };
struct Font { const char* name; int pixelHeight, glyphCount; Material* material; Material* glow; Glyph* glyphs; };
static_assert(sizeof(GfxImage) == 36 && sizeof(Material) == 72 && sizeof(Glyph) == 24);
constexpr int kMaterial = 4, kFont = 0x13;

struct Assets { IDirect3DTexture9* picture[kSurvivalMapCount]{}; IDirect3DTexture9* armoryTex[3]{}; const Font* title = nullptr; const Font* text = nullptr; } assets;
volatile bool assetsReady;

IDirect3DTexture9* texture(const Material* m, const char* image) {
    if (!m || IsBadReadPtr(m, sizeof *m) || !m->name || !m->textures || IsBadReadPtr(m->textures, 12)) return nullptr;
    if (IsBadReadPtr(m->textures[0].image, sizeof(GfxImage)) || IsBadReadPtr(m->textures[0].image->name, 1)) return nullptr;
    const GfxImage* i = m->textures[0].image;
    return i && i->name && !strcmp(i->name, image) ? i->texture : nullptr;
}
const Font* font(const char* name) {
    const Font* f = static_cast<const Font*>(gameAsset(kFont, name));
    if (!f || IsBadReadPtr(f, sizeof *f) || IsBadReadPtr(f->material, sizeof(Material)) || IsBadReadPtr(f->material->textures, 12) || IsBadReadPtr(f->material->textures[0].image, sizeof(GfxImage))) return nullptr;
    return f && f->name && !_stricmp(f->name, name) && f->glyphs && f->material && f->material->textures && f->material->textures[0].image ? f : nullptr;
}

// load state: set when the game opens a survival zone, cleared when the level's script starts
volatile LONG loading;
HANDLE zoneFile;
volatile LONGLONG zoneSize, zoneRead;
int mapIndex = -1;
DWORD loadStart;

BOOL(WINAPI* readFile)(HANDLE, LPVOID, DWORD, LPDWORD, LPOVERLAPPED);
BOOL WINAPI onReadFile(HANDLE h, LPVOID b, DWORD n, LPDWORD got, LPOVERLAPPED o) {
    if (loading && h == zoneFile) zoneRead += n;
    return readFile(h, b, n, got, o);
}
BOOL(WINAPI* readFileEx)(HANDLE, LPVOID, DWORD, LPOVERLAPPED, LPOVERLAPPED_COMPLETION_ROUTINE);
BOOL WINAPI onReadFileEx(HANDLE h, LPVOID b, DWORD n, LPOVERLAPPED o, LPOVERLAPPED_COMPLETION_ROUTINE r) {
    if (loading && h == zoneFile) zoneRead += n;
    return readFileEx(h, b, n, o, r);
}

volatile LONG frames[2], swaps; // diagnostics
// ---- drawing ----
struct Vertex { float x, y, z, rhw; D3DCOLOR color; float u, v; };
constexpr DWORD kFvf = D3DFVF_XYZRHW | D3DFVF_DIFFUSE | D3DFVF_TEX1;
D3DCOLOR rgba(float r, float g, float b, float a) { return D3DCOLOR_COLORVALUE(r, g, b, a); }

void quad(IDirect3DDevice9* d, float x, float y, float w, float h, D3DCOLOR top, D3DCOLOR bottom, float u0 = 0, float v0 = 0, float u1 = 1, float v1 = 1) {
    x -= 0.5f, y -= 0.5f;
    const Vertex v[4] = {{x, y, 0, 1, top, u0, v0}, {x + w, y, 0, 1, top, u1, v0}, {x, y + h, 0, 1, bottom, u0, v1}, {x + w, y + h, 0, 1, bottom, u1, v1}};
    d->DrawPrimitiveUP(D3DPT_TRIANGLESTRIP, 2, v, sizeof(Vertex));
}
void solid(IDirect3DDevice9* d) {
    d->SetTexture(0, nullptr);
    d->SetTextureStageState(0, D3DTSS_COLOROP, D3DTOP_SELECTARG1);
    d->SetTextureStageState(0, D3DTSS_COLORARG1, D3DTA_DIFFUSE);
    d->SetTextureStageState(0, D3DTSS_ALPHAOP, D3DTOP_SELECTARG1);
    d->SetTextureStageState(0, D3DTSS_ALPHAARG1, D3DTA_DIFFUSE);
}
void textured(IDirect3DDevice9* d, IDirect3DTexture9* t, bool glyphs) {
    d->SetTexture(0, t);
    d->SetTextureStageState(0, D3DTSS_COLOROP, glyphs ? D3DTOP_SELECTARG2 : D3DTOP_MODULATE);
    d->SetTextureStageState(0, D3DTSS_COLORARG1, D3DTA_TEXTURE);
    d->SetTextureStageState(0, D3DTSS_COLORARG2, D3DTA_DIFFUSE);
    d->SetTextureStageState(0, D3DTSS_ALPHAOP, D3DTOP_MODULATE);
    d->SetTextureStageState(0, D3DTSS_ALPHAARG1, D3DTA_TEXTURE);
    d->SetTextureStageState(0, D3DTSS_ALPHAARG2, D3DTA_DIFFUSE);
}
const Glyph* glyph(const Font* f, unsigned char c) {
    for (int i = 0; i < f->glyphCount; ++i)
        if (f->glyphs[i].letter == c) return &f->glyphs[i];
    return nullptr;
}
float textWidth(const Font* f, const std::string& s, float scale) {
    float w = 0;
    for (const unsigned char c : s)
        if (const Glyph* g = glyph(f, c)) w += g->dx * scale;
    return w;
}
// text with its baseline at y, the height of a capital about pixelHeight * scale
void text(IDirect3DDevice9* d, const Font* f, const std::string& s, float x, float y, float scale, D3DCOLOR color, bool shadow = true) {
    if (!f) return;
    textured(d, f->material->textures[0].image->texture, true);
    for (int pass = shadow ? 0 : 1; pass < 2; ++pass) {
        const float o = pass ? 0 : (std::max)(1.0f, scale);
        const D3DCOLOR c = pass ? color : D3DCOLOR_ARGB((color >> 24) * 3 / 4, 0, 0, 0);
        float cx = x;
        for (const unsigned char ch : s) {
            const Glyph* g = glyph(f, ch);
            if (!g) continue;
            if (g->width) quad(d, cx + g->x0 * scale + o, y + g->y0 * scale + o, g->width * scale, g->height * scale, c, c, g->s0, g->t0, g->s1, g->t1);
            cx += g->dx * scale;
        }
    }
}
// wraps at word boundaries to lines no wider than w; returns the y after the last line
float paragraph(IDirect3DDevice9* d, const Font* f, const std::string& s, float x, float y, float w, float scale, float lineGap, D3DCOLOR color) {
    if (!f) return y;
    std::string line, word;
    auto flush = [&] { text(d, f, line, x, y, scale, color); y += lineGap; line.clear(); };
    for (size_t i = 0; i <= s.size(); ++i) {
        if (i < s.size() && s[i] != ' ') { word += s[i]; continue; }
        const std::string next = line.empty() ? word : line + " " + word;
        if (!line.empty() && textWidth(f, next, scale) > w) flush(), line = word;
        else line = next;
        word.clear();
    }
    if (!line.empty()) flush();
    return y;
}

// Drawing over the finished frame: the game's state is saved and put back afterwards.
struct Overlay {
    IDirect3DDevice9* d;
    IDirect3DSurface9 *back = nullptr, *oldTarget = nullptr, *oldDepth = nullptr;
    IDirect3DStateBlock9* saved = nullptr;
    float W = 0, H = 0;
    bool scene = false, ok = false;
    explicit Overlay(IDirect3DDevice9* device);
    ~Overlay();
};
Overlay::Overlay(IDirect3DDevice9* device) : d(device) {
    if (FAILED(d->GetBackBuffer(0, 0, D3DBACKBUFFER_TYPE_MONO, &back))) return;
    D3DSURFACE_DESC desc{};
    back->GetDesc(&desc);
    if (FAILED(d->CreateStateBlock(D3DSBT_ALL, &saved))) { back->Release(); back = nullptr; return; }
    d->GetRenderTarget(0, &oldTarget);
    d->GetDepthStencilSurface(&oldDepth);
    d->SetRenderTarget(0, back);
    d->SetDepthStencilSurface(nullptr);
    W = static_cast<float>(desc.Width), H = static_cast<float>(desc.Height);
    const D3DVIEWPORT9 view{0, 0, desc.Width, desc.Height, 0, 1};
    d->SetViewport(&view);
    d->SetVertexShader(nullptr);
    d->SetPixelShader(nullptr);
    d->SetFVF(kFvf);
    for (const auto [state, value] : {std::pair<D3DRENDERSTATETYPE, DWORD>{D3DRS_ZENABLE, FALSE}, {D3DRS_ZWRITEENABLE, FALSE}, {D3DRS_ALPHABLENDENABLE, TRUE},
             {D3DRS_SRCBLEND, D3DBLEND_SRCALPHA}, {D3DRS_DESTBLEND, D3DBLEND_INVSRCALPHA}, {D3DRS_BLENDOP, D3DBLENDOP_ADD}, {D3DRS_CULLMODE, D3DCULL_NONE},
             {D3DRS_LIGHTING, FALSE}, {D3DRS_ALPHATESTENABLE, FALSE}, {D3DRS_SCISSORTESTENABLE, FALSE}, {D3DRS_STENCILENABLE, FALSE}, {D3DRS_FOGENABLE, FALSE},
             {D3DRS_COLORWRITEENABLE, 0xF}, {D3DRS_SRGBWRITEENABLE, FALSE}, {D3DRS_SEPARATEALPHABLENDENABLE, FALSE}})
        d->SetRenderState(state, value);
    for (const auto [state, value] : {std::pair<D3DSAMPLERSTATETYPE, DWORD>{D3DSAMP_MINFILTER, D3DTEXF_LINEAR}, {D3DSAMP_MAGFILTER, D3DTEXF_LINEAR},
             {D3DSAMP_MIPFILTER, D3DTEXF_NONE}, {D3DSAMP_ADDRESSU, D3DTADDRESS_CLAMP}, {D3DSAMP_ADDRESSV, D3DTADDRESS_CLAMP}, {D3DSAMP_SRGBTEXTURE, FALSE}})
        d->SetSamplerState(0, state, value);
    d->SetTextureStageState(1, D3DTSS_COLOROP, D3DTOP_DISABLE);
    d->SetTextureStageState(1, D3DTSS_ALPHAOP, D3DTOP_DISABLE);
    d->SetTextureStageState(0, D3DTSS_TEXCOORDINDEX, 0);
    d->SetTextureStageState(0, D3DTSS_TEXTURETRANSFORMFLAGS, D3DTTFF_DISABLE);

    scene = SUCCEEDED(d->BeginScene()); // the game may present from inside its own scene
    ok = true;
}
Overlay::~Overlay() {
    if (!back) return;
    if (scene) d->EndScene();
    saved->Apply();
    saved->Release();
    d->SetRenderTarget(0, oldTarget);
    d->SetDepthStencilSurface(oldDepth);
    if (oldTarget) oldTarget->Release();
    if (oldDepth) oldDepth->Release();
    back->Release();
}

void drawLoading(IDirect3DDevice9* d) {
    if (!loading || mapIndex < 0 || !assets.title || !assets.text) return;
    if (GetTickCount() - loadStart > 240000) { loading = 0; return; } // something went wrong: never stay forever
    const SurvivalMap& m = kSurvivalMaps[mapIndex];
    Overlay o(d);
    if (!o.ok) return;
    const float W = o.W, H = o.H, s = H / 480.0f;
    ++frames[o.scene];
    {
        solid(d);
        quad(d, 0, 0, W, H, rgba(0, 0, 0, 1), rgba(0, 0, 0, 1));
        if (IDirect3DTexture9* t = assets.picture[mapIndex]) { // the whole screen, cropped to keep the picture's shape
            // MP's loadscreen_mp_<map> pictures are 4:3 art squeezed into 1024 x 1024 (MP draws them over the whole 640 x 480
            // screen), so their shape is 4:3, not the texture's 1:1
            const float aspect = 4.0f / 3.0f;
            float u0 = 0, v0 = 0, u1 = 1, v1 = 1;
            if (W / H > aspect) { const float cut = (1 - aspect * H / W) / 2; v0 = cut, v1 = 1 - cut; }
            else { const float cut = (1 - W / H / aspect) / 2; u0 = cut, u1 = 1 - cut; }
            textured(d, t, false);
            quad(d, 0, 0, W, H, rgba(1, 1, 1, 1), rgba(1, 1, 1, 1), u0, v0, u1, v1);
            solid(d);
        }
        quad(d, 0, H * 0.45f, W, H * 0.55f, rgba(0, 0, 0, 0), rgba(0, 0, 0, 0.9f)); // dark at the bottom for the text
        quad(d, 0, 0, W, 70 * s, rgba(0, 0, 0, 0.75f), rgba(0, 0, 0, 0));
        const float left = 40 * s, gold[3] = {1.0f, 0.82f, 0.35f};
        const float big = 30.0f / assets.title->pixelHeight * s, body = 13.0f / assets.text->pixelHeight * s; // fonts are checked in loadScreenAssets
        text(d, assets.title, "SURVIVAL", left, 46 * s, 0.75f * big, rgba(gold[0], gold[1], gold[2], 1));
        text(d, assets.text, "Tier " + std::to_string(m.tier) + "   " + kTierDifficulty[m.tier - 1], left + textWidth(assets.title, "SURVIVAL   ", 0.75f * big), 44 * s, body, rgba(0.9f, 0.9f, 0.9f, 1));
        text(d, assets.title, m.title, left, H - 120 * s, 1.5f * big, rgba(1, 1, 1, 1));
        float y = paragraph(d, assets.text, m.place, left, H - 92 * s, W - 2 * left, body, 17 * s, rgba(0.92f, 0.92f, 0.92f, 1));
        paragraph(d, assets.text, std::string("Enemies: ") + kTierEnemies[m.tier - 1], left, y, W - 2 * left, body, 17 * s, rgba(1.0f, 0.65f, 0.52f, 1));
        // progress: the share of the level's fastfile read so far, then "Starting" while the level sets itself up
        const float frac = zoneSize > 0 ? (std::min)(1.0f, static_cast<float>(zoneRead) / zoneSize) : 0.0f;
        const float barY = H - 30 * s, barW = W - 2 * left;
        solid(d);
        quad(d, left - 1, barY - 1, barW + 2, 6 * s + 2, rgba(0.5f, 0.5f, 0.5f, 0.6f), rgba(0.5f, 0.5f, 0.5f, 0.6f));
        quad(d, left, barY, barW, 6 * s, rgba(0, 0, 0, 0.85f), rgba(0, 0, 0, 0.85f));
        quad(d, left, barY, (std::max)(1.0f, barW * frac), 6 * s, rgba(gold[0], gold[1], gold[2], 1), rgba(gold[0] * 0.75f, gold[1] * 0.75f, gold[2] * 0.75f, 1));
        const std::string state = frac >= 1 ? "Starting..." : "Loading...  " + std::to_string(static_cast<int>(frac * 100)) + "%";
        text(d, assets.text, state, left + barW - textWidth(assets.text, state, body), barY - 7 * s, body, rgba(0.9f, 0.9f, 0.9f, 1));
    }
}

// Survival's 3D armory icons + distance, MW3 style: rendered in a single D3D9 pass from cg.refdef (zero lag/vibration).
// Script sends "mml <kind> <open> <x> <y> <z> ..." into a double buffer for atomic, flicker-free rendering.
struct Label { int kind, open; float p[3]; };
Label labelBuf[2][8];
int labelCountBuf[2];
volatile LONG labelIdx;
volatile DWORD labelTime;
void survivalLabels(const char* s) {
    const LONG next = 1 - labelIdx;
    int n = 0, used, kind, open;
    float x, y, z;
    for (s += 3; n < 8 && sscanf_s(s, " %d %d %f %f %f%n", &kind, &open, &x, &y, &z, &used) == 5; s += used)
        labelBuf[next][n++] = {kind, open, {x, y, z}};
    labelCountBuf[next] = n;
    InterlockedExchange(&labelIdx, next);
    labelTime = GetTickCount();
}
void ensureArmoryTextures() {
    static const char* const kMat[3] = {"surv_mm_weapons", "surv_mm_equipment", "compass_objpoint_airstrike"};
    static const char* const kImg[3] = {"hud_m4carbine", "grenadeicon", "compass_objpoint_airstrike"};
    for (int i = 0; i < 3; ++i)
        if (!assets.armoryTex[i])
            assets.armoryTex[i] = texture(static_cast<const Material*>(gameAsset(kMaterial, kMat[i])), kImg[i]);
}
void drawLabels(IDirect3DDevice9* d) {
    const LONG cur = labelIdx;
    const int n = labelCountBuf[cur];
    if (n <= 0 || GetTickCount() - labelTime > 1500 || !assets.text || loading) return; // stale: the level ended or paused
    if (gameDvar("cl_paused") == "1") return;
    ensureArmoryTextures();
    const char* rd = reinterpret_cast<const char*>(0x720078);
    const int vw = *reinterpret_cast<const int*>(rd + 8), vh = *reinterpret_cast<const int*>(rd + 12);
    const float tx = *reinterpret_cast<const float*>(rd + 16), ty = *reinterpret_cast<const float*>(rd + 20);
    const float* org = reinterpret_cast<const float*>(rd + 24);
    const float* ax = org + 3;
    if (vw <= 0 || vh <= 0 || tx <= 0 || ty <= 0) return;
    Overlay o(d);
    if (!o.ok) return;
    const float sx = o.W / vw, sy = o.H / vh, s = o.H / 480.0f, scale = 10.5f / assets.text->pixelHeight * s;
    static const float kAccent[3][3] = {{1.0f, 0.85f, 0.30f}, {0.45f, 0.98f, 0.55f}, {0.45f, 0.82f, 1.0f}};
    for (int i = 0; i < n; ++i) {
        const Label& lb = labelBuf[cur][i];
        const float v[3] = {lb.p[0] - org[0], lb.p[1] - org[1], lb.p[2] - org[2]};
        const float fwd = v[0] * ax[0] + v[1] * ax[1] + v[2] * ax[2];
        if (fwd < 4) continue; // behind
        const float left = v[0] * ax[3] + v[1] * ax[4] + v[2] * ax[5], up = v[0] * ax[6] + v[1] * ax[7] + v[2] * ax[8];
        const float px = (vw / 2.0f) * (1 - left / fwd / tx) * sx, py = (vh / 2.0f) * (1 - up / fwd / ty) * sy;
        const int kind = lb.kind >= 0 && lb.kind < 3 ? lb.kind : 0;
        const float bw = (kind == 0 ? 30.0f : 22.0f) * s, bh = 20.0f * s, bd = (std::max)(1.0f, 1.5f * s);
        const float bx = px - bw * 0.5f, by = py - bh * 0.5f;
        const float alpha = lb.open ? 0.88f : 0.60f;
        const D3DCOLOR bg = rgba(0.05f, 0.07f, 0.10f, alpha);
        const D3DCOLOR edge = lb.open ? rgba(kAccent[kind][0], kAccent[kind][1], kAccent[kind][2], 0.95f) : rgba(0.48f, 0.52f, 0.58f, 0.75f);
        solid(d);
        quad(d, bx - bd, by - bd, bw + bd * 2, bh + bd * 2, edge, edge);
        quad(d, bx, by, bw, bh, bg, bg);
        if (IDirect3DTexture9* tex = assets.armoryTex[kind]) {
            const float iw = (kind == 0 ? 24.0f : 15.0f) * s, ih = (kind == 0 ? 12.0f : 15.0f) * s;
            const D3DCOLOR ic = lb.open ? rgba(1.0f, 1.0f, 1.0f, 0.98f) : rgba(0.62f, 0.65f, 0.70f, 0.85f);
            textured(d, tex, false);
            quad(d, px - iw * 0.5f, py - ih * 0.5f, iw, ih, ic, ic);
        }
        const int meters = static_cast<int>(sqrtf(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) * 0.0254f + 0.5f);
        const std::string t = std::to_string(meters) + " m";
        const D3DCOLOR tc = lb.open ? rgba(1.0f, 1.0f, 1.0f, 0.95f) : rgba(0.75f, 0.78f, 0.82f, 0.80f);
        text(d, assets.text, t, px - textWidth(assets.text, t, scale) / 2, py + bh * 0.5f + 11.0f * s, scale, tc, true);
    }
}

volatile LONG inPresent;
HRESULT(WINAPI* presentOriginal)(IDirect3DDevice9*, const RECT*, const RECT*, HWND, const RGNDATA*);
HRESULT WINAPI onPresent(IDirect3DDevice9* d, const RECT* a, const RECT* b, HWND w, const RGNDATA* g) {
    InterlockedExchange(&inPresent, 1);
    drawLoading(d);
    survivalFrame();
    drawLabels(d);
#ifdef COD4MOD_TEST
    testFrame(d);
#endif
    const HRESULT r = presentOriginal(d, a, b, w, g);
    InterlockedExchange(&inPresent, 0);
    return r;
}
HRESULT(WINAPI* swapOriginal)(IDirect3DSwapChain9*, const RECT*, const RECT*, HWND, const RGNDATA*, DWORD);
HRESULT WINAPI onSwap(IDirect3DSwapChain9* chain, const RECT* a, const RECT* b, HWND w, const RGNDATA* g, DWORD fl) {
    if (loading) InterlockedIncrement(&swaps);
    if (!inPresent) { // the device's own Present comes here too
        IDirect3DDevice9* d = nullptr;
        if (SUCCEEDED(chain->GetDevice(&d))) {
            drawLoading(d);
            survivalFrame();
            drawLabels(d);
#ifdef COD4MOD_TEST
            testFrame(d);
#endif
            d->Release();
        }
    }
    return swapOriginal(chain, a, b, w, g, fl);
}
// Swaps the entry in the object's table. Code patches on Present do not last: RivaTuner (RTSS) writes its own over them
// after the first frame (seen in the MW3 mod), so the loading screen never showed with native Direct3D 9.
template <class T> void hookSlot(void* object, int slot, T* replacement, T** original) {
    void** entry = *static_cast<void***>(object) + slot;
    DWORD old;
    if (*entry == reinterpret_cast<void*>(replacement) || !VirtualProtect(entry, sizeof *entry, PAGE_READWRITE, &old)) return;
    *original = reinterpret_cast<T*>(*entry);
    *entry = reinterpret_cast<void*>(replacement);
    VirtualProtect(entry, sizeof *entry, old, &old);
}
HRESULT(WINAPI* createOriginal)(IDirect3D9*, UINT, D3DDEVTYPE, HWND, DWORD, D3DPRESENT_PARAMETERS*, IDirect3DDevice9**);
HRESULT WINAPI onCreate(IDirect3D9* self, UINT a, D3DDEVTYPE ty, HWND w, DWORD fl, D3DPRESENT_PARAMETERS* p, IDirect3DDevice9** out) {
    const HRESULT r = createOriginal(self, a, ty, w, fl, p, out);
#ifdef COD4MOD_TEST
    if (w) testWindow(w);
#endif
    if (SUCCEEDED(r) && *out) { // every device (a video restart makes a new one); hookSlot skips a table already patched
        hookSlot(*out, 17, &onPresent, &presentOriginal);
        IDirect3DSwapChain9* chain = nullptr;
        if (SUCCEEDED((*out)->GetSwapChain(0, &chain))) {
            hookSlot(chain, 3, &onSwap, &swapOriginal);
            chain->Release();
        }
        modLog("[mod] device hooked\n");
    }
    return r;
}
} // namespace

void deviceCreated(void* d3d) {
    if (!d3d || createOriginal) return;
    hookSlot(d3d, 16, &onCreate, &createOriginal);
    MH_CreateHookApi(L"kernel32", "ReadFile", reinterpret_cast<void*>(onReadFile), reinterpret_cast<void**>(&readFile));
    MH_CreateHookApi(L"kernel32", "ReadFileEx", reinterpret_cast<void*>(onReadFileEx), reinterpret_cast<void**>(&readFileEx));
    MH_EnableHook(MH_ALL_HOOKS);
}

// main thread (menu): the pictures and fonts, looked up while no level loads
void loadScreenAssets() {
    if (assetsReady) return;
    for (int i = 0; i < kSurvivalMapCount; ++i) {
        const std::string image = std::string("loadscreen_mp_") + (kSurvivalMaps[i].map + 5);
        assets.picture[i] = texture(static_cast<const Material*>(gameAsset(kMaterial, image.c_str())), image.c_str());
        if (IDirect3DTexture9* t = assets.picture[i]) {
            const GfxImage* g = static_cast<const Material*>(gameAsset(kMaterial, image.c_str()))->textures[0].image;
            D3DSURFACE_DESC td{}; t->GetLevelDesc(0, &td);
            char line[260];
            sprintf_s(line, "[mod] load screen picture %s: image %ux%u picmip %d,%d noPicmip %d category %d, texture %ux%u format %08x levels %lu\n", image.c_str(),
                g->width, g->height, g->picmip[0], g->picmip[1], g->noPicmip, g->category, td.Width, td.Height, static_cast<unsigned>(td.Format), t->GetLevelCount());
            modLog(line);
        }
    }
    assets.title = font("fonts/objectiveFont");
    assets.text = font("fonts/normalFont");
    assetsReady = true;
    modLog(std::string("[mod] load screen assets: picture ") + (assets.picture[0] ? "yes" : "no") + ", fonts " + (assets.title ? "yes" : "no") + "/" + (assets.text ? "yes" : "no") + "\n");
}
void zoneOpened(const char* name, HANDLE file) { // surv_<map>.ff opened from survival\zone
    std::string map = name;
    if (map.size() > 3 && !_stricmp(map.c_str() + map.size() - 3, ".ff")) map.resize(map.size() - 3);
    const SurvivalMap* m = survivalMap(map.c_str());
    if (!m || file == INVALID_HANDLE_VALUE) return;
    const int index = static_cast<int>(m - kSurvivalMaps);
    if (file) { // the zone itself: its reads drive the bar
        LARGE_INTEGER size{};
        GetFileSizeEx(file, &size);
        zoneRead = 0;
        zoneSize = size.QuadPart;
        zoneFile = file;
    } else { // the level's load film starts before the zone opens: show the screen from then on, the bar at 0
        zoneFile = nullptr;
        zoneSize = 0;
    }
    if (loading && mapIndex == index) return;
    mapIndex = index;
    loadStart = GetTickCount();
    InterlockedExchange(&loading, 1);
    modLog("[mod] loading screen for " + map + "\n");
}
void levelStarted() {
    if (InterlockedExchange(&loading, 0)) modLog("[mod] loading screen done after " + std::to_string((GetTickCount() - loadStart) / 1000.0) + " s, frames " + std::to_string(frames[1]) + " + " + std::to_string(frames[0]) + " outside a scene, swaps " + std::to_string(swaps) + "\n");
}

void survivalLabelPoints(const char* s) { survivalLabels(s); }
