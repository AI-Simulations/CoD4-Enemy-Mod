"""Hidden, muted run of iw3sp.exe with the test DLL. Usage: run.py <plan.json>
plan: {"args": [...], "seconds": n, "cmds": [[t, "text"], ...], "until": "log text that ends the run"}.
The game runs from test/game (links to the installed files, own profile and DLL)."""
import ctypes, json, os, shutil, subprocess, sys, time
from ctypes import wintypes as w
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAME = os.path.join(ROOT, "test", "game") # links to the installed game: nothing there is touched
plan = json.load(open(sys.argv[1]))
OUT = os.path.join(ROOT, "test", "out")
DLL = os.path.join(GAME, "d3d9.dll"); LOG = os.path.join(OUT, "log.txt")

class SI(ctypes.Structure):
    _fields_ = [("cb", w.DWORD), ("r1", w.LPWSTR), ("lpDesktop", w.LPWSTR), ("title", w.LPWSTR), ("x", w.DWORD), ("y", w.DWORD), ("xs", w.DWORD), ("ys", w.DWORD),
        ("xc", w.DWORD), ("yc", w.DWORD), ("fill", w.DWORD), ("flags", w.DWORD), ("show", w.WORD), ("r2", w.WORD), ("r3", ctypes.c_void_p), ("i", w.HANDLE), ("o", w.HANDLE), ("e", w.HANDLE)]
class PI(ctypes.Structure):
    _fields_ = [("hProcess", w.HANDLE), ("hThread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]
u = ctypes.WinDLL("user32", use_last_error=True); k = ctypes.WinDLL("kernel32", use_last_error=True)
u.GetWindowThreadProcessId.argtypes = [w.HWND, ctypes.c_void_p]; u.GetWindowTextW.argtypes = [w.HWND, w.LPWSTR, ctypes.c_int]; u.GetClassNameW.argtypes = u.GetWindowTextW.argtypes
u.SendMessageTimeoutW.argtypes = [w.HWND, w.UINT, w.WPARAM, ctypes.c_void_p, w.UINT, w.UINT, ctypes.c_void_p]; u.EnumChildWindows.argtypes = [w.HWND, ctypes.c_void_p, w.LPARAM]
u.CreateDesktopW.restype = w.HANDLE
u.CreateDesktopW.argtypes = [w.LPCWSTR, w.LPCWSTR, ctypes.c_void_p, w.DWORD, w.DWORD, ctypes.c_void_p]
k.CreateProcessW.argtypes = [w.LPCWSTR, w.LPWSTR, ctypes.c_void_p, ctypes.c_void_p, w.BOOL, w.DWORD, ctypes.c_void_p, w.LPCWSTR, ctypes.POINTER(SI), ctypes.POINTER(PI)]
k.SetProcessAffinityMask.argtypes = [w.HANDLE, ctypes.c_size_t]
k.WaitForSingleObject.argtypes = [w.HANDLE, w.DWORD]; k.TerminateProcess.argtypes = [w.HANDLE, w.UINT]
k.GetExitCodeProcess.argtypes = [w.HANDLE, ctypes.POINTER(w.DWORD)]
from pycaw.pycaw import AudioUtilities
import threading


def audio(mute, pid, timeout=3.0):
    """Mutes/unmutes the game's audio session in a helper thread: a hung pycaw/COM call cannot stall the run.
    Returns True when the session was found and set in time."""
    done = []
    def work():
        import comtypes
        comtypes.CoInitialize()
        try:
            for s in AudioUtilities.GetAllSessions():
                if s.ProcessId == pid: s.SimpleAudioVolume.SetMute(mute, None); done.append(1)
        except Exception as e: done.append(0); print("audio:", repr(e)[:200], flush=True) if not getattr(audio, "said", 0) and not setattr(audio, "said", 1) else None
        finally: comtypes.CoUninitialize()
    th = threading.Thread(target=work, daemon=True); th.start(); th.join(timeout)
    return 1 in done
for attempt in range(195): # another session's game goes first
    busy = subprocess.run(["tasklist", "/FO", "CSV", "/NH"], capture_output=True, text=True).stdout.lower()
    for pid in os.environ.get("COD4MOD_IGNORE_PID", "").split(): # a hung copy without a window does not count
        busy = "\n".join(l for l in busy.splitlines() if '"%s"' % pid not in l)
    names = [n for n in ("iw3sp.exe", "iw5sp.exe", "iw7_ship.exe", "shadps4.exe", "aces.exe") if n in busy]
    if not names: break
    time.sleep(3)
else: raise SystemExit("%s is running: one game at a time" % names)
for d in (OUT,): os.makedirs(d, exist_ok=True)
for f in os.listdir(OUT):
    if f.endswith((".txt", ".bmp", ".png", ".log")): os.remove(os.path.join(OUT, f))
os.environ.update(COD4MOD_TEST_DIR=OUT, COD4MOD_TEST_D3D9=r"E:\ports\mw3-mod\ref\dxvk\dxvk-3.2\x32\d3d9.dll", DXVK_LOG_PATH=OUT, DXVK_STATE_CACHE_PATH=OUT, __COMPAT_LAYER="RunAsInvoker")
desk = u.CreateDesktopW("Cod4Tests", None, None, 0, 0x10000000, None)
if not desk: raise SystemExit("no desktop: %d" % ctypes.get_last_error())
pi = PI(); muted = False
try:
    shutil.copy2(os.path.join(ROOT, "build", "test", "d3d9.dll"), DLL)
    if os.path.exists(os.path.join(GAME, "__iw3sp")): os.remove(os.path.join(GAME, "__iw3sp")) # left by a killed run: the game would ask for safe mode
    si = SI(); si.cb = ctypes.sizeof(si); si.lpDesktop = "Cod4Tests"
    args = [os.path.join(GAME, "iw3sp.exe"), "+set", "r_fullscreen", "0", "+set", "r_mode", "640x480",
        "+set", "com_maxfps", "30", "+set", "snd_volume", "0", "+set", "com_introPlayed", "1", "+set", "com_recommendedSet", "1",
        "+set", "r_picmip_manual", "1", "+set", "r_picmip", "3", "+set", "r_picmip_bump", "3", "+set", "r_picmip_spec", "3", "+set", "sm_enable", "0", "+set", "r_glow_allowed", "0"] + plan.get("args", [])
    if plan.get("record"): # a video: full graphics, with sound (record.cpp keeps it from the speakers)
        os.environ["COD4MOD_RECORD"] = "1"
        args = args[:1] + ["+set", "r_fullscreen", "0", "+set", "r_mode", "1920x1080", "+set", "com_maxfps", "60", "+set", "com_introPlayed", "1", "+set", "com_recommendedSet", "1", "+set", "snd_volume", "0.8",
            "+set", "r_picmip_manual", "1", "+set", "r_picmip", "0", "+set", "r_picmip_bump", "0", "+set", "r_picmip_spec", "0", "+set", "sm_enable", "1", "+set", "r_glow_allowed", "1", "+set", "r_texFilterAnisoMin", "8", "+set", "cg_fov", "65", "+set", "cg_drawMantleHint", "0"] + plan.get("args", [])
    if not k.CreateProcessW(None, ctypes.create_unicode_buffer(subprocess.list2cmdline(args)), None, None, False, 0x4000, None, GAME, ctypes.byref(si), ctypes.byref(pi)):
        raise SystemExit("start error %d" % ctypes.get_last_error())
    k.SetProcessAffinityMask(pi.hProcess, 0x7F)
    limit = plan["seconds"] + 60 + (90 if plan.get("record") else 0)
    def watchdog(): # whatever hangs (pycaw, the game, PIL): unmute, end the game and exit
        print("watchdog: run exceeded %ds, killing the game; unmuted" % limit, audio(0, pi.pid, 2.0), flush=True)
        k.TerminateProcess(pi.hProcess, 1)
        mark = os.path.join(GAME, "__iw3sp")
        if os.path.exists(mark): os.remove(mark)
        os._exit(3)
    dog = threading.Timer(limit, watchdog); dog.daemon = True; dog.start()
    t0 = time.time(); cmds = list(plan.get("cmds", [])); code = w.DWORD(); seen = 0; next_mute = 0.0
    while time.time() - t0 < plan["seconds"]:
        if time.time() >= next_mute: # until muted every 0.5 s, then every 2 s (the session can be recreated)
            muted = audio(1, pi.pid) or muted
            next_mute = time.time() + (2.0 if muted else 0.5)
        if k.WaitForSingleObject(pi.hProcess, 50) == 0: break
        if cmds and time.time() - t0 >= cmds[0][0] and not os.path.exists(os.path.join(OUT, "cmd.txt")):
            tmp = os.path.join(OUT, "cmd.tmp")
            open(tmp, "w", newline="\n").write(cmds.pop(0)[1])
            os.replace(tmp, os.path.join(OUT, "cmd.txt"))
        if plan.get("until") and os.path.exists(LOG) and os.path.getsize(LOG) != seen:
            seen = os.path.getsize(LOG)
            if plan["until"] in open(LOG, errors="replace").read(): time.sleep(plan.get("after", 2)); break
    if plan.get("hang_test"): time.sleep(10 ** 6) # checks the watchdog
    if plan.get("record"):
        open(os.path.join(OUT, "cmd.tmp"), "w").write("test_rec stop"); os.replace(os.path.join(OUT, "cmd.tmp"), os.path.join(OUT, "cmd.txt")); t1 = time.time()
        while time.time() - t1 < 80 and "[rec] stop" not in open(LOG, errors="replace").read(): time.sleep(0.5)
    def seen_window(h, _):
        a = ctypes.create_unicode_buffer(400); pid = w.DWORD(); u.GetWindowThreadProcessId(h, ctypes.byref(pid))
        if pid.value == pi.pid:
            u.GetWindowTextW(h, a, 400); cl = ctypes.create_unicode_buffer(99); u.GetClassNameW(h, cl, 99); kids = []
            def kid(c, _):
                b = ctypes.create_unicode_buffer(400); u.SendMessageTimeoutW(c, 13, 400, b, 2, 200, None); kids.append(b.value); return True
            cb2 = PROC(kid); u.EnumChildWindows(h, cb2, 0); print("window", cl.value, a.value, kids, flush=True)
        return True
    PROC = ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM); cb = PROC(seen_window)
    if plan.get("windows"): u.EnumDesktopWindows(w.HANDLE(desk), cb, 0)
    k.GetExitCodeProcess(pi.hProcess, ctypes.byref(code))
    print("ran %.0fs exit 0x%x muted %s" % (time.time() - t0, code.value, muted), flush=True)
finally:
    if pi.hProcess:
        print("unmuted", audio(0, pi.pid), flush=True) # unmute first: Windows keeps an app's mute for its next start (snd_volume 0 keeps it silent)
        k.TerminateProcess(pi.hProcess, 1); k.WaitForSingleObject(pi.hProcess, 5000)
    mark = os.path.join(GAME, "__iw3sp")
    if os.path.exists(mark): os.remove(mark)
    from PIL import Image
    for f in os.listdir(OUT):
        if f.endswith(".bmp"): Image.open(os.path.join(OUT, f)).convert("RGB").save(os.path.join(OUT, f[:-3] + "png")); os.remove(os.path.join(OUT, f))
    print(sorted(f for f in os.listdir(OUT)), flush=True)
