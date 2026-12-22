"""Port asset: seamless detail textures for the ground surfaces (roads and
runways, rivers, the dithered ground patches), made procedurally (no outside
source). Three greyscale details packed in one image, mean about 0.5:
  R  tarmac: fine aggregate, hairline cracks, darker patch repairs.
  G  water: interfering ripple trains (whole numbers of waves across the
     tile so they repeat) with a little noise; the shader scrolls two
     samples of it against each other.
  B  blotches: clumpy mid-scale noise with fine ragged edges, for blending a
     surface's two colours in natural patches instead of the dither.

    python3 tools/make_surface.py godot/textures/surface_detail.png
"""
import sys
import numpy as np
from PIL import Image

N = 1024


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

# R: tarmac.
agg = fractal(0.6, 200, 31)
mid = fractal(1.6, 10, 32)
crack_n = fractal(1.8, 6, 33)
cracks = np.exp(-np.abs(crack_n - 0.5) * 120) * np.clip((fractal(1.5, 4, 34) - 0.45) * 5, 0, 1)
repair = np.clip((fractal(2.2, 3, 35) - 0.68) * 12, 0, 1)
R = norm(0.55 * agg + 0.35 * mid - 0.6 * cracks - 0.25 * repair, 0.5, 0.16)

# G: ripples.
rng = np.random.default_rng(36)
waves = np.zeros((N, N))
wobble = fractal(2.0, 4, 40)
for i in range(16):
    kx, ky = rng.integers(-24, 25, 2)
    if kx == 0 and ky == 0:
        kx = 11
    amp = rng.uniform(0.3, 1.0) / (1 + 0.05 * (kx * kx + ky * ky) ** 0.5)
    waves += amp * np.sin(2 * np.pi * (kx * x + ky * y) + 5.0 * wobble + rng.uniform(0, 6.28))
waves = np.sign(waves) * np.abs(waves) ** 0.8
waves += 1.2 * (fractal(1.2, 24, 37) - 0.5)
G = norm(waves, 0.5, 0.18)

# B: blotches.
clump = fractal(2.0, 6, 38)
rag = fractal(0.9, 60, 39)
B = norm(0.8 * clump + 0.2 * rag, 0.5, 0.2)

img = (np.stack([R, G, B], -1) * 255).astype(np.uint8)
Image.fromarray(img, "RGB").save(sys.argv[1])
print("means", img.reshape(-1, 3).mean(0) / 255)
