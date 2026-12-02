// Test build only: video and sound of a run for editing, and the view of the soldier the script plays (see video_bot in the script).
#ifdef COD4MOD_TEST
#include <windows.h>
#include <cmath>
#include <cstdio>
#include <string>
#include <d3d9.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <condition_variable>
#include <deque>
#include <mutex>
#include <thread>
#include <vector>
#include "MinHook.h"
#include "mod.h"
namespace {
constexpr int kFps = 60;
double now() { LARGE_INTEGER f, c; QueryPerformanceFrequency(&f); QueryPerformanceCounter(&c); return double(c.QuadPart) / f.QuadPart; }
volatile bool recording;
double begin;
std::string dir;

// ---- video: the back buffer goes to ffmpeg at a constant rate
HANDLE pipeIn, encoder;
long long framesOut;
constexpr int kRing = 3;
IDirect3DSurface9 *target[kRing], *plain[kRing];
double stamp[kRing];
int ring; unsigned width, height;
std::mutex lock; std::condition_variable wake;
std::deque<std::pair<std::vector<char>, int>> queue;
void writer() {
    for (;;) {
        std::pair<std::vector<char>, int> item;
        { std::unique_lock l(lock); wake.wait(l, [] { return !queue.empty(); }); item = std::move(queue.front()); queue.pop_front(); }
        if (item.first.empty()) { CloseHandle(pipeIn); return; }
        DWORD n;
        for (int i = 0; i < item.second; ++i) if (!WriteFile(pipeIn, item.first.data(), (DWORD)item.first.size(), &n, nullptr)) break;
    }
}
bool startEncoder() {
    SECURITY_ATTRIBUTES sa{sizeof sa, nullptr, TRUE}; HANDLE out;
    if (!CreatePipe(&out, &pipeIn, &sa, 1 << 22)) return false;
    SetHandleInformation(pipeIn, HANDLE_FLAG_INHERIT, 0);
    HANDLE err = CreateFileA((dir + "\\ffmpeg.log").c_str(), GENERIC_WRITE, FILE_SHARE_READ, &sa, CREATE_ALWAYS, 0, nullptr);
    char cmd[900];
    sprintf_s(cmd, "ffmpeg -y -loglevel warning -f rawvideo -pix_fmt bgra -s %ux%u -r %d -i - -c:v libx264 -preset ultrafast -crf 14 -threads 4 -pix_fmt yuv420p \"%s\\video.mkv\"", width, height, kFps, dir.c_str());
    STARTUPINFOA si{sizeof si}; PROCESS_INFORMATION pi{};
    si.dwFlags = STARTF_USESTDHANDLES; si.hStdInput = out; si.hStdOutput = err; si.hStdError = err;
    const bool ok = CreateProcessA(nullptr, cmd, nullptr, nullptr, TRUE, CREATE_NO_WINDOW | BELOW_NORMAL_PRIORITY_CLASS, nullptr, nullptr, &si, &pi);
    CloseHandle(out); CloseHandle(err);
    if (ok) { CloseHandle(pi.hThread); encoder = pi.hProcess; std::thread(writer).detach(); }
    modLog(ok ? "[rec] encoder started\n" : "[rec] NO ENCODER\n");
    return ok;
}
void collect(int i) {
    if (!stamp[i]) return;
    const int want = int((stamp[i] - begin) * kFps) + 1 - int(framesOut);
    stamp[i] = 0;
    if (want <= 0) return;
    D3DLOCKED_RECT r{};
    IDirect3DDevice9* d; target[i]->GetDevice(&d);
    const HRESULT h = d->GetRenderTargetData(target[i], plain[i]); d->Release();
    if (FAILED(h) || FAILED(plain[i]->LockRect(&r, nullptr, D3DLOCK_READONLY))) return;
    std::pair<std::vector<char>, int> item; item.first.resize(size_t(width) * height * 4); item.second = want;
    for (unsigned y = 0; y < height; ++y) memcpy(item.first.data() + size_t(y) * width * 4, static_cast<char*>(r.pBits) + y * r.Pitch, width * 4);
    plain[i]->UnlockRect();
    std::lock_guard l(lock);
    if (queue.size() > 5) return; // the encoder is behind: the next picture stands in for this one
    framesOut += want; queue.push_back(std::move(item)); wake.notify_one();
}

// ---- sound: what the game hands to Windows, before any volume or mute; what is played is silence
constexpr int kClients = 4;
struct Client { void* self; BYTE* data; long long frames; FILE* file; } clients[kClients];
unsigned rate = 48000, block = 8;
HRESULT (STDMETHODCALLTYPE* getBuffer)(void*, UINT32, BYTE**);
HRESULT (STDMETHODCALLTYPE* releaseBuffer)(void*, UINT32, DWORD);
Client* clientOf(void* self) {
    for (Client& c : clients) { if (c.self == self) return &c; if (!c.self) { c.self = self; return &c; } }
    return nullptr;
}
HRESULT STDMETHODCALLTYPE onGetBuffer(void* self, UINT32 n, BYTE** data) {
    const HRESULT h = getBuffer(self, n, data);
    if (SUCCEEDED(h)) if (Client* c = clientOf(self)) c->data = *data;
    return h;
}
HRESULT STDMETHODCALLTYPE onReleaseBuffer(void* self, UINT32 n, DWORD flags) {
    Client* c = clientOf(self);
    if (c && c->data && n) {
        if (recording) {
            if (!c->file) { char path[MAX_PATH]; sprintf_s(path, "%s\\sound%d.raw", dir.c_str(), int(c - clients)); fopen_s(&c->file, path, "wb"); c->frames = 0; }
            if (c->file) {
                static const std::vector<char> silence(size_t(48000) * 64);
                const long long due = static_cast<long long>((now() - begin) * rate);
                if (due - c->frames > rate / 5) { long long gap = due - c->frames; c->frames += gap; for (; gap > 0; gap -= 48000) fwrite(silence.data(), block, size_t(gap > 48000 ? 48000 : gap), c->file); }
                fwrite(flags & AUDCLNT_BUFFERFLAGS_SILENT ? silence.data() : reinterpret_cast<char*>(c->data), block, n, c->file);
                c->frames += n;
            }
        }
        memset(c->data, 0, size_t(n) * block);
        c->data = nullptr;
    }
    return releaseBuffer(self, n, flags);
}
DWORD WINAPI hookSound(void*) {
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    IMMDeviceEnumerator* e = nullptr; IMMDevice* dev = nullptr; IAudioClient* a = nullptr; IAudioRenderClient* r = nullptr; WAVEFORMATEX* f = nullptr;
    if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, __uuidof(IMMDeviceEnumerator), reinterpret_cast<void**>(&e))) && SUCCEEDED(e->GetDefaultAudioEndpoint(eRender, eConsole, &dev)) &&
        SUCCEEDED(dev->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(&a))) && SUCCEEDED(a->GetMixFormat(&f)) && SUCCEEDED(a->Initialize(AUDCLNT_SHAREMODE_SHARED, 0, 10000000, 0, f, nullptr)) &&
        SUCCEEDED(a->GetService(__uuidof(IAudioRenderClient), reinterpret_cast<void**>(&r)))) {
        rate = f->nSamplesPerSec; block = f->nBlockAlign;
        char line[200]; sprintf_s(line, "[rec] sound %u Hz %u channels %u bytes\n", rate, f->nChannels, block); modLog(line);
        void** vt = *reinterpret_cast<void***>(r);
        MH_CreateHook(vt[3], reinterpret_cast<void*>(onGetBuffer), reinterpret_cast<void**>(&getBuffer)); MH_EnableHook(vt[3]);
        MH_CreateHook(vt[4], reinterpret_cast<void*>(onReleaseBuffer), reinterpret_cast<void**>(&releaseBuffer)); MH_EnableHook(vt[4]);
    } else modLog("[rec] NO SOUND\n");
    return 0;
}

// ---- the view: turns smoothly to where the script wants to look
float* const view = reinterpret_cast<float*>(0x868728); // the client's own view angles: pitch, yaw
float want[2], speed[2], offset[2], past[8][2];
bool looking, known; int pastAt; double last;
float wrap(float a) { a = fmodf(a, 360.f); return a > 180 ? a - 360 : a < -180 ? a + 360 : a; }
void turn() {
    const double t = now(); const float dt = last ? float(t - last) : 0.016f; last = t;
    memcpy(past[pastAt++ & 7], view, 8);
    if (!looking || !known || dt > 0.2f) return;
    for (int i = 0; i < 2; ++i) {
        const float off = wrap(want[i] - view[i] - offset[i]);
        const float k = 13.f; // a spring without overshoot, with a hand's limits
        speed[i] += (off * k * k - 2 * k * speed[i]) * dt;
        const float top = i ? 330.f : 200.f;
        if (speed[i] > top) speed[i] = top; else if (speed[i] < -top) speed[i] = -top;
        view[i] += speed[i] * dt;
    }
}
} // namespace
// "bot a <pitch> <yaw>": the view right now; "bot t <pitch> <yaw>": look there; "bot off"
void botCommand(const char* s) {
    float p, y;
    if (sscanf_s(s, "bot a %f %f", &p, &y) == 2) {
        const float* old = past[(pastAt + 6) & 7]; // the server's news is a frame or two old
        const float moved = fabsf(wrap(old[1] - view[1])) + fabsf(old[0] - view[0]);
        const float op = wrap(p - old[0]), oy = wrap(y - old[1]);
        if (!known || moved < 0.4f || fabsf(wrap(oy - offset[1])) > 25 || fabsf(wrap(op - offset[0])) > 25) { offset[0] = op; offset[1] = oy; known = true; }
    } else if (sscanf_s(s, "bot t %f %f", &p, &y) == 2) { want[0] = p; want[1] = y; looking = true; }
    else { looking = false; speed[0] = speed[1] = 0; }
}
void recordCommand(const char* s) {
    if (strstr(s, "start") && !recording) {
        begin = now(); framesOut = 0; recording = true; modLog("[rec] start\n");
    } else if (strstr(s, "stop") && recording) {
        recording = false;
        { std::lock_guard l(lock); queue.push_back({}); wake.notify_one(); }
        if (encoder) WaitForSingleObject(encoder, 60000);
        for (Client& c : clients) if (c.file) { fclose(c.file); c.file = nullptr; }
        char line[99]; sprintf_s(line, "[rec] stop %lld frames\n", framesOut); modLog(line);
    }
}
double recordTime() { return recording ? now() - begin : -1; }
void recordFrame(IDirect3DDevice9* d) {
    static double seen; if (now() - seen < 0.002) return; seen = now(); // the device's Present calls the swap chain's
    turn();
    if (!recording) return;
    if (!target[0]) {
        IDirect3DSurface9* back; D3DSURFACE_DESC s;
        if (FAILED(d->GetBackBuffer(0, 0, D3DBACKBUFFER_TYPE_MONO, &back))) return;
        back->GetDesc(&s); back->Release(); width = s.Width; height = s.Height;
        for (int i = 0; i < kRing; ++i) { d->CreateRenderTarget(width, height, s.Format, D3DMULTISAMPLE_NONE, 0, FALSE, &target[i], nullptr); d->CreateOffscreenPlainSurface(width, height, s.Format, D3DPOOL_SYSTEMMEM, &plain[i], nullptr); }
        if (!startEncoder()) { recording = false; return; }
    }
    collect(ring);
    IDirect3DSurface9* back;
    if (SUCCEEDED(d->GetBackBuffer(0, 0, D3DBACKBUFFER_TYPE_MONO, &back))) { if (SUCCEEDED(d->StretchRect(back, nullptr, target[ring], nullptr, D3DTEXF_NONE))) stamp[ring] = now(); back->Release(); }
    ring = (ring + 1) % kRing;
}
void installRecorder(const std::string& out) {
    dir = out;
    if (GetEnvironmentVariableA("COD4MOD_RECORD", nullptr, 0)) CloseHandle(CreateThread(nullptr, 0, hookSound, nullptr, 0, nullptr));
}
#endif
