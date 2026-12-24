"""The radial menus' icons -> godot/art/radial_icons.png: white with grey tones,
tinted by scripts/radial_menu.gd. Six cells of 128 across, in the order of
RadialMenu.ICONS. The vehicles come from render_vehicle_icons.gd's pictures of
the port's own models; the rest are drawn here.

    python make_icons.py <folder of vehicle pictures> <radial_icons.png>
    python make_icons.py <a sheet made before> <radial_icons.png>    (its vehicles kept)
"""
import math
import sys
from PIL import Image, ImageDraw

CELL, SS, ACROSS = 128, 8, 6
VEHICLES = ["heavy_tank", "light_tank", "mdp", "rtv", "hovercraft",
            "bomber", "fighter", "helicopter", "airship"]


class Pen:
    """A one-channel cell drawn SS times too big, in 0..128 units."""

    def __init__(self):
        self.im = Image.new("L", (CELL * SS, CELL * SS), 0)
        self.d = ImageDraw.Draw(self.im)

    def pts(self, p):
        return [(x * SS, y * SS) for x, y in p]

    def poly(self, p, c=255):
        self.d.polygon(self.pts(p), fill=c)

    def box(self, x0, y0, x1, y1, c=255, r=0):
        self.d.rounded_rectangle([x0 * SS, y0 * SS, x1 * SS, y1 * SS], r * SS, fill=c)

    def dot(self, x, y, r, c=255):
        self.d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=c)

    def line(self, p, w, c=255):
        self.d.line(self.pts(p), fill=c, width=int(w * SS), joint="curve")
        for x, y in p:
            self.dot(x, y, w / 2, c)

    def arc(self, x, y, r, a0, a1, w, c=255):
        """r is the middle of the stroke; degrees clockwise from the right."""
        o = r + w / 2
        self.d.arc([(x - o) * SS, (y - o) * SS, (x + o) * SS, (y + o) * SS], a0, a1, fill=c, width=int(w * SS))
        for a in (a0, a1):
            self.dot(x + r * math.cos(math.radians(a)), y + r * math.sin(math.radians(a)), w / 2, c)


def engine(p):
    p.box(44, 22, 82, 31, r=2)                       # the air cleaner and its neck
    p.box(57, 28, 69, 42)
    p.poly([(34, 40), (86, 40), (94, 50), (104, 50), (104, 90), (92, 90), (80, 102), (46, 102), (34, 90)])
    p.box(14, 48, 23, 88, r=2)                       # the fan and its shaft
    p.box(20, 63, 36, 73)
    p.box(109, 56, 117, 84, r=2)


def engine_on(p):
    engine(p)
    p.poly([(74, 44), (50, 74), (64, 74), (56, 98), (84, 66), (69, 66)], 0)


def engine_off(p):
    engine(p)
    p.line([(18, 14), (112, 112)], 20, 0)
    p.line([(18, 14), (112, 112)], 9)


def waypoint(p):
    p.poly([(55, 46), (105, 46), (80, 86)])          # the pin
    p.dot(80, 38, 26)
    p.dot(80, 38, 10, 0)
    for x, y in ((14, 98), (28, 109), (46, 114), (64, 110), (76, 99)):  # the route to it
        p.dot(x, y, 5.5)


def beacon(p):
    p.line([(64, 52), (42, 112)], 8)                 # the mast
    p.line([(64, 52), (86, 112)], 8)
    p.line([(54, 80), (74, 80)], 7)
    p.line([(48, 98), (80, 98)], 7)
    p.dot(64, 44, 10)
    for r in (26, 44):
        p.arc(64, 44, r, -40, 40, 8)
        p.arc(64, 44, r, 140, 220, 8)


def disk(p, x, y, s):
    """A diskette, s across."""
    def q(a):
        return a * s
    p.poly([(x, y), (x + q(.8), y), (x + s, y + q(.2)), (x + s, y + s), (x, y + s)])
    p.box(x + q(.22), y, x + q(.72), y + q(.33), 0)
    p.box(x + q(.52), y + q(.05), x + q(.64), y + q(.27))
    p.box(x + q(.16), y + q(.5), x + q(.84), y + s - q(.08), 0)
    p.box(x + q(.27), y + q(.61), x + q(.73), y + q(.68))
    p.box(x + q(.27), y + q(.76), x + q(.73), y + q(.83))


def save(p):
    disk(p, 20, 20, 88)


def load(p):
    disk(p, 42, 42, 44)                              # the diskette, wound back to
    p.arc(64, 64, 47, -130, 160, 10)
    p.poly([(16, 9), (49, 24), (19, 47)])


def yes(p):
    p.line([(24, 68), (52, 96), (106, 32)], 17)


def no(p):
    p.line([(30, 30), (98, 98)], 17)
    p.line([(98, 30), (30, 98)], 17)


def empty(p):
    for a in range(4):                               # a vehicle's place, with nothing in it
        for u in ((20, 20, 42, 20), (20, 20, 20, 42)):
            q = []
            for x, y in ((u[0], u[1]), (u[2], u[3])):
                for _ in range(a):
                    x, y = 128 - y, x
                q.append((x, y))
            p.line(q, 8)
    p.line([(64, 46), (64, 82)], 9)
    p.line([(46, 64), (82, 64)], 9)


def hangar(p):
    p.poly([(8, 56), (64, 16), (120, 56), (120, 112), (8, 112)])
    p.box(30, 62, 98, 112, 0)
    for y in (70, 86, 102):
        p.box(30, y, 98, y + 8)


def look_modern(p):
    p.dot(64, 64, 22)                                # the sun
    for a in range(0, 360, 45):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        p.line([(64 + 34 * c, 64 + 34 * s), (64 + 50 * c, 64 + 50 * s)], 9)


def look_original(p):
    rows = ("100010001", "010000010", "000111000", "001111100", "101111101",
            "001111100", "000111000", "010000010", "100010001")
    for r, row in enumerate(rows):                   # the same sun in the original's big pixels
        for i, on in enumerate(row):
            if on == "1":
                p.box(10 + i * 12, 10 + r * 12, 22.2 + i * 12, 22.2 + r * 12)


def names(p):
    p.box(10, 22, 118, 76, r=9)                      # a name over the thing it belongs to
    p.poly([(50, 74), (78, 74), (64, 92)])
    p.box(24, 35, 104, 44, 0, r=3)
    p.box(24, 54, 78, 63, 0, r=3)
    p.dot(64, 108, 9)


def names_off(p):
    names(p)
    p.line([(18, 14), (112, 112)], 20, 0)
    p.line([(18, 14), (112, 112)], 9)


def autopilot_off(p):
    waypoint(p)
    p.line([(18, 14), (112, 112)], 20, 0)
    p.line([(18, 14), (112, 112)], 9)


DRAWN = [engine_on, engine_off, waypoint, beacon, save, load, yes, no, empty, hangar, look_modern, look_original,
         names, names_off, autopilot_off]


def vehicle(path):
    im = Image.open(path).convert("RGBA")
    im = im.crop(im.getbbox())
    k = (CELL - 8) / max(im.size)
    im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    cell = Image.new("RGBA", (CELL, CELL), (255, 255, 255, 0))
    cell.paste(im, ((CELL - im.width) // 2, (CELL - im.height) // 2))
    return cell


def main(folder, out):
    if folder.endswith(".png"):
        old = Image.open(folder).convert("RGBA")
        cells = [old.crop((i % ACROSS * CELL, i // ACROSS * CELL, (i % ACROSS + 1) * CELL, (i // ACROSS + 1) * CELL))
                 for i in range(len(VEHICLES))]
    else:
        cells = [vehicle("%s/%s.png" % (folder, n)) for n in VEHICLES]
    for f in DRAWN:
        p = Pen()
        f(p)
        a = p.im.resize((CELL, CELL), Image.LANCZOS)
        cell = Image.new("RGBA", (CELL, CELL), (255, 255, 255, 0))
        cell.putalpha(a)
        cells.append(cell)
    sheet = Image.new("RGBA", (CELL * ACROSS, CELL * math.ceil(len(cells) / ACROSS)), (255, 255, 255, 0))
    for i, c in enumerate(cells):
        sheet.paste(c, (i % ACROSS * CELL, i // ACROSS * CELL))
    sheet.save(out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
