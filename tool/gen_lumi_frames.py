#!/usr/bin/env python3
"""Extract per-state frames from the LUMI clips, remove backgrounds, crop to a
stable union bbox. Re-run when the enhanced desk clip lands:
  python3 tool/gen_lumi_frames.py /downloads/animation.gif-e61296fa.mp4 /downloads/lumi-veo-flow-720p-d02e2a1f.mp4
then tool/make_lumi_lottie.py to rebuild assets/lumi_motion/*.json."""
import subprocess, sys
from pathlib import Path
from PIL import Image
from rembg import remove, new_session

desk, snow = sys.argv[1], sys.argv[2]
only = set(sys.argv[3:]) if len(sys.argv)>3 else None
# state -> (source, start_sec, duration_sec)
STATES = {
    'attentive':  (desk, 0.02, 1.80),
    'thinking':   (desk, 2.45, 1.38),
    'writing':    (desk, 4.25, 3.10),
    'processing': (desk, 1.82, 0.62),
    'idle':       (snow, 0.00, 0.90),
    'greeting':   (snow, 2.20, 1.40),
    'ready':      (snow, 5.45, 2.36),
}
if only and only.difference(STATES):
    raise SystemExit(f"Unknown animation state(s): {', '.join(sorted(only.difference(STATES)))}")
for source in (desk, snow):
    if not Path(source).is_file():
        raise SystemExit(f'Input video does not exist: {source}')
FPS = 12
out_root = Path('/tmp/lumiframes')
out_root.mkdir(parents=True, exist_ok=True)
session = new_session('u2net')
for name, (src, start, dur) in STATES.items():
    if only and name not in only: continue
    d = out_root / name
    d.mkdir(parents=True, exist_ok=True)
    for stale in (*d.glob('f_*.png'), *d.glob('c_*.png')):
        stale.unlink()
    subprocess.run(['ffmpeg','-v','error','-ss',str(start),'-i',src,'-t',str(dur),
        '-vf',f'fps={FPS},scale=320:-2:flags=lanczos','-q:v','3', f'{d}/f_%03d.png','-y'], check=True)
    frames = sorted(d.glob('f_*.png'))
    if not frames:
        raise RuntimeError(f'{name}: ffmpeg produced zero frames')
    boxes = []
    outs = []
    desk_scene = src == desk
    for f in frames:
        im = Image.open(f).convert('RGB')
        cut = remove(im, session=session, alpha_matting=True,
                     alpha_matting_foreground_threshold=245,
                     alpha_matting_background_threshold=8,
                     alpha_matting_erode_size=11)
        if desk_scene:
            # keep a feathered workspace island (monitor + desk) so the
            # computer reads clearly; union with the crisp character mask
            from PIL import ImageFilter
            w, h = im.size
            scene = Image.new('L', (w, h), 0)
            from PIL import ImageDraw
            dr = ImageDraw.Draw(scene)
            dr.rounded_rectangle((int(.01*w), int(.04*h), int(.99*w), int(.99*h)),
                                 radius=int(.09*w), fill=255)  # full desk setup vignette
            scene = scene.filter(ImageFilter.GaussianBlur(int(w/36)))
            from PIL import ImageChops
            alpha = ImageChops.lighter(cut.getchannel('A'), scene)
            cut = im.convert('RGBA'); cut.putalpha(alpha)
        outs.append(cut)
        b = cut.getbbox()
        if b: boxes.append(b)
    if not boxes:
        raise RuntimeError(f'{name}: background removal produced no visible content')
    l = min(b[0] for b in boxes); t = min(b[1] for b in boxes)
    r = max(b[2] for b in boxes); bt = max(b[3] for b in boxes)
    pad = 5
    l = max(0,l-pad); t = max(0,t-pad); r = min(outs[0].width,r+pad); bt = min(outs[0].height,bt+pad)
    for i, cut in enumerate(outs):
        cut.crop((l,t,r,bt)).save(d / f'c_{i:03d}.png')
    for f in frames: f.unlink()
    print(name, len(outs), 'frames', f'crop={r-l}x{bt-t}', flush=True)
print('FRAMES DONE')
