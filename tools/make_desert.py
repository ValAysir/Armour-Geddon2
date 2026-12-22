"""Port asset: a seamless desert ground texture, made procedurally (no outside
source). Spectral synthesis gives fractal noise that tiles exactly; on it go
wind ripples (a sine whose frequency is a whole number over the tile, bent by
noise), darker gravel patches and scattered small stones. The colours are a
detail map: the ground shader multiplies the game's ground colour by them
divided by their mean, so the game's palette (time of day) still rules.

    python3 tools/make_desert.py godot/textures/desert_ground.png
"""
import sys
import numpy as np
from PIL import Image

N = 1024
rng = np.random.default_rng(1993)


def fractal(beta, lo=1.0, seed=None):
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1
    amp = 1.0 / np.maximum(k, lo) ** beta
    amp[0, 0] = 0
    ph = np.fft.fft2(r.standard_normal((N, N)))
    out = np.real(np.fft.ifft2(ph * amp))
    out -= out.min()
    return out / out.max()


big = fractal(2.2, 2, 1)       # broad colour drifts
mid = fractal(1.6, 8, 2)       # patches
fine = fractal(0.9, 64, 3)     # grain
warp = fractal(2.0, 4, 4)
y, x = np.mgrid[0:N, 0:N] / N
# Ripples: 22 crests across the tile, running at an angle (whole numbers of
# waves each way so they tile), bent by the warp noise.
ph = 2 * np.pi * (22 * x + 9 * y) + 9.0 * (warp - 0.5)
ripple = np.sin(ph)
ripple = np.sign(ripple) * np.abs(ripple) ** 0.6  # sharper crests
ripple_mask = np.clip((mid - 0.35) * 3, 0, 1)    # only in the open sand

gravel = np.clip((0.55 - mid) * 4, 0, 1) * np.clip((big - 0.3) * 3, 0, 1)

light = np.array([214, 186, 140], float)
dark = np.array([168, 132, 90], float)
grey = np.array([140, 126, 108], float)
t = np.clip(0.25 + 0.6 * big + 0.25 * (mid - 0.5), 0, 1)[..., None]
col = dark + (light - dark) * t
col += (ripple * ripple_mask)[..., None] * 9
col += ((fine - 0.5) * 26)[..., None]
col = col * (1 - 0.45 * gravel[..., None]) + grey * 0.45 * gravel[..., None]

# Stones: small dark blobs with a lit edge, more in the gravel.
stones = rng.random((N, N)) < (0.0006 + 0.004 * gravel)
for sy, sx in zip(*np.nonzero(stones)):
    r = rng.integers(1, 4)
    shade = rng.uniform(0.55, 0.8)
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if dx * dx + dy * dy <= r * r:
                yy, xx = (sy + dy) % N, (sx + dx) % N
                k = shade if dy >= 0 else min(1.15, shade + 0.45)
                col[yy, xx] *= k

col = np.clip(col, 0, 255).astype(np.uint8)
Image.fromarray(col, "RGB").save(sys.argv[1])
print("mean", col.reshape(-1, 3).mean(0))
