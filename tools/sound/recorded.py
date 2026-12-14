"""Swaps some of the main story's synthesized placeholder sounds for real recordings from
SFX Kit by Wyzowl (CC0 1.0, no credit needed; credited anyway in mods/main_story/audio/CREDITS.md).

    npm pack @fastmotion/sfx@0.6.0 && tar xzf fastmotion-sfx-0.6.0.tgz
    python3 tools/sound/recorded.py package/sounds

Needs ffmpeg. Each game sound name maps to one recording, trimmed of silence, level-matched and
written as Ogg Vorbis into mods/main_story/audio/.
"""
import os, subprocess, sys

SRC = sys.argv[1] if len(sys.argv) > 1 else "package/sounds"
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "mods", "main_story", "audio")

PICKS = {
    # game name: (recording, gain dB)
    "swing": ("whooshes/whoosh-fast-hard.flac", 0),
    "hit": ("impacts/impact-medium-firm.flac", -2),
    "break": ("impacts/impact-heavy-hard.flac", -2),
    "coins": ("money/money-coin-drop.flac", -3),
    "chest": ("everyday-props/props-box-open.flac", 0),
    "cast_lightning": ("cinematic-hits/cinematic-thunder-big.flac", -4),
    "page": ("everyday-props/props-page-turn.flac", 0),
    "splash": ("everyday-props/props-splash.flac", -2),
}

for name, (rel, gain) in PICKS.items():
    src = os.path.join(SRC, rel)
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-af",
                    "silenceremove=start_periods=1:start_threshold=-50dB,loudnorm=I=-18:TP=-1.5,volume=%ddB" % gain,
                    "-ac", "1", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "6", dst], check=True)
    print("wrote", dst)
