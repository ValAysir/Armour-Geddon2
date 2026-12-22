"""Port asset: the hills' detail texture at 2048 x 2048 (Shapes, terrain),
made procedurally (no outside source), in place of make_rock.py's 1024.
The same three greyscale details, each with mean about 0.5 (the shader
scales a face's colour by them around 1), finer and richer:
  R  layered sandstone: beds of varying thickness and hardness, fine
     laminations inside them (some cross-bedded), harder ledges lit along
     their tops, soft beds recessed with grooves, and dark weathering streaks
     running down the faces.
  G  cracked rock: large blocks and smaller fractures (two scales of cells),
     each block a facet of its own tone, dark joints, pitted skin.
  B  scree: pebbles of mixed sizes shaded as rounded stones in dark gaps,
     with fine grit between.
Everything repeats exactly across the tile (spectral noise; cells on a torus).

    python3 tools/make_rock_hd.py godot/textures/rock_detail_hd.png
"""
import sys
import numpy as np
from PIL import Image

N = 2048
rng = np.random.default_rng(11)
y, x = np.mgrid[0:N, 0:N].astype(np.float32) / N


def fractal(beta, lo, seed, stretch_x=1.0, stretch_y=1.0):
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(N).astype(np.float32) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt((fx * stretch_x) ** 2 + (fy * stretch_y) ** 2)
    k[0, 0] = 1
    amp = 1.0 / np.maximum(k, lo) ** beta
    amp[0, 0] = 0
    out = np.real(np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N)).astype(np.float32)) * amp)).astype(np.float32)
    out -= out.min()
    return out / out.max()


def norm(a, mean=0.5, spread=0.18):
    a = (a - a.mean()) / (a.std() + 1e-9)
    return np.clip(mean + spread * a, 0, 1)


def worley(cells, seed, xs, ys):
    """Cells on a torus: one jittered point per cell. Returns F1, F2, the
    nearest point's id and the offset from it (in cell units)."""
    r = np.random.default_rng(seed)
    jit = r.random((cells, cells, 2)).astype(np.float32)
    gx = xs * cells
    gy = ys * cells
    ix = np.floor(gx).astype(np.int32)
    iy = np.floor(gy).astype(np.int32)
    f1 = np.full(xs.shape, 9.0, np.float32)
    f2 = np.full(xs.shape, 9.0, np.float32)
    who = np.zeros(xs.shape, np.int32)
    ox = np.zeros(xs.shape, np.float32)
    oy = np.zeros(xs.shape, np.float32)
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            cx = ix + di
            cy = iy + dj
            wx = cx % cells
            wy = cy % cells
            px = cx + jit[wy, wx, 0]
            py = cy + jit[wy, wx, 1]
            dx = gx - px
            dy = gy - py
            d = np.sqrt(dx * dx + dy * dy)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            who = np.where(closer, wy * cells + wx, who)
            ox = np.where(closer, dx, ox)
            oy = np.where(closer, dy, oy)
            f1 = np.where(closer, d, f1)
    return f1, f2, who, ox, oy


# --- R: sandstone ---------------------------------------------------------------
beds = 41
edges = np.sort(rng.random(beds)).astype(np.float32)
hard = rng.random(beds).astype(np.float32)
cross = rng.random(beds) < 0.3  # cross-bedded beds
tilt = (rng.random(beds) - 0.5).astype(np.float32) * 0.6
lam_f = (rng.integers(40, 120, beds)).astype(np.float32)
warp = fractal(2.2, 2, 21, stretch_x=0.3)
yy = (y + 0.03 * (warp - 0.5) + 0.008 * np.sin(2 * np.pi * x * 3)) % 1.0
idx = np.searchsorted(edges, yy) % beds
lo_e = edges[idx - 1]
gap = (edges[idx] - lo_e) % 1.0 + 1e-6
frac = np.clip(((yy - lo_e) % 1.0) / gap, 0, 1)
bed = hard[idx]
# Laminations: fine lines in each bed, tilted where cross-bedded.
lam_y = yy + np.where(cross[idx], tilt[idx] * ((x * 7) % 1.0) * gap, 0.0)
lam = 0.5 + 0.5 * np.sin(2 * np.pi * lam_y * lam_f[idx] * 8 + fractal(1.6, 12, 31) * 6)
ledge = np.exp(-frac * 10.0)  # the hard top edge, lit
groove = np.exp(-((frac - 0.85) ** 2) / 0.004) * (1 - bed)  # soft beds undercut near the bottom
streak = fractal(1.5, 6, 32, stretch_x=1.0, stretch_y=0.08)  # long vertical runs
streak = np.clip((streak - 0.55) * 3.0, 0, 1) * (0.4 + 0.6 * np.clip(frac * 1.4, 0, 1))
grain_r = fractal(0.9, 160, 22)
strata = 0.42 * bed + 0.16 * lam + 0.22 * ledge - 0.18 * groove - 0.2 * streak + 0.18 * grain_r
R = norm(strata, 0.5, 0.17)

# --- G: cracked rock ---------------------------------------------------------------
wx = fractal(1.9, 3, 26)
wy = fractal(1.9, 3, 27)
xw = (x + 0.04 * (wx - 0.5)) % 1.0
yw = (y + 0.04 * (wy - 0.5)) % 1.0
b1, b2, bwho, box, boy = worley(9, 41, xw, yw)
s1, s2, swho, sox, soy = worley(30, 42, xw, yw)
tones = np.random.default_rng(43).random(81).astype(np.float32)
slopes = np.random.default_rng(44).standard_normal((81, 2)).astype(np.float32) * 0.5
rough0 = fractal(1.2, 40, 28)
joint_big = np.clip((b2 - b1) * 9 + 0.2 * (rough0 - 0.5), 0, 1) ** 0.6
joint_small = np.clip((s2 - s1) * 5 + 0.3 * (rough0 - 0.5), 0, 1) ** 0.5
facet = tones[bwho] * 0.55 + (box * slopes[bwho, 0] + boy * slopes[bwho, 1]) * 0.6
pits = np.clip((fractal(0.7, 200, 45) - 0.62) * 6, 0, 1)
rough = fractal(1.1, 60, 23)
G = norm(0.36 * facet + 0.28 * joint_big + 0.14 * joint_small + 0.22 * rough - 0.12 * pits, 0.5, 0.18)

# --- B: scree ------------------------------------------------------------------------
def pebbles(cells, seed):
    f1, f2, who, ox, oy = worley(cells, seed, x, y)
    rad = 0.28 + 0.4 * np.random.default_rng(seed + 1).random(cells * cells).astype(np.float32)
    tone = np.random.default_rng(seed + 2).random(cells * cells).astype(np.float32)
    rr = rad[who]
    inside = np.clip(1 - f1 / rr, 0, 1)
    dome = np.sqrt(inside)  # a rounded stone
    lit = np.clip(0.55 - (ox + oy) / rr * 0.45, 0, 1)  # lit from the top left
    return dome, lit, tone[who], f1 < rr

d1, l1, t1, in1 = pebbles(48, 51)
d2, l2, t2, in2 = pebbles(140, 54)
grit = fractal(0.8, 300, 24)
stones = np.where(in1, 0.25 + 0.45 * l1 * d1 + 0.3 * t1 * d1, np.where(in2, 0.2 + 0.4 * l2 * d2 + 0.25 * t2, 0.12))
B = norm(0.72 * stones + 0.28 * grit, 0.5, 0.17)

img = (np.stack([R, G, B], -1) * 255).astype(np.uint8)
Image.fromarray(img, "RGB").save(sys.argv[1])
print("means", img.reshape(-1, 3).mean(0) / 255)
