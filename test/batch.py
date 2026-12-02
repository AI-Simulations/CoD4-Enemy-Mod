"""Runs the plans of one list under E:\\ports\\GAME_LOCK. Usage: batch.py <list.json>: [[name, plan], ...]; keeps each log as test/logs/<name>.txt."""
import json, os, shutil, subprocess, sys, time
LOCK = r"E:\ports\GAME_LOCK"; HERE = os.path.dirname(os.path.abspath(__file__)); end = time.time() + 14400
while True:
    try: os.mkdir(LOCK); break
    except FileExistsError:
        if time.time() > end: sys.exit("no lock")
        time.sleep(0.5)
owner = os.path.join(LOCK, "owner")
try:
    open(owner, "w").write("cod4-mod session")
    os.makedirs(os.path.join(HERE, "logs"), exist_ok=True)
    begin = time.time()
    for name, plan in json.load(open(sys.argv[1])):
        if time.time() - begin > 900: # others wait too
            os.remove(owner); os.rmdir(LOCK); time.sleep(1200)
            while True:
                try: os.mkdir(LOCK); break
                except FileExistsError: time.sleep(0.5)
            open(owner, "w").write("cod4-mod session"); begin = time.time()
        p = os.path.join(HERE, "plan.json"); json.dump(plan, open(p, "w"))
        subprocess.run([sys.executable, "-B", os.path.join(HERE, "run.py"), p])
        log = os.path.join(HERE, "out", "log.txt")
        if plan.get("record"):
            take = os.path.join(HERE, "takes", name); shutil.rmtree(take, ignore_errors=True); os.makedirs(take)
            for f in os.listdir(os.path.join(HERE, "out")):
                if f.endswith((".mkv", ".raw", ".log", ".txt")) and f != "cmd.txt": shutil.move(os.path.join(HERE, "out", f), os.path.join(take, f))
        if os.path.exists(log): shutil.copy2(log, os.path.join(HERE, "logs", name + ".txt"))
finally:
    if os.path.exists(owner): os.remove(owner)
    os.rmdir(LOCK)
