"""Port asset: seamless detail textures for the structures (Shapes'
shader, `structure`), made procedurally (no outside source). Three
greyscale details packed in one image, mean about 0.5:
  R  concrete: cast panels (4 x 4 a tile) with dark joints, faint
     horizontal board marks, aggregate, and rain stains running down.
  G  metal plate: panels (6 x 3 a tile) with lapped seams, a row of rivets
     along each, light brushing, scuffs.
  B  corrugated sheet: 48 vertical ribs a tile (lit and shaded flanks), with
     streaks of rust and dirt running down.
All repeat exactly across the tile (spectral noise; grids by whole numbers).

    python3 tools/make_structure.py godot/textures/structure_detail.png
"""
import sys
import numpy as np
from PIL import Image

N = 1024


def fractal(beta, lo, seed, sx=1.0, sy=1.0):
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt((fx * sx) ** 2 + (fy * sy) ** 2)
    k[0, 0] = 1
    amp = 1.0 / np.maximum(k, lo) ** beta
    amp[0, 0] = 0
    out = np.real(np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N))) * amp))
    out -= out.min()
    return out / out.max()


def norm(a, mean=0.5, spread=0.17):
    a = (a - a.mean()) / (a.std() + 1e-9)
    return np.clip(mean + spread * a, 0, 1)


y, x = np.mgrid[0:N, 0:N] / N
rng = np.random.default_rng(51)

# Streaks running down (long in y): x varies fast, y slow.
streak = fractal(1.6, 6, 52, sx=1.0, sy=8.0)

# R: concrete.
px, py = (x * 4) % 1.0, (y * 4) % 1.0
joint = np.minimum(np.minimum(px, 1 - px), np.minimum(py, 1 - py))
joints = np.exp(-joint * 260)
cell = (np.floor(x * 4) + 4 * np.floor(y * 4)).astype(int)
tone = rng.random(16)[cell]
boards = 0.5 + 0.5 * np.sin(2 * np.pi * y * 64) * (0.5 + 0.5 * fractal(1.5, 8, 53))
agg = fractal(0.7, 160, 54)
stain = np.clip((streak - 0.55) * 3, 0, 1) * np.clip((0.35 - py) * 4 + 0.6, 0, 1)
R = norm(0.25 * tone + 0.1 * boards + 0.45 * agg - 0.7 * joints - 0.35 * stain + 0.2 * fractal(2.0, 4, 55), 0.5, 0.16)

# G: metal plate.
qx, qy = (x * 6) % 1.0, (y * 3) % 1.0
seam_x = np.minimum(qx, 1 - qx)
seam_y = np.minimum(qy, 1 - qy)
seam = np.exp(-np.minimum(seam_x * 2, seam_y) * 300)
lap = np.where(qy < 0.012, 0.6, 0.0)  # the lapped edge catches the light
# rivets: every 1/48 along each horizontal seam, just below it
rx = (x * 48) % 1.0
riv = np.exp(-(((rx - 0.5) * 2) ** 2 + ((qy - 0.035) * 60) ** 2) * 6)
brush = fractal(0.9, 40, 56, sx=0.15, sy=1.0)
plate = rng.random(18)[(np.floor(x * 6) + 6 * np.floor(y * 3)).astype(int)]
scuff = np.clip((fractal(1.2, 30, 57) - 0.7) * 6, 0, 1)
G = norm(0.25 * plate + 0.3 * brush - 0.6 * seam + 0.3 * lap + 0.5 * riv - 0.25 * scuff + 0.15 * streak, 0.5, 0.16)

# B: corrugated sheet.
rib = np.sin(2 * np.pi * x * 48)
flank = 0.5 + 0.5 * rib * np.abs(rib) ** 0.3
rust = np.clip((streak - 0.5) * 2.5, 0, 1) * (0.6 + 0.4 * fractal(1.0, 60, 58))
sheet = np.exp(-np.minimum((y * 2) % 1.0, 1 - (y * 2) % 1.0) * 400)
B = norm(0.6 * flank - 0.4 * rust - 0.3 * sheet + 0.1 * fractal(1.0, 80, 59), 0.5, 0.17)

img = (np.stack([R, G, B], -1) * 255).astype(np.uint8)
Image.fromarray(img, "RGB").save(sys.argv[1])
print("means", img.reshape(-1, 3).mean(0) / 255)
