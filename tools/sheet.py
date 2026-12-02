"""Contact sheet of a take: sheet.py <video> <start s> <seconds> <per second> <out.jpg>"""
import subprocess, sys
v, s, n, r, out = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4]), sys.argv[5]
count = int(n * r); cols = 8; rows = (count + cols - 1) // cols
vf = "fps=%g,scale=300:-1,drawtext=fontfile='C\\:/Windows/Fonts/arial.ttf':text='%%{pts\\:flt\\:%g}':x=4:y=4:fontsize=20:fontcolor=yellow:box=1:boxcolor=black,tile=%dx%d" % (r, s, cols, rows)
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss", str(s), "-t", str(n), "-i", v, "-vf", vf, "-frames:v", "1", "-q:v", "4", out], check=True)
