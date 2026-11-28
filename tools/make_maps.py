import json, os
OUT=os.path.join(os.path.dirname(__file__), '..', 'mods', 'main_story', 'maps')
def grid(w,h,ch='.'): return [[ch]*w for _ in range(h)]
def rect(g,x,y,w,h,ch):
    for j in range(y,y+h):
        for i in range(x,x+w): g[j][i]=ch
def house(g,x,y,w,door):
    rect(g,x,y,w,2,'r'); rect(g,x,y+2,w,1,'h')
    for i in range(x+1,x+w-1,2): g[y+2][i]='w'
    g[y+2][x+door]='d'
def border(g,ch='T',gaps=()):
    h=len(g); w=len(g[0])
    for i in range(w): g[0][i]=ch; g[h-1][i]=ch
    for j in range(h): g[j][0]=ch; g[j][w-1]=ch
    for (x,y) in gaps: g[y][x]='='
def out(name,g,meta):
    meta['tiles']=[''.join(r) for r in g]
    assert all(len(r)==len(meta['tiles'][0]) for r in meta['tiles'])
    json.dump({'maps':{name:meta}},open(f'{OUT}/{name}.json','w'),indent=1)

# ---------------- village: 2x2 screens (40x20)
g=grid(40,20)
border(g)
rect(g,1,7,38,2,'=')          # main road
rect(g,19,1,2,18,'=')         # north-south road
rect(g,21,15,19,2,'=')        # east road to the forest
for y in (15,16): g[y][39]='='
house(g,4,2,7,3)              # post office
house(g,25,2,6,2)             # smithy
house(g,32,2,6,3)             # tavern
house(g,4,11,6,2)             # Wren's cottage
house(g,27,10,6,3)            # Granny Fennick
rect(g,27,13,6,1,"p")
rect(g,10,15,5,3,'~')         # pond
rect(g,2,15,2,1,'f'); rect(g,6,15,2,1,'f')
# secret pocket in NE corner: trees around a tiny clearing, bush as the way in
rect(g,34,10,5,4,'T'); rect(g,35,11,3,2,'.'); g[11][34]='.'
for y in (1,2,3,4,5,6):
    g[y][24]= 'T' if y<5 else g[y][24]
ents=[
 {"type":"npc","id":"odo","name":"Postmaster Odo","x":7,"y":5,"talk":"odo","look":{"skin":"e8b98f","hair":"d9d4c7","shirt":"7a3b3b","pants":"3b3b4f","hat":"2f4f7a"}},
 {"type":"npc","id":"brannoc","name":"Brannoc","x":28,"y":5,"talk":"brannoc","look":{"skin":"c68e63","hair":"2b1f1a","shirt":"5a5a5a","pants":"3b2a20"}},
 {"type":"npc","id":"marla","name":"Marla","x":35,"y":5,"talk":"marla","look":{"skin":"f1c27d","hair":"c46a2f","shirt":"6b8e4e","pants":"6e4527"}},
 {"type":"npc","id":"fennick","name":"Granny Fennick","x":30,"y":14,"face":0,"talk":"fennick","look":{"skin":"eac4a0","hair":"efefef","shirt":"8e6bb0","pants":"5a4a6a"}},
 {"type":"npc","id":"kid","name":"Tam","x":16,"y":11,"talk":"tam","look":{"skin":"8d5524","hair":"2b1f1a","shirt":"d9a441","pants":"4f7cac"}},
 {"type":"sign","x":3,"y":6,"text":"BRAMBLEMOOR POST. Letters, parcels, and the occasional goat."},
 {"type":"sign","x":8,"y":14,"text":"Wren's cottage. Please knock. Wren is probably out delivering something."},
 {"type":"sign","x":38,"y":14,"text":"East: Whisperwood. Beware of rats, goblins, and the hermit's opinions."},
 {"type":"decor","art":"well","x":17,"y":9,"text":"The village well. A bucket, a rope, and somebody's lost boot."},
 {"type":"decor","art":"barrel","x":31,"y":5},{"type":"decor","art":"barrel","x":38,"y":5},
 {"type":"dig","id":"buried_pan","x":2,"y":13,"secret":True,"hint":"The soil behind the cottage has been dug before... you'd need a shovel.",
   "do":[{"do":"give_item","item":"frying_pan"},{"do":"message","text":"Grandpa Fennick's legendary frying pan!"},{"do":"complete_quest","quest":"shovel"}]},
 {"type":"bush","id":"bramble_pocket","x":34,"y":11,"secret":True},
 {"type":"chest","id":"pocket_chest","x":36,"y":11,"do":[{"do":"give_item","item":"tonic"},{"do":"give_gold","amount":20}]},
 {"type":"warp","x":39,"y":15,"w":1,"h":2,"to":"whisperwood","spawn":"west"},
]
out('village',g,{"name":"Mossbury","ambient":"fff6e8",
 "spawns":{"start":[6,14],"east":[37,15],"healer":[30,15]},
 "screens":{"0,0":"post_office","1,0":"market_row","0,1":"cottages","1,1":"east_road"},"entities":ents})

# ---------------- whisperwood: 2x1 screens (40x10)
g=grid(40,10,'.')
border(g)
for x in range(40):
    for y in (1,8):
        if (x*7+y*3)%4!=0: g[y][x]='T'
rect(g,0,4,40,2,'=')
for y in (4,5): g[y][0]='='; g[y][39]='='
house(g,11,1,5,2)                              # Mugwort's hut
rect(g,6,6,2,1,'T'); rect(g,24,2,3,1,'T'); rect(g,30,6,2,2,'T')
# rock ring with a hidden glade (secret)
rect(g,24,6,6,3,'R'); rect(g,25,7,4,1,'.'); g[7][24]='.'
ents=[
 {"type":"npc","id":"mugwort","name":"Old Mugwort","x":14,"y":4,"talk":"mugwort","look":{"skin":"dcb48c","hair":"cfcfcf","shirt":"4b3f72","pants":"3b2f52","hat":"4b3f72"}},
 {"type":"sign","x":2,"y":3,"text":"Whisperwood. The trees are listening. Mind your manners."},
 {"type":"enemy","enemy":"rat","x":8,"y":6},{"type":"enemy","enemy":"rat","x":18,"y":3},
 {"type":"enemy","enemy":"rat","x":22,"y":6},{"type":"enemy","enemy":"rat","x":33,"y":3},
 {"type":"enemy","enemy":"goblin","x":36,"y":6},
 {"type":"crack","id":"glade_rock","style":"cave","x":24,"y":7,"secret":True,"hint":"One of these rocks has a crack running through it."},
 {"type":"chest","id":"glade_chest","x":27,"y":7,"do":[{"do":"learn_spell","spell":"mend"}]},
 {"type":"warp","x":0,"y":4,"w":1,"h":2,"to":"village","spawn":"east"},
 {"type":"warp","x":39,"y":4,"w":1,"h":2,"to":"gloomhollow","spawn":"west"},
]
out('whisperwood',g,{"name":"Whisperwood","ambient":"e8f0dc","spawns":{"west":[1,4],"east":[38,4]},
 "screens":{"0,0":"hermit_clearing","1,0":"deep_woods"},"entities":ents})

# ---------------- gloomhollow: 2x1 screens, dark (40x10)
g=grid(40,10,'_')
border(g,'#')
for y in (4,5): g[y][0]='_'
rect(g,8,1,2,4,'#'); rect(g,14,5,2,4,'#'); rect(g,22,1,1,5,'#')
rect(g,30,1,1,3,'#'); rect(g,30,6,1,3,'#')
rect(g,3,1,4,2,'#')
# hidden room in the top-left behind a cracked wall
rect(g,1,1,6,2,'#'); rect(g,2,1,3,1,'_'); g[2][3]='_'
ents=[
 {"type":"enemy","enemy":"goblin","x":6,"y":6},{"type":"enemy","enemy":"rat","x":12,"y":3},
 {"type":"enemy","enemy":"goblin","x":19,"y":7},{"type":"enemy","enemy":"goblin","x":26,"y":3},
 {"type":"enemy","enemy":"goblin_knight","id":"knight","x":35,"y":4},
 {"type":"crack","id":"hidden_room","style":"cave","x":3,"y":2,"secret":True},
 {"type":"chest","id":"hoard","x":3,"y":1,"do":[{"do":"give_gold","amount":40},{"do":"give_item","item":"tonic"}]},
 {"type":"decor","art":"barrel","x":37,"y":2,"text":"Stolen mail, sorted by how tasty it smells."},
 {"type":"trigger","id":"boss_intro","x":31,"y":1,"w":1,"h":8,"once":True,"event":"boss_intro"},
 {"type":"warp","x":0,"y":4,"w":1,"h":2,"to":"whisperwood","spawn":"east"},
]
out('gloomhollow',g,{"name":"Gloomhollow Cave","ambient":"3a3550","dark":True,"spawns":{"west":[1,4]},
 "screens":{"0,0":"cave_mouth","1,0":"goblin_hall"},"entities":ents})
for f in os.listdir(OUT): print(f)
for r in json.load(open(OUT+'/village.json'))['maps']['village']['tiles']: print(r)
