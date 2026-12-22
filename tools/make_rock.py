"""Port asset: seamless detail textures for the hills (Shapes, terrain), made
procedurally (no outside source). Three greyscale details packed in one
image, each with mean about 0.5 (the shader scales the face's colour by
them around 1):
  R  layered sandstone: horizontal beds of varying thickness and hardness,
     wavy, with harder ledges lighter and soft beds darker and eroded.
  G  cracked rock: blocky fractured faces (Worley cells) with dark joints.
  B  scree: loose gravel and grit.
Each repeats exactly across the tile (spectral noise; cells on a torus).

    python3 tools/make_rock.py godot/textures/rock_detail.png
"""
import sys
import numpy as np
from PIL import Image

N = 1024
rng = np.random.default_rng(7)


def fractal(beta, lo, seed, stretch=1.0):
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt((fx * stretch) ** 2 + fy ** 2)
    k[0, 0] = 1
    amp = 1.0 / np.maximum(k, lo) ** beta
    amp[0, 0] = 0
    out = np.real(np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N))) * amp))
    out -= out.min()
    return out / out.max()


def norm(a, mean=0.5, spread=0.18):
    a = (a - a.mean()) / (a.std() + 1e-9)
    return np.clip(mean + spread * a, 0, 1)


y, x = np.mgrid[0:N, 0:N] / N

# R: beds. A 1D profile of bed hardness down the tile (whole-tile periodic),
# bent by a long wave and noise so the beds undulate.
beds = 23
edges = np.sort(rng.random(beds))
hard = rng.random(beds)
warp = fractal(2.2, 2, 21, stretch=0.3)  # long along x
yy = (y + 0.035 * (warp - 0.5) + 0.01 * np.sin(2 * np.pi * x * 2)) % 1.0
idx = np.searchsorted(edges, yy) % beds
bed = hard[idx]
# within a bed: lighter at its top edge (a ledge), darker under it
pos = (yy - edges[idx - 1]) % 1.0
gap = (edges[idx] - edges[idx - 1]) % 1.0 + 1e-6
frac = np.clip(pos / gap, 0, 1)
ledge = np.exp(-frac * 9.0)
grain_r = fractal(1.1, 48, 22, stretch=0.5)
strata = 0.55 * bed + 0.25 * ledge + 0.2 * grain_r
R = norm(strata, 0.5, 0.17)

# G: cracked rock. Worley F2-F1 on a torus for joints, cells shaded by a
# random tone and a gradient (a lit facet).
wx = fractal(1.9, 3, 26)
wy = fractal(1.9, 3, 27)
xw = (x + 0.06 * (wx - 0.5)) % 1.0  # warped, so the blocks are irregular
yw = (y + 0.06 * (wy - 0.5)) % 1.0
pts = rng.random((70, 2))
tones = rng.random(70)
slopes = rng.standard_normal((70, 2)) * 0.8
rough0 = fractal(1.2, 20, 28)
best1 = np.full((N, N), 9.0)
best2 = np.full((N, N), 9.0)
who = np.zeros((N, N), int)
for i, (px, py) in enumerate(pts):
    dx = np.abs(xw - px)
    dx = np.minimum(dx, 1 - dx)
    dy = np.abs(yw - py)
    dy = np.minimum(dy, 1 - dy)
    d = np.sqrt(dx * dx + dy * dy)
    closer = d < best1
    best2 = np.where(closer, best1, np.minimum(best2, d))
    who = np.where(closer, i, who)
    best1 = np.where(closer, d, best1)
joint = np.clip((best2 - best1) * 55 + 0.25 * (rough0 - 0.5), 0, 1) ** 0.7
ox = (xw - pts[who, 0] + 0.5) % 1.0 - 0.5
oy = (yw - pts[who, 1] + 0.5) % 1.0 - 0.5
facet = tones[who] * 0.6 + (ox * slopes[who, 0] + oy * slopes[who, 1]) * 1.5
rough = fractal(1.3, 30, 23)
G = norm(0.4 * facet + 0.3 * joint + 0.3 * rough, 0.5, 0.18)

# B: scree. Fine grit with scattered pebbles.
grit = fractal(0.8, 90, 24)
pebble = fractal(1.6, 60, 25)
peb = np.clip((pebble - 0.62) * 8, 0, 1)
B = norm(0.6 * grit + 0.4 * peb, 0.5, 0.17)

img = (np.stack([R, G, B], -1) * 255).astype(np.uint8)
Image.fromarray(img, "RGB").save(sys.argv[1])
print("means", img.reshape(-1, 3).mean(0) / 255)
