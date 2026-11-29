"""Packs rendered character frames into a sprite sheet (one column per frame, rows: down, up, left, right),
lightly sharpened (see crisp.py). No outline: Bill didn't like the dark border.
    python3 tools/render/sheet.py FRAMES_DIR NAME OUT.png
Needs Pillow and numpy.
"""
import sys
sys.path.insert(0, __import__('os').path.dirname(__file__))
from crisp import sharpen
import numpy as np
from PIL import Image, ImageFilter

src, name, out = sys.argv[1:4]
import glob, os
FRAMES = len(glob.glob(os.path.join(src, "_%s_0_*.png" % name)))

frames = [[Image.open("%s/_%s_%d_%d.png" % (src, name, d, f)).convert("RGBA") for f in range(FRAMES)] for d in range(4)]
w, h = frames[0][0].size
sheet = Image.new("RGBA", (w * FRAMES, h * 4))
for d in range(4):
    for f in range(FRAMES):
        sheet.paste(sharpen(frames[d][f]), (f * w, d * h))
sheet.save(out)
print("wrote", out)
