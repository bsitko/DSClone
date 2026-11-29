"""Packs rendered character frames into a sprite sheet (3 columns x 4 rows: down, up, left, right)
and adds a soft dark outline around the figure (not its shadow), so characters read on busy ground.
    python3 tools/render/sheet.py FRAMES_DIR NAME OUT.png
Needs Pillow and numpy.
"""
import sys
import numpy as np
from PIL import Image, ImageFilter

src, name, out = sys.argv[1:4]
OUTLINE = (38, 24, 16)
import glob, os
FRAMES = len(glob.glob(os.path.join(src, "_%s_0_*.png" % name)))

def with_outline(im):
    a = np.asarray(im).astype(np.float32)
    alpha = a[..., 3]
    body = Image.fromarray(((alpha > 245) * 255).astype(np.uint8))
    grown = np.asarray(body.filter(ImageFilter.MaxFilter(5))).astype(np.float32) / 255
    soft = np.asarray(Image.fromarray((grown * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))).astype(np.float32) / 255
    ring = np.clip(soft - (alpha > 245), 0, 1) * 0.9
    # draw the ring over the shadow, under nothing else
    out = a.copy()
    k = ring[..., None]
    out[..., :3] = out[..., :3] * (1 - k) + np.array(OUTLINE) * k
    out[..., 3] = np.maximum(alpha, ring * 255)
    return Image.fromarray(out.clip(0, 255).astype(np.uint8))

frames = [[Image.open("%s/_%s_%d_%d.png" % (src, name, d, f)).convert("RGBA") for f in range(FRAMES)] for d in range(4)]
w, h = frames[0][0].size
sheet = Image.new("RGBA", (w * FRAMES, h * 4))
for d in range(4):
    for f in range(FRAMES):
        sheet.paste(with_outline(frames[d][f]), (f * w, d * h))
sheet.save(out)
print("wrote", out)
