"""Crops a screen render (from yard.py) into sprites and writes them into a story pack's map.
    python3 tools/render/pack.py RENDER_DIR PACK_DIR MAP_ID GROUND_NAME
Reads _full_<name>.png and _meta.json, writes art/<name>.png and art/<GROUND_NAME>.jpg, and replaces the
map's "sprite" entities (other entities are kept). Needs Pillow.
"""
import sys, os, json
from PIL import Image

src, pack, map_id, ground = sys.argv[1:5]
art = os.path.join(pack, "art")
os.makedirs(art, exist_ok=True)
Image.open(os.path.join(src, ground + ".png")).convert("RGB").save(os.path.join(art, ground + ".jpg"), quality=92)
meta = json.load(open(os.path.join(src, "_meta.json")))
sprites = []
for name, m in meta.items():
    im = Image.open(os.path.join(src, "_full_%s.png" % name)).convert("RGBA")
    box = im.getchannel("A").point(lambda a: 255 if a > 6 else 0).getbbox()
    if not box:
        continue
    im.crop(box).save(os.path.join(art, name + ".png"))
    sprites.append({"type": "sprite", "image": "art/%s.png" % name, "x": box[0] / 2, "y": box[1] / 2,
                    "base_y": round(m["base_y"] * 32, 1)})
data_path = os.path.join(pack, "data.json")
data = json.load(open(data_path))
mp = data["maps"][map_id]
mp["backdrop"] = "art/%s.jpg" % ground
mp["entities"] = sprites + [e for e in mp["entities"] if e.get("type") != "sprite"]
json.dump(data, open(data_path, "w"), indent=1)
print("packed", len(sprites), "sprites")
