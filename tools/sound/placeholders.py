"""Synthesizes simple placeholder sounds and a short lute tune for the main story, so the game
has audio before real recordings arrive. Swap any file for a real one with the same name.

    python3 tools/sound/placeholders.py mods/main_story/audio
Needs numpy and ffmpeg (writes .ogg).
"""
import sys, os, subprocess, tempfile, wave
import numpy as np

SR = 44100
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

def t(sec):
    return np.arange(int(SR * sec)) / SR

def env(n, a=0.005, d=0.3, curve=4.0):
    x = np.arange(n) / SR
    e = np.minimum(1.0, x / max(a, 1e-4)) * np.exp(-curve * np.maximum(0, x - a) / max(d, 1e-4))
    return e

def noise(sec):
    return rng.uniform(-1, 1, int(SR * sec))

def lowpass(x, cutoff):
    # one-pole filter, cutoff may be an array (sweeps)
    a = np.exp(-2 * np.pi * np.asarray(cutoff) / SR) * np.ones_like(x)
    y = np.zeros_like(x); acc = 0.0
    for i in range(len(x)):
        acc = (1 - a[i]) * x[i] + a[i] * acc
        y[i] = acc
    return y

def highpass(x, cutoff):
    return x - lowpass(x, cutoff)

def pluck(freq, sec, damp=0.996, bright=0.5):
    n = int(SR / freq)
    buf = rng.uniform(-1, 1, n) * bright + (1 - bright) * np.sin(np.linspace(0, 2 * np.pi, n))
    out = np.zeros(int(SR * sec))
    for i in range(len(out)):
        out[i] = buf[i % n]
        buf[i % n] = damp * 0.5 * (buf[i % n] + buf[(i + 1) % n])
    return out

# these are real recordings now (tools/sound/recorded.py); don't overwrite them with synth
RECORDED = {"swing", "hit", "break", "coins", "chest", "cast_lightning", "page", "splash"}

def save(name, x, gain=0.8):
    if name in RECORDED:
        return
    x = np.asarray(x, dtype=np.float64)
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    tmp = tempfile.NamedTemporaryFile(suffix=".wav", delete=False).name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "4",
                    os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(tmp)
    print("wrote", name)

# --- combat
n = noise(0.22); save("swing", highpass(lowpass(n, np.linspace(5000, 600, len(n))), 300) * env(len(n), 0.04, 0.08), 0.5)
n = noise(0.18); thud = np.sin(2 * np.pi * 90 * t(0.18) * np.exp(-t(0.18) * 6)) * env(len(n), 0.002, 0.06)
save("hit", thud + lowpass(n, 1800) * env(len(n), 0.001, 0.03) * 0.8, 0.7)
x = t(0.3); save("hurt", (np.sign(np.sin(2 * np.pi * (300 - 200 * x / 0.3) * x)) * 0.3 + lowpass(noise(0.3), 1200)) * env(len(x), 0.005, 0.1), 0.5)
x = t(0.5); save("enemy_die", (np.sin(2 * np.pi * (420 * np.exp(-x * 3)) * x) + lowpass(noise(0.5), 900) * 0.6) * env(len(x), 0.005, 0.18), 0.6)
x = t(2.2); save("death", sum(np.sin(2 * np.pi * f * x) * np.exp(-x * 1.2) for f in (110, 131, 165)) * env(len(x), 0.05, 1.2, 1.5), 0.6)
# --- world
x = t(0.7); creak = np.sin(2 * np.pi * (180 + 40 * np.sin(x * 9)) * x) * (rng.uniform(0.6, 1, len(x)) ** 3)
save("chest", lowpass(creak, 1500) * env(len(x), 0.05, 0.4, 2) + pluck(523, 0.7, 0.995) * 0.6 * (x > 0.35), 0.6)
n = noise(0.35); save("dig", lowpass(n, 700) * env(len(n), 0.01, 0.12) + lowpass(noise(0.35), 3000) * env(len(n), 0.002, 0.03) * 0.4, 0.7)
n = noise(0.6); save("break", lowpass(n, np.linspace(3000, 300, len(n))) * env(len(n), 0.002, 0.25), 0.8)
n = noise(1.2); save("burn", highpass(lowpass(n, 2500), 400) * (rng.uniform(0, 1, len(n)) > 0.985) * 3 + lowpass(n, 500) * env(len(n), 0.1, 0.7, 1.5), 0.6)
save("coins", sum(pluck(f, 0.5, 0.998, 0.9) * (np.arange(int(SR * 0.5)) > SR * d) for f, d in ((1760, 0), (2093, 0.06), (2637, 0.11))), 0.5)
# --- magic
x = t(0.6); n = noise(0.6)
save("cast_fire", lowpass(n, np.linspace(400, 4000, len(n))) * env(len(n), 0.08, 0.3) + np.sin(2 * np.pi * 70 * x) * env(len(x), 0.02, 0.3) * 0.5, 0.7)
save("cast_frost", sum(np.sin(2 * np.pi * f * x) * env(len(x), 0.003 + k * 0.03, 0.25) for k, f in enumerate((2093, 2637, 3136, 4186))) + highpass(n, 6000) * env(len(n), 0.01, 0.2) * 0.3, 0.5)
n = noise(0.5); crack = n * (rng.uniform(0, 1, len(n)) > 0.7) * env(len(n), 0.001, 0.12)
save("cast_lightning", crack + lowpass(noise(0.5), 200) * env(len(n), 0.01, 0.35) * 2, 0.8)
x = t(1.0); save("heal", sum(np.sin(2 * np.pi * f * x) * env(len(x), 0.05 + k * 0.08, 0.5, 2) for k, f in enumerate((523, 659, 784, 1047))), 0.5)
# --- jingles
seq = [(523, 0), (659, 0.12), (784, 0.24), (1047, 0.36)]
save("level_up", sum(pluck(f, 1.2, 0.998, 0.6) * (np.arange(int(SR * 1.2)) > SR * d) for f, d in seq), 0.6)
seq = [(392, 0), (523, 0.15), (659, 0.3), (784, 0.45), (659, 0.6), (784, 0.75)]
save("quest", sum(pluck(f, 1.6, 0.998, 0.6) * (np.arange(int(SR * 1.6)) > SR * d) for f, d in seq), 0.6)
# --- ambience loops (seamless: crossfade the ends)
def loop(x, fade=1.0):
    k = int(SR * fade)
    x = x.copy(); x[:k] = x[:k] * np.linspace(0, 1, k) + x[-k:] * np.linspace(1, 0, k)
    return x[:-k]
L = 24.0
bed = lowpass(noise(L + 1), 350) * 0.6
birds = np.zeros(int(SR * (L + 1)))
for _ in range(26):
    st = rng.uniform(0, L - 1); f0 = rng.uniform(2600, 4200); dur = rng.uniform(0.08, 0.22)
    for r in range(rng.integers(1, 4)):
        xx = t(dur); i = int((st + r * dur * 1.4) * SR)
        chirp = np.sin(2 * np.pi * (f0 + rng.uniform(-600, 900) * xx / dur) * xx) * env(len(xx), 0.01, dur / 2, 3)
        birds[i:i + len(xx)] += chirp[: len(birds) - i] * rng.uniform(0.2, 0.5)
save("village_day", loop(bed * 0.5 + birds), 0.5)
wind = lowpass(noise(L + 1), 250 + 200 * (np.sin(t(L + 1) * 0.4) + 1)) * (0.6 + 0.4 * np.sin(t(L + 1) * 0.25))
save("forest_wind", loop(wind + birds * 0.4), 0.5)
drips = np.zeros(int(SR * (L + 1)))
for _ in range(30):
    i = int(rng.uniform(0, L) * SR); f = rng.uniform(900, 1800)
    d = np.sin(2 * np.pi * f * t(0.15) * (1 + t(0.15) * 4)) * env(int(SR * 0.15), 0.001, 0.04)
    drips[i:i + len(d)] += d * rng.uniform(0.2, 0.6)
save("cave_drips", loop(lowpass(noise(L + 1), 120) * 0.8 + drips), 0.5)
# --- a gentle village tune on a plucked lute: I - vi - IV - V in D, 4 bars each twice
D = {"D": 293.66, "F#": 369.99, "A": 440.0, "B": 493.88, "G": 392.0, "E": 329.63, "C#": 554.37, "d": 587.33}
chords = [("D", "F#", "A"), ("B", "D", "F#"), ("G", "B", "D"), ("A", "C#", "E")]
beat = 0.42
bars = []
mel = ["A", "B", "A", "F#", "D", "F#", "E", "D", "G", "B", "d", "B", "A", "C#", "E", "A"]
total = np.zeros(int(SR * beat * 4 * 8 + SR * 2))
for bar in range(8):
    ch = chords[bar % 4]
    for b in range(4):
        tt = (bar * 4 + b) * beat
        note = ch[[0, 1, 2, 1][b]]
        p = pluck(D[note] / 2, 1.4, 0.997, 0.4) * 0.5
        i = int(tt * SR); total[i:i + len(p)] += p[: len(total) - i]
        if b % 2 == 0:
            m = mel[(bar * 2 + b // 2) % len(mel)]
            q = pluck(D[m] * (1 if bar < 4 else 2) / 1.0, 1.0, 0.996, 0.7) * 0.45
            total[i:i + len(q)] += q[: len(total) - i]
total = total[: int(SR * beat * 4 * 8)]
save("village_theme", total, 0.6)
