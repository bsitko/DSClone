"""Placeholder water sounds: a babbling brook loop (with a far-off waterfall) and a splash for
wading through fords. Swap either file for a real recording with the same name.

    python3 tools/sound/water.py mods/main_story/audio
Needs numpy and ffmpeg (writes .ogg).
"""
import sys, os, subprocess, tempfile, wave
import numpy as np

SR = 44100
OUT = sys.argv[1]
rng = np.random.default_rng(11)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def lowpass(x, cutoff):
    # FFT brick-ish lowpass with a soft knee (fast for long loops)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / (1 + (f / cutoff) ** 4)
    return np.fft.irfft(X, len(x))


def band(x, lo, hi):
    return lowpass(x, hi) - lowpass(x, lo)


def env(n, a, d):
    x = np.arange(n) / SR
    return np.minimum(1, x / a) * np.exp(-np.maximum(0, x - a) / d)


def save(name, x, gain=0.8):
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    tmp = tempfile.NamedTemporaryFile(suffix=".wav", delete=False).name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "4",
                    os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(tmp)
    print("wrote", name)


def loop(x, fade=1.0):
    k = int(SR * fade)
    x = x.copy(); x[:k] = x[:k] * np.linspace(0, 1, k) + x[-k:] * np.linspace(1, 0, k)
    return x[:-k]


L = 24.0
N = int(SR * (L + 1))
# running water: a hiss that swells and settles, plus hundreds of little gurgles (rising bubbles)
hiss = band(rng.uniform(-1, 1, N), 300, 2400) * (0.7 + 0.3 * lowpass(rng.uniform(-1, 1, N), 0.6) * 20)
gurgle = np.zeros(N)
for _ in range(900):
    i = int(rng.uniform(0, L) * SR); d = rng.uniform(0.02, 0.07); f0 = rng.uniform(500, 1500)
    x = t(d)
    b = np.sin(2 * np.pi * (f0 + f0 * 1.5 * x / d) * x) * env(len(x), 0.003, d / 3)
    gurgle[i:i + len(b)] += b[: N - i] * rng.uniform(0.1, 0.4)
roar = lowpass(rng.uniform(-1, 1, N), 500) * 0.8          # the falls, far off
birds = np.zeros(N)
for _ in range(14):
    st = rng.uniform(0, L - 1); f0 = rng.uniform(2600, 4000); dur = rng.uniform(0.08, 0.2)
    for r in range(rng.integers(1, 4)):
        x = t(dur); i = int((st + r * dur * 1.4) * SR)
        c = np.sin(2 * np.pi * (f0 + rng.uniform(-500, 800) * x / dur) * x) * env(len(x), 0.01, dur / 3)
        birds[i:i + len(c)] += c[: N - i] * rng.uniform(0.15, 0.35)
save("brook", loop(hiss * 0.5 + lowpass(gurgle, 3000) * 0.9 + roar * 0.6 + birds * 0.5), 0.55)
# a splash: a burst of bright noise, then drips
x = t(0.5)
sp = band(rng.uniform(-1, 1, len(x)), 400, 5000) * env(len(x), 0.004, 0.08)
for k in range(5):
    i = int(rng.uniform(0.08, 0.35) * SR); d = 0.04; xx = t(d)
    dr = np.sin(2 * np.pi * rng.uniform(900, 1600) * xx * (1 + xx * 8)) * env(len(xx), 0.002, 0.012)
    sp[i:i + len(dr)] += dr * 0.4
save("splash", sp, 0.45)
