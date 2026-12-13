#!/usr/bin/env python3
"""Build assets/lumi_motion/*.json + poster PNGs from the cutout frames produced by
tool/gen_lumi_frames.py. Frame states embed WebP frames as data URIs; authored
states (sleeping, error) animate the idle cutout with transform/shape layers."""
import base64, io, json, shutil
from pathlib import Path
from PIL import Image

FR = Path('/tmp/lumiframes')
OUT = Path('assets/lumi_motion'); OUT.mkdir(exist_ok=True)
POST = Path('assets/lumi_motion'); POST.mkdir(exist_ok=True)
SEQUENCE_STATES = ('idle','greeting','attentive','thinking','writing','processing','ready')
if not FR.is_dir():
    raise SystemExit(f'Frame directory does not exist: {FR}')
for state in SEQUENCE_STATES:
    frames = sorted((FR/state).glob('c_*.png'))
    if not frames:
        raise SystemExit(f'{state}: no processed frames found; existing Lottie assets were kept')
    dimensions = set()
    for frame in frames:
        with Image.open(frame) as im:
            dimensions.add(im.size)
            im.verify()
    if len(dimensions) != 1:
        raise SystemExit(f'{state}: frame dimensions differ: {sorted(dimensions)}')
if not (FR/'idle'/'c_000.png').is_file():
    raise SystemExit('idle: required c_000.png base frame is missing; existing Lottie assets were kept')
# Validate every state before removing the previous WebP assets.
for old in POST.glob('*.webp'): old.unlink()

def ident(w, h):
    return {"o":{"a":0,"k":100},"r":{"a":0,"k":0},"p":{"a":0,"k":[w/2,h/2,0]},
            "a":{"a":0,"k":[w/2,h/2,0]},"s":{"a":0,"k":[100,100,100]}}

def seq(name):
    frames = sorted((FR/name).glob('c_*.png'))
    assets, layers = [], []
    w = h = 0
    for i, f in enumerate(frames):
        im = Image.open(f).convert('RGBA'); w, h = im.size
        fn = f'fr_{name}_{i:03d}.webp'
        im.save(OUT/fn, 'WEBP', quality=88, method=4)
        assets.append({"id":f"img_{i}","w":w,"h":h,"u":"","p":fn,"e":0})
        layers.append({"ddd":0,"ind":i+1,"ty":2,"refId":f"img_{i}","sr":1,
                       "ks":ident(w,h),"ip":i,"op":i+1,"ao":0})
    n = len(frames)
    doc = {"v":"5.9.6","fr":12,"ip":0,"op":n,"w":w,"h":h,"nm":name,
           "assets":assets,"layers":layers}
    (OUT/f'{name}.json').write_text(json.dumps(doc, separators=(',',':')))
    shutil.copy(frames[0], POST/f'{name}.png')
    print(name, n, f'{w}x{h}', (OUT/f'{name}.json').stat().st_size//1024, 'KB')

def ellipse_layer(ind, d, color, pkeys, okeys):
    return {"ddd":0,"ind":ind,"ty":4,"sr":1,
      "ks":{"o":{"a":1,"k":okeys},"r":{"a":0,"k":0},
            "p":{"a":1,"k":pkeys},"a":{"a":0,"k":[0,0,0]},
            "s":{"a":0,"k":[100,100,100]}},
      "shapes":[{"ty":"gr","it":[
        {"ty":"el","d":1,"p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[d,d]}},
        {"ty":"fl","c":{"a":0,"k":color},"o":{"a":0,"k":100},"r":1},
        {"ty":"tr","p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},
         "s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}]}]}

def kf(keys):  # keys: [(t, value)] linear
    out = []
    for i,(t,v) in enumerate(keys):
        k = {"t":t,"s":[v] if not isinstance(v,list) else v}
        if i < len(keys)-1:
            k["i"]={"x":[0.42],"y":[0.42]}; k["o"]={"x":[0.58],"y":[0.58]}
        out.append(k)
    return out

def authored(name, body_ks, extra_layers, op, fr=30, w=320, h=180):
    base = Image.open(FR/'idle'/'c_000.png').convert('RGBA')
    bw, bh = base.size
    base.save(OUT/'fr_base_idle.png', optimize=True)
    assets = [{"id":"img_base","w":bw,"h":bh,"u":"","p":"fr_base_idle.png","e":0}]
    body = {"ddd":0,"ind":1,"ty":2,"refId":"img_base","sr":1,"ks":body_ks,"ip":0,"op":op,"ao":0}
    doc = {"v":"5.9.6","fr":fr,"ip":0,"op":op,"w":w,"h":h,"nm":name,
           "assets":assets,"layers":[body]+extra_layers}
    (OUT/f'{name}.json').write_text(json.dumps(doc, separators=(',',':')))
    shutil.copy(FR/'idle'/'c_000.png', POST/f'{name}.png')
    print(name, 'authored', (OUT/f'{name}.json').stat().st_size//1024, 'KB')

for s in ('idle','greeting','attentive','thinking','writing','processing','ready'):
    seq(s)

# sleeping: breathing body + rising dream bubbles
sc = 150/162*100
body = {"o":{"a":0,"k":100},"r":{"a":0,"k":0},
        "p":{"a":0,"k":[150,168,0]},"a":{"a":0,"k":[91,158,0]},
        "s":{"a":1,"k":kf([(0,[sc,sc,100]),(45,[sc+3,sc+3,100]),(90,[sc,sc,100])])}}
bubs = []
for i, st in enumerate((0, 22, 48)):
    bubs.append(ellipse_layer(2+i, 9+i*3, [0.62,0.78,0.97,1],
        kf([(st,[205,86,0]),(st+38,[215,38,0])]),
        kf([(st,0),(st+8,90),(st+34,0)])))
authored('sleeping', body, bubs, 90)

# error: droop + sweat drop
body = {"o":{"a":0,"k":100},
        "r":{"a":1,"k":kf([(0,0),(10,-6),(60,-6)])},
        "p":{"a":1,"k":kf([(0,[160,170,0]),(10,[160,176,0]),(60,[160,176,0])])},
        "a":{"a":0,"k":[91,158,0]},
        "s":{"a":0,"k":[sc,sc,100]}}
drop = ellipse_layer(2, 8, [0.45,0.75,1,1],
    kf([(6,[208,52,0]),(34,[212,92,0])]),
    kf([(6,0),(12,95),(34,0)]))
authored('error', body, [drop], 60)
print('LOTTIE DONE')
