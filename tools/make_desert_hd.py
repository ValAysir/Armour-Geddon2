"""Port assets for the modern look's desert floor (Display.lit), made
procedurally (no outside source):

  desert_ground_hd.png  2048 x 2048: tools/make_desert.py's ground (broad
      drifts, patches, grain, wind ripples, gravel) at twice the resolution,
      its stones drawn as smooth rounded pebbles (antialiased, lit from the
      sun's side, a soft shadow below) instead of 1-3 pixel blobs.
  desert_micro.png      2048 x 2048, the close-up detail map, tiled a few
      metres across near the camera:
        R  colour detail (mean 0.5): sand grain, small pebbles, crust flakes
        G  height (mean 0.5): the pebbles' domes, the crust's cracks, tiny
           ripples, for the sun to light as relief
        B  pebble cover (0 sand .. 1 stone), unused for now

After regenerating, re-import (godot --headless --import) or Godot keeps the old copies.

    python3 tools/make_desert_hd.py godot/textures
"""
import sys
import numpy as np
from PIL import Image

N = 2048
y, x = np.mgrid[0:N, 0:N].astype(np.float32) / N


def fractal(beta, lo, seed):
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(N).astype(np.float32) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1
    amp = 1.0 / np.maximum(k, lo) ** beta
    amp[0, 0] = 0
    out = np.real(np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N)).astype(np.float32)) * amp)).astype(np.float32)
    out -= out.min()
    return out / out.max()


def norm(a, mean=0.5, spread=0.18):
    a = (a - a.mean()) / (a.std() + 1e-9)
    return np.clip(mean + spread * a, 0, 1)


def splat_stones(count_map, rng, rmin, rmax, tone_lo=0.5, tone_hi=0.85):
    """Rounded pebbles where count_map (per-pixel chance) says: returns the
    shade to multiply by (1 = none), the dome height and the cover."""
    shade = np.ones((N, N), np.float32)
    height = np.zeros((N, N), np.float32)
    cover = np.zeros((N, N), np.float32)
    ys, xs = np.nonzero(rng.random((N, N)) < count_map)
    for sy, sx in zip(ys, xs):
        r = rng.uniform(rmin, rmax)
        squash = rng.uniform(0.65, 1.0)
        ang = rng.uniform(0, np.pi)
        tone = rng.uniform(tone_lo, tone_hi)
        R = int(np.ceil(r * 1.6)) + 1
        oy, ox = np.mgrid[-R:R + 1, -R:R + 1].astype(np.float32)
        ca, sa = np.cos(ang), np.sin(ang)
        u = (ox * ca + oy * sa) / r
        v = (-ox * sa + oy * ca) / (r * squash)
        d = np.sqrt(u * u + v * v)
        inside = np.clip((1.0 - d) * r, 0, 1)  # antialiased edge, a pixel wide
        dome = np.sqrt(np.clip(1 - d * d, 0, 1))
        # lit from the top left: the face's slope toward the light
        lit = np.clip(0.75 + 0.6 * (-(ox + oy) / (r * 1.6)) * dome, 0.3, 1.3)
        stone = tone * lit
        # the shadow it casts, down and to the right
        sd = np.sqrt(((ox - r * 0.45) / (r * 1.1)) ** 2 + ((oy - r * 0.5) / (r * squash * 1.1)) ** 2)
        shadow = 1 - 0.35 * np.clip(1 - sd, 0, 1) ** 1.5
        k = shadow * (1 - inside) + stone * inside
        yy = (sy + np.arange(-R, R + 1)) % N
        xx = (sx + np.arange(-R, R + 1)) % N
        blk = np.ix_(yy, xx)
        shade[blk] *= k
        height[blk] = np.maximum(height[blk], dome * inside * r)
        cover[blk] = np.maximum(cover[blk], inside)
    return shade, height, cover


def ground(out):
    rng = np.random.default_rng(1993)
    big = fractal(2.2, 2, 1)
    mid = fractal(1.6, 8, 2)
    fine = fractal(0.9, 128, 3)
    warp = fractal(2.0, 4, 4)
    ph = 2 * np.pi * (22 * x + 9 * y) + 9.0 * (warp - 0.5)
    ripple = np.sin(ph)
    ripple = np.sign(ripple) * np.abs(ripple) ** 0.6
    ripple_mask = np.clip((mid - 0.35) * 3, 0, 1)
    gravel = np.clip((0.55 - mid) * 4, 0, 1) * np.clip((big - 0.3) * 3, 0, 1)
    light = np.array([214, 186, 140], np.float32)
    dark = np.array([168, 132, 90], np.float32)
    grey = np.array([140, 126, 108], np.float32)
    t = np.clip(0.25 + 0.6 * big + 0.25 * (mid - 0.5), 0, 1)[..., None]
    col = dark + (light - dark) * t
    col += (ripple * ripple_mask)[..., None] * 9
    col += ((fine - 0.5) * 26)[..., None]
    col = col * (1 - 0.45 * gravel[..., None]) + grey * 0.45 * gravel[..., None]
    # The same number of stones per area as the 1024 texture, twice the size in pixels.
    shade, _, _ = splat_stones((0.0006 + 0.004 * gravel) / 4, rng, 1.2, 4.0, 0.72, 0.98)
    col *= shade[..., None]
    col = np.clip(col, 0, 255).astype(np.uint8)
    Image.fromarray(col, "RGB").save(out + "/desert_ground_hd.png")
    print("ground mean", col.reshape(-1, 3).mean(0))


def micro(out):
    rng = np.random.default_rng(7)
    grain = fractal(0.6, 400, 11)
    soft = fractal(1.4, 20, 12)
    patch = fractal(1.8, 4, 13)
    # crust: flakes of a dried skin, in patches (cells on a torus)
    cells = 26
    jit = rng.random((cells, cells, 2)).astype(np.float32)
    gx, gy = x * cells, y * cells
    ix, iy = np.floor(gx).astype(np.int32), np.floor(gy).astype(np.int32)
    f1 = np.full((N, N), 9.0, np.float32)
    f2 = np.full((N, N), 9.0, np.float32)
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            cx, cy = ix + di, iy + dj
            px = cx + jit[cy % cells, cx % cells, 0]
            py = cy + jit[cy % cells, cx % cells, 1]
            d = np.sqrt((gx - px) ** 2 + (gy - py) ** 2)
            f2 = np.where(d < f1, f1, np.minimum(f2, d))
            f1 = np.minimum(f1, d)
    crack = 1 - np.clip((f2 - f1) * 14, 0, 1)  # 1 in a crack
    crust_k = np.clip((patch - 0.55) * 5, 0, 1)
    # tiny ripples, whole waves across the tile so it repeats
    rw = fractal(2.0, 4, 14)
    rp = 2 * np.pi * (31 * x + 12 * y) + 7 * (rw - 0.5)
    rip = np.sin(rp)
    rip = np.sign(rip) * np.abs(rip) ** 0.6
    rip_k = np.clip((0.5 - patch) * 4, 0, 1)
    pebble_k = np.clip((soft - 0.45) * 3, 0, 1)
    shade, dome, cover = splat_stones(0.00012 + 0.0009 * pebble_k, rng, 2.5, 11.0)
    small, sdome, scover = splat_stones(0.0006 + 0.002 * pebble_k, rng, 0.9, 2.4)
    col = (0.55 + 0.25 * (grain - 0.5) + 0.12 * (soft - 0.5)) * shade * small
    col = col * (1 - 0.3 * crack * crust_k) + 0.04 * crust_k
    h = (0.0 * rip * rip_k + 0.5 * (soft - 0.5) + 0.15 * (grain - 0.5)
         - 0.6 * crack * crust_k + 0.08 * dome + 0.08 * sdome)
    R = np.clip(0.5 + (col - col.mean()) * 0.9, 0, 1)  # stones keep their own tone, not stretched
    G = norm(h, 0.5, 0.17)
    B = np.clip(np.maximum(cover, scover), 0, 1)
    img = (np.stack([R, G, B], -1) * 255).astype(np.uint8)
    Image.fromarray(img, "RGB").save(out + "/desert_micro.png")
    print("micro mean", img.reshape(-1, 3).mean(0) / 255)


ground(sys.argv[1])
micro(sys.argv[1])
