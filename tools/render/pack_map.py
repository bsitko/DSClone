"""Second half of map3d.py (runs with plain Python + Pillow): crops the sprites, saves the pictures
into the pack and writes the backdrop and sprite entities into the map file.
    python3 tools/render/pack_map.py PACK_DIR MAP_FILE MAP_ID
"""
import sys, os, json
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import crisp
from crisp import sharpen

pack, map_file, map_id = sys.argv[1:4]
tmp = os.path.join(__import__("tempfile").gettempdir(), "map3d_" + map_id)
info = json.load(open(os.path.join(tmp, "meta.json")))
crisp.MAP_LIGHT = json.load(open(map_file))["maps"][map_id].get("light", "")
art = os.path.join(pack, "art", map_id)
os.makedirs(art, exist_ok=True)
sharpen(Image.open(os.path.join(tmp, "ground.png")).convert("RGB")).save(os.path.join(art, "ground.jpg"), quality=95)
# the render's size: 64 px per tile at 2x, 96 at 3x; sprite positions are in the game's 32 px tiles
W = len(json.load(open(map_file))["maps"][map_id]["tiles"][0])
f = Image.open(os.path.join(tmp, "ground.png")).width / (W * 32.0)
sprites = []
for name, m in sorted(info["meta"].items(), key=lambda kv: kv[1]["base_y"]):
    im = Image.open(os.path.join(tmp, name + ".png")).convert("RGBA")
    box = im.getchannel("A").point(lambda a: 255 if a > 6 else 0).getbbox()
    if not box:
        continue
    sharpen(im.crop(box)).save(os.path.join(art, name + ".png"), optimize=True)
    sprites.append({"type": "sprite", "image": "art/%s/%s.png" % (map_id, name),
                    "x": round((m["left"] + box[0]) / f, 2), "y": round((m["top"] + box[1]) / f, 2),
                    "base_y": round(m["base_y"] * 32, 1), "scale": round(1.0 / f, 5)})
data = json.load(open(map_file))
mp = data["maps"][map_id]
mp["backdrop"] = "art/%s/ground.jpg" % map_id
# where the water is and which way it flows (16 px per tile): the game animates it from this
fx = os.path.join(tmp, "water_fx.png")
if os.path.exists(fx):
    Image.open(fx).save(os.path.join(art, "water.png"))
    mp["water_fx"] = "art/%s/water.png" % map_id
else:
    mp.pop("water_fx", None)
# drop the sprites from an earlier render of this map, keep hand-placed ones (like a body by a cart)
ents = [e for e in mp["entities"] if not (e.get("type") == "sprite" and str(e.get("image", "")).startswith("art/%s/" % map_id))]
for i, e in enumerate(ents):
    e.pop("baked", None)
rendered = [e for e in ents if e.get("type") != "sprite"]   # map3d numbers entities without sprites
for i in info["baked"]:
    rendered[i]["baked"] = True     # drawn by the render; still collides and can be read
mp["entities"] = sprites + ents
json.dump(data, open(map_file, "w"), indent=1)
print("packed", len(sprites), "sprites into", map_file)
