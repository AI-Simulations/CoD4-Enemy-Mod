"""Cuts the YouTube video from the recorded takes (test/takes/<name>/video.mkv + sound*.raw, see src/record.cpp).
Usage: edit.py -> video/all_ghillied_up_enemy.mp4 and video/thumbnail.jpg"""
import glob, os, subprocess
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TAKES = os.path.join(ROOT, "test", "takes"); OUT = os.path.join(ROOT, "video"); TMP = os.path.join(OUT, "parts")
os.makedirs(TMP, exist_ok=True)
FONT = "C\\:/Windows/Fonts/bahnschrift.ttf"
def esc(t): return t.replace("\\", "\\\\").replace("'", chr(0x2019)).replace(":", "\\:").replace("%", "\\%")
def sound(take): return glob.glob(os.path.join(TAKES, take, "sound*.raw"))[0]

def caption(text, start, length, y="h*0.80", size=46):
    a = "if(lt(t,%g),0,if(lt(t,%g),(t-%g)/0.35,if(lt(t,%g),1,max(0,(%g-t)/0.35))))" % (start, start + 0.35, start, start + length - 0.35, start + length)
    return "drawtext=fontfile='%s':text='%s':x=(w-text_w)/2:y=%s:fontsize=%d:fontcolor=white:alpha='%s':borderw=3:bordercolor=black@0.85" % (FONT, esc(text), y, size, a)

def counter(lost):
    return "drawtext=fontfile='%s':text='SOLDIERS LOST %d':x=60:y=50:fontsize=34:fontcolor=0xE0C9A6:borderw=2:bordercolor=black@0.8" % (FONT, lost)

parts = []
def part(take, a, b, captions=(), lost=None, speed=1.0, fade_in=0.12, fade_out=0.12):
    n = len(parts); out = os.path.join(TMP, "p%02d.mp4" % n); dur = (b - a) / speed
    vf = ["setpts=(PTS-STARTPTS)/%g" % speed]
    if lost is not None: vf.append(counter(lost))
    vf += [caption(*c) for c in captions]
    vf += ["fade=in:st=0:d=%g" % fade_in, "fade=out:st=%g:d=%g" % (dur - fade_out, fade_out), "format=yuv420p"]
    af = ["asetrate=192000*%g" % speed, "aresample=48000", "afade=in:st=0:d=%g" % fade_in, "afade=out:st=%g:d=%g" % (dur - fade_out, fade_out)]
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss", str(a), "-t", str(b - a), "-i", os.path.join(TAKES, take, "video.mkv"),
        "-f", "f32le", "-ar", "192000", "-ac", "2", "-ss", str(a), "-t", str(b - a), "-i", sound(take),
        "-vf", ",".join(vf), "-af", ",".join(af), "-r", "60", "-c:v", "libx264", "-preset", "medium", "-crf", "17", "-c:a", "aac", "-b:a", "256k", "-ar", "48000", out], check=True)
    parts.append(out)

def card(lines, length, take=None, at=0):
    """Text on black; the take's sound under it."""
    n = len(parts); out = os.path.join(TMP, "p%02d.mp4" % n)
    vf = [caption(t, s, l, y, size) for t, s, l, y, size in lines] + ["format=yuv420p"]
    audio = ["-f", "lavfi", "-t", str(length), "-i", "anullsrc=r=48000:cl=stereo"] if not take else ["-f", "f32le", "-ar", "192000", "-ac", "2", "-ss", str(at), "-t", str(length), "-i", sound(take)]
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-t", str(length), "-i", "color=c=0x0b0c0a:s=1920x1080:r=60"] + audio +
        ["-vf", ",".join(vf), "-af", "aresample=48000,afade=in:d=0.5,afade=out:st=%g:d=0.6" % (length - 0.6), "-shortest", "-c:v", "libx264", "-preset", "medium", "-crf", "17", "-c:a", "aac", "-b:a", "256k", "-ar", "48000", out], check=True)
    parts.append(out)

# ---- the cut
part("t0", 44.6, 48.7, fade_in=0.05, fade_out=0.6)                                  # cold open: the last sniper falls
card([("ALL GHILLIED UP", 0.3, 3.9, "h*0.40", 120), ("but you are the enemy", 0.9, 3.3, "h*0.55", 56)], 4.4, "t6", 1.0)
part("t6", 0.2, 9.0, [("Pripyat, 15 years ago. You are one of Zakhaev’s guards.", 4.6, 4.2)], lost=0)
part("t6", 13.0, 17.5, [("Somewhere in this grass: Price and MacMillan.", 0.3, 4.0)], lost=0)
part("t6", 22.0, 27.0, [("Veteran. One bullet and you are out.", 0.3, 4.4)], lost=0)
part("t6", 33.0, 38.5, [("When a soldier dies, you take over the next one.", 0.3, 5.0)], lost=0)
part("t6", 44.0, 48.4, [("Contact.", 1.6, 2.0)], lost=0)
part("t6", 48.4, 56.6, [("Next soldier. Same sniper.", 0.6, 3.2)], lost=1)
part("t6", 61.0, 73.6, [("Their sniper team does not stay in one place.", 0.4, 4.6)], lost=3)
part("t6", 79.0, 94.2, [("Hunting them in the open field...", 0.4, 4.0)], lost=4)
card([("TAKE TWO", 0.2, 2.4, "h*0.42", 90), ("Hardened", 0.6, 2.0, "h*0.56", 50)], 2.8, "t5", 24.0)
part("t5", 27.0, 33.0, [("A ghillie suit in the red dot.", 0.3, 3.2)], lost=0)
part("t5", 31.4, 33.2, [("REPLAY", 0.1, 4.2, "h*0.08", 40)], speed=0.4, fade_in=0.05, fade_out=0.3)
part("t5", 33.0, 44.6, [("One sniper down. MacMillan is still out there.", 0.6, 4.2)], lost=0)
part("t5", 44.6, 51.8, [("He gets the next soldier...", 0.2, 2.6), ("...but not the one after.", 3.4, 2.6)], lost=1, fade_out=0.8)
card([("Every soldier you meet in the mission is you.", 0.3, 3.4, "h*0.40", 54), ("Mod: play Call of Duty 4 as the enemy, 14 more missions.", 3.9, 6.1, "h*0.40", 46),
      ("Gameplay played by a scripted bot through the mod.", 3.9, 6.1, "h*0.50", 34),
      ("github.com/AI-Simulations/CoD4-Enemy-Mod", 3.9, 6.1, "h*0.60", 52)], 10.0, "t6", 105.0)

lst = os.path.join(TMP, "list.txt")
open(lst, "w").write("".join("file '%s'\n" % p.replace("\\", "/") for p in parts))
final = os.path.join(OUT, "all_ghillied_up_enemy.mp4")
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", lst, "-c:v", "copy", "-af", "loudnorm=I=-14:TP=-1.5:LRA=11", "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-movflags", "+faststart", final], check=True)
# thumbnail: the red dot on the ghillie suit
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss", "30.9", "-i", os.path.join(TAKES, "t5", "video.mkv"), "-frames:v", "1", "-vf",
    "crop=1280:720:320:200,scale=1280:720,eq=contrast=1.15:saturation=1.1," + caption("YOU ARE THE ENEMY", -1, 99, "h*0.08", 104) + "," + caption("ALL GHILLIED UP", -1, 99, "h*0.80", 84), os.path.join(OUT, "thumbnail.jpg")], check=True)
print(final)
