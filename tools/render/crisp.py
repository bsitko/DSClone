"""Final step for all rendered art: the game's color palette, then a light unsharp mask on the color
only (alpha untouched) so fine detail survives the denoiser and the half-size display.
LOOK=soft skips both. PALETTE picks the grade; "harvest" is the one Bill chose (2026-11-29): a blend
of the earthy and golden test grades: olive-to-yellow greens, a bit less saturation, warm light."""
import os
import numpy as np
from PIL import Image, ImageFilter

ON = os.environ.get("LOOK", "crisp") == "crisp"
PALETTE = os.environ.get("PALETTE", "harvest")
# the map's time of day (pack_map.py sets it from the map file; LIGHT=... overrides). The harvest grade
# warms the light; a morning keeps its light cool instead.
MAP_LIGHT = ""


def _lum(a):
    return (a * np.array([0.2126, 0.7152, 0.0722])).sum(-1, keepdims=True)


def grade(rgb):
    """rgb: float array 0..1, shape (h, w, 3)."""
    if PALETTE != "harvest":
        return rgb
    a = rgb
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    green = np.clip((g - np.maximum(r, b)) * 3, 0, 1)[..., None]     # how "pure green" each pixel is
    olive = np.stack([g * 0.92, g * 0.88, b * 0.85], -1)
    a = a * (1 - green * 0.52) + olive * green * 0.52                # greens toward olive and dry yellow-green
    l = _lum(a)
    a = l + (a - l) * 0.76                                             # a little less saturation
    l = _lum(a)
    if (os.environ.get("LIGHT") or MAP_LIGHT) == "morning":
        a = a + np.array([-0.02, -0.005, 0.03]) * (1 - l) + np.array([0.0, 0.01, 0.02]) * l     # cool, clean morning air
    else:
        a = a + np.array([-0.005, -0.005, 0.015]) * (1 - l) + np.array([0.06, 0.03, -0.04]) * l   # warm light, cool shade
    a = np.clip(0.5 + (a - 0.5) * 1.1, 0, 1) * np.array([1.015, 1.0, 0.97])
    return np.clip(a, 0, 1)


def _graded(rgb_im):
    a = grade(np.asarray(rgb_im).astype(np.float32) / 255)
    return Image.fromarray((a * 255 + 0.5).astype(np.uint8))


def sharpen(im, radius=1.1, percent=70, threshold=2):
    """Palette grade plus sharpening (the name stays for the scripts that call it)."""
    if not ON:
        return im
    if im.mode == "RGBA":
        r, g, b, a = im.split()
        rgb = _graded(Image.merge("RGB", (r, g, b))).filter(ImageFilter.UnsharpMask(radius, percent, threshold))
        return Image.merge("RGBA", (*rgb.split(), a))
    return _graded(im.convert("RGB")).filter(ImageFilter.UnsharpMask(radius, percent, threshold))
