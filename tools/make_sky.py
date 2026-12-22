"""Port asset: a seamless high-cloud texture for the sky (Backdrop), made
procedurally (no outside source). Spectral fractal noise, stretched along one
axis for wind-drawn cirrus, shaped into soft-edged wisps with clear gaps.
R: the cloud's cover (0-255); G: its shading (lit side brighter); B unused.

    python3 tools/make_sky.py godot/textures/sky_clouds.png
"""
import sys
import numpy as np
from PIL import Image

N = 1024


def fractal(beta, stretch, lo, seed):
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt((fx * stretch) ** 2 + fy ** 2)  # stretch > 1: long along x
    k[0, 0] = 1
    amp = 1.0 / np.maximum(k, lo) ** beta
    amp[0, 0] = 0
    out = np.real(np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N))) * amp))
    out -= out.min()
    return out / out.max()


body = fractal(2.2, 1.6, 2, 11)       # where the cloud fields are
wisp = fractal(1.7, 4.0, 4, 12)       # streaks across the wind (x stretched)
grain = fractal(1.0, 2.0, 40, 13)
cover = 0.5 * body + 0.45 * wisp + 0.05 * grain
cover = np.clip((cover - 0.44) / 0.24, 0, 1)
cover = cover * cover * (3 - 2 * cover)   # soft edges
# Shading: lighter where the cover thickens toward +y (the sun's side).
shade = np.clip(0.75 + 1.5 * (cover - np.roll(cover, 6, axis=0)) + 0.15 * (grain - 0.5), 0, 1)
img = np.zeros((N, N, 3), np.uint8)
img[..., 0] = (cover * 255).astype(np.uint8)
img[..., 1] = (shade * 255).astype(np.uint8)
Image.fromarray(img, "RGB").save(sys.argv[1])
print("cover mean %.3f, clear share %.2f" % (cover.mean(), (cover < 0.05).mean()))
