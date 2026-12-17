"""Bakes one map into the game's look: renders it (map3d.py), packs the pictures into the story pack
(pack_map.py) and clears the map's "draft" mark. The Bramblemoor Toolkit runs this through Blender:

    blender -b --python-exit-code 1 -P bake.py -- PACK_DIR MAP_FILE MAP_ID [--quick]

It also runs with any Python that has the bpy module (pip install bpy==5.1.2), as the cloud does:

    python bake.py PACK_DIR MAP_FILE MAP_ID [--quick]

Blender's own Python lacks Pillow; the first bake installs it into ~/.bramblemoor/pylib.
"""
import sys, os, json, runpy, subprocess, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [a for a in sys.argv[1:] if not a.endswith(".py")]
flags = [a for a in args if a.startswith("--")]
pack, map_file, map_id = [a for a in args if not a.startswith("--")][:3]
T0 = time.time()


def step(msg):
    print("BAKE %5.0fs %s" % (time.time() - T0, msg), flush=True)


try:
    import PIL  # noqa: F401
except ImportError:
    lib = os.path.join(os.path.expanduser("~"), ".bramblemoor", "pylib")
    os.makedirs(lib, exist_ok=True)
    sys.path.insert(0, lib)
    try:
        import PIL  # noqa: F401
    except ImportError:
        step("first bake: installing the picture library (Pillow) for Blender's Python")
        subprocess.run([sys.executable, "-m", "ensurepip"], check=False)
        subprocess.run([sys.executable, "-m", "pip", "install", "--disable-pip-version-check", "--target", lib, "pillow"], check=True)
        import importlib
        importlib.invalidate_caches()
        import PIL  # noqa: F401

step("rendering %s (this takes a while: the ground first, then every house, tree and prop)" % map_id)
sys.argv = ["map3d.py", pack, map_file, map_id] + flags
runpy.run_path(os.path.join(HERE, "map3d.py"), run_name="__main__")
step("packing the pictures into the story pack")
sys.argv = ["pack_map.py", pack, map_file, map_id]
runpy.run_path(os.path.join(HERE, "pack_map.py"), run_name="__main__")
data = json.load(open(map_file))
data["maps"][map_id].pop("draft", None)
data["maps"][map_id].pop("rebake", None)   # props moved over the old picture: tidied now
for k in ("baked_tiles", "baked_at", "patch", "stamps"):   # the Toolkit's notes for showing the old picture while editing
    data["maps"][map_id].pop(k, None)
json.dump(data, open(map_file, "w"), indent=1)
step("DONE")
