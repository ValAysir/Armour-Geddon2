# Armour-Geddon II: reverse-engineering notes

Addresses are in the relocated image produced by `tools/load.py` and `godot/scripts/amiga_exe.gd`:
hunk 0 (code + data) at 0x000000, hunk 1 (bss) at 0x100000, hunk 2 (chip data) at 0x200000,
hunk 3 (chip bss) at 0x300000. Everything is big-endian. "Confirmed" means decoded and checked;
"observed" means seen in the data or code but not yet decoded.

## Files

| File | What it is | State |
|---|---|---|
| `AG2` / `AG2B` | Boot loader: shows "Loading" text, LoadSegs `AG2INTRO`, `ag2.exe`, `ag2extro` in turn | confirmed |
| `AG2.EXE` | Main game, 4 hunks: code 0x53528, bss 0x16BF8, chip 0x2A99C, chip bss 0x15AB0. Not packed | confirmed |
| `AG2INTRO`, `AG2EXTRO` | Intro and win/lose sequences (own 3D animation player) | observed |
| `*.CD` | Animation data for intro (cap, cap3, satez, scan, cor, robw, test27) and extro (shu3z, shr4z, pbo2z, esc2z, sasz, satc, satw, satoz) | not decoded |
| `*.SQ3` | 320x200x32-colour screens | confirmed |
| `themap.68k` | World map: object placement on a 64x64 grid | confirmed (object lists); several header fields open |
| `BLOB` | Cracker intro, unrelated to the game (`tools/unblob.py` unpacks it) | confirmed |

Two builds exist on the supplied disks. The CLS disks carry the build used here (AG2.EXE 539564 bytes).
The MST disks and the HD archive carry a different build (main program `AG2`, 537372 bytes, an extra
`ops25.sq3`, different SQ3 and map sizes).

## SQ3 pictures (confirmed)

Decoder in the game at 0x1C122 (uses the blitter); ports in `tools/sq3.py` and `godot/scripts/sq3.gd`.

- word N, then N bytes of control stream, then a stream of 16-bit words.
- The screen is 20 columns of 16 pixels. Each column is 1000 words: 5 bitplanes x 200 lines, plane 0 first.
- Control byte c: c > 0 repeats the next word c+1 times; c < 0 copies the next -c words;
  c == 0 takes a signed 16-bit count from the word stream with the same meaning.
- Runs continue from the bottom of one column into the top of the next.

Load order and buffers (0xBDF2, 0x21D48): R&D6, resrc12, manu9c, cpbot1, ncp2r6, cpbot3 into the
pointers at chip 0x1F514..0x1F528; themap.68k into the pointer at 0x21FC4.

## Palettes (confirmed visually)

- 0x3946: 19 palettes x 32 colours (0x0RGB words, 64 bytes each). Palettes 0-6 fade the whole world from
  day (0) to night (6). Palettes 7-18 keep colours 0-15 fixed (a greener set) and fade only colours 16-31.
  After them come green ramps (night sight or fade tables, not decoded).
- World colours in palette 0: 9 = sky (0xAAF), 8 = ground (0x875), 12 = water, 5/6/7 = sand and rock.
  The horizon (0x6BE, see "The horizon") fills the sky with colour 9 and the ground with colour 8.
- 0x25A8A: palette of the management screens (manufacture, R&D, resources); 0x25B4A and 0x25B8A are
  further screen palettes (set at 0x10CB4 and 0x115AA).
- The current palette pointer is at 0x24E5E.

## Camera and projection (confirmed from code)

Projection at 0x9AE: screen_x = centre_x + x * fx / z, screen_y = centre_y + y * fy / z.
The values come from 28-byte view descriptors copied to 0x7D88 by the selectors at 0x24894..0x248DE:
centre x, centre y, y min, y max, x min, x max, height, ?, fx, fy, x scale (applied to the view matrix
at 0x1EEF0 as scale/16384), bitplane size, ?, ?.

| Descriptor | Window | Centre | fx, fy | x scale | Effective focal length |
|---|---|---|---|---|---|
| 0x249F6 | 320x200 full screen | 159, 99 | 159, 99 | 10220 | 159 px both ways |
| 0x24A12 | 260x200 | 129, 99 | 129, 99 | 12588 | 129 px |
| 0x249DA | 320x109 (cockpit) | 159, 54 | 159, 54 | 5546 | 159 px |
| 0x249A2 | hangar floor, full screen | | | | 159 px |
| 0x24986 | hangar weapon box | | | | 44 px |
| 0x2496A | hangar item | | | | 41 px |
| 0x2494E | manufacture | | | | 46 px |
| 0x24932 | research | | | | 31 px |
| 0x24916 | 170 px high panel window | 87, 104 | 84, 84 | 16384 | 84 px |

0x1EECE multiplies the view matrix's x and z rows by x scale / 16384, so a point's z shrinks with x and the
effective focal length is fx both ways (fy x 16384 / x scale comes to the same within a pixel). Every
in-world view has a focal length of 159 pixels: the cockpit window (320x109) is about 90 degrees across and
38 high, the full screen 90 across and 64 high. (An earlier reading took fy as the focal length, 99 and 54,
and the port drew 1.75 times closer in to make up for it; checked against the Amiga's lift view, whose
corners now land within a pixel, the port draws at 159 with no zoom: `Cockpit.FOCAL`, `ZOOM` 1.) The
narrower view is what shows more distant mountains and clouds over the horizon than the earlier port did.

## The horizon (0x6BE, every 3D frame before the world; port `horizon.gd`)

Two points, (-9000, 5000) and (9000, 5000) ahead of the camera on x and z, are turned by the camera's
heading only (0x74B0 with the matrix at 0x6AA, built from the heading 0x6BC at 0x1EE7E: rows [c 0 s;
0 0x4000 0; -s 0 c]; the outside views build it from their own direction, 0x1ED8E), and get y = -(camera y
>> 9) - 0x39: on the ground the line is 57 units above the eye at 5000 ahead, and it sinks by 1 for every
512 the camera climbs. They are turned into the view with the view matrix 0xEDCE (0x7840) and projected
(0x958: z at least 100; a divs overflow puts x at the window's right edge, or the left for a negative y).
With the left point (d2, d3) and the right (d0, d1), the signs of d0 - d2 and d1 - d3 pick a case (0x73A..
0x77C, a 3 x 3 table) and one of four fill tables, four words each (0x8A0..0x8B8: the bottom rows, right of
the line, left of it, the top rows; 0xFFFF sky, 0 ground):

| x right of left | y lower | equal | higher |
|---|---|---|---|
| less (rolled over) | 0x8B0, sloped | 0x8A0, level | 0x8A0, sloped |
| equal (vertical) | 0x8A8, by x | nothing drawn | 0x8A0, by x |
| more (upright) | 0x8A8, sloped | 0x8A8, level | 0x8B8, sloped |

The points are ordered by x and clipped to the window's sides (0x8C0, 0x932), then by y and clipped to the
top and bottom (0x8E6, 0x90C). Level (0x814): top rows = d1 - ymin + 1 (none above the window), bottom rows =
ymax - d1. Sloped (0x7AA): all top rows if the line is below the window, all bottom rows if above, all one or
the other if it is off a side (by which way it leans), else top = d3 - ymin, a band of d1 - d3 + 1 rows,
bottom = ymax - d1. Vertical: all bottom or all top off the sides, else a band the height of the window.
The fill (0xA20) clears plane 1 by blitter, fills plane 0 by CPU from the window's last row up (the bottom
rows, then the band if more than one row: a 16.16 step per row from the lower point, 0xB12, the pixels left
of the line from the third word and the rest from the second, then the top rows; counts past the window go
on above it), clears plane 2 and sets plane 3: sky 9, ground 8. When the two points project to the same
place nothing is written: the window keeps what it had two frames before.

Port: worked out each frame for the view on show with the game's integer arithmetic (the view matrix is the
camera's basis as words), into a 320-wide image drawn as the canvas background behind the 3D world; the
focal length is 159 and the window the game's (centre 159, 99 full screen, 159, 54 in the cockpit window).
shot_horizon prints the table, points and rows for level, banked, climbing, high, rolled-over and
straight-down views.

## Program landmarks (observed)

| Address | Role |
|---|---|
| 0x23CA2 | Load file (a0 = name, a1 = buffer) through dos.library |
| 0x1C122 | SQ3 decoder |
| 0x1E78A | Camera setup, dispatch on view type `$18(a4)` (14 view kinds) |
| 0x1EECE..0x1F0A6 | Rotation matrix build and matrix multiply; view matrix at 0xEDCE |
| 0x74B0, 0x7840, 0x78E0 | Vector transform helpers |
| 0x7BEE..0x7D44 | Polygon clipping against the view pyramid |
| 0x7DA8.. | Face drawing: colour words from (a2), vertex-offset words from (a1) into projected vertices (a3) |
| 0x7DCC, 0x7EA4 | Dot/point object drawing; object record a5: position longs at +4, definition pointer at +$14, colour at +$26 of the definition |
| 0x958..0x9DA | Perspective projection; screen centre and scale at 0x7D88..0x7D9A |
| 0x2528A, 0x2508A | Sine tables |
| 0x24848 | Pointer to the current screen buffer (5 planes of 8000 bytes) |
| 0x13B5C..0x16026 | Vehicle movement models (heavy use of the sine tables); not read yet |
| 0x13D80..0x14DE0, 0x18D5C..0x1B6C4 | Computer units, weapons, hits and damage; see "Weapons and damage" and "Computer forces" |
| 0x1D4E6 | Per-frame draw of vehicles: records of 0xE6 bytes, 6 player vehicles then 48 others; type word at +0, position longs at +2/+6/+$A, type-table offset at +$12 |

## 3D shapes (confirmed)

208 shapes in one chained table at 0x2B4DA..0x50804. Ports: `tools/shapes.py`, `godot/scripts/shapes.gd`.
The game walks the table at 0x10BB6 and draws a shape at 0x8630/0x864E (object record in a5:
shape pointer at +$14, draw-list selector at +$20, position longs at +4/+8/+$C).

Shape record, offsets from the record start:

| Offset | Size | Meaning |
|---|---|---|
| +0x00 | 8 words | Offsets of 8 draw lists. Same faces in different order (and in 106 shapes a different subset); the game picks one through +$20 of the object, presumably by viewing direction so faces come out back to front |
| +0x10 | word | Offset of the vertex table (0x2E in every shape seen) |
| +0x12 | word | Vertex count (observed) |
| +0x14 | word | Negative: vertices are 3 x int16. Otherwise 3 x int32 (large objects) |
| +0x16..+0x2D | | Not decoded (sizes, a colour word at +0x26 used when the object is drawn as a dot) |

Draw list: vertex offsets to transform (each >= 0), then face offsets (each < 0, relative to the address
after the word), then one word >= 0. The next shape record starts after that word; a negative first word
ends the table.

Face: word n, word front colour, word back colour, then n+1 vertex offsets. Vertex offsets step by 6
(index x 6); for int32 tables the game doubles them. The game takes the screen-space cross product of the
first three vertices and uses the front or the back colour word by its sign (0x876A); a colour word of 0
means "do not draw". Two-vertex faces are lines.

Colour word: bits 10-13 = palette index (0-15), bits 2-4 = fill routine (jump table at 0x87A4). Routine 0
fills with the colour. Routines 1, 4, 5 and 7 write planes 0-3 only, each chosen by a bit of the word (plane 0 bit 0, 1 bit 1, 2
bit 14, 3 bit 15; bits 2-4 hold the routine number); the planes not chosen, and plane 4, keep what is on the
screen (plane 4 is set only for the one object drawn with 0x88BC set, 0x1202A). All four read their
patterns by d5, the face's lowest screen row (0x8818, from the clipped polygon at 0x7750), and line them up
with the screen's 16-pixel words:
- Routine 1 (0x8BE8, 829 sides): two blits a plane, every other row (modulo two rows): the rows of d5's
  parity take the word at a5 + 8p - 2, the others a5 + 8p - 4, with a5 = 0x2941E + (word & 0x3FE0) +
  2 (d5 & 1). So the even rows always read a5 + 8p - 2 of the base, the odd rows a5 + 8p - 4 or a5 + 8p by
  the parity of d5. Two colours, mostly half and half (0xC047: 0 and 2). (Earlier notes here had planes
  0-4 by bits 0-4 and the others cleared: wrong.)
- Routine 4 (0x99B2, 100 sides): one blit a row, going up from d5, the pattern word taken with -(a4) each
  row: a5 + 0x40p - 2 - 2j for the row j above d5, a5 = 0x2883A + (word & 0x3FE0) + 2 (d5 & 15) (minterm
  0xCA: the pattern inside the face, the screen outside). The blocks are 16 words long, so a face that
  reaches above its own band of 16 rows reads on into the words before it (the previous block, or the
  previous plane's).
- Routine 7 (0xA7E8, 113 sides, the smoke puffs too): a one-plane mask, a word a row as routine 4, from
  0x2837A + (word & 0x3E0) + 2 (d5 & 15); where it is set each chosen plane is set or cleared by bits 10-13
  (minterms 0xEA / 0x2A); elsewhere the screen is left.
- Routine 5 (0x9E56, 12 sides, the clouds): as 7 with a two-row mask rowed as routine 1, from 0x2820E +
  ((word & 0x3E0) >> 2) + 2 (d5 & 1). The cloud words are 0xC417 (front faces) and 0x8414 (back faces,
  which clear plane 3 only).

Port (shapes.gd shader): all of this, per pixel, from the game's memory 0x27E00..0x2D400 put in a texture;
d5 is worked out in the vertex shader from the face's first four corners (faces of five or six corners,
29 of them, use those four), the row and column from the same projection. The planes a face doesn't write
are taken as 0 (every patterned world face but the clouds' backs chooses all four planes), and for the
clouds as the sky, colour 9, so both their faces come out colour 1, white by day. shot_patterns checks a
face of each routine pixel for pixel against these rules (all match). Godot's compatibility renderer
flips y in its projection when it draws into a texture, so the rows are worked out from the view-space
position with the projection's scale taken unsigned; and its GLSL lost `~` on ints, so the shader
does without it.
The surfaces (map section 2: roads, fields) are drawn after everything else without writing depth, ordered
by where the map first lists each shape, so where they overlap the result no longer flickers.

Axes: x right, y down, z forward. Godot uses (x, -y, -z), which keeps the winding: front faces are
clockwise in both.

## World map: themap.68k (confirmed by parsing; placement checked visually)

Ports: `godot/scripts/world_map.gd`. Game code: 0x21EB4 (header), 0x22474 (scenery), 0x2205C (structures),
0x22546 (surface). The ground is a flat plane; hills, rivers and roads are all objects.

Header: +2 word width (64), +4 word height (64), +6 long cell size (0x80000 units), +0x12/+0x14/+0x16 word
offsets of the three sections, +0x18.. object counts (150, 49, 511, 175, 362, 102 observed; 150/511/362 are
the entry counts of the three sections). One unit is about 0.76 cm (64 cells of 4 km gives the manual's
65000 km2), so the Godot ports scale by 1/128 to get roughly metres.

Each section has one object list per cell, cell index = cell_x * height + cell_z. A list is a run of
[word code, long x, long z] ended by a negative word; x and z are offsets inside the cell, except in the
structures section where they are absolute. A cell that
starts with a negative word v has no list and re-uses the list of cell (-v - 2); a cell pointing at itself
is empty. All three sections parse to exactly the next section start / end of file, and expanding the
re-used cells gives 10869 + 511 + 3661 = 15041 objects (the box says "over 15000").

| Section | Offset | Contents | Code to shape |
|---|---|---|---|
| Scenery | 64 | hills, plain buildings | type offset = code x 8 |
| Structures | 9756 | bases, factories, mines, defences (x and z are absolute, not cell offsets) | kind = code & 0x1FF, owner = (code + 0x64) >> 9; record = 0x2274A + kind x 32; type offset = word at 0x180DE + 2 + word(record) + (word(record+6) >> 2) x 2 |
| Surface | 23058 | roads, rivers, runways | type offset = word at 0x22696 + code x 4 + 2 |

A type offset indexes the shape pointer table the game builds at 0x2320A from the word list at 0x50B70
(0x50806 is the low-memory variant): positive n adds shape n-1 once, negative n adds shape |n|-1 twice,
0x8000 ends. Type offset 0 is entry 268 of that table; entry = 268 + offset / 4.

Objects are placed with y = -(long at shape +0x22) / 2, i.e. half their height above the ground.

The structure loader (0x2205C) by class (the kind record's word +2), before the record is filled in
(0x2217E; no class picks a different shape):
- kind 0x3F: the launch sites; 0x21FC8 picks one of the first four at random (0x2225A), the others become
  kind 0x3C; the kept one is 0x17A02, the briefing's map point (its x and z >> 10 at 0x53178), and the
  last class 0x1D structure before it becomes the target of mission 21;
- class 4 (our factory): +$11 = 0x40 (on the tactical map, no trigger), then as 0x14; class 0x14 (theirs):
  the enemy manufacture rate 0x4462 += 8; both get a 0x20-byte factory record (0x222CC);
- class 5 (our mine): 0x10FF6 = its record, +$11 = 0x40, then as 0x15; class 0x15: a 0x0C-byte mine record
  (0x22312) with the four starting stocks;
- class 0 (control tower): a 0x1E-byte base record (0x22316, list 0x10FD90: the tower's x and z, -0xE00,
  +$10 the structure);
- class 0x1D (complex): remembered (0x22456) for the launch site;
- classes 0, 4, 5, 0x14, 0x15, 0x1D: an entry in the list 0x113052 (0x2235E; below);
- class -1: a lift record (0x223A4, list 0x10FEF6) and no structure record at all, so the lifts are
  never hit, tested or counted as structures (port: not in `structure_cells`).

The list 0x113052: 6-byte entries [structure, cell] in map order, an entry skipped when its cell is the
one before's, ending at the shape table 0x113214: 75 entries at most (the loader flashes the background,
0x22388, for any past that); this map gives 71. The repair pass (0x178D6), the raids (0x1918C, a player
structure of class 0-15 but not 5) and the cruise missiles (0x18FDA, a class 13 captured complex) all work
through it, the last two with one cursor (0x1942E), six entries a try. (Earlier notes had every
structure's cell run in it, 175 entries: wrong.)

Open: the remaining header fields, and object rotation (none stored in the lists).

## Vehicles (partly confirmed from code)

Vehicle records are 0xE6 bytes. Fields seen so far: +$00 state word, +$02/+$06/+$0A position longs,
+$0E flags (bit 7 = under control), +$12 type-table offset, +$28 distance moved this frame,
+$2C/+$2E/+$30 velocity words, +$3C shape pointer, +$40 half height, +$54 3x3 rotation matrix
(words, 0x4000 = 1.0), +$66 movement model, +$68/+$6A/+$6C angles (+$6A = heading, 2048 units per turn),
+$7A fuel (long), +$B8 maximum throttle (0x400), +$C0 wanted speed, +$C2 current speed, +$E0 speed factor.

Each frame the state word indexes a table of branches (0x1545E + state x 4, called at 0x1D00E). States
0-4 are the ground movement routines; states 110-118 initialise the nine vehicle types
(0x1C23A..0x1C366) and set +$66, which then becomes the state (0xF0BE).

| State | Routine | Model | Used by |
|---|---|---|---|
| 0 | 0x13884 | Tracked, acceleration 3 | Vindicator heavy tank |
| 1 | 0x13900 | Tracked, acceleration 5 | Seeker light tank |
| 2 | 0x1387E | Tracked, acceleration 3 | Groundhog |
| 3 | 0x13976 | Wheeled: turn rate scales with speed | Resource transport |
| 4 | 0x139F8 | Hover: thrust, drag and mass | Hovajet |

Tracked model, per frame (port: `godot/scripts/ground_vehicle.gd`): stick x and y are -127..127
(0x1D1EA, 0x1D1EC). Wanted speed += stick y, clamped to -0x200..0x400, with |wanted| < 0x20 treated as 0
(0x14EC0). Current speed moves toward it by the acceleration, doubled when the change reduces |speed|.
Heading -= stick x / 4. Distance = speed x (+$E0) / 256; x -= distance x sin(heading),
z += distance x cos(heading), using the sine table at 0x2508A (cosine at 0x2528A; 1024 words,
index = heading & 0x7FE).

Wheeled model: throttle as above with acceleration 5. If moving and the stick is off centre,
turn = ((stick x x distance) >> 8) >> 3, plus 8 or minus 8 by the sign of the product; heading -= turn.
So the turn grows with speed, there is none at a standstill, and it reverses when backing up.

Hover model: throttle 0..0x400 with acceleration 10 (0x14E6C, no reverse). The vehicle rises 8 units per
frame to 0x96 above its resting height (+$C8) and can only turn once off the ground; heading -= stick x / 2.
The velocity (16.16 fixed point, +$2C/+$32 and +$30/+$36) is turned into the vehicle's own frame (0x7840)
to get forward and sideways speed. Each gets drag = -sign(v) x (v x v / 4 + 1000); the forward force adds
thrust = speed factor x current speed. The force is turned back to world axes (0x1F026), divided by the
mass (0x1C666) and added to the velocity. Mass = word at sub-record +$04 (4970 for the Hovajet) plus
fuel weight (+$D2 >> 8); the port leaves the fuel weight out, and the extra 0x10000 drag term used when
the vehicle is parked and uncontrolled.

### Fixed-wing flight model (confirmed from code; ported in the game's integer arithmetic)

States 7-10 are the aircraft: 7 = bomber (0x15B4C), 8 = fighter (0x156C8), 9 = Firefly jetheli (0x169D8),
10 = recon unit (0x16762). All four are read and ported. The fighter and bomber share one routine
(`godot/scripts/aircraft.gd`); the description below is the fighter, the bomber's differences follow it.
The jetheli and recon unit are separate models (`godot/scripts/rotorcraft.gd`), described after the bomber.

Per frame, fighter: throttle from its own control (0x1D1F0), range 0..0x400, engine follows by 5 per frame
(0x14E68). Forces (0x158CA) are worked out in the aircraft's own axes from the velocity turned into that
frame (0x7840), v = (side, down, forward):

- forward drag = forward^2 / 64 (+2000 on the ground, +forward^2 / 8 + 10000 with flag +$D0 set,
  +5000 with +$92 set), against the motion
- side drag = side^2, vertical drag = down^2 x 16, each against the motion
- lift = ((forward^2 >> 8) x coefficient) >> 8, with the sign of the angle of attack; coefficient from the
  table at 0x15B10 (16 words, angle 0-63 units) or 0x15B30 (14 words, 64-90 units); zero beyond 90 units
  (about 16 degrees): the stall. Peak 3000 at about 70 units
- thrust = (engine x power) >> 4, power = +$E0, reduced by (y + 0x14B6E9) >> 7 above about 10 km
- mass = +$CE + (fuel weight +$D2 >> 8), minus (0x1400 + y) when within 5120 units of the ground
- the force is turned to world axes (0x1F026) and divided by the mass into the 16.16 velocity; gravity adds
  0xC0000 (12 units per frame squared) to the vertical velocity

Gravity ties the scale and the frame rate together: 12 units x 0.76 cm = 9.1 cm per frame squared, which is
9.1 m/s2 at exactly 10 frames per second. That supports both the 10 Hz choice and the map scale.

The angle of attack and sideslip are then measured from the new velocity (0x16202, 0x1626E) for the next
frame. Controls in the air (0x157CA), speed v capped at 1500: roll and pitch rates = (stick x v) >> 12
angle units per frame, yaw the same from the rudder (0x1D1EE). The nose is pulled toward the airflow when
sin(angle of attack) exceeds 1000/16384, by (sin -/+ 1000) >> 10; below a speed of 1000 the same happens
for sideslip with >> 12. Banking adds a turn toward the low wing of half the high byte of matrix
element +$56. The new attitude is built at 0x16006 (below) and the three angles +$68/+$6A/+$6C read back.

The attitude (0x16006). In: d0, d1, d2, the frame's turns about the body's x (nose: -(stick y x v >> 12) plus
the pull toward the airflow), y (yaw: rudder, sideslip) and z (roll: stick x), and the word 0x1617C, the turn
from bank. The three are negated and masked (& 0x7FE) into 0x1617E..0x16182. Two reference vectors, down
(0, 0x4000, 0) and forward (0, 0, 0x4000), are each turned by the bank word in the world's x-z (0x161EA),
into the body with the old matrix (0x7840), then by the three turns, each skipped when 0: y-z (0x161CA), x-z
(0x161EA), x-y (0x161AA). Each turn is p c +- q s as muls, >> 14 kept as a word (0x161AA and 0x161CA: p c + q
s, q c - p s; 0x161EA: p c - q s, q c + p s). The new down D and forward F (0x16184, 0x1618A) give the angles:
- roll: (D.x, D.y) scaled to 0x4000 (0x16202: the square root 0x16230 found bit by bit as a word, then each
  (v << 16 >> 2) divs the root); roll = atan(-x, y) & 0x7FF;
- pitch: D's x and y turned back by the roll (0x161A2); pitch = atan(D.z, y') & 0x7FF;
- heading: F turned back by the roll, then by the pitch (0x161C2: y-z with cos = that y', sin = D.z);
  heading = atan(x, z) & 0x7FF;
- the matrix is built again from the three (0x1E604).
The arctangent 0x1626E takes (sine-like, cosine-like) and reads the table at 0x162FC (an arcsine, 0x200 for
0x4000, by value >> 5) for the smaller of the two, by octant. The values are not scaled to 0x4000 for the pitch
and heading, so those read back the angles to within a unit, not exactly. The bank word: the fighter's is the
high byte of +$56 (matrix row 0's y), +1 if negative, >> 1.

The forces in detail: velocity words into the body with 0x7840 (rows times the vector, longs, >> 14 as words);
the lift takes the low word of forward^2 >> 8 (mulu), so above a forward speed of 4096 it wraps; the thrust
is mulu of the speed and the power words, asr.l 4; the force goes to the world with 0x1F026 (each long by a
matrix word with 0x1F0A6: magnitudes, the long's high and low words apart, >> 14, the sign after; an overflow
in asl.l #2 returns the shifted high part alone); 0x1C664 divides by the mass word with two divu's into 16.16
(the fractions are +$32..+$36, the whole words +$2C..+$30, added with addx). On the ground the velocity is
turned into the body, x cleared and z kept at 0 or more, turned back with 0x74B0 (words; the fractions are
kept). The new sideslip (0x15F90) is atan of (x, z) scaled; the angle of attack +$CA is atan of (y, along)
scaled, where along = (z zn - x xn) >> 14 (a minus where a length would have a plus; small).

Touching down reads the raw words: pitch +$68 from 0x1C to 0x78D, or roll +$6C from 0x71 to 0x78D, is a crash;
the vertical speed word is cleared (its fraction only on the ground).

On the ground (+$CC set, 0x1570A): roll is zero, steering = (stick x + 2) >> 2 (a quarter of that with the
nose up), the nose can only be raised. Leaving the ground clears +$CC. Touching down (0x15886) is a crash
if the sink rate is over 100, the pitch is outside about -5..+20 degrees or the roll beyond about 20
degrees; rolling faster than 0x5B5 on the ground is also a crash.

In the air both also run the steer-to-target mode (0x324E, 0x16CD0); see its own section below.

#### Bomber (state 7, 0x15B4C; forces at 0x15D46)

Instruction for instruction the fighter routine with these changes (everything else, including the touch-down
limits and the ground steering, is identical):

| | Fighter | Bomber |
|---|---|---|
| Throttle entry, engine step | 0x14E68, 5 | 0x14E6E, 10 |
| Forward drag | forward^2 >> 6 | forward^2 >> 5 |
| Extra drag on the ground / +$92 / +$D0 | 2000 / 5000 / f^2/8 + 10000 | 1000 / 10000 / f^2/8 + 30000 |
| Side drag | side^2 | (side << 2 as a 16-bit word)^2 |
| Lift tables | 0x15B10, 0x15B30, peak 3000 | 0x15F96, 0x15FB6, peak 5000 (same shape, x 5/3) |
| Thrust ceiling term | y + 0x14B6E9 | y + 0x17AC78 (about 11.8 km) |
| Ground mass reduction | 0x1400 + y | 0x1E00 + y |
| Nose follows sideslip | below forward speed 1000, >> 12 | always, >> 11 |
| Turn from bank (byte b at +$56) | (b + 1 if b < 0) >> 1 | (b x 3) >> 3 |
| Ground roll crash speed (+$92 clear / set) | 0x5B5 / 0x491 | 0x6D9 / 0x5B5 |
| Arrival distance for 0x16CD0 | 0x1900 | 0x3200 |

Design record 5: speed factor 2000, mass (+$04) 25000, fuel 4000, type-table offset -80 (shape 6).
In the port the bomber lifts off at a forward speed of about 1010 (about 275 km/h at 10 Hz) after roughly
900 m with the stick pulled back from 1000, climbs at about 60-80 units per frame and lands on a powered
approach; a power-off glide like the fighter's comes in too fast and sinks too hard.

### Angle-based attitude: matrix from three angles (0x1E604, confirmed)

The jetheli and recon unit keep pitch (+$68), heading (+$6A) and roll (+$6C) as signed angles and rebuild the
matrix at +$54 from them each frame. With s/c from the sine and cosine tables (index = angle & 0x7FE) and
m(a, b) = (a x b) >> 14 kept as a word:

    row 0 (right)   = cr.ch - m(sp, sr.sh),  m(-sr, cp),  m(sp, ch.sr) + sh.cr
    row 1 (down)    = m(sp, sh.cr) + ch.sr,  m(cr, cp),   sr.sh - m(sp, cr.ch)
    row 2 (forward) = m(-cp, sh),            sp,          m(cp, ch)

(the products of two inside are m() too). Positive pitch is nose down, negative roll is right wing down,
heading falls when turning right. Ported exactly (`Aircraft._build_matrix`, shared with the jetheli and recon unit); checked orthonormal to 0.0002.

### Firefly jetheli (state 9, 0x169D8; forces 0x16650)

Design 7: speed factor 1400, mass 3255, fuel 1000, type-table offset -96 (shape 14). Throttle entry
0x14E64, engine step 15. +$4A (rotor animation) += min((|vertical| + |forward| + engine) / 2, 500).

Forces in body axes from the velocity turned into that frame (side, down, forward):

- forward: -(f^2 >> 8) - 1000 when moving forward, (f^2 >> 8) + 1000 backward
- side: against the motion, (s^2 >> 1) + 1000
- vertical: -(d^2) - 30 when sinking, d^2 + 10 when rising (asymmetric)
- rotor lift along the body's up axis = (engine x power) >> 4, power = speed factor, plus
  (h^2 >> 16) with h = y + 0x2000 when lower than 0x2000 (about 62 m: ground effect), or plus
  (y + 0x42F10) >> 6 (floored at 0) above 0x42F10 (about 2.1 km: ceiling)
- mass = +$CE + fuel weight, no ground-effect reduction; gravity 0xC0000 as for the fighter

Then the position is moved. On the ground (y + half height >= 0): y is set to the ground; a crash if the
world z velocity word (+$30, not the forward speed) exceeds 0x80, or on touchdown if the sink rate is over
12 and either over 150 or pitch or roll is 0x71 or more (about 20 degrees). Otherwise pitch and roll move 10
toward zero and every velocity word is cleared, so it cannot move on the ground and no controls are read.

In the air (unless steering to a target via 0x324E/0x16BB4):

- roll = roll + ((-stick x) >> 2), pitch = pitch + ((-stick y) >> 2); each then moves 1 toward zero if
  within 20 units (about 3.5 degrees), else is clamped to ±0x155 (60 degrees). So the stick sets the angle
  and there is no real self-levelling
- rudder: heading -= ((rudder x max(0x4B0 - |forward|, 0x78)) >> 8) >> 3, so the pedal turn is fastest
  in the hover (74 units, 13 degrees per frame at full rudder)
- bank turn: heading += (((roll x (min(|forward|, 500) + 0x20)) >> 8) + 8) >> 4

In the port it lifts off at about 35% power (ground effect) and hovers at about 53%.

### Recon/defence unit (state 10, 0x16762; forces 0x168D8)

Design 8: speed factor 1000, mass 1400, fuel 900, type-table offset -224 (shape 10). Calls 0x5D12 first
(not read). Throttle entry 0x14E6C, step 10. +$4A += min(engine, 0x138).

Forces, with g = 0xA00 on the ground, else 0:

- forward: -((f^2 + g) >> 3) - 8 forward, ((f^2 + g) >> 2) + 3 backward
- side: (s^2 + g) x 4 against the motion; vertical: d^2 x 4 against the motion
- thrust along the nose = (engine x power) >> 6, power = speed factor plus (y + 0x38D17) >> 6 above
  0x38D17 (about 1.77 km), floored at 0
- a constant world-axis force of (+300, 0, +100) every frame (longs at 0x169D0/0x169D4, never written)
- no gravity. Above 0x38D17 the height over it is added to the vertical acceleration (16.16), pushing it down

Controls, v = (|forward| << 3) as a word: stick terms are (stick x v) >> 16, so the stick does nothing at
a standstill; heading += (roll x v) >> 16 (roll uses last frame's value). Centring rate
c = max(0x800 - v, 0) >> 10: 2 at rest, 1 when slow, 0 above a forward speed of 128. Pitch = pitch - stick
term, then moved c toward zero (not past it), clamped to ±0xAA (30 degrees); roll the same with ±0xE3.
On the ground: y set to the ground, crash if the world z velocity exceeds 0x190, or on touchdown with a
sink over 12 and over 100, pitch 0x71 or more or roll 0x55 or more. Only the whole-unit vertical velocity
word is cleared.

In the port its top speed is about 350 (about 97 km/h at 10 Hz); it climbs at about 150 per frame with the
nose 26 degrees up, and with the power off in the air it neither falls nor stops, drifting at about (9, 0, 11).

Assumed in the port: fuel weight equal to the design's fuel figure (the original sums the fuel pods
loaded); the +$D0 and +$92 drag flags are left clear. A crash just puts the aircraft back on the ground.

### Design records (confirmed)

0x25C78, 0x22 bytes each (lookup at 0x1104E). Records 0-8 are the nine vehicles, later ones are weapons
and equipment. +$02 offset of the description text, +$04 offset of a sub-record, +$08 type-table offset
(gives the shape), +$0A vehicle type. Sub-record +$14 is the speed factor copied to +$E0 (0x1C3E8);
+$04, +$0C (fuel), +$0E, +$11, +$12 are read too but not decoded.

| Design | Name | Type | Speed factor | Shape |
|---|---|---|---|---|
| 0 | Vindicator heavy tank | 0 | 80 | 0 |
| 1 | Seeker light tank | 1 | 150 | 1 |
| 2 | Groundhog | 3 | 130 | 12 |
| 3 | Resource transport | 4 | 120 | 8 |
| 4 | Hovajet | 2 | 140 | 2 |
| 5 | Knockout bomber | 5 | 2000 | 6 |
| 6 | Single seat fighter | 6 | 1360 | 17 |
| 7 | Firefly jetheli | 7 | 1400 | 14 |
| 8 | Recon/defence unit | 8 | 1000 | 10 |

### Scenery collisions (confirmed from code, port in `world_map.gd`)

Routine 0x1758C, for the six player vehicles. Only objects in the vehicle's own map cell are tested
(cell = (x >> 19) x 64 + (z >> 19), stored at +$16). For each scenery object and structure there:
skip if the vehicle's altitude is above the object's height (long at shape +$22); pick a height slice,
index = (altitude >> word at shape +$2E) & 0xFFF0; the slice at shape +$30 + index holds four longs,
x min, x max, z min, z max; with r = long at +$16 of the vehicle's shape, it is a hit when
dx + r > x min, dx - r < x max, dz + r > z min and dz - r < z max. Structures with a zero shift word
are skipped; structure classes 0x0A and 0x1A call 0x18820 instead, and the test of that vehicle ends there.

Fuel dumps (classes 0x0A ours and 0x1A theirs; 50 of class 0x1A on the map, kind 76, shape 179: three fuel
drums): 0x18820 fills the main tank (d0 = +$E2 - +$7A, added to +$7A and to the total +$D2; the fuel tanks
are left alone), and the dump goes: health +$16 = -1, +$06 = 0, the class word made negative (st.b on its
high byte) and the type offset +$12 cleared, so it is neither drawn nor tested again. The class counts at
0x113B68 are left alone; then the mission check 0x18976 runs. No message, no log entry. The collision pass
runs for all six of our records, so a vehicle nobody drives takes a dump too. Port: `WorldMap.entered` /
`take`, `Strategy.take_dump`, `Fuel.fill`; a used dump is kept as such in saves.
Ground vehicles respond at 0x17550: the last move is undone and velocity, wanted speed and speed are
zeroed. Surface objects (roads, rivers) are not tested here.

### Frame timing (answered: no limiter in the 3D view)

The main loop at 0xFB8 draws, runs one update pass (0x1542C) and swaps screens through 0x1D7B2. That is the
entry *after* the wait at 0x1D7A4, which loops until the vertical-blank counter 0x1C65E (counted by the
interrupt at 0x21846) reaches d7. So the 3D view never waits and the game ran as fast as the Amiga could draw;
movement is per frame. The management screens do wait: they run the world one pass per call (0x1539E) and swap
through 0x1D80E. The loop at 0x12F4A uses 0x153F0, which repeats the update pass N times per drawn frame,
N = word at 0x136E8 (set to 1 at 0x10658; probably time acceleration, writers not found yet). The counter
0xBF3E, also bumped by the interrupt, is real time and only spaces the low-fuel warnings.

The port runs the logic at 10 frames per second (`godot/scripts/game_clock.gd`, the one clock for every
vehicle) and blends positions for drawing; gravity is the argument for 10 Hz (see the fixed-wing section).
At 10 Hz and 0.76 cm per unit the Seeker tops out near 164 km/h and the Vindicator near 88 km/h, taking 20
and 34 seconds to get there.

### Steer-to-target mode / autopilot (confirmed from code; port in `aircraft.gd`, `rotorcraft.gd`)

The byte at +$1F picks a target. 0 is off. 1-5 are waypoints from the vehicle's route (list at 0x10FDEE +
byte +$82: a count word, then 4-byte entries); 0x32BA turns their map-screen pixels into world positions,
x = ((px - 16) x 8) x 0x5555 and z = ((0xC4 - py) x 8) x 0x5555, less a correction word from +$84 of the
entry x 64 (a 192-pixel map across the 64 cells). 6 and up is another vehicle (record (n - 6) x 0xE6 from
0x10FFCE), followed as it moves; if it is gone (+$0F bit 7 or +$66 negative) a message shows and +$1F is
cleared. For the player's current vehicle (0x1D1E4) the target is also copied to 0x1310C/0x13110 (the map
marker). Setting a target, at 0x1020A or the next-waypoint key at 0x20A9A (wraps to 1), stores the current y in
+$D4 of the vehicle's slot record (0x50EDA + +$84): the height to hold.

All four aircraft call 0x324E each frame in the air (the recon unit also on the ground); while it returns a
target, a steering routine replaces the stick input:

- 0x16CD0 (fighter, bomber, recon unit; d5 = arrival distance 0x1900, 0x3200, 0x7D00) and 0x16BB4 (jetheli,
  fixed 0xC80). Both set the wanted throttle to the maximum if there is fuel. Arrival is max(|dx|, |dz|) <=
  the distance; the first time, +$1F is negated and 0x31E4 shows "waypoint n reached". The steering goes on,
  so it circles the point.
- The offset to the target is turned into the body frame (0x78E0: scaled to fit 16 bits, then the matrix).
  With side s and ahead a: if a >> 5 (jetheli >> 6) is negative, turn toward the side of s; if |s| > a >> 5,
  turn that way; otherwise level the wings with stick x = roll clamped to ±0x20 (jetheli ±0x40). Turning
  is stick x = ±0x14 until the roll reaches ±100 (jetheli ±0x20 until ±0x40).
- Height, 0x16CD0: stick y = ((y - held y) >> 5) + pitch, unclamped. 0x16BB4: wanted pitch =
  ((held y - y) >> 7) + 32 clamped to 0..256, stick y = -((wanted - pitch) >> 1).
- The recon unit multiplies both results by 4.

In the port (`shot_autopilot.gd`, waypoint 6 km behind and to the right): the fighter arrives in 60 s and
circles within 700 m, holding its height within 25 m; the jetheli in 100 s, circling within 450 m and drifting
up about 120 m (full power, pitch only); the recon unit in 270 s, within 300 m and 4 m of its height. With the
float attitude the port had before milestone 45, the bomber slowed into a stall circling the waypoint; with
the game's own attitude arithmetic it holds the circle (shot_autopilot: arrived after 81 s, then 5 minutes
within 1600 m and 60..86 m for a cruise height of 86 m).

### Fuel use (0xBF40; ported, see "Fuel")

Called at the start of every movement routine. If fuel (+$7A) is left: d2 = |engine| + +$C6 + +$B6, +2 when
under control (+$0E bit 7), + (+$11 << 4) when +$0E bit 6 is set, masked with the word at 0x7266, x +$BE >> 8.
That is taken from +$D2 (fuel weight) and from either the fuel pod in use (0x50EE8 + +$84 + +$D6) or +$7A.
Running dry sets +$B4 to -1 and clears +$D2 and +$7A.

Open: fuel use and weight (0xBF40, observed above), the extra stick term at 0x1D1F0 used by state 0, river
and damage. Vehicle-to-vehicle collisions: see "Our vehicles running into each other".

## Weapons and damage (confirmed from code; port in `godot/scripts/combat.gd`)

### The record array and the frame

All moving things are 0xE6-byte records from 0x10FFCE: 0-5 player vehicles, 6-15 computer vehicles (0x110532),
16-35 player projectiles (0x110E2E; split 10/10 between the players in two-player mode, 0x11172A), 36-53 computer
projectiles (0x112026). The state table at 0x1545E (66 entries, `bra.w`) runs each record's routine; a second
table at 0x1556C is indexed by state for "destroyed" handlers (0x19D72), and one at 0x15640 by weapon type for
launches. The update pass 0x1542C runs: input (0xFEAE), all records (0x1CF50: player vehicles, then records
6-53, then the fire buttons), structure triggers (0x18556), player vehicles bumping each other (0x173CE),
direct hits (0x17818), vehicles and projectiles against scenery (0x1758C), projectiles against structures
(0x17A92), 0x17B76. Two players have separate input words (0x1D1EA.. copied from 0x1D1F2.. or 0x1D204..).

States used by weapons: 42 decoy (0x1B42E), 43 rocket (0x13CF2), 44 mini rocket (0x13D4C), 45 bomb (0x13BE0),
46 retarded bomb (0x13B8A), 47 shell (0x13C8A), 48 homing missile (0x1A7DA), 49 dropped fuel tank (0x1B3DC: falls 5 faster a frame up to 1000, loses 1/16 of its sideways speed (asr),
turns over by +$68 += 14; on the ground 0x1833E, the bomb's explosion with blast 0x2800),
51 missile out of time (0x14DE0), 52 laser/flak bolt (0x13CAC), 53 (0x1B222), 54 teleport (0x1B2C2), 55 fuel pod
(0x1B568), 59/60/61 explosions (0x137FE, 0x13818, 0x13832: the shape type offset +$12 steps by 8 from -0x210 to
-0x1D8, -0x250 to -0x228, -0x1B8 to -0x168, then the record is freed). 34 is a falling wreck (0x150EE).
Projectile fields: +$12 shape type offset, +$20 top speed, +$28 speed, +$2C..+$30 velocity words, +$7E target,
+$82 damage, +$92 frames left, +$94 boost/phase byte, +$96 owner (set to -1 once it explodes).

### Weapons and the loadout

Design records 9-23 are weapons and equipment: +$00 name, +$08 type offset (shape of the projectile; copied to
the vehicle's +$74 and then the shot's +$12), +$0A weapon type, +$0C equipment type. Weapon sub-records:
+$04 mass per round, +$06 rounds per pod, +$0C muzzle speed, +$0E life (frames), +$10 damage, +$12 reload.

| Design | Name | Type | Rounds | Speed | Life | Damage | Reload | Launch |
|---|---|---|---|---|---|---|---|---|
| 9 | Laser (magneto/plasma) | 0 | 1 (not used up) | 855 | 100 | 1 | 4 | 0x1AFF6 |
| 10 | Bomb ("Blitz") | 1 | 5 | - | - | 5 | 8 | 0x1B092 |
| 11 | Rocket ("Arrowhead") | 2 | 10 | 1482 | 100 | 3 | 8 | 0x1B5D2 |
| 12 | Missile | 3 | 3 | 1368 | 300 | 3 | 16 | 0x1AEA4 |
| 13 | Retarded bomb ("Slowmo") | 5 | 5 | - | - | 3 | 8 | 0x1B106 |
| 15 | Shells ("Hardhat") | 6 | 22 | 350 (barrel) | - | 2 | 8 | 0x1AF06 |
| 16 | Fuel tank ("Fatman") | 7 | 1 | | | 2 | entry | 0x1B384 |
| 17 | Teleport ("Zipper") | 8 | 1 | | | | | 0x1B254 |
| 18 | Fuel pod ("Oasis") | 9 | 1 | | | | | 0x1B510 |
| 21 | Mini rocket ("Firestick") | 10 | 40 | 1995 | 100 | 2 | 8 | 0x1B5A8 |
| 22 | Mini missile ("Smart-ass") | 11 | 20 | 1710 | 300 | 3 | 6 | none (automatic) |

Fuel tank (0x1B384): no height or attitude check, so ground vehicles can let one go too. The reload is the
entry's +$14, the entry's rounds are cleared, what the tank holds (+$0E) comes off the total +$D2 and it is
emptied, then 0x11DFA picks the next tank. The record falls from the muzzle (0x1AC16) with the vehicle's
velocity and attitude, damage +$82 = 2 (a direct hit on whatever it falls into), state 49. Its explosion's
blast reaches the vehicle that let it go as well, so a tank dropped from a ground vehicle hurts it. Port:
`Combat._launch` (W.FUEL_TANK), `_tank`, `Fuel.jettison`.

The loadout is eight 0x1A-byte slots per vehicle at 0x50EDA + +$84 (filled on the equipment screen, 0x11AEE):
+$00 weapon type, +$02 rounds, +$04 design, +$08 equipment type, +$0A hardpoint bit, +$0E speed, +$10 life,
+$12 damage, +$14 reload, +$16 sub-record offset. +$86 is the selected slot, +$88 a pool descriptor (+$16 count,
+$18 first record). Set-up adds rounds x mass to +$CE (0x1C43C). The word at 0x7266 is -1; it is added to round
counts and ANDed into fuel use and damage, and the cheat at 0x7250 / 0x1F9A0 flips it to 0 (unlimited rounds,
no damage, no fuel use).

Firing (0xFE1C): +$6E counts down each frame; once it is out and the button is down the fire flag is set
(missiles also need a lock, 0x1CE90 / +$94). The fire routine (0x1AAD4) needs rounds > 0, takes a free record
from the pool, subtracts the weapon mass from +$CE and jumps through 0x15640. The launch point is a hardpoint
offset (table 0x1AC56 by vehicle type, entry chosen by the slot's +$18) turned by the vehicle's matrix. Each
launch sets the vehicle's +$6E to the slot's reload.

- Laser: the shot's shape is the vehicle's +$74, set when the entry is armed (0x17126) from the design's
  +$08, except that the laser's 0xFD90 (the gun in the stores) becomes 0xFF98, the beam (shape 30).
  Frames left and damage from the slot; with the slot's hardpoint bit 0 the bolt is aimed by the gun
  elevation +$48 and the heading, otherwise along the vehicle; speed = muzzle speed + vehicle speed.
- Bombs: refused below 1000 units (retarded bomb 500), with the roll more than 0x100 off level or sinking
  faster than 500 (message 0x666A = -4). They start with the vehicle's velocity.
- Rockets: start at the vehicle's speed, +$94 = 20. The mini rocket also starts a 5-frame auto-repeat
  (0x1D202 / 0x1D210), so one press fires six.
- Missile: target = the vehicle's lock (+$94), boost 12 frames.
- Shells: elevation +$48 (keys move it by 8, -280..0), a 350-unit barrel, then 1500 per frame with x and y
  jitter of -8..7 and no vehicle velocity.
- Decoys (0x1AA3A, separate key): +$83 of them (vehicle sub-record byte +$11); 127 frames; from ground
  vehicles they go up at 200, from aircraft they drop at 50.

### Flight

- Bolt (52): straight; on reaching the ground it explodes unless it is shallow (vertical speed under 700) and
  the low two bits of x are zero, in which case it bounces with 5 frames left.
- Rocket (43): +100 per frame, after the 20-frame boost -100 net once at the top speed. Mini rocket (44): +150
  per frame for 20 frames, then toward the top speed by 75.
- Shell (47): +8 per frame downward. Bomb (45): downward speed +50 up to 500, horizontal speed loses 1/256
  (at least 1). Retarded bomb (46): settles at 300 down (-20 or +30 per frame), horizontal loses 1/64.
- Homing missile (48): during the boost (+$94 counting down) +100 per frame and no steering. Then each frame:
  frames left -1 (out of time: state 51, falls with +12 per frame for 50 frames, then explodes); if the target
  record is freed it explodes; the target gets +$0E bit 2 (missile warning). The target offset, led by one
  frame of the target's velocity (0x142DC), is turned into the missile's frame (0x78E0). Heading turn: count
  how many doublings of |side| reach the forward distance, from 9 down (behind = 9), table 0x1A832
  (0, 1, 1, 1, 2, 10, 20, 40, 79, 79); pitch the same with |down| against |forward|. Within 150 units of the
  ground the pitch change is forced to -1. The matrix is rebuilt from pitch and heading (0x1A960). Speed
  moves by 50 toward launch speed + 0x6A4 + the target's speed.
- Decoy (42): looks at two records a frame from 16 to 45; a homing missile within 0x1180 (0x2300 for records
  from 0x112026) on every axis that is not already after it is turned onto it with 20 frames left. Falls toward
  30 per frame, horizontal speed moves by 32 toward 0, freed on the ground.

All projectiles reaching y >= 0 explode with a blast: bolts state 60, radius 0x400 (0x182F8); rockets and
missiles state 59, 0x1000 (0x1830E); bombs and shells state 61, 0x2800 (0x1833E).

### Hits and damage

- Direct hits (0x17818): each live vehicle among records 0-15 against projectiles in the same map cell (+$14,
  the cell bytes x >> 19 and z >> 19) whose point lies inside the vehicle's position +- +$44 on every axis.
  Player vehicles are tested against records 16-45, computer vehicles against 16-35; never their own shots.
  The shot becomes an explosion (0x184E6, alternately state 59 and 60) without a blast. Because the test is a
  point per frame, fast shots often step over a box: a flak bolt (4000 per frame) against a 1300-wide tank, or
  a missile at 1700.
- Blasts (0x18352): vehicles in the cell within the radius on every axis, d = the largest axis distance. From
  player shots (records 16-35) every vehicle among 0-15, from computer shots only the player's. Player
  vehicles: damage (r - d) >> 2, at most 0x7D00. Computer vehicles: d >> 10 (sic: nothing at the centre, most
  at the edge). Then structures in the cell (0x1842E): ((r - d) >> 7, at most 0x7D00) >> 3.
- Player vehicles (0x19A92, direct hits enter with damage << 10): hit = ((damage x +$AC) >> 16) << 6; the shield
  +$C4 takes it; if it goes negative, half the overflow is added to +$78, the shield is emptied and a random
  system is damaged (see "System damage"); +$78 >= 0xCFF destroys the vehicle (0x19D2E). +$AC =
  (0x726C x vehicle sub-record +$12) >> 16.
- Shields (0xC02A, inside the fuel routine every frame): +$C4 = min(+$C4 + +$C6, 0x33FC) - 0x20, at least 0.
  +$C6 is the shield power, changed by 4 per key press up to +$BA = 0x5C (0x20C80); it starts at 0 and also
  costs fuel. So shields only build up while power is put in.
- Computer vehicles: +$78 is hit points; below zero, the "destroyed" handler for their state runs.
- Structures (0x17EE6): a shot's damage comes off +$16; classes 3 and 19 cannot be hurt; below zero +$16 = -1,
  the class word is made negative, the shape changes to the rubble (0x180B2, see "Structure shapes") and a message shows.

### Difficulty (confirmed)

Four words at 0xE74C..0xE752, set together by presets (0xE2C8..0xE3B8): (100, 5, 0, 0), (20, 20, 40, 30),
(65, 50, 60, 70), (90, 90, 100, 90); the executable holds the second. 0xE540 derives: armour factor 0x726C =
w3 x 350 + 1000; fuel factor 0x726A = (w2 >> 4) + 4; turret fire rates 0x13EA8 = w1 >> 4, 0x13EA6 =
((100 - w1) >> 4) + 2; structure trigger steps 0x186AC = ((w0 x 3200) >> 16) + 3 and 0x186AE =
((w0 x 15000) >> 16) + 15.

## Ground defences (confirmed from code; port in `combat.gd`)

Structures become 0x32-byte records at 0x104AA0 (built at 0x2205C from the kind record 0x2274A + kind x 32):
+$00 class (kind +2), +$02/+$06/+$0A position (y from kind +$0A), +$0F spawns (kind byte +9), +$10 owner,
+$11 bit 7 set unless kind +4 is negative, +$12 type offset, +$16/+$18 health (kind +6), +$1A reload (|kind +4|),
+$1C timer, +$1E (kind +0), +$20 the unit it has put up, +$22..+$2E active box (position + kind +$0E, +$12, +$16,
+$1A). Classes 16-31 are enemy-owned; capturing subtracts 16 (0x187B8, 0x1893E).

0x18556 takes two player vehicles a frame; for each structure in the vehicle's own map cell with bit 7 set and
health >= 0, the timer drops by 0x186AC; when it goes negative it is reset to +$1A and, if +$0F is not zero and
the vehicle is inside the box, the class handler runs (table 0x186B4). A second loop does the same for
computer vehicles and structures with bit 7 clear. Handlers: 3 drops resource-transport materials (0x18842),
20/21 are taken over by landing (0x187A2, 0x18794), 29 captures a whole base (0x188B4), 30 puts up a flak turret
(0x1A21E), 31 a missile turret (0x1A19C), 32-39 other spawns (0x19518, 0x19432, 0x1948C, 0x18C58, 0x19A84, 0x19E3E,
0x19D90, 0x19DD8). The map has 24 class-30 and 59 class-31 structures; their box is about +-384000 by
+-268000 units, so in practice the whole map cell.

Turrets (state 39, 0x14B00; set up at 0x1A2F4): a computer record on the structure, shape type offset
0xFCE8, y = -(shape height + 0x100), unlimited rounds (+$88 = -1), hit points never set (0, so the first hit
destroys it), first shot after 30 frames, then every +$70 frames: (+$18 - +$16 + 1) x 8 for classes 14 and 30,
that x 8 for class 15, (that + 0x18) x 8 otherwise (0x1A394): 8 frames for flak, 256 for missiles while the
structure is undamaged. The reload counts down by 0x13EA8 (state 41 uses 0x13EA6). Each frame the turret
keeps its structure's timer at 24 (so no second turret), gives up (record freed) when the target is gone,
cloaked, more than 0x60000 away on any axis or on its own side, marks the target (+$0E bit 1), and turns:
target offset (led for some weapons, 0x14316) in the turret's frame; behind it, heading +-0x100; otherwise
pitch and heading steps from 0x14C5A (0, 1, 2, 5, 10, 20, 40, 79, 151, 256, 512) by how many halvings of the
forward distance |down| or |side| exceeds, pitch kept within -300..0. It fires without an aim check (0x1A45C ->
0x1A438) into records 36-45: flak (weapon 8, 0x1A77A) is a bolt at 4000 per frame from a random point up to 4095
units back along the turret's axis, damage 1, 100 frames; missiles (weapon 7, 0x1AE64) start at the turret's
speed with top speed 0, 800 frames, boost 8, damage 6. Destroyed (0x17A64), the turret becomes a wreck and its
structure is destroyed too.

Computer units in general use +$84 weapon (0-10, table 0x1A4D4), +$88 rounds (switching to the second weapon
+$86/+$8A/+$8C/+$8E when out, 0x1A3C6), +$70 period, +$6E reload, range limits per weapon at 0x1A4AC and aim
limits at 0x1A3F6 (0x1A41C), and a behaviour script at +$A4 (list of routine addresses run by 0x13DCC; e.g.
0x13DE0: attack the target flying a +-19200 square around it, return home over a +-64000 square, repeat).
Their states and the strategic AI are described in "Computer forces" below.

Assumed in the port: each vehicle gets a fixed loadout (no equipment screen yet); missiles lock on the nearest
turret ahead within 0x60000 (the game's targeting is not read); ground vehicles' lasers use the elevation path;
every vehicle fires from its first hardpoint; random numbers come from Godot (the game reads a table at
0x20F29C); the wreck simply falls and bursts.

## Computer forces (confirmed from code; port in `godot/scripts/enemy.gd`)

Computer vehicles are records 6-15; a free one has +$66 negative. Their fields: +$12 shape, +$44 size, +$78 hit
points (9 for aircraft, 5 for hover craft; not set for tanks, patrols and turrets, so 0), +$7E target (a player
vehicle or a structure), +$AC home (a structure, or a rendezvous point kept at +$B0 of the record), +$84/+$88
weapon and rounds, +$70 period, +$74 shot shape, +$86/+$8A/+$8C/+$8E the second weapon taken when the rounds
run out (0x1A3C6; +$86 = -1 none), +$92 lifetime, +$9C/+$9E speed limits, +$9A wanted speed, +$90/+$94/+$C0
timers, +$A4 behaviour script (routine addresses run by 0x13DCC, a negative long jumps back), +$A8 waypoint
list, +$A0 bob pattern. A target "is still there" if it is a vehicle in state < 14 or a structure of class
0-13 (`cmpi.w #$E,(a5)`).

### Directors (0x1CF84 -> 0x18D5C: 0x18F62, 0x18D68, 0x1914C)

Each counts a timer down by 0x186AE = ((w0 x 15000) >> 16) + 15 (19 at the default difficulty) per frame.

- Waves, 0x18D68 (timer 0x18E78): the next unit for the current player vehicle, or, when the wave is used up,
  the next of the six player vehicle records; if that one is missing or cloaked the timer becomes
  (rand & 0x3F8) + 0xFA0. A wave is one unit of a random kind (rand & 0x1C)/4; between units the timer is
  (rand & 0x1F8) + 0x320. The unit appears at a rendezvous point (0x18ED0..0x18F60): 0x1000 along the
  target's forward axis plus scatter (x + (r & 0x3FF) - 0x200, z + (r >> 6) - 0x200), all shifted left by 9
  (aircraft, about 16 km), 8 (hover craft, 8 km) or 6 (tanks, 2 km); not below ground (else y = -0x6400).
  Kinds: 0-2 aircraft (0x19530 bolts, 0x1944A missiles, 0x194A4 bolts, or leading bombs against vehicles in
  states 0-2), set straight to state 21; 3-5 hover craft (0x1A042 missiles, 0x19FAC bolts, 0x19FEE
  rockets) in state 15; 6-7 tanks (0x19E5A shells, 0x19DF4 missiles) in state 16, only against vehicles in
  states below 7 (otherwise kind 0).
- Raids, 0x1914C (timer 0x19404, starts at 0xE10): pick, from the structure list (0x113052, six entries a
  time), a player structure (class 0-15, not 5); 1 or 2 units; kind (rand & 0xC)/4; the unit starts at
  +(sin, cos) x 32 (x 64 for kinds 2-3) of a random angle from it, 0xC800 up (0x3200 for hover craft), and
  its home is the opposite point, so it crosses the structure. Kinds 0-1 are hover craft in state 14
  (0x192CC, 0x19318), 2-3 aircraft in state 23 (0x19364, 0x193B4). Timer 0xB40 after each unit, 0x4B00
  when nothing is found.
- Cruise missiles, 0x18F62 (timer 0x19412, a long): target a class-13 structure (a captured complex), or,
  one time in four (d3 & 3 = 0), one of our bases: the list at 0x10FD90 (0x1E-byte entries, built at 0x22316
  from the class 0 structures in map order; +$10 points at the structure), entry max((d3 >> 4) & 3, 1) - 1;
  1 or 2 missiles from 0x2EE00..0x32DF8 frames apart in timer units; launched 256 x (sin, cos) of a random
  angle away (about 32 km), 0x9600 up, speed 400, damage 16, lifetime 0x94C, state 24.

### Spawns from enemy structures (handler table 0x186B4)

Same trigger as the turrets (0x18556). Class 32: aircraft with bolts climbing from the structure (0x19518,
state 22); 33: with missiles (0x19432); 34: bolts or bombs (0x1948C); 35: a patrol (0x18C58); 36: sets a flag
at 0xB1 (0x19A84, not read); 37-39: tanks with shells, bolts or missiles (0x19E3E, 0x19D90, 0x19DD8). Classes
35 and 37-39 only answer vehicles in states below 7 (0x19E34), and decrement the structure's +$0F; units
that get home add it back. This map has one each of classes 32, 33 and 39.

Unit kits (period, shot shape, rounds, weapon; second weapon) and speeds are in the `KIT` table of
`enemy.gd`; set-up: aircraft 0x19570 (speed d2 + rand & 0x1FF, +$94 = (rand & 0x3C) + 0x28 climb frames,
random heading), hover craft 0x1A096 (shape -0x150, +$9A = 2000), tanks 0x19E96 (shape -0x140, y = -height/2,
+$9A = (rand & 0xFF) + 400, +$92 = (rand & 0x1FF) + 800), patrols 0x18D20 (shape -0x138).

### Unit states

- 22 (0x148B8): climb 100 per frame for +$94 frames, then 21.
- 21, aircraft attacking (0x146B4): to 23 when damaged (+$78 not 9), +$92 < 500, out of rounds, the target is
  gone, or the target is higher than 3000 for bombers. Aim at the led target (0x14316) in the unit's frame.
  Behind: a +$C0 = (rand & 0x3F) + 0x80 frame run-on, then bank 0x100 toward it; pitch wanted -2. Ahead
  (0x14810): bank from 0x14800 (0, 10, 20, 40, 79, 151, 256) by how many halvings of the forward distance
  the side offset exceeds, pitch the same with the down offset (shifted by bank index / 4), pitch kept within
  +-0x80, nose up 0x80 below 3200 units; roll and pitch move an eighth of the way each frame, heading +=
  roll / 8. Speed (0x147AA) follows the target's, at least 0x48C, at most +$9C, by 50. Fire (0x1A41C) when the
  reload (+$6E, minus 0x13EA8 a frame) runs out. Reaching the ground: state 35 (0x15FF8).
- 23, aircraft going home (0x14178): vanish within 7000 of home; +$92 out: falls (0x17A54). Undamaged and
  armed, it looks for a target every 16-48 frames (0x140BA: the first structure listed in its cell if the
  player's and within +-256000, else a player vehicle there) and attacks it (state 21). Speed limit lowered
  by 256 per point of damage.
- 14, hover craft travelling (0x143EC) and 15, attacking (0x145FE): vanish within 0x3200 of home (giving the
  spawn back); search as above for state 15. Movement (0x144A6): speed toward the wanted value by 100,
  pitch = speed / 32 (nose down), bank and turn as aircraft (table 0x14502), climb or sink by an eighth of
  the offset along the body's down axis (at most 800 a frame) but never below 1000 units, move along the
  heading. Wanted speed when attacking: the target's (at most +$9C), less 300 within 0x3200, +$9C beyond
  0xFA00; travelling, half of +$9C. Because the nose is down, a distant target ahead lies "above" in the
  body frame and they climb (up to 800 m or so) before coming down on it.
- 16, tanks (0x1499E): wanted speed 0 within 40000 of the target, else 400 (-60 / +30 a frame); turn by
  0x14ABC (0, 1, 2, 5, 10, 20, 30, 40, 45, 50, 55) until lined up, then fire without an aim check (0x1A408).
  When +$92 drops to 200, or the target is gone, or out of rounds, the script moves on to 17.
- 17, tanks going home (0x148CC): 400 a frame, turning 14 a frame when off by more than an eighth; vanish
  within 2000 of home; +$92 out: wrecked.
- 18-20, patrols (script 0x13DE0: 19, 20, 18 repeating): kinematic, x and z speeds nudged by 8 toward the
  waypoint within +$9E..+$9C, height bobbing by the pattern at 0x14048; 18 patrols (0x13FFC: three points west
  of home) while one of the six player records (state < 14, not cloaked) is inside home's box and attacks the
  first within 15000; the flag 0x13EB8 is cleared at the start of each call (0x13EBA), so with nobody in the
  box the patrol goes and gives its spawn back (the port had it never cleared until milestone 32); 19 flies figure-of-eight runs over the target
  (0x13FC4: over it, +-19200 corners) and fires; 20 goes back to the first patrol point.
- 24, cruise missile (0x1A8F4): level flight toward the target, heading turns as the homing missile, speed
  to 0x6A4; within 0x9C400 it becomes 25 (0x1A7CE), the homing missile without the boost, which also pitches
  down onto the target. It is a vehicle record, so it can be shot down (+$78 is 0).
- Destroyed (0x19D72 by state, table 0x1556C): 14, 15, 18-23 fall (0x17A14 / 0x17A08, state 31), 16-17 wreck
  (0x17A76, state 34), 24-25 burst or tumble at random (0x17A20).

### Unit weapons (+$84, table 0x1A4D4)

Range limit 0x1A4AC (compared with a quarter of the forward distance for aircraft and hover craft) and aim
gate 0x1A3F6 (both aim errors must be within it, weapons 3 and up, gated callers only):

| +$84 | Routine | What | Range | Gate |
|---|---|---|---|---|
| 0 | 0x1A56E | bomb, damage 8, when within 1500 on x and z | 0x7D00 | - |
| 1 | 0x1B17A | dropped missile (state 53, then homing); only when exactly in line on x and z | 0xFA00 | - |
| 2 | 0x1A508 | bomb, damage 10, when the fall point (y / -300 frames ahead) is within 0x1900 | 0x7D00 | - |
| 3 / 9 | 0x1A714 / 0x1A6FA | rocket: 250 frames, damage 4, top speed max(speed + 900, 1000), boost 8 | 0xBB80 | 20 |
| 4 / 8 | 0x1A768 / 0x1A74E | bolt at 4000 + speed from up to 4095 back, damage 1, not counted | 0xFA00 | 20 |
| 5 / 7 | 0x1AE52 / 0x1AE38 | homing missile: 800 frames, boost 8, damage 6 | 0xFA00 | 151 |
| 6 / 10 | 0x1A604 / 0x1A5EA | shell: elevation -(byte 0x1A68A[distance >> 11]) - 7, up to 0x38000, damage 4, barrel 550 | 0x17700 | 20 |

7-10 are the same with the home structure as owner.

In the port (`shot_enemy.gd`): hover craft fire 140-180 shots in a pass and come within 300-400 m; wave
aircraft strafe within 25 m; tanks close to about 200 m; a parked Seeker without shields is destroyed by the
directors in about 16 minutes; raids cross their structure within a few tens of metres. Wave aircraft start
16-18 km ahead and slow to 0x48C against a parked target, so their 2600 frames often run out (state 23 at
+$92 < 500) just as they get within missile range; against a moving player this is shorter.

Assumed in the port: one player vehicle record (slot 0 of six); the structure list is the map order; falling and crashing units (states 31, 32, 35) are drawn as the wreck or
a burst.

## Strategy layer (confirmed from code; `strategy.gd`, `game_text.gd`, `strategy_screen.gd`)

### Items (0x25C78, 24 records of 0x22 bytes, set up at 0x25BEA)

Self-relative words: +$00 name (length-prefixed), +$02 description, +$04 first stage; +$06 flags, +$0A
vehicle design or weapon type, +$16..+$1C launch data (used by combat). Run-time words: +$0E scientists
assigned, +$12 stock in the stores, +$14 research points still needed, +$1E stage being researched (0 = none
left), +$20 stage developed (0 = none).

Items: 0 heavy tank, 1 light tank, 2 MDP, 3 RTV, 4 hovercraft, 5 bomber, 6 fighter, 7 helicopter, 8 airship
(recon unit), 9 laser, 10 bomb, 11 rocket, 12 missile, 13 retarded bomb, 14 night sight, 15 shells, 16 fuel
tank, 17 teleport, 18 fuel pod, 19 cloaker, 20 recycle pod, 21 mini rocket, 22 mini missile, 23 materials.

A stage is 0x0C bytes: +0 research cost (negative: developed from the start, stock = -cost - 1), +2 offset of
its recipe (placed just before it), +4 weight (unsigned), +6 rounds per item, +8 offset of its description,
+$0A offset of the next stage (0 = last). Items have three stages, materials two. A recipe is a word `mult`,
then (resource x 2, kg) pairs up to a negative word. Resources: 0 explodium, 1 petroxonium, 2 electinium,
3 structonium (vehicles use 1-3, weapons need explodium). At the start everything with a negative first cost
is developed and in stock (two heavy tanks, 20 rockets, 60 mini rockets, 50 materials...), and research
waits on the next stage. The tester mode (0xE75E) replaces the costs; not ported.

### Sites (built with the structures at 0x2205C)

- Factories: class 4 (ours) and 20 (enemy), 32 records of 0x20 bytes at 0x113BA8: +0 structure offset,
  +2..+8 head of a mine chain per resource (offsets from 0x113BA8), +$0A..+$10 kg still needed per resource
  for the current item, +$12/+$14, +$16/+$18, +$1A/+$1C a queue of three (item, count) orders, +$1E "ran
  short" flag. Each enemy factory adds 8 to the enemy manufacture rate 0x4462.
- Mines: class 5 and 21, 24 records of 0x1C bytes at 0x113FA8: +0 structure offset, +2..+8 next mine in each
  chain, +$0A..+$16 stock per resource (longs, kg; starting values from 0x513EA, 16 bytes per mine in map
  order), +$1A the factory it supplies (negative = none). The last of our mines is the recycling store
  (0x10FF6). Mines do not produce: their stock only goes down (or up by recycling).
- Our sites get +$11 = $40 (shown on the map, no trigger). Enemy sites are hidden until revealed.
- Counts per class: 0x113B28 at the start, 0x113B68 now (captures move one count, destruction removes one).
- Kind 63 (four candidate launch sites): one, picked at random from the random table 0x20F29C, stays kind
  63 (0x17A02); the others become kind 60 (class 18). The last class 29 complex built before it (the site's
  own complex) becomes the target of mission 21, whose coordinates are set to the site (x, z >> 10).

### Supplying, manufacturing, research (one step per world pass)

- RESOURCE screen (0x1A16): a mine of ours dragged onto a factory of ours (0x1BA6) is first taken off every
  chain (0x1DC4), then put at the head of the factory's chain for each resource it still holds. A drag that
  went further than 32 map pixels (about 42 km) never links; dropping anywhere else unlinks. A click under 8
  frames shows MINE STATUS (0x1C22).
- Manufacture, 0x2B54, one factory per pass in turn (all 32): skip if destroyed; if the first order is empty
  or its count 0, the queue moves up (0x2C4A). With the item developed and nothing needed, the needs are set
  to kg x mult per resource (0x2C68). Then for each resource it pulls up to kg (the recipe amount) from the
  chain: from the head mine while it has enough, else the mine is emptied, taken off the chain and the rest
  comes from the next one; "ran short" is set when the chain ends with something still wanted (and, a quirk,
  also when a mine runs out mid-pull). A further quirk (a5 = a4 at 0x2BFE): when two mines run dry in one
  visit, the second stays on the chain until the next visit. When nothing is needed any more, the item's
  stock goes up by one and the order count down. So an item takes `mult` visits = mult x 32 passes (a heavy
  tank 1280 passes) if the chains hold enough.
- Research, 0x17350, one item per pass in turn (items 0-22): research points -= scientists assigned; at 0 or
  below the stage is developed and research moves to the next stage, or, after the last, the scientists go
  back to the pool (0x11B8E, 10 at the start). Light tank stage 2 (2160 points) with 10 scientists: 216
  visits, about 4970 passes.
- Recycling, 0x10F68: one item from the stores gives back mult x kg x 720 / 100 / 8 (90 %) of each resource
  to the recycling mine, unless that would pass 0x1312D000.
- The order screen (0x1EA0, MANU9c): item and slot (0x2184), counts 0..99 (0x2000 / 0x207A); changing the item
  of the first slot drops what was pulled for the old one (0x21C6). Progress shown is (total - needed) x 100
  / total. Not drawn in the port yet.

### Time

- The vertical-blank interrupt (0x21B24) subtracts 0x21B66 (1 on the management screens, the passes per
  frame in the 3D view) from 0x24516; below zero it reloads 75 (0x21E8E) and flags a game minute (0x1CF4E).
  One game minute is 1.5 s of real time at x1.
- 0x172E6 advances the "Time DD:HH:MM" text at 0xCC83 (copied from "01 12:00" at 0xCC70: day 1, 12:00). Every
  ten minutes 0x3600 sets the daylight step: 11 (night) before 06:00, then one brighter per ten minutes to 0 at
  07:50; from 20:00 one darker per ten minutes to 11 at 21:50. The step indexes 12 palette pointers at 0x3886
  (0x4266 instead in view type 12). 0x36A4 then fills the copper lists for that step: the world's colours
  0-14 from the 16-word palettes of table 0x3886 (0x3946 day, then 0x3986.. 32 bytes apart; colour 15, the
  display green, is left; the list's colours 16-31 repeat 0-15, as in the full palette at 0x3946), the
  cockpit panel's 32 colours from table 0x38E6 (0x3AE6.., 64 bytes apart: 0-11 darken, 12-31, the lights and
  displays, stay), and, in the cockpit view with the night sight on (+$90), its greens from tables 0x38B6
  (16, for the window) and 0x3916 (32). The night sight's list takes over down to line 0x219B6, which moves
  4 lines a frame toward 0x219B8 (200 on, 0 off; 0x21A3A): the greens wipe down the screen.
  Port (`world_viewer.gd` `_palettes`): the 3D view takes its palettes from these tables by
  `Strategy.daylight` and rebuilds what it draws when the step changes (30-80 ms); the panel now has its own
  palette (it used the world's before). The night sight's line (`night_line`) moves as in the game (4 a
  blank, 20 a game frame; 0 again for a new cockpit, 0x12E8A); above it the panel is drawn in table 0x3916's
  colours, and the window through a shader that maps each of the world's 16 colours to the sight's green of
  the same index (the world is drawn flat, so each pixel is one of them).
- The world pass (0x1539E menus, 0x1542C 3D view) runs: the clock if flagged (0x1CF50), 0x56E (map
  animation), 0x178D6, the rocket race 0x4376, 0x1D24C (pick-ups), the directors 0x18D5C, then triggers
  0x18556, ..., research and manufacture 0x17350. The management screens run one pass per vertical blank
  (they swap through 0x1D80E); the port's hub does the same, 50 a second. Under the 3D view the port feeds five
  blanks per 10 Hz frame.

### The rocket race (0x4376, every eighth pass)

Our progress is the launch site's health word (+$16) with a fraction (0x4454; 8 % at the start). Below 25 %
it grows; from 25 % only once mission 21 (capture the launch site) is done; at 100 % with mission 18 done we
win (0x4450 = 1, the end sequence). It grows by twice our manufacture rate (0x4460) a step, paid from the
building materials delivered (0x445C, +0x4000 for each unloaded at a launch pad, class 3 handler 0x18842);
the site's shape follows the health (0x180B2). The enemy's (0x4458) grows by twice theirs (0x4462, 248 at the
start) and wins at 100 % (0x4450 = 2): about 105,000 passes, half an hour on the management screens or
three hours of 10 Hz play if nothing slows them. Captured complexes move 8 from their rate to ours;
missions 18 (+10/-10), 19 (+80) and 20 (+40/-40) do more.

### Missions

- Records: offsets at 0x52072 (32 words) from 0x520B2: x, z (map units >> 10, about 7.8 m), extra (x, z)
  pairs up to a negative word, then four texts: briefing, a coordinates note, objective, notes. Missions 1-11
  and 16-23 are real; 0 and 12-15, 24-31 point at a dummy.
- A structure's mission is (map code + 100) >> 9 (+$10); 0x113B08 counts the targets per mission at load.
  Destroying (0x17FE2), capturing its complex (0x188B4) or picking up (0x176D8) a target counts it off
  (0x18976): "TARGETS REMAINING n", or at 0 "MISSION COMPLETED", bit n of 0x18B16, and the unlock handler
  (jump table 0x189E0).
- Unlock lists (0x18B1A): mission numbers up to 0 (added to the available list 0x18B88 / mask 0x18B12),
  factory indices and mine indices to reveal, each up to a negative byte. New game: 0x18BA8 (mission 16,
  mines 0 and 1). Chain: 16 -> 17 -> 18, 22 -> 1, 2, 19 ... Mission 16's list lacks its last end byte and
  runs on into mission 17's (also revealing mines 18, 22, 3, 4); kept. Mission 22 also frees 15 scientists.
- MISSIONS view (0x4B28, big printer): "Mission n (of m)", briefing, "Coordinates: x,z", the note,
  objective, notes, "Mission status: Incomplete/Completed"; top half of the map = previous, bottom = next.
  Some briefing lines are wider than the box (201 pixels from x = 19) by the width table; not checked
  against the real game.

### Captures (structure class handlers, same trigger as the turrets)

A player vehicle no higher than 0x500 above the ground inside the box: class 21 / 20 (0x18794 / 0x187A2)
become 5 / 4 ("MINE CAPTURED", "FACTORY CAPTURED"; not revealed if hidden, no mission count). Class 29
(0x188B4) takes the whole map cell: every class 16-31 structure there loses 16 (the complex becomes class 13,
the cruise missiles' target), triggers cleared except launch pads and factories, a factory sets bit 28 of the
completed missions (a quirk), our rate +8 and theirs -8, "COMPLEX CAPTURED", and the complex's mission is
counted off. The complex's shape changes too (+$1E, 0x180B2, see "Structure shapes"). Destroying our mine unlinks it;
destroying our factory empties its chains (0x17F04..0x17F82).

### Text printers

- Small, 0x4E76 (loop 0x4E6C): 4x6 cells, font 0x2808A (6 bytes per character from the space, glyph in the
  high nibble), lines 6 apart, tabs code x 4. One call stops after a new line, so callers print line by line.
- Big, 0x53F0 (loop 0x53E6): proportional, widths 0x5706, 9-row glyphs 0x5766, advance width + 1, lines 11
  apart, tabs code x 8.
- Codes: 0x0C new line, 0x0D n name n (table 0x27953), 0x0F/0x10 caller's strings (0x5AC6/0x5ACA), 0x11 line
  up, 0x12 f b colour with a shadow (b drawn one pixel up-left first), 0x13 x y position x + 200, 0x14 n
  column, 0x15-0x1A names and characters from the caller's a2 stream, 0x1B d p w number (d digits, leading
  zeros as p, none if p = 0), 0x1C x y position, 0x1D signed number, 0x1E c colour, 0x1F nothing.
- Colour bytes with high nibble F draw only the glyphs; others fill the run's background with the high
  nibble. Text writes bitplanes 0-3 only (0x5D10 = 3), so on the map (colours 16-31) it comes out as 16 + c.
  The same holds for the map markers (0x2A02) and lines (0x2872, per-plane 16-pixel patterns from 0x2864).

### The hub (RESRC12, 0x1492)

Mode 0x1A72: -1 map, 0 RESOURCE, 1 MISSIONS. Buttons (tables 0x15BC / 0x16BA / 0x175E, handlers after
them): RESOURCE (224,116)-(284,128), MISSIONS (224,138)-(284,150), R&D (224,160)-(284,171) -> 0x10BF4, OPS
(224,182)-(284,194) -> 0xC0E2, the TACT panel (217,0)-(319,104) back to the map, NAV arrows and six vehicle
slot buttons (0x481C..0x4830, slot waypoints at 0x10FDEE, 0x16 bytes each). Sites (0x26D6): factories with
the marker at chip 0x2036D8, mines 0x2036CC, at (x >> 16) x 3/8 + 16, (0x1FF - (z >> 16)) x 3/8 + 3; colour
14 ours (1 blinking when short), 0 enemy, 12 destroyed; a mine that supplies a factory is joined to it with
line pattern 0xF064; the drag line is 0xF054, or 0xF045 once too long. MISSIONS fills (16,4)-(207,195) with
colour 1. MINE STATUS: boxes (32,32)-(143,93) colour 1 and (33,33)-(142,92) colour 0, texts at 0x1D2C
(stocks as five digits and four digits "KG" lines, or NOT AVAILABLE).

Port choices: the clock, rates and rocket percentages are shown in an extra info line (the game shows the
clock on the OPS screen, 0xC77E); the frame animation when the MINE STATUS box opens (0x2568) is not drawn.

### Manufacture screen (MANU9c, 0x1EA0; palette 0x25A8A)

Opened by clicking any revealed factory still standing (0x1E82, even an enemy one). Buttons (0x1F62 /
0x1FCC): EXIT (261,172)-(307,193) back to the hub; item < > (225,91) / (268,91) over the 24 items (0x11B8A,
shared with R&D); the three order rows (8,118/127/136) put the item into that slot with count 1 (0x2184);
- and + beside each (95.. / 110..) change the count 0..99, + only with an item (0x207A / 0x2000); the
picture window (217,1)-(313,79) recycles the item (0x10F2A). Held buttons repeat (0x135A: first after 10
frames, 12 for recycling, then one frame shorter each time down to 2).
Drawn (0x21E4): progress "nnn %" at (140,8); the rows (0x246E) at y 120, 129, 138: count at x 108, stores
after a tab, name at x 16, or blanks and dashes; the chain totals of the four resources at (112, 20/41/62/83)
as five and four digits "KG", colour 15 on 0, blinking to 5 when the item needs a resource whose chain is
empty; "STORES nnn" at (204,178); the item name at (8,178) with " (STAGE n)" (developed stage) or " (NOT
DEVELOPED)"; the description at (8,186) (offset +$02 from the item record). The 3D window (view descriptor
0x2494E: x 219-311, y 3-78, centre 265,40, fy 37): the item's shape (type offset +$08 into the table at
0x113644) at four times its radius (+$16), pitch 0xC8, turned 16 per frame (0x1D5BE). It is drawn by
0x1D5FA (as are the hangar's vehicle box and floor), which builds the view with 0x1EFBE = 2 (0x1EECE): the
view matrix's z row is asr'd by 2, so every depth is a quarter and the shape is four times the size, the
same as four times the window's focal length (port: `DEPTH_ZOOM`). The target view (0x63D2) does the same
with 3. The view is built from the matrix of the three angles (0x1E604, then 0x1EECE with heading 0) and the
position turned back by it (0x1F026), so the shape stands at the position in the window turned by that
matrix: a point v of the shape is at M v (port: `ModelView.show_shape_game`). With the box's angles (0x200,
0x200, 0) the nose points right, at hardpoint 0 (the port drew it the other way until milestone 49).

### R&D screen (R&D6, 0x10BF4; palette 0x25B4A)

Items 0-22 (0x11B8A clamped). Buttons (0x1C554 / 0x10D3A): < > (16,82) / (48,82); the upper small button
(255,41) takes a scientist off the item (0x10E98), the lower (255,57) adds one from the pool (0x10E12: only
while it is in development, at most 30 on one item); TACT (240,125) back; RECYCLE (89,0)-(103,51).
Drawn: "DEVICE nn" (index + 1) and the name centred at (16,64) (a tab of (16 - length) / 2 patched into the
text at 0x1133F); "DEVELOPED" (all stages done) or "DEVELOPING" (scientists on it) at (28,56); "% DEV" (cost
- points left) x 100 / cost of the stage in development, "TOTAL" (stock) and "WEIGHT" (developed stage +4) at
(16,115); the three stages' descriptions (stage +8) at y 136, 157, 178, the developed one's heading in colour
1, the others 12 (0x11368..). Scientists (0x11212): figures from 0x203764 (five 16x11 five-plane frames of
0x6E bytes, drawn through 0x1DEF8), the free ones five to a row from (272,24), the item's as one figure per
five at x 216 and one per one at x 240, rows 12 apart. 3D window: descriptor 0x24932 (x 16-79, y 8-69, centre
47,38, fy 30).

### Hangar (equipment screen 0x114B0; picture in chip data at 0x20FDBC, palette 0x25B8A)

Reached from OPS (EQUIP); in the port, for now, from the hub's OPS button. Buttons (0x1C586 / 0x116AE): the
stores box (11,123)-(94,180), the vehicle box (218,123)-(306,194), < > (123,149) / (155,149) through the stores
list, three lifts (137,25) / (185,25) / (233,25), OPS (153,134) back, six slot buttons (108 + 16k, 167)
-(121 + 16k, 180) (0x1203E: not the slot already shown). On entry the last slot stays, else the first empty
one (0x114CE).

- Slots are the player vehicle records 0-5 (0x10FFCE + 0xE6 k): +$66 the state (negative = empty), +$10 the
  item (design), +$00 negative until launched, +$CE weight (the vehicle stage's weight +4, set at 0x1C39E, plus
  the load), +$84 offset of its load: eight 0x1A-byte entries at 0x50EDA + 0xD8 k (+0 weapon type = item +$0A,
  +2 count, +4 item, +8 item +$0C, +$0A the hardpoint's mask, +$0E..+$14 stage words +$0C..+$12, a fuel
  capacity from +$E2 / +$E4 for type 7, +$16 stage offset). Records reset at 0x11C32.
- Stores list (0x12132): for an empty slot the vehicles (0x12160: items 0-8), else the design's list from
  0x1213A (heavy tank: shells, laser, rocket, night sight, cloaker, fuel tank, recycle pod; light tank:
  shells, laser, mini rocket, night sight, fuel tank; ...). The stores box (0x11ED6) shows the item under a
  loaded hardpoint the mouse is over (0x116EC), else the list's: stock (11,176), name (11,123), the developed
  stage's weight (64,176) or "----- KG", its shape in descriptor 0x2496A (x 11-94, y 123-180, fy 28).
- Hardpoints: the muzzle table 0x1AC56 (x, y, z, mask, up to x >= 1000). On screen (0x1B7DA) a plan from
  above: box at ((z x k) >> 16) + 256, ((x x k) >> 16) + 150, 16x16, k per design from 0x1B7C8. Icons
  (0x1B92A, 16x16 four planes, 128 bytes, from chip 0x206E42): the loaded item's, 24 when empty, +30 when the
  hardpoint takes the stores item (mask & item flags +$06). The vehicle box also shows the vehicle's shape
  (descriptor 0x24986: x 218-306, y 131-186, fy 27; distance byte 0x1B920 x 128; angles 0x200, 0x200, 0), the
  weight at (277,190) and the name at (218,123).
- Dragging (the pointer becomes the item, 0x2451C): from the stores one pack, min(stage +6, stock), leaves the
  stores at once (0x119C0; only for an empty slot or a vehicle not launched, developed items only); dropped
  on the vehicle box it goes to the nearest empty hardpoint whose mask takes it (0x11A50), or, for an empty
  slot, the vehicle goes in (0x11BB0, set-up by kind through 0x15614); anywhere else it goes back. A loaded
  hardpoint (0x118D0) or the vehicle (0x1181E, with all its load) goes back to the stores only when dropped
  on the stores box.
- The vehicle on the hangar floor (0x11FBA): full-screen descriptor 0x249A2, at (0x220, -height/2 - 0x100,
  0x2800), angles 0x60, 0x580, 0x0C, until it has gone up.
- Lifts: the map's class -1 objects are the lifts (0x223A4, list 0x10FEF6, 0x18 bytes: +0 state, +1 busy,
  +2 / +$0A position, +$10 the vehicle), three per base in map order. Lift button b is base b; the lift is
  entry LIFT_KIND[state] + 3b (0x1E836: tanks 1, other ground vehicles and the bomber 0, the fighter,
  jetheli and recon unit 2). It must stand and be idle, with no vehicle of ours within 3000 units (0x11D22).
  Launch (0x107FE): the slot's waypoint start is the base (0x107CE), the vehicle takes the lift's heading
  (0x11DBE), stands 0x7D0 below the lift and rises with it (0x1D24C, +100 a pass), "PILOTED"; then the 3D
  view (0x12DF4). A vehicle already up is simply taken over (0x11DD0).

- Slot buttons (0x1B71C, every frame the hangar redraws; not on the start menu, 0xCCE2): the six rectangles
  of 0x1C5C6 (8 bytes each: x0, y0, x1, y1; (108 + 16k, 167)) each get an icon from the hangar bank 0x206E42:
  25 ("NA") for an empty slot (+$66 negative); for a launched vehicle (+$00 not negative) in state 14 or more,
  26, or 27 for state 0x1E (a teleport under way); else the vehicle's item icon (+$10). The slot on show
  (0x11B86) takes the lit icon (+30), and the partner's slot (0x11B88 = 0xFCFC; two players) gets the overlay 0x207C42
  (icon 28) on top.
- The vehicle box is drawn as outlines: 0x1B8E0 sets 0x87A0 = 0x20 for the draw, and the face dispatch
  (0x8796: (mode word & 0x1C) + 0x87A0 into the branch table 0x87A4) then sends every face mode to 0x87E0,
  which clears the face to the background (0x88BE; colour 16 in the box) and draws its edges with the line
  routine 0x8018 (all planes: colour 31, which is green 0x0D0 in the hangar palette). Faces go in the order
  of the draw list picked by the shape's octant in its own axes (0x1F652), and each shows the word of the side
  facing the eye (0x8782; nothing when that word is 0), so nearer faces hide the lines of farther ones: a
  green hidden-line plan. The same switch is toggled by raw key 0x19 at 0x10B64 and by 0x21032 (the 3D
  view); the port has not got those toggles.

The models in the screens' windows (the hangar floor, the item windows of the hangar, manufacture and R&D)
are drawn with plane 4 set, so a face's colour 0-15 shows as the screen's colour 16-31 (the hangar: 17 white,
18 the grey, 23 the brown, 25 and 28 the blues), with the fill patterns as in the 3D view. Port:
`StrategyScreen.model_palette`, and the patterns switched on when the screens start (they had been only
once the 3D view had run); until milestone 61 the models took the picture's colours 0-15, the floor's browns.

Port: the slot buttons and the box's outline plan are drawn into the screen as the game draws them
(`StrategyScreen._slot_buttons`, `_wire_shape`); the drag pointer is the hardpoint icon; the vehicle rides up on the lift (see "Lifts") with its fuel tanks filled (see "Fuel"); in the 3D view
the vehicle carries its real load, and going back (Tab) keeps its position and remaining rounds in the slot.
The hangar-floor shape and the vehicle box's plan match the user's Amiga screenshots (milestones 47, 49, 51).

### OPS screen (0xC0E2; picture in chip data at 0x21AC24, palette 0x25ACA)

The game starts here (CONFIG as the start menu, 0xCCE2 set until 1 PLAYER) and returns here after
SURRENDER. The menu bar (small printer at 56,19; the current page in colour 0x91): TACT (69-86) -> the hub,
EQUIP (93-117) -> the hangar, CONFIG (125-154), STATS (161-186), MAP (193-210), MESSAGES (216-255), all on
y 19-24. Each page has its own click list (MAP 0xC4F4, STATS 0xC6A2, MESSAGES 0xC6D4, CONFIG 0xC620 in a game
and 0xC54E as the start menu; entries with x >= 1000 are off) over one handler list (0xC47A). Page word
0xD3F0: 0 MAP, 1 STATS, 2 CONFIG, -1 MESSAGES. Every page but CONFIG first clears (48,18)-(271,108) in
planes 0-3 (0x1BBA0), so the CONFIG labels are in the picture.

- CONFIG (0xCA68): bars of the difficulty words 0xE74C..0xE752 (launch, fire, charge rates, damage level)
  at the slider rects 0xC5EE ((165, 27 + 11k), 100 wide, 6 high: filled colour 2, a one-pixel marker 1,
  the rest 0; shown values ease an eighth a frame, 0xE73C). Presets (0xE2B2..): TRAINING 100,5,0,0 (floor
  10, testers' mode 0xE75E on), EASY 20,20,40,30 (30), DIFFICULT 65,50,60,70 (60), HARD 90,90,100,90 (90).
  A slider click (0xE3D2) sets the value to the click's x within the bar (up to 100), but lowering it never
  goes below the preset's floor 0xE754. Frames round 1 PLAYER / 2 PLAYERS (0x135E). The controller
  icon (64,74)-(95,90), drawn after the sliders (0xE5A6 -> 0xE65E): the picture of the control mode 0x209AC
  (0 mouse, 1 analogue joystick, 2 keyboard, 3 joystick), 32 x 16 in four planes, 0x100 bytes a mode from
  chip 0x21F5D4 (each plane 16 rows of 4 bytes, one after the other), blitted over planes 0-3 at screen
  offset 0xB98; a click on it (entry 14 of both CONFIG lists, 0xE760) steps the mode (0x20934, as the C
  key does), and C does the same on the management screens (0x20774). The save disk
  (119,74) opens the save / load panel; SURRENDER (198,98) asks "End current Game ?" (requester 0x2401A,
  code 4: box (86,72) colour 2, text centred on 160 with code 0x0E, YES (121,111) / NO (164,111)), then
  0xE1DE ends the game. 1 PLAYER (0xF9C2) starts the game and shows MAP; 2 PLAYERS starts the serial link
  (0xFA36). In a game the presets, sliders and player buttons are off.
- STATS (0xC73E): "Time DD HH:MM" (0xCC78, big printer, 132,96); four bars at (139, 29 + 6k), 3 high, on
  dark rows (colour 15): the enemy's rocket (blinking from 75 %), the enemy's manufacture rate / 4, our
  rocket (the launch site's health; blinking from 20 % while mission 21 is open, or from 90 % while 18 is),
  our rate / 4; then CAP. / NME. / DEAD. for HQs (classes 13 / 29), mines (5 / 21) and factories (4 / 20)
  from the class counts (start 0x113B28, now 0x113B68), and the two rocket percentages (0xC960).
- MESSAGES (0xCCE4): header 0xCD4C at (56,26), then up to twelve log entries ending at the scroll
  position 0xD31C; < > scroll, the middle button goes back to the newest. The log (0xD32E): a ring of 0x0C-byte
  entries at 0xD0C4..0xD31C, each the offset of a message text and its argument bytes, recorded from the
  message's template when it happens (0xFE day digits, 0xFF "HH:MM", 0x17 the vehicle's state, 0xFD its slot
  digit, 0x16 a unit's class, anything else a structure's class); the text prints them with codes 0x15-0x1A.
  Messages from 0xCD52: DAY, PILOTED, HIT AND DAMAGED, ..., (n) DESTROYED (0xCF52), <structure> DESTROYED
  (0xCF7B), NME INSTALATION LIBERATED (0xCFE4), MISSION COMPLETED (0xD003), MINE / FACTORY CAPTURED (0xD03F /
  0xD052), TARGET REACHED, AUTO PILOT DISENGAGED / LOST.
- MAP (0xD508 -> 0xDDE2): a 3D view of the map square, worked out every frame:
  - Camera: the camera (0xD4CC..0xD4D4) and the point it looks at (0xD4D8..0xD4E0) each move an eighth of
    the way a frame (0xDDB4: at least 1, clamped to -0x1400000..0x3400000) toward the map's middle
    (0x1000000, 0, 0x1000000) and (0x1000000, 0x420000, -0xB00000), or, following a slot (the six buttons
    bottom right, 0xCC8C.., 0xCCDC / record 0xCCDE), toward the record's (x, y, z) and 0x100000 south of it;
    a record whose +$66 is negative ends the following (0xD594). The pitch 0xD4F6 moves 10 a frame toward 0xC0
    (0xDD98). SPIN (0xD4A0) turns the heading 0xD4C6 by 0xD4CA a frame; < > change the turn or its speed.
  - Transform: 0x1E604 / 0x1EECE build the matrix 0xEDCE from (pitch, heading, 0) with rows 0 and 2 times
    the descriptor's x scale (0x249BE +20 = 6658 / 16384); the offset 0xD4E4 = (look - camera) >> 11, x and
    z also scaled. A point: matrix . ((p - look) >> 11) + offset (0x8364 / 0x7840), projected with
    descriptor 0x249BE (centre 159,63, window x 34-285 y 12-114, fx 125, fy 51); a point is kept when
    |x| < z and |y| < z.
  - Relief, when 0xDA06 is not 0 (the view button (273,19) cycles 0, 1, 2 at 0xCB16; 1 at the start): the
    shape of type 0x1F0 (record 0x113834; 41 points and 10 flat faces spanning +-0x1000000), drawn by 0x8330
    about the map's middle at y 0 (look x and z are moved by 0x1000000 for it). 0x1F55E's size check gets
    (0, camera y, 0).
  - Grid, when 0xDA06 is not 1: 17 lines each way over (0,0)-(0x2000000,0x2000000) at y 0 (0xDD2C), word
    0xA802.
  - In a game (0xCCE2 clear; it is 0xFFFF from loading until 1 PLAYER, 0xF9C2 -> 0x1F904, clears it): a
    line figure: 32 points (x, z) easing like the camera from 0xDB6A (0 at
    load) to 0xDA5A, and four fixed points of an arrow (0xDB5A) turned by the matrix and set at (0x320,
    0x2BC, 0x3E8) in view space; edges at 0xDC6A (point * 6, point * 6, word offset into 0xDA1A, ending at a
    negative word).
  - Sites (0xDE0E): the revealed factories and mines as the map markers: destroyed 2, enemy 4, ours 15, a
    factory short of materials 1 while 0x4453 bit 2 blinks.
  - Smoke: the 80 puffs at 0x10F750 as dots (word 0xDA3E).
  - Records 0-53 (0xDF38): table 0xE0D2 holds two bytes per state. A negative first byte (shots, states
    42-53, 62-63) draws a dot (0xDA56, 0xF803). Otherwise the record gets a line from the ground (x, 0, z) up
    to it (0xDA4E, 0xE803) and a 5-row symbol on top (0x205E7E + byte 0, colour byte 1, 0x1E238; only for x
    up to 0x110 and y 16-0x6C). Symbols by state: 0-6 (40, 1), 7-13 (10, 1), 14-15 (10, 14), 16-17 (40, 14),
    18-25 (10, 14), 30 / 54 / 56 (90, 1), 38-39 (80, 14), 40-41 (80, 1), 55 / 57 (70, 1), wrecks and
    explosions symbol 0.
  - Line words (0x7FA6 -> 0x8018): the low nibble picks the planes drawn, bits 10-13 the value each gets, so
    a line keeps the picture's other planes.

Port: the MAP page draws into the OPS picture as above (strategy_screen.gd `OpsMap`): Bresenham lines with a
near cut at z 4 and a window clip, and scanline-filled relief faces (in place of the blitter area fill), each
face's colour the first of its fill word's pair. Milestone 61: the smoke dots from the shared 80 puffs
(0xDEAE: a live puff, its colour word not 0, turned like the records, one pixel with the word at 0xDA3E,
0xC803: planes 0 and 1 written, 0 and 1; so over a colour that already has them it shows nothing), and
0x1F55E's size check on the relief (0xD694: (0, the camera's y from 0xD4D0, 0) each against the relief
object's +$28, the draw limit F8 sets as for any map object, (shape +$1E x the level's range) >> 3). With
the relief's +$1E of 474,531,320 that limit is over two thousand million at every level, far above any
height the map camera reaches, so in practice the relief is always drawn. Milestone 62: the lines and the fill are
only drawn on the map's own interior (colour 16 and up, plane 4 set); the game fills every pixel in its
window, frame edges included, which showed as pale wedges past the sides when the relief turned near
the edges. Port addition: dragging with the left button across the map window turns it (4 heading units
a pixel; the press still reaches the buttons under it, and the SPIN turning waits while dragging). The two-player serial link: see below. Until milestone 40
the port drew the line figure before a game instead of in one (0xCCE2 read the wrong way round).

### Vehicle routes and the TACT / NAV panel (hub default view; `strategy_screen.gd`, `ground_vehicle.gd`)

- Routes: 0x10FDEE + 0x16 x slot: a count word, then up to five points (x, y map pixels), point 0 the
  slot's base; each point has a pair of correction words 0x84 bytes on (+$84 x, +$86 y). World position
  (0x32BA): x = ((px - 16) x 8) x 0x5555 - (fx x 64), z = ((0xC4 - py) x 8) x 0x5555 - (fy x 64). A new game
  puts every slot's point 0 at (26,183) (0x1FA88); a launch moves it to the base's pixel (0x107CE: (27,182),
  (41,104), (96,183)).
- Panel (list 0x15BC): six slot buttons (265..316, 67..100; 0x4832) pick the route shown (0x487C) and
  clear the waypoint selection (0x487E); the button at (296,52) steps the selection 1..count (0x1994,
  repeating); the four arrows (0x18C8 up, 0x18CC left, 0x18D0 right, 0x18D4 down) move the selected
  waypoint through its correction words, by a speed that grows +5 a frame to 600 (0x1992), one pixel per
  0xAAA, within x 17..206, y 5..194. The selected waypoint's world x and z >> 10 show in the panel's two
  boxes (0x47D0, text 0x17FC: five digits at (292,23) and (292,35); blanks 0x180F without a selection).
- Map clicks on the selected slot's points (within 4 pixels, 0x488A): a click under 10 frames puts the
  point back and inserts a copy after it (no more than four waypoints), which follows the mouse until the
  next click (0x4540); a drag moves the point (x 19..204, y 7..192, corrections cleared; point 0 stays),
  shows its position by the mouse (0x475E, text 0x480A: (px - 16) x 0x1B4E >> 12 and (0xC4 - py) x 0x1B4E
  >> 12), and on release snaps to a revealed site whose marker is within 8 pixels (0x4594: the corrections
  then put it exactly on the site) and is removed if it lies within 3 pixels of the point before or after
  it (0x4672).
- Drawn (0x48EA): every slot's route, the other slots' first (markers 0x2036E4 at (x-2, y-2) in colour 5,
  lines 0xC003), the selected slot's last (colour 1, its selected point blinking in 0, numbers 1-5 beside the
  points (0x4A96: x + 4, or - 8 past x 0x68), lines 0xC403); the line routine 0x8018 writes the planes in the
  word's low bits, each set or cleared by the bit ten places up. Then our vehicles that are up (0x4964): a
  five-row icon from chip 0x205E7E (offset per state at 0xE0D2: 40 ground, 10 aircraft) at ((x >> 16) - 6) x
  3/8 + 16, (0x1F9 - (z >> 16)) x 3/8 + 3, colour 1 (blinking 0 for the selected slot).
- Autopilot target +$1F: n = 1..count+1 is route point n - 1 (0x32BA); the key at 0x20A6C steps it, wrapping
  to 1 (an unsigned compare, so a reached target also goes back to 1).
- Ground vehicles (0x1387E, 0x13900, 0x13976, 0x139F8: while 0x324E gives a target, throttle 0x400 and the
  turn from 0x2C88 in place of the stick; tracked heading -= turn, wheeled the turn as the stick, hover
  +$76 = -turn x 4). 0x2C88: the nearest object in the vehicle's cell (largest of |dx|, |dz| less its radius),
  structures (by their world positions) then scenery (cell-local). With one, the octant of the target
  (0x2D8E from: west +1, south +2, mostly z +4, mostly x +8) is kept in the slot's +$D3 while avoiding (+$D2
  = 0), changing only when the new one is the old + 7; our position relative to the object in quarters of
  its radius (at least 0xC80) indexes a 16x16 table (0x2FE4 for even octants, 0x30E4 for odd, mirrored and
  swapped by octant pair, + 0x200 per pair): the entry x 8 gives a heading, and the turn is the difference
  >> 6 (at least 1). Off the table (0xFF) or with nothing near: +$D2 = -1 and straight at the target
  (0x2F60): reached at max(|dx|, |dz|) <= 0x1900 (first time: +$1F negated, 0x31E4 "TARGET REACHED", log
  0xD068), turn from 0x2FB2 (10, 10, 10, 6, 4, 2, 1, 0...) by how many doublings of the side offset reach the
  forward one, toward the target's side.

Port: the route coordinate text and markers as above; Alt+A in the 3D view steps the target, Shift+A
switches the autopilot off (see "Cockpit keys"); a waypoint dropped on a site puts the target in
the site's own area, which a ground vehicle then circles without reaching.

### Vehicles nobody is driving (`Strategy.slot_pass`)

The player-record loop 0x1CF88..0x1D046 is part of 0x1CF50, which every world pass calls, on the management
screens (0x1539E, one pass per vertical blank) and in the 3D view (0x1542C). It runs all six records at
0x10FFCE (skipping one whose +$8D is set) through the state table 0x1545A, driven or not. Only the record
being driven (index 0x11B84) gets the joystick: 0x1CFBA copies the reader's values to 0x1D1EA (stick x),
0x1D1EC (stick y), 0x1D1EE and 0x1D1F0 (throttle keys); for every other record 0x1D01A clears them. So a
vehicle left without a target keeps its throttle and heading and rolls on in a straight line; with one
(+$1F, set by the 3D view's key handler 0x20A6C, cleared at launch 0x10854) its routine steers itself, e.g.
0x1387E for the tracked vehicles: 0x324E, then 0x2C88 with throttle input 0x400, else the stick. The
remote-link code (0x1020A, byte from the serial buffer 0xFBAC) can also set another record's +$1F; nothing
on the management screens does.

0x324E is called every pass, so the target follows the route as it is now (moving a waypoint on the NAV
panel turns the vehicle): |+$1F| 1..5 is route point n-1 (0x32BA; past the route's end = lost), 6..11
follows player record n-6 (lost if its +$0F or +$66 is negative). Lost: "(n) AUTO PILOT LOST" (0xD0A7) and
+$1F = 0 (0x3296). Arrival is the same for every record (0x2F96 / 0x16C08 / 0x16D20 -> 0x31E4, "(n) TARGET
REACHED" 0xD068); nothing moves a record on to the next point by itself, so a vehicle sent to a waypoint
circles it until it is given another. Disengaging logs 0xD084.

Port: each deployed slot keeps its running vehicle object (`VehicleSlot.sim`), which is also the one the 3D
view drives when the slot is taken over, so speed and target carry over; `slot_pass` runs the others after
every world pass on the hub and after every game frame in the 3D view (also in the free camera), and copies
position, heading, target, throttle and speed back into the slot for the map and the save. The hub runs 50
passes a second against the 3D view's 10, so vehicles cover ground five times as fast there, as in the game
(its 3D view ran as fast as the Amiga could draw). Combat reaches them too (see "Combat away from the driven
vehicle"). Not yet: an aircraft left in the air
is simulated with zero input (crashes reset it as for the driven one). Saves keep target, throttle and speed
of ground vehicles; an aircraft comes back on the ground.

### Structure shapes (0x180B2): damage, rubble, repair, capture

A structure's shape follows its health: 0x180B2 takes the word at 0x180E0 + +$1E + (+$16 >> 2) x 2 as its
type offset (+$12) and sets +$06 = -(that shape's height / 2). +$1E is the kind record's word +0, the
structure's row: the word before the row's start is for health -1 (every row has the rubble, 0xFBE0, there),
then one shape per 4 points of health. At load every structure already has the shape its full health gives
(all 511 match). Rows with stages: the complexes (class 29; kinds 46 / 47) take their damaged shape below
20, kinds 37 / 38 below 12 and 20, and the launch site (kind 63, row 0x190) shows the rocket at 0xD8 below
28 %, 0xE0 below 60 %, 0xE8 below 100 % and 0xF0 at 100 % (0x43EC sets its health from our progress).

It is called when a structure is hit and stands (0x1800E; a base (class 0) also gets its lifts set,
0x1803E, and below 8 health a base or a complex (class 13) shows "BASE / COMPLEX BADLY DAMAGED" (0x4D4B,
0x4D82) for 20 frames), when it is destroyed (0x17FCE: health -1, the rubble), when it is repaired
(0x17994), when a complex (class 29) is captured (0x188C0: +$1E += ((+$18 >> 2) + 2) x 2, the next row,
its captured shapes; the sites of classes 20 / 21 only change their class word and keep their shape) and
when our rocket grows. The collision tests read +$12, so rubble collides as rubble.

A base's lifts (0x1803E; bases are the pointers 0x10FDA0 / 0x10FDBE / 0x10FDDC, the class 0 structures in
map order): 4 bytes a base at 0x22468, for health >= 24, >= 16, >= 8 and below 8; bit n set = lift n is
broken (its record's +$00, +$18, +$30 at 0x10FEF6 + base x 0x48). The bytes are made at map set-up
(0x223EE): a random first lift (rand x 3 >> 16) and step (1 or 2), so the lifts go one by one in that order:
0, {a}, {a, b}, {a, b, c}. Repair brings them back. Destroying a base does not call it.

Repair (0x178D6, from every world pass at 0x1CF76, working on every second one): the next entry of the
list 0x113052 (control towers, factories, mines, complexes: see "World map"; 0x2245A entries, 71 on this
map) and the structures in that cell.
With the entry's structure standing, each turret's firing period +$70 is set from that structure's damage
d = (+$18 - +$16 + 1) x 8 (classes 30 and 14: d; 15: d x 8; 31: (d + 0x18) x 8) and every structure of
class 0-31 below its health gets a point back (and its shape, and a base its lifts). With it destroyed,
turrets fire every 0x12C (classes 30, 14) or 0xBB8 (31, 15) and nothing is repaired. So each structure
mends a point every 2 x 71 passes when its cell has a listed structure (cells without one are never repaired).

Destroyed or negative class words (the lifts are class -1) take no hits. In testers' mode (0xE75E) the map
set-up (0x21F56) also destroys bases 1 and 2 (0x10FDBE, 0x10FDDC) and breaks their lifts; not ported.

+$06 starts as the kind record's +$0A, which is 0 for every kind, until the first reshape. Port choice: the 3D
view stands every structure on the ground by its current shape (half its +$22 height up), which is what +$06
holds after a reshape; drawing at -+$06 from the start sank undamaged buildings by half their height (the
control tower showed it most; milestone 53).
Port: `WorldMap.reshape` (the shape, +$06, the collision entry, and a queue for the 3D view, which hides
the structure's MultiMesh instance and draws it on its own in the new shape; a rebuild takes the current
shapes); `Combat.repair_pass` from `Game.world_pass`; `Strategy.base_lifts` and `lift_breaks` (saved with
the structures' rows). The random order of the lifts comes from the port's own generator.

### System damage (0x19AC6, every hit that gets through the shields and does not destroy)

0x19A92: a record in state 14 or above takes nothing. Otherwise, when the shield goes negative and +$78
stays below 0xCFF: the next word of the random table (0x20F29C, index 0x2483E += 2) & 0x3C picks one of 16
branches at 0x19B1A; then "(n) HIT AND DAMAGED" is logged (0xCD6F via 0xD32E; "(n) HIT WITHOUT DAMAGE" at
0xCD8C is loaded on the other path but not logged there), the shield is emptied, and for the record on
screen (0x24E62, +$18 = 0) 0x219B0 = 0x11: for 17 vertical blanks the copper code (0x21A18) writes byte
0x219D0[count] to BPLCON1, so the whole picture jumps right by 8, 0, 7, 1, 6, 0, 5, 2, 4, 1, 3, 0, 2, 2, 1, 0,
0 pixels. Then 0x1FD34 redraws the shield dial. All of it is cleared at launch (0x1C47E..0x1C4A2: +$AE..+$B7,
+$78, +$B8 = 0x400, +$BA = 0x5C, +$B6, +$DA..).

| Branch (& 0x3C) | Routine | Effect |
|---|---|---|
| 0 | 0x19BB0 engine | +$AF set; throttle limit +$B8 -= 0x80 (at 0: +$AE, dead); +$C0 clamped to +-+$B8 at once; the throttle input (0x14EE2) and the autopilots (0x16BD0 / 0x16CEC) use +$B8 |
| 1 | 0x19B9C fuel | +$B6 (leak, burnt every frame by 0xBF40) += 0x15E; +$B5 set |
| 2 | 0x19C2E scanner | +$B0 += 1: the scanner (0x1D940) is not drawn when a random nibble is below +$B0 x 4 (blank from four hits) |
| 3 | 0x19BFE generator | +$B3 set; Help's limit +$BA -= 0x14 (at 0: +$B2, dead); +$C6 clamped to it |
| 4, 5, 6 | 0x19C34 hardpoint | from entry (+$0C & 7, the low bits of z) round the eight (0x50EDA + +$84, 0x1A each), the first not empty and not destroyed (entry byte +$0C negative); by its item's class (item word +$0C, copied to entry +$08 at 0x11B1C): 0 halve the count, the weight of the rest off +$CE, at 0 destroyed and a selected weapon (+$86) dropped; 1 (night sight) +$0C counts down from 0, so destroyed by one hit: +$06 cleared, +$90 cleared; 2 (recycle pod) nothing; 3 (mini missiles) leak += 0x15E; 4 (cloaker) destroyed by one hit, +$06 cleared, uncloaked; 5 (materials) jumps into class 0's code. Entry +$0D marks it damaged |
| 7 | 0x19B5A steering x | +$DA starts at +-3 (by the random word's low byte) and grows away from 0 by 3 |
| 8 | 0x19B7C steering y | +$DB likewise by 1 |
| 9-15 | 0x17582 | nothing |

The steering (0xFD36, the input reader, so only for the driven record): with +$DA below 0x20 (signed, so any
negative one too) the stick's offset +$DE moves one a frame toward +$DA; from 0x20 up it moves toward
random points (& 0x3F) - 0x20 (+$DC), a new one each time it gets there. The stick x is offset by +$DE and
clamped to -127..127; y likewise with +$DB / +$DD / +$DF.

Port (`Combat._system_hit`, `_hardpoint_hit`, `steer`): the fields live on the vehicle's record (kept
while it is out, cleared at launch); the sims take the throttle limit (`throttle_max`) and the fuel the
leak each frame; the destroyed flag and the damaged mark are entries 6 and 5 of a combat slot; a destroyed
night sight or cloaker will not come on (payload S); the screen shake moves the 3D view's screen layer by
the low nibble. Not ported: what +$06 / +$90 / 0x3600 do beyond switching the kit off, and the one-frame
scanner skip +$B1.

### Sound (0x668A, the samples in the chip data)

The sound numbers the key handlers give 0xFAE2 (0x1B the brake, 0x15 refuelling, ...) go only to the
other machine over the serial link (0xFCF8); played locally they reach 0x12396, an rts. The sound that is
heard comes from the objects themselves and from the speech codes.

Objects (0x64C8 / 0x64DE -> 0x64EA, as each record is drawn): within reach, it asks with volume
0x658C[state] - (max(|dx|, |dy|, |dz|) to the camera >> 0x6549[state]) (shift byte negative: silent). The
request (0x65CE; 0x662C: sound on) goes into a list of four kept in order of volume (0x662E, 0x6636,
0x6646, 0x6656). Once a frame 0x668A gives the channels out (records of 0x28 bytes at 0x70A4: +$00 the
object, +$04 its last distance, +$0B / +$0D the volume as it is / wanted, +$0E / +$10 the period, +$16 the
audio registers, +$1A the DMA bit, +$24 the interrupt bit): an object a channel already plays keeps it
(0x6714), a new one takes a free one (0x682C -> 0x6838), the rest fall silent (0x67A4). The sample is the
state's descriptor (0x6BB2[state], 18 bytes: address, Doppler shift (-1 none), length in words, period, then
0xFFFF and the loop: the whole sample again); the handlers (0x688C[state]: a start and a continue offset)
set the wanted period: ground vehicles (states 0-4, 0x71FC) and the rotorcraft (9, 10, 0x71E0) base -
|+$C2| / 4 with the engine on (+$0E bit 7), volume 0 with it off; the jets (7, 8, 0x719E) base +
(-|+$28| / 8 - +$C2) / 2 with the engine on, base - |+$28| / 16 rolling with it off, volume 0 standing;
the rest (0x7144) the base. Each frame (0x7144) the change in distance << the Doppler shift is added; the
period goes a quarter of the way to it (at least 1) and the volume half (at least 1); a new channel starts
there (0x718A). The samples (chip data): 0x2093E2 light vehicles and missiles, 0x2203D2 heavy vehicles,
0x20EBAC hover and pods, 0x20A8B2 jets and rockets, 0x20BED2 propellers, 0x20F29C shells, bombs and bolts,
0x20D002 explosions (no Doppler).

Speech (0x6EB4..0x6EEA): codes -6..-10 go to slot A (0x666A), -11..-13 to slot B (0x667A), the lower code
winning (0x6EB4, -7, only into a free slot); a pending code takes a channel (0x66A8, priority 0x7FFF) and
plays its list (0x69D6[-code]) through the audio interrupt (0x6EFA): [repeats, address, length] for a
block, then [period, volume] for each pass of it, a new block when the repeats run out, a negative period
the end, 0 a stop. In use: -7 the missile lock (0x1CE82; a 4-byte click), -8 fire with nothing left
(0x1AAEA / 0x1AB4C), -9 fuel low (0xBFE2), -10 out of fuel (0xC01A); -6 and -11..-13 have no caller. The
Amiga plays channels 0 and 3 on the left, 1 and 2 on the right.

Port (`sound.gd`): the samples are read from the user's AG2.EXE at run time as looping 8-bit streams, the
period as a pitch scale and the volume /64 as gain, on four players panned hard left / right as Paula's;
the 3D view hands it every drawn record once a drawn frame (`_sound_frame`), the camera's position as the
reference; each speech list is rendered once (each pass of its block at its period and volume) and played
on a player of its own. Not checked: whether the game's distance box (+$28 of the view, 0x64F6) cuts
anything the volume would not.

### The end of a game (0x4450, 0xBD66, the loader AG2 and AG2EXTRO)

When a rocket reaches 100 % (0x440E ours, with mission 18 done; 0x4432 theirs) the game sets 0x4450 (1 we
won, 2 they did) and jumps straight to 0xBD66, the program's exit: interrupts off, the chip memory and
libraries given back, and 0x4450 returned in d0. In testers' mode (0xE75E) neither happens and play goes
on. The quit key's path (0x206E0, after its requester) clears 0x4450 and leaves the same way.

The loader is the AG2 program (AG2B on the hard disk set-up; the startup-sequence runs it): it runs
AG2INTRO, then AG2.EXE, each called with d0 = "PDH1" and the last result in d1 (0x5D8). With 0 back it
quits (0x3A8); with 1 or 2 it prints its card for the result (texts at loader 0x187 and 0x20A), runs
AG2EXTRO and then loads the game again (the loop at 0xC6), so the next game starts from its start screen.
The cards use the loader's text engine (0xB06): 0x1D x y the position (lines centred on x; 160 and 80 for
the win card, 160 and 40 for the lose card), 0x1E c the colour, 0x19 centre the line and start the next,
0x15 a new line, below 0x15 code x 8 pixels of space; the last two lines say that the sequence is loading.

AG2EXTRO (3 hunks: code 0x2BBC at 0, chip code and data 0xBC98 at 0x100000 in the tools' image, chip
space 0xD098) plays the end sequence: d1 = 2 takes the lose branch (0xA7A), anything else the win branch
(0x6F8). Its two file lists (0x604 / 0x646, each name with its size) are the win animations shu3z, shr4z,
pbo2z, esc2z and the lose animations sasz, satc, satw, satoz (.cd); a second task loads them in turn into
two buffers (0x5B0 / 0x5B4), signalling each (0x6A6 / 0x6AA; 0x58E / 0x58F negative when one failed, and
that scene is passed over).

The vertical blank (0x1E8C): swap the two picture buffers if asked (0x2898: 0x2890 is shown from +0xFF8,
0x2894 drawn), copy the palettes into the copper list if asked (0x28A2 -> 0xEFE), count (0x289C), step the
sound sequencer (0x1FB6), type the text (0x1036, one character every 0x106A = 1 blanks), and look at the
fire button and left mouse button (0x2398), which cut the sequence short. The main code waits on the
counter (0x237E: until it reaches d7, then it is cleared).

- A .cd file is a control stream of words followed by a data stream of bytes (the code knows where the data
  starts: shu3z 0x1CF0, shr4z 0x168E, pbo2z 0x1F40, esc2z 0x4052, sasz 0x5C52, satc 0x2EDA, satw 0x28E6,
  satoz 0x7368). A frame (0xE48) is two streams read one after the other: the picture (0xE74, into the
  drawn buffer, four planes of 8000 bytes, rows 40 bytes apart) and its palette (0xE6A, into 0x209E98,
  200 rows of 16 colour words, rows 32 bytes apart). Each stream: a start word (not 0: bytes go across, 0:
  down, a row each), then offset words added to the write pointer (signed), 0xFFFF its end. After each
  offset, runs from the data: a negative byte n then ~n + 1 bytes as they are, a positive n then one byte
  n + 1 times, 0 the next offset, 0x7F a word back (control stream) and the runs again from that many bytes
  before (to their 0 or 0x7F), then the next offset. A control word with bit 15 set before a frame ends the
  animation early. Each file's streams end exactly after 1 + (count + 1) frames, the counts below, except
  satoz, which holds more than it plays.
- The copper list (hunk 1, 0x2C on; 0x58 bytes an entry) sets colours 1-15 of each entry from words 1-15 of a
  palette row (0xEFE; word 0 is not used, colour 0 stays black). 0xFB0: 200 entries of one line each, rows
  0-199 (0xFF8 = 0, 0xFFA = 0, 0xFFC = 0xC7). 0xF64: 100 entries of two lines each, the first line's
  modulos -40 so each row shows twice, from row 50 (0xFF8 = 0x7D0) with palette rows 50-149 (0xFFA =
  0x640, 0xFFC = 0x63): the animations are 320 x 100, doubled.
- Fades: 0x2284 in (a working table 0x20B798 from black, 16 steps, each nibble a step toward the palette;
  each step copied at once and again at the blank after d7 blanks), 0x21FA out (16 steps down to black).
  The text's: 0x1E1E colours 16-31 (all one colour 0x1DD4) up from 0 by 0x100 to 0xF00, red, 15 steps of
  d7 blanks; 0x1DD6 down again and the text plane cleared.
- Text (0x106E, BPLCON0 0x5200: plane 5 at 0x207D00): 0x1E x y the position, 0x1F a new line 16 rows down,
  0x1D centre the line on 160 (widths + 1 summed), other codes below 0x20 x += 2 code, characters XORed in
  from the 16 x 16 font at 0xDBA + 32 x code, then x += width (0x113A + code) + 1. 0 the end (0x1062 = 0).
- Sound (0x1FB6; channel records of 0x22 bytes at 0x2582, started by 0x1FA8 with a sequence): see
  extro_music.gd for the commands (notes on the period table 0x20EA, rests, samples from the table 0x260A:
  start, length, the repeat part the audio interrupt 0x1F30 sets, volume and period slides, repeats,
  transpose, the filter). Channels 0 and 3 left, 1 and 2 right.
- Win (0x6F8): 0xFB0, five planes, the text 0x28AC ("Congratulations ...") with the sequences 0x26AE /
  0x265E / 0x26AE, text fade in (2), typed, 0x31 + 1 times 4 blanks, fade out, 0x13 + 1 x 4. Then 0xF64,
  four planes, and each scene: (not the first) a fade out; both buffers cleared (0xFFE / 0x1012); frame 0
  drawn at once (0x28A0) and shown with its palette (0x23EA: the swap, then the shown picture copied into
  the drawn one, so the next frame draws over it; the full palette shows for that blank before the fade
  starts from black); the scene's sequences; a fade in (2); count + 1 frames, each drawn, then 4 blanks
  (0x23D8), then shown with its palette. shu3z 0x44 (0x27CC, 0x27C9, 0x26AE), shr4z 0x5A (0x27F2, 0x27EF),
  pbo2z 0x6A (0x2818, 0x2815, 0x26AE), esc2z 0x43 (0x285E, 0x285B, 0x287B, 0x2878). Then a fade out, 0xFB0,
  the text 0x2910 ("... Thank you for playing") as before (0x26AE / 0x2680 / 0x26AE). About 49 s.
- Lose (0xA7A): the text 0x29C0 ("Emergency Priority 1 ...") held 0x95 + 1; the scenes sasz 0x8C (its
  fade in before its sequences 0x26BF, 0x26BC), satc 0x6C (0x26F5, 0x2737, 0x26F2), satw 0x3A (0x2767,
  0x2764), satoz 0x77 (0x277B, 0x27A5, 0x2778, 0x27A2); the texts 0x2A7C ("Hellfire 1 has so far ...")
  held 0x95 + 1 and 0x2B4A ("Thank you for playing ... Please try again", no new sequences) held 0x63 + 1.
  About 85 s.

Port (`game_over.gd`, `cd_player.gd` (shared with the intro), `extro_music.gd`, `Game.ended`): when the outcome is set (on the
screens or in the 3D view) the game goes to the card, read from the user's AG2 file (its text blocks in file
order: intro, game, win, lose) and drawn with the game's big printer instead of the loader's font, held
three seconds or until a key (the loader shows it while AG2EXTRO loads); then the sequence from the user's
AG2EXTRO and .cd files, as above, blank by blank at 50 Hz; a key or a click ends it; then a new game waits
on OPS (Game.end_game). Without the files the card stays six seconds, without its loading lines. The
sound's filter is not modelled and a note starts at once rather than at the next blank; the picture is
redrawn at most once a display frame.

### The intro (AG2INTRO)

The loader runs AG2INTRO first (d0 = "PDH1"), then AG2.EXE. AG2INTRO is the same engine as AG2EXTRO (3
hunks: code 0x3008, chip 0x13D4C, chip space 0xD098) at other addresses: frames 0xD80 (0xDAC picture,
0xDA2 palette), frame loop 0xD6A, waits 0xD5E / 0x269E, show 0x270A, fades 0x25A4 in / 0x251A out, text
fades 0x1D56 / 0x1D0E, text 0xF6E (pointer 0xF9A; font 0xCF2, widths 0x1072), 200 rows 0xEE8, 100 rows
doubled 0xE9C, sound 0x22B0 (channel records 0x28A2.., periods 0x23F2, samples 0x292A, 9 of them), fire
and left mouse button 0x26C0. Files (0x5FA): cap, cap3, satez, scan, cor, robw, test27 (.cd).

The script (0x6DC): 200 rows, four planes. cap (data at 0x58C: the Psygnosis picture, one frame) shown, the
sequences 0x2A56 / 0x2A53 / 0x2A50 / 0x2A4D on channels 0-3, fade in, 0x4F + 1 times 4 blanks, fade out.
cap3 (0x3F4, the title) shown, fade in, 0x77, fade out, 0x27. Text 0x1D8E ("Date: July 2013 ..."; 0x2A03 /
0x29C6) held 0x77. 100 rows: satez (0xE012) shown, fade in, then its sequences (0x2AD6, 0x2AE5, 0x2AF7
then 0x2B09 on channel 2 again), 0xDE + 1 frames, fade out, 0x13. 200 rows, text 0x1E8A ("Date: March 2084
... tracking station"; 0x2A11 / 0x2A1F) held 0x3B. 100 rows: scan (0x6B06; 0x2A6E, 0x2AAB, 0x2ABB, 0x2AC4,
then the fade in) up to 0x31F + 1 frames, which its end word cuts to 149; 0x13, fade out, 0x1D. Text 0x1F4A
("... Space research base"; 0x2A03 / 0x29C6) held 0x45. cor (0x5C88; 0x2B1B, 0x2B2A, 0x2B39; 92 frames),
0x13, fade out; robw (0x601A; 0x2B44, 0x2B7E, 0x2C0A, 0x2C13; 130 frames), 0x13, fade out, 0x31. Text
0x2044 ("Date: May 2084 ... Yuri Gegarin Launch site"; 0x2A03 / 0x29C6) held 0x4F. test27 (0x2C44; 0x2C1C,
0x2C25, 0x2C34, 0x2C6E; 72 frames), 0x13, fade out over 4 blanks a step, 0x13. About 150 s. Each long
animation's control stream ends with an end word (0xFFFF read as a frame start, bit 15) just before its
data, so the 0x31F counts are never reached; cap also has one.

Port (`intro.gd`, the main scene, and `cd_player.gd` with result 0): the game starts with the intro from
the user's AG2INTRO and .cd files; a key or a click goes straight to OPS, as does a missing AG2INTRO or
-- --skip-intro on the command line (port only). AG2.EXE is loaded once the intro is over or skipped. Some
palette words have bits above the twelve colour bits; the fades step them like the others, so a few rows
keep a faint colour after a fade out (as they would on the Amiga, which ignores only bits 12-15).

### Combat away from the driven vehicle (one world, records 0-5)

The world pass 0x1CF50 runs on the management screens (one pass a vertical blank) as in the 3D view, and
everything in it works on all six player records, driven or not:

- the directors' waves go round the six records (0x18D68, 0x18E7E);
- a unit looking for something to attack (0x140BA) takes the first structure of ours in its cell, else
  the first of the six records within +-256000 (state < 0x1E, not cloaked; one 3000 up is passed over by
  a bomb-armed unit, weapons 0 and 2); patrols (0x13EBA) watch all six in the box;
- the structure triggers (0x18556) look at two records a pass, round the six (pointer 0x1854E): a turret
  set off by a record shoots at that record;
- shots in a vehicle's box (0x17818) are tested against all sixteen vehicle records: ours by records
  16-45, theirs by 16-35, skipping only the record that fired, so our shots hit our other vehicles too;
- blasts (0x18352) reach records 0-5 (their shots) or 0-15 (ours), skipping wrecks (state >= 0x1F);
- damage (0x19A92) is per record (shields, then +$78; 0xCFF destroys), as is the shield charge (0xC02A);
- a destroyed record goes through the same wreck states as the driven one (0x19D2E -> 0x1556C), logged
  "(n) DESTROYED" (0xCF52); when it is gone the slot is empty.

Port: the records 0-5 and the computer's records 6-53 live in `Game.combat`, which outlives the screens;
`Game.world_pass(driven, fire, decoy)` is the one world pass for the screens, the 3D view (driving, the
free camera, a wreck) and the tests: the vehicles nobody drives move, their records follow them
(`Combat.sync_slots`), the combat, the strategy part, then the wrecks of the vehicles nobody drives
(`Combat.slot_wrecks`; their smoke goes in the same puff records, `Combat.add_puff`), then the smoke (0x1D212). Taking over a slot takes its record as it is
(`drive_record`: damage, shields, rounds); a vehicle on a lift has no live record; a test vehicle stands
in for record 0 while it is driven. Until milestone 32 the 3D view ran the strategy pass twice a game
frame (the clock, pods and lifts at double speed); now once. All of it is saved
(see "Saving").

### Cockpit keys (key map 0x20502, actions 0x20796)

The keyboard interrupt (0x21742) keeps the raw key code of the last key pressed in 0x246B4 and a byte per
key at 0x247BA (0 while held, -1 when up: 0x2177A clears it on a press, 0x2179A sets it on a release;
0x2481A/0x2481B are the two Shifts, 0x2481E Left Alt, 0x24820 Left Amiga). The handlers test Shift by
ANDing the two Shift bytes: negative means neither is held, so `bmi` after the AND is the key alone and
`bpl` is with Shift. (Until milestone 40 the port had read this the other way round for H, C, F, F7-F9.)
In the 3D view 0x2077E reads the vehicle's key map (pointer in the design record; all nine designs
use 0x20502, 0x80 bytes by raw code) and jumps through the long table at 0x20796 (action v at 0x20796 + 4v;
action 0 = nothing). Other maps: 0x20582 and 0x20602 (other views), 0x20482 / 0x20682 (data, not maps). The
map agrees with the manual's key list:

| Key (Amiga) | Action | Port key |
|---|---|---|
| cursor keys | stick (0x1D1EA/0x1D1EC) | W/S/A/D (cursor keys still work) |
| + / - | throttle (0x1D1F0) | + / - (main or keypad) |
| < > | rudder | , . |
| \\ | engine start/stop (0x20C08) | \\ |
| Backspace | brake (0x20C42) | Backspace |
| W / S / V | next payload entry 0x16EAA / select 0x17082 / small screen display 0x20BBE | Q / E / V |
| T, Shift+T | next vehicle / structure target from the radar (0x20E68 -> 0x20E82) | T, Shift+T |
| Space | fire | Space |
| Tab / Ctrl | gun up 0x20F44 / down 0x20F26 | Tab / Caps Lock (the manual's text also names Caps Lock) |
| Right Alt, Right Amiga | flare (0x106AC) | Right Alt, Right Ctrl |
| Help / Del | shield charge rate up 0x20C80 / down 0x20CA4 | Insert / Delete |
| A | autopilot (0x209F8): with Left Alt next waypoint (0x20A6C), with Left Amiga next beacon (0x20A0E), alone off | Alt+A / Ctrl+A / Shift+A |
| B | beacon on/off (0x20E14: not.b +$0F); with Shift the first base record as second target +$98 (0x20E44) | B / Shift+B |
| F | refuel from a fuel pod (0x214FC -> 0x21548: 0x1D200 -> 0x21556); with Shift the next fuel pod as second target +$98 | F / Shift+F |
| L | onto a lift, down into the base (0x20CC2) | L |
| F1-F6 | into vehicle 1-6 (0x16DBC..0x16DD0 -> 0x16E30); with Shift (0x16DE2) vehicle k's record becomes the second target +$98 (+$9C = k) for the 0 views, the driven vehicle's own key clearing both | F1-F6 / Shift+F1-F6 |
| Esc | OPS screen (0xC0B0); with Shift self destruct (0x19D2E) | Esc / Shift+Esc (slot lost, OPS; no explosion sequence) |
| M | tactical map (0x142A, nothing driven: 0x11B84 = -1); with Shift last message (0x1420) | M / Shift+M |
| P | pause (0x2104A) | P |
| 1-9, ` | views (see "Views") | the same keys |
| [ ] ; ' keypad, J U | turning and moving the view | the same keys (' or # for the manual's #) |
| I / O / K | cockpit view: radar range in / out / reset (0x20F64 / 0x20F92 / 0x20FC0) | I / O / K |
| 0 | the +$98 views (0x211FE) | 0 / Shift+0 |
| H, C, F7-F10 | HUD colour, control mode, clouds, view level, time factor, resolution (see "Option keys") | the same keys |

On the management screens (0x20730) Esc opens OPS, P pauses, and F1-F6 (raw 0x50-0x55) go to a vehicle's
cockpit; the port does Esc and F1-F6 there (no quit key; close the window). The port has no keys of its own in the 3D view any more (the test vehicles, palette, computer-attacks
and free-camera keys of the viewer were dropped); key repeats are ignored, as the game takes a key once.

Ctrl+A (0x20A0E): from target |+$1F| + 1 (6 if outside 6..11), six steps through the records from slot
target-6, wrapping after the last and skipping the driven one; the first with +$0F not negative (beacon on)
ends it with +$1F = 11 - d0, d0 counting down from 5. So the number is 6 + the steps taken, not the slot
found: right only when the search starts at slot 1 (kept; the port also requires the slot to be deployed).
0x324E loses a follow target whose beacon is off. The "(n) AUTO PILOT DISENGAGED" log text (0xD084) has no
reference found yet; turning the autopilot off shows "AUTOPILOT DISENGAGED" only.

### Cockpit (`cockpit.gd`; set up at 0x3382, updated at 0x12508)

Each player state has a cockpit record (longs at 0x3334 by +$66; 5 and 6 unused): +$00 key map, +$04 ?,
+$08 picture pointer (0x21F520 CPBOT1, 0x21F524 NCP2R6, 0x21F528 CPBOT3), +$0C radar mask (chip data), +$10
radar routine, +$14 the four dial centres (to 0x1142F0), +$24 the small screen's view descriptor (selector
0x248B8), +$28 ?, +$2C / +$2E words, +$30 the radar range text position (x, y bytes, into 0x128A8), +$32 a long
to 0x114304, +$36 16 bytes of text positions and colours (0x630B, 0x6365, 0x64B5, 0x1282A, 0x12852, 0x12836),
+$46 a long to 0x34D0, +$4A eight words to 0x1CE94 (two rectangles; the centre of the second goes to
0x13170), +$5A four words (0x12C02, 0x12C04, 0x12C66, 0x12DEE), then from +$62 three lists, each a
count - 1 (negative = none): blits inside the decoded picture (0x35A0: source offset, target offset, blit
size, modulo; offsets in a 40-byte plane row), the rectangles kept for redrawing (0x34E4 into 0x114248: 0 the
small screen, 1 the radar, 2 ?, 3-6 the dials) and a second set (0x34D8 into 0x114280).

| State | Vehicle | Picture | Dials at y | Radar |
|---|---|---|---|---|
| 0 | Vindicator | NCP2R6 | 188 | small (0x1D8E4) |
| 1 | Seeker | CPBOT1, its round radar block moved to (96,113) | 195 | large (0x1D896) |
| 2 | Groundhog | CPBOT3 | 198 (left) | large |
| 3, 4 | transport, Hovajet | CPBOT1 | 195 | small |
| 7 | bomber | CPBOT3 | 198 (left) | large |
| 8 | fighter | CPBOT1 | 195 | small |
| 9 | Firefly | CPBOT3 | 198 (left) | large |
| 10 | recon unit | NCP2R6 | 188 | small |

The picture is decoded into the screen, rearranged by the blits, and its rows 109-199 are the panel; its top
rows hold spare pieces (lit and unlit lights and so on) and are drawn over by the world. The world is drawn in
the 320x109 window of descriptor 0x249DA (centre (159, 54), fx 159, fy 54, x scale 5546: a focal length of 159
pixels both ways, so about 90 degrees wide and 38 high; see the projection table).

View 0 (the cockpit, 0x1E868) puts the eye at the state's offset in the vehicle's own axes (three signed
bytes x 4 at 0x1E920: mostly (0, -100, 300..400); the Hovajet's is (-300, -48, 300), the bomber's (0, 0, 300),
the recon unit's (0, 300, 400)) and adds a shake (a random word & +$92, times the speed +$28). Look-around
uses +$1A / +$1C.

Dials (0x1BD56..0x1BE12, redrawn when a value changes, 0x1FCA2..0x1FD5C): the saved background is put back
and a needle drawn with the line drawer 0x8018 in colour 3, 10 pixels from the centre at angle a (0x800 a
turn, 0 up, clockwise: x + sin x 10, y - cos x 10; tables 0x2508A / 0x2528A). 1: throttle +$C0 / 2 (states
0-3; the others x 2 - 0x200); 2: fuel, min(+$7A >> 6 x +$BC >> 16, 0x400) - 0x200; 3: shield charge rate
+$C6 x 21 / 2 - 0x200; 4: shields +$C4 / 16 - 0x200.

Radar (0x1D91C): the radar rectangle is put back, then each record group of the table 0x1DC80 (count, first
record, plot routine, check-alive flag) and the structures of the 3 x 3 map cells round the vehicle (cell
lists 0x102AA0 / 0x104AA0, offsets 0x1DA42) go through 0x1DA6A: within 0x400000 on x and z, shifted down by
+$AA + 1 (11-16; in the cockpit view I narrows, O widens, K resets to 11; the text ".5 1 2 4 8 16" + "KM"),
turned by the right and forward rows of +$54, kept if x + cx < w and cz - z < h (large radar 0x30, 0x54,
0x25, 0x4A with mask rows of 12 bytes; small 0x20, 0x3F, 0x1E, 0x3C, 8 bytes) and the mask bit is set; one
pixel written in planes 0-3. Colours: our vehicles 15, the computer's 9, our shots 2, records 46-50 5, 51-53
6, the computer's shots 14, structures 10. A structure plotted for the first time gets +$11 bit 6 (known: it
shows on the hub map) and sound 8. The target (+$94) blinks; jamming (+$B0, +$B1) skips frames.

Lights (0x12600..0x126F2, each redrawn when its counter is set, e.g. 0x126FC = 2 after the engine key): the
third list of the cockpit record keeps a lit and an unlit picture for each, taken from the picture's spare
rows (lit row 92/93, unlit row 98/99) and drawn at its place on the panel in planes 0-3 (0x354C). In order:
E the engine (+$0E bit 7), C the cloak (bit 6), B the brake (+$D0), R being targeted (bit 1: a counter of 7,
lit while it is 4 or more, so 4 frames lit and 4 dark), M a missile warning (bit 2: counter 5, 3 lit and 3
dark), then the beacon (+$0F not zero) and the autopilot (+$1F not zero) lights at the record's own place.

Engine (\, 0x20C08): bchg of +$0E bit 7. Starting needs fuel (+$7A > 0); stopping clears the throttle +$C0;
sounds 0x1D / 0x1E. A launch leaves the engine off (0x1C4B2 clears +$0E with the throttle and speed). With the
engine off the throttle routine (0x14EBA / 0x14E70) leaves the throttle alone, so the vehicle cannot move; the
tracked vehicles turn only while +$C2 (their speed) is not zero (0x138B6, 0x1392C); the hovercraft sinks 8 a
frame and, resting, gets 0x10000 more drag (0x13A5C); the aircraft autopilots start it (0x16BBA, 0x16CD6).

Brake (Backspace, 0x20C42): not.b +$D0, sound 0x1B, light B. Only the fighter (0x15910: forward^2 >> 3 + 10000)
and the bomber (0x15D8C: >> 3 + 30000) add it to their forward drag; on the ground they add 2000 / 1000.

Targets (T, 0x20E68): with the payload display (+$8C) showing something else it only goes back to the target
display; otherwise it sets 0x136E6 and the frame loop calls 0x20E82, which in the cockpit view steps the cursor
0x1D1D4 through the radar's list (0x1138E8 up to 0x1CD36, made by every radar draw: things of the groups with
the check flag, i.e. vehicles of either side, and structures, inside the radar box, alive and not us) to the
next vehicle (>= 0x10FFCE), or with Shift to the next structure; past the end the cursor goes back to
0x1138E4, whose long is -1, so there is no target; meeting the starting entry again changes nothing. The
target is +$94 (sounds 0x18 / 0x17); each frame a target whose state word is negative is dropped (0x12F56).
Missiles need +$94 and the lock flag 0x1CE90 (0xFE5A), which the HUD's target icon sets. On the radar the
counter 0x1DB5E grows by 0x1000 with every thing in the box; while it is negative the target is not drawn
(it blinks). +$98 is the other target the views and the F key (fuel pods, records 51-53) use.

The radar's list follows the record groups of table 0x1DC80 (count, first record, plot routine, listed
flag): records 0-5 (ours) and 6-15 (the computer's) are listed, then the shots 16-35, records 36-45, the
pods 46-50 and the fuel pods 51-53 are drawn only. A group with the flag skips records whose +$66 is
negative; a record is listed when its +$00 is not negative and it is not the driven one. Then the
structures (0x1D9C6) of the nine cells round the driven record's cell (+$14 / +$15), in the order of the
table at 0x1DA42 (dx, dz, cell-word step): (0,0) (1,0) (-1,0) (0,1) (1,1) (-1,1) (0,-1) (1,-1) (-1,-1),
a cell byte outside 0..0x3F passed over; each cell's run of structures in map order (0x102AA0 ->
0x104AA0, 0x32 bytes, while +$14 is the cell). So T can pick one of our own vehicles: its record is the
target, and our missiles home on it.

The base list 0x10FD90 (three 0x1E-byte records, 0x10FD90 / 0x10FDAE / 0x10FDCC, built at 0x22316 from the
class 0 structures, the control towers, in map order): +$02 / +$0A the tower's x and z, +$06 -0xE00, +$10 the
tower structure, +$00 cleared. 0x10FDEA points at the current base (the first at a new game, 0x1FBB4, where
0x11496 also takes its x and z). 0x204D4 steps it on, wrapping after the third, to the first base whose
tower's +$16 (health) is not negative, trying d7 + 1 of them (0x204E6 tries the current one first); none
found changes nothing.
- ` (0x2130E): unless already in the tower view, a standing current base is kept; otherwise (or if its
  tower is down) the next two are tried, and if neither stands nothing happens. Then +$8E keeps the view and
  the view becomes 5 (the tower view).
- Shift+B (0x20E44): if +$98 is one of the three records it adds 0x1E, but every path then reaches the
  line that sets +$98 to 0x10FD90, so it is always the first base's record (Tower ALPHA). The 0 / Shift+0
  views then look from or at its tower top. F (0x214FC) after it starts at the first fuel pod.
- The tower watch (0x136EC; action 12, reached from the OPS and TACT screens' ` key, 0x206BC, in a game:
  0xCCE2 clear): the current base, or the next standing one (0x204E6, three tries; none: nothing), and its
  record stands in as the driven record (0x24E62); the full screen (0x202FC2 = 0x4200). Each frame
  (0x1378C): the keys by map 0x20602, back to OPS (0xC0E2) when its tower has fallen (0x137B4), the camera
  (0x1EDEE: at the record's x, -0xE00, z, level, turned by the look angle +$1C easing to +$1A, 0x1EE48),
  the world (0x12398), "Tower View ALPHA / BETA / DELTA" at the top left with the big printer (0x133B6 ->
  0x53E6; texts 0x122D7 / 0x122ED / 0x12302), the message channels, the world pass (0x153F0). Map 0x20602:
  ` the next standing base (action 13, 0x204C6: two tries), [ ] ; ' and the keypad turn the view, F1-F6
  straight into a vehicle (actions 37-42, 0x16E1A..), Esc to OPS (action 50, 0xC0E2), P, C, F7-F10; no
  H, M or cockpit keys.

### The structures' names (0x279A8)

A table of 55 words, offsets from its own start, to names (a length byte, then the letters) by the structure's class:
0 OUR BASE, 1 CAPTURED BUILDING ... 17 ENEMY BUILDING, 20 ENEMY FACTORY, 29 ENEMY HQ ... 54 BOOBY TRAP; empty for 6-9, 16
and 22-25. From class 47 up it is one short of the classes the map uses (the gun pits of class 50 are at 49, the booby
traps, 55, at 54), judged by the shapes that stand there. No code found that reads it; the port's names do (names.gd).

### The HUD (0x13072, every frame of the cockpit view)

After the world and its ground marks, while +$18 is 0 (0x13070 set at 0x12F8E): the speed figure (0x12C06),
the aircraft's height ladder and height (0x12A24), then the weapon's name and its sight (0x12C96); then the
cockpit pieces (0x1BE5C, 0x130FA) go over all of it, so the canopy frame hides what lies under it. All in
colour 15 (OR into planes 0-3; the copper sets it from H, 0x219BC, in the cockpit and to 0xFFF in the outside
views, 0x13274). The places come from the cockpit record's +$5A: 0x12C02 the ladder, 0x12C04 the height,
0x12C66 the speed (screen offsets in a 40-byte plane row; -1 = none: only the aircraft have the first two),
0x12DEE the weapon name's x, y bytes (the header 0x12DED).
- Speed (0x12C06): 0x128D0 = record +$28 x 0x2BF2 >> 16 (0x1FD5E, every frame), four digits of the small font
  from "0" (0x280EA, 6 bytes a character) in 4-pixel halves of bytes (0x12B70 high, 0x12B7A low), 5 rows;
  below 0 a dash (0x0E, two rows down in the byte before) and the size.
- Height (0x12B14, inside 0x12A24): -y / 33 (0 below the ground), five such digits.
- Height ladder (0x12A24, at 0x12C02, aircraft only): a pointer word 0xE0E0 on the tape's row 24, two bytes
  in; then 13 marks four rows apart from the words at 0x12A00 read backwards (0x3C00, 0x3800, 0x3E00, 0x3800
  repeating: the long 0x3E00 every fourth), scrolled by v = ((-y + 0x1350) << 4) / 0xCE4: v & 3 rows down
  and (v & 0xC) / 2 bytes into the pattern. Each long mark gets a "dd.d" label two rows up and a byte right
  (offset -0x4F) in 4-pixel halves (0x12B84 / 0x12B88: the small font by character code, 0x27FCA + code x 6),
  starting from the hundreds, tens and units of v >> 4 (ASCII at 0x12A1E) and counting down by one, with a
  borrow, at each long mark; no label once the first character is below "0". The pointer is ORed over the
  label's dot on its row.
- Weapon (0x12C96): with +$86 set and rounds in the load entry, the item's name (its record + word +0, +1)
  with the small printer at 0x12DEE; the sight picture is the item's +$1C (none if negative), moved down by
  +$48 / 2 (the gun elevation) when the hardpoint's mask (+$0A) has bit 0. Without a weapon (or out of
  rounds): the vehicle's own picture by its design byte (0x12D10). Pictures: 15 longs at 0x12CD4, each 32 x
  32 one-bit (4 bytes a row), ORed in at byte column 0x12 (x 144) from row 0x26: designs 0-8 the cross, the
  laser (9) the circle, the others their own marks.
- Ground marks (0xEAA4, every view, after the world): while the eye is less than 0x28000 above the ground,
  an 8 x 8 lattice of points on the ground every 0x8000 on x and z around it (from the eye rounded down to
  0x8000, less 0x20000, plus a step), turned into the view in units of 8, kept where |x| and |y| are below
  z, projected by the view's descriptor and EORed into plane 2 (colour 8 to 12): one pixel from z 0x200 out
  (scaled view units), two pixels nearer (0xEC1E), and a second row from 0x100 in. A list of lines at
  0xEA4A drawn first when 0xEAA2 is set (0xEA20) are the stars (milestone 59, below).
- Stars (0xEA20, first in 0xEAA4 when 0xEAA2 is not negative): entry k is the point (word k, -800, word
  k + 3) of the list at 0xEA4A (entries overlap, a word apart), turned by the view's rotation only (0x78E4:
  no position, so they stay in the sky whatever the camera does), projected (0x7DE8: in front, |x| and |y|
  within z) and plotted as one pixel by 0x7E1C with d6 0x3800 (planes 1-3 set, plane 0 cleared: colour 14),
  after the world, so over anything in the sky. 0xEAA2 is the count less one, set with the daylight step
  every ten game minutes by 0x3600 from the clock text ("HH" at 0xCC86 taken as a word, the tens of minutes
  at 0xCC89): before "20", 0x27, then from "06" (9 - tens of minutes since 06:00) x 4 (one star at 07:30, none
  from 07:40; the hours 10-19 come out far negative); from "20" the tens of minutes since 20:00 x 4, up to
  0x27. At 0x1E or more (0xEAAE) the ground marks are left out. Port: `World viewer.star_count`, `_stars`,
  drawn with the ground marks (`Cockpit._dots`).

The outside views (the loop at 0x13282, every frame) print with 0x13358 the line 0x1285E with the small
printer: VELOCITY (0x128D0 as above) at x 0xF4, HEADING (((-heading) & 0x7FF) x 45 >> 8) at 0x7C, and for
the aircraft (0x1288E = 0x1C for states 7 and up, 0 ends the line for the others, 0x131F2) ALTITUDE (-y / 33,
0x1FC3A) at 4, all on row 0xC2; then the view's name with the big printer at the top left, from the longs at
0x1317A by +$18 ("External View 1".. "Weapon Camera"; the tower view names the tower, 0x133B6). The user's
Amiga lift-view screenshot shows VELOCITY at the left edge and HEADING where 0x7C puts it, so the version
played there may place it differently; the port keeps this executable's 0xF4. View 0xB (the nose camera)
also gets a sight there, before the texts (0x13310 calls 0x12C68): the cockpit's pictures at row 0x53 of the
full screen (centred on row 99), the selected weapon's item +$1C (none if negative; a turret's moving down by
+$48 / 2) whatever its rounds, which this one does not test, else the vehicle's own picture by its design
byte (the cross); colour 15, white there.

Port: `Cockpit._hud`, `_ladder`, `_nose_sight`, `_dots`, `World viewer._outside_texts`, `_ground_dots`; the marks are drawn in colour 12
rather than EORed (a mark over the sky or an object would differ).

Sight (0x1CD3C, every frame; drawn over the world at 0x13114 with the one-bit 16x16 sprites at 0x2032CC: 0x00
the target box, 0x40 the icon locked, 0x60 the icon drifting; colour 15 in planes 0-3, 0x1E1C8): unless the
selected weapon is a bomb (type 1: the bomb sight 0x1CED2 instead), the lock 0x1CE90 is cleared and, with a
target (+$94), its position less the camera's is turned into the vehicle's axes and projected (0x9DE) less 7
(the sprites' top left). Inside the first rectangle at 0x1CE94 (record +$4A) the box is drawn there; the
icon (0x13170, started at the middle of the second rectangle 0x1CE9C, put back at (0x98, 0x37) when a weapon
is selected, 0x17162) moves 4 pixels a frame on each axis toward the point, kept inside that rectangle and
never past the point; on it, the icon changes and the lock is set (sound 0x6EB4). A missile only leaves with
the lock and a target (0xFE5A..0xFE6A).

Small screen (0x61BE, the first kept rectangle put back each time; +$8C: V cycles 0 / 1 / 2 without Shift,
0x20BBE; with Shift it shows a message instead): 0 the target: "RANGE nnnnn M" (max(|dx|, |dz|) >> 7, dashes
from 0xFDE8) at the record's +$38 and the target's shape drawn in the view descriptor of +$24 (0x63CC..:
the camera at our vehicle looking at the target, level (0x1ED00); the shape of the target's +$12 placed
8 x its radius ahead (0x1F162: the radius long +$16's low word times the view's forward row, << 3), in the
target's own orientation (+$38 for a vehicle record, none for a structure); with fx 36, fy 28 it is a
small picture);
1 "PAYLOAD INFO" at +$36, then each load entry (count from 0x6244 by the vehicle): "EMPTY.." or its name and
count (column 15, two digits; a fuel tank its fuel, column 13, four digits), colours 0x624E: FF, F2 for the
highlighted entry, FE / F1 when armed (+6); 2 "TELEPORTS" and the five teleport pods (records 46-50) with
their positions. Under all three our position, x >> 10 and z >> 10 (0x6470, at +$3A).

W (0x16EAA): in the payload display the highlight 0x16EA8 moves to the next entry with a count (none: -1),
in the teleport display to the next pod; otherwise it only switches to the payload display. S (0x17082):
switches to the payload display and works the highlighted entry by its kit class (item +$0C, 0x170E4): 0
weapons and pods: armed (+$86 = the entry, the others' +6 cleared, +6 = 1), or disarmed if it was (+$86 = -1);
1 night sight: flips +7 bit 0 into +$90; 2 recycle pod: drops one by a vehicle in trouble (0x17200); 3 mini
missiles: +$1E, automatic; 4 cloaker: flips +$0E bit 6 (needs fuel). In the teleport display S teleports to
the highlighted pod (0x16F58). A launch leaves nothing armed (0x10732).

Panel instruments, redrawn when they change (0x125A2..0x125F0, 0x1270A..0x12786): the arrows, a 16x16
four-plane picture (0x208C42 + 0x80 n; colour 0 see-through, 0x1DDE2) at the record's +$28, chosen by the
table 0x127BE from where the target (+$94, else +$98) is in our axes: right / left when x > z / 4 or x <= -z / 4
(z the depth), above / below likewise from y; all lit when it is ahead or there is none. The compass tape
(0x1E098): the third kept rectangle (32x7) put back, then the bits of 32 pixels of the one-plane strip at
0x21F52C (96x7, 12 bytes a row; W, N, E, S every 64 pixels) from pixel (-heading & 0x7FE) >> 5 cleared in
planes 0-3. The heading, ((-heading & 0x7FF) x 45) >> 8 degrees, three digits in colour 0x0F at the record's
+$3C (a position code 0x13 or 0x1C and its two bytes); the decoys left (+$83), two digits, at +$3F (redrawn
when one is dropped, 0x12850).

Over the world (0x13078, after the sight): with the autopilot on, at +$42, "WP" and the point's number
(1-5; a vehicle followed, 6-11, prints "VWP" and 1-6), and on the next line the range to the autopilot's
target (0x1310C / 0x13110, set by 0x324E), max(|dx|, |dz|) >> 7 in five digits, " - - " from 0xFDE8. Then the
list at the record's +$46 (0x34D0) is blitted over the screen (0x1BE5C): the pieces of the cockpit that lie
over the window (window and canopy frames, struts, the strip along the top). The list: a count, then per
piece a flag word (0 a plain rectangle, otherwise masked), a long of plane bits (bit 16 + p: plane p comes
from data, otherwise bit p fills it with ones or zeros), the width in bytes, the screen offset (40-byte
rows, so word-aligned), the size of one plane's data, the blit size, then the mask (masked pieces only)
and the planes that have data. Masked: D = mask ? plane : screen (minterm 0xCA), or OR / AND NOT with the
mask for filled planes (0xFA / 0x0A); plain: straight copy or constant fill (0x9F0 / 0x1F0). Only planes 0-3
are written. The heavy and light tanks, the transport, Hovajet and bomber share one list (window, side
pillars, a strip along the top with a 9-pixel bar); the Groundhog and recon unit have three windows, the
fighter and Firefly a canopy frame. The texts printed over that bar and the window come from two message
channels (0x4C42.. and 0x4D26.., positions at the record's +$2C / +$2E, 0x131BC).

Bomb sight (a bomb selected, cockpit view looking ahead, 0x1CED2): 0x1CEA4 adds up how far the bombs fall
while their speed goes from our climb (+$2E) to the 500 they fall at (50 more a frame), the fall takes
(height + that) / 500 frames, and the landing point is our position plus our velocity (+$2C, +$30) times that
on the ground; turned into the camera's axes it must be more than 10 ahead. 0x17DCE projects it, draws a line
(colour 31, clipped to the box rectangle 0x1CE94) from (159, 55) to it and, if it fits inside that rectangle,
the box (point below row 55) or the diamond (above) at it less (8, 7).

Messages (0x13046, every frame after the sight): two channels, each a frame counter, a text pointer and a
position prefix: the vehicle's own (0x4C42 / 0x4C44, prefix 0x4C49; set by the keys: autopilot, payload,
view; 40 frames, the teleport 30) and the game's (0x4D26 / 0x4D28, prefix 0x4D2D; missions, damage, captures;
20 frames; Shift+M sets the counter to 20 again). While a counter is not negative it is counted down and the
text printed with the small font in colour 15. The cockpit set-up copies the positions from the record's
+$2C / +$2E: (132, 10) and (112, 29); the fighter and Firefly (132, 1); the other views (0x131B8) (132, 1)
and (112, 29). The texts carry their own indent (a leading skip code).

Teleport pods (records 46-50 at 0x112922): a new game makes the first (0x1FB2A) 0x1388 east of the first
control tower, 20000 up, state 0x36: falling (0x1B2C2: 20 faster a frame up to 400, turning 0x20 a frame)
until half its size above the ground, then state 0x38 (0x1B30C: turning; while its counter +$BE runs down
it shows the lit shape 0xE950 from 20 to 0, else 0xE980). The teleport display lists the live ones as
"Tn xxxxx-zzzzz" (x, z >> 10), the highlighted one (0x16F56, moved by W) in colour 0xFE. S there (0x16F58):
with Shift the highlighted pod is destroyed (state 0x3B); otherwise we must be within 0x280 of a pod on x
and z, and no vehicle of either side (the 16 records from 0x10FFCE) within 0xF00 of the highlighted one:
"TELEPORT ACTIVATED", our state 0x1E (standing by), our pod's counter 25 and the other's 30; when ours
reaches 10 we are put at the other pod and get our state back (0x1B340). A dropped pod (item type 8) falls
as a bomb and becomes a pod record 2000 above the ground (0x1B254); fuel pods likewise (0x1B510, state 0x37).

Other kit: the recycle pod (0x17200) recycles (0x10FFA: every load entry and the vehicle through the
stores' recycling 0x10F92, then the record is freed) each other vehicle of ours within 0x3200 of us on all
three axes. Mini missiles (0x5FB0, called by every state routine while +$1E holds their entry): the target
is the nearest of the remembered one (+$7E), a thing of state 0x1E-0x34 in our map cell and 0x18552, each
within 0x80000 on x and z; every 50 frames (+$72) one leaves: state 0x30, 40 units nose up on our heading,
our speed, 250 frames, damage 6, shape -0x88; when the entry is empty the next entry of type 11 is armed.
The night sight (0x1717E) flips +$90 and sets 0x219B8 to 200 or 0: the line down to which the copper list
uses the night sight's green palettes (see the clock notes under "Strategy layer").

### Views (`views.gd`; view kind +$18, jump table 0x1E78A, keys 0x21196..0x2144E)

| Key | Kind | Camera |
|---|---|---|
| 1 | 0 cockpit (0x1E868) | the eye offset through the vehicle's axes, turned by the look angle +$1C, which goes an eighth of the way to +$1A each frame (0x1EE48); y less (random & +$92) x speed >> 16 |
| 2 | 11 nose (0x1E942) | the vehicle's position and axes, no cockpit (not from the lift) |
| 3 | 12 satellite (0x1E9C2) | straight down from +$A6 above (20000; J / U take or add an eighth, 1000..0x1B0000) |
| 4 | 13 weapon (0x1EA16) | 500 behind and 200 above our next shot in flight (states 0x2B-0x33), in its axes if guided, else level on its heading; again: the next shot |
| 5 | 1 external 1 (0x1EBCC) | level, direction +$A0 going to +$9E + heading; the vehicle + (+$A4 up, +$A2 back): -0x100, -0x800 |
| 6 | 2 external 2 (0x1EB66) | the same from a fixed compass direction |
| 7 | 3 external 3 (0x1EAE4) | the same in the vehicle's own axes (it banks with it) |
| 8 | 10 fly-by (0x21196) | from the point 50 right and a frame's travel ahead, 32 times over, 500 up, fixed at the key press, looking at the vehicle (0x1ED00) |
| 9 / Shift+9 | 6 / 7 target (0x1EC96 / 0x1EC7A) | from the vehicle at its target (+$94), or from the target at the vehicle, moved by (+$A2, +$A4) |
| 0 / Shift+0 | 8 / 9 | the same for +$98 |
| ` | 5 tower (0x1EC36) | from a control tower (class 0 structures, 0xE00 up), looking at the vehicle; again: the next tower |
| - | 4 lift (0x1E7D0) | set at launch and by L: from the lift's x - 0xBB8, 1000 up, z + 0xBB8, looking at the vehicle; back to the cockpit when the lift reaches the top (0x1D2A4) |

A view whose subject is gone returns to the one before (+$8E / +$8F). All but the cockpit fill the screen
(descriptor 0x249F6). [ ] turn +$1A (cockpit) or +$9E by 0x20; ; and ' (the manual's ;#) go to the next
eighth of a turn; the keypad sets a direction (8 ahead, 4 left, 2 behind, 6 right, the corners between;
the external views take it from the far side), with Shift at once; I / O move +$A2 by 0x200 between -0x400
and -0x4000, K resets it; J / U move +$A4 by 100.

Port: the status line of the earlier viewer is off (F12 shows it); the look and direction angles turn once a game frame; the shake is ported (it shows in a wreck,
see "Crashes and destruction"); the
tower view sits inside the tower model (its roof shows); a dropped teleport or fuel pod becomes a falling pod
at once; the tactical map also shows the pods (port only, see "Fuel"); the recycle
pod is not used up; the mini missiles only look for the computer's vehicles and get the entry's own top
speed (the game clears +$20).


Port: the panel is redrawn from the arranged picture whenever a needle, a dot, the range or the palette
changes, in the world palette of the moment; the fuel dial follows the fuel (see "Fuel"); the target
is any listed thing (our vehicles by their records, see "Targets"); the tower view's base is the strategy's
current base (`Strategy.base`, saved), and the base records are `Strategy.base_marks`; the tower watch
is `watching` in the 3D view (nobody driven; the world goes on with Game.world_pass), its name printed over
the world like the message channels; the
sight is worked out from the cockpit eye in every view, drawn in colour 31 (planes 0-3 set over the
world's colours 16-31, the waypoint text and the bomb sight likewise); the bombs' prediction ignores the
1/256 of speed the bombs lose a frame, as in the game (about 50 m out from 150 m up); the cockpit pieces
over the window, the sight and the waypoint text keep plane 4 clear, as over the sky and ground (colours 9
and 8): they show in colours 0-15 whatever is under them (the same colours by day; at night the game's
would follow the world's under them); the target picture is drawn with Godot's camera from the
descriptor's focal length (fy 28; the x scale 12568 is left out); the ground vehicles keep their brake flag
only for the light; structures become known from the radar in every view. The radar's one-frame skip +$B1
is cleared at 0x1D938 but nothing found sets it; not ported.

Message channels (0x4E5C / 0x4E4A, printed each frame while their counters 0x4C42 / 0x4D26 run; Shift+M,
0x1420, shows channel 1's last text again for 20): a header (0x4C49 / 0x4D2D: 0x1C x y, 0x1E 0xFF; x y from
the cockpit record's +$2C / +$2E, 0x33C8, or 0x8401 / 0x701D for the full screen, 0x131B8), then the text
pointed at by 0x4C44 / 0x4D28, which carries its own indent (a first byte 1-11 moves it right). The game's
texts (0x4C4F..0x4E49) and where they are set, with their counters (game frames):
- channel 0: VIEW LEVEL n (F8, 0xB9B6, the digit patched at +$0C, 20), LOW / HIGH RESOLUTION (F10,
  0x42A8, 20), TIME FACTOR *n (F9, 0x20B8A, +$0E, 20), the control modes (C, 0x20954, 20), "Vk TARGET
  REACHED" / "Vk WP-n REACHED" (0x31E4, any vehicle reaching its target: a beacon target or a waypoint, k
  and n patched in, 40), AUTOPILOT LOST (0x3296, 20), TELEPORT ACTIVATED (0x1702A, 30), and Shift+V (0x20BE0)
  the vehicle's name (code 0x0D with its state) and "(k)" (20). "AUTOPILOT DISENGAGED" (0x4CF5) has no
  reference.
- channel 1: BASE / COMPLEX BADLY DAMAGED (a hit leaving +$16 below 8, 0x18024 / 0x17FFC, 20), BASE /
  COMPLEX DESTROYED (0x17FA2 / 0x17F8E, 20), MINE / FACTORY CAPTURED (0x187CE, 50), COMPLEX CAPTURED
  (0x18958, 20), MISSION COMPLETED (0x18990, 20), TARGETS REMAINING n (0x189C4: the count into 0x4E48, the
  word of its number code, 20), UNLOADING / EMPTY (0x18882 / 0x188A0, for the driven vehicle only, 20),
  CRUISE MISSILE DETECTED (0x1907C, as each cruise missile sets off, 20), THAT GUYS OUT OF HERE (0x18800,
  class 55 at 0x187E4, 50; see "Crashes"). BASE / COMPLEX UNDER ATTACK (0x4D6F / 0x4DAC) have no reference.
Nothing else is shown: the log's texts (0xCD52..; "PILOTED", "DESTROYED", "HIT AND DAMAGED", ...) only go
to the log, and there are no messages for the beacon, the autopilot's waypoints or recycling.
Port: `Game.message(channel, address, frames, patches)`; the port's own texts for the rest go only to its
status line (F12) and the tests. Until milestone 42 the port centred its own wordings instead.

Launch pads (class 3, handler 0x18842): a record in state 3 (the transport) in a pad's trigger box whose
selected payload entry (+$84) holds building materials (item 0x17) with a count left: one is taken, the
rocket's materials (0x445C) gain 0x4000, the pad's timer +$1C is set to 0 so it fires again on the next
look, and the driven vehicle is told UNLOADING; otherwise EMPTY. Port: `Strategy.unload_materials` from
`Combat._triggers_for` (the entry's count in the record's payload entries).

### Crashes and destruction (`wreck.gd`; player states 0x1F-0x25, routines at 0x1545E + 4 x state)

How a vehicle is lost, and the message each logs (templates 0xCD52..):

| Cause | Where | Message | Wreck |
|---|---|---|---|
| damage reaches 0xCFF | 0x19A92 -> 0x19D2E | "(n) DESTROYED" (0xCF52) | by +$66 (table 0x1556C): states 7 bomber and 9 Firefly spiral (0x17A14), 8 fighter and 10 recon unit spin in (0x17A54), the rest tumble (0x17A76) |
| self destruct (Shift+Esc) | 0xC0C4 -> 0x19D2E, flag 0x19D2C | "HAS SELF DESTRUCTED" (0xCECE) | as above |
| aircraft on the ground faster than 0x5B5 (0x491 with +$92 set) | 0x157B2 | "UNDERCARRIAGE COLLAPSED" (0xCE7E) | skid 0x25 |
| touchdown sinking faster than 100 | 0x15896 | "DESTROYED AFTER HEAVY LANDING" (0xCEA3) | skid 0x25 |
| touchdown pitch outside 0x1C..0x78E or roll outside 0x71..0x78E; helicopters: any failed landing check (0x16874..0x168B6) | 0x158A8.., 0x15FDA | "CRASH LANDED" (0xCE64) | half the speed, slide 0x23 |
| destroyed while riding a lift | 0x19D48 (state 0x3F) | "DESTROYED IN LIFT" (0xCEEF) | the lift turns round (0x1D320) and the vehicle is recycled at the bottom (0x1D2A2 -> 0x10FFA / 0x10F92; resources capped at 0x1312D000) |
| ground vehicle at speed 0 in water (+$91, 0x17B80) | 0x14EAA | "DESTROYED IN WATER" (0xCF0E) | explosion, gone; in water the stick does not move the throttle |
| aircraft on the ground in water | 0x157A2 / 0x15C26 -> 0x15FD2 | "HAS SUNK" (0xCE4E) | crash-landing slide 0x23 |
| our vehicles into each other (see "Our vehicles running into each other"): a ground vehicle too fast | 0x17508 -> 0x17A76 | "DESTROYED IN VEHICULAR COLLISION" (0xCDCD) | tumble 0x22 |
| the same: bomber, fighter, recon unit in the air (y + +$40 < 0); Firefly anywhere | 0x1751E / 0x174DC | "DESTROYED IN MID-AIR COLLISION" (0xCDFB) | an explosion (0x151F4), then spin 0x20 (0x17A54; the bomber too) or, Firefly, spiral 0x1F (0x17A14) |
| the same: bomber, fighter, recon unit on the ground | 0x1751E -> 0x151E0 | "DESTROYED IN VEHICULAR COLLISION" (0xCDCD) | an explosion, gone |
| an aircraft (states 7-10) inside scenery or a structure | 0x1758C -> 0x177CC -> 0x17806 | "DESTROYED AFTER COLLISION" (0xCE27) | 0x18534: state 0x3D, the explosion shape grows, gone |
| a wreck still moving (states 0x1F-0x25) inside scenery | 0x177CC | none | 0x18534 as above |
| booby trap: class 55 structure, y >= -0x280 | 0x187E4 -> 0x1507A (state 0x21) | "THAT GUYS OUT OF HERE" (0x4DE6, 50 frames), log 0xD01A "DESTROYED BY BOOBY TRAP" | thrown up (+$2E = -9000, gravity +0x14), dark smoke, tumbling; on landing 0x18534, state 0x3D: the explosion shape -0x1B8 grows by 8 to -0x168, then gone (about 900 frames, about 2M units high) |

The wreck routines (+$68 pitch, +$6A heading, +$6C roll, +$28 speed, +$2C.. velocity, +$92 timer):
- 0x1F spiral (0x15228): a smoke puff a frame (size 250); roll goes down by 10 to -0xE3, heading turns by
  roll / 8, the nose is brought down (pitch below 0x100 or above 0x600 +10, 0x200-0x2FF -10), speed +6, the
  velocity along the nose with the old climb + 0x2C (it falls ever faster); on the ground -> 0x23.
- 0x20 spin (0x152FE): a puff a frame; roll +0xA0, the nose toward straight down by 4, speed +6, the
  velocity all along the nose; on the ground -> 0x23 (or an explosion, 0x18534, with +$0E set).
- 0x22 tumble (0x150EE): pitch +0x3C, heading +0x64, roll +0x32; thrown up at -100 and falling 20 faster a
  frame; each time it hits the ground an explosion (0x151F4: a free computer shot record becomes one,
  0x184E6, rocket and laser explosions in turn), the sideways speed / 4 and it bounces back up at -(fall) +
  20; when that is no longer upward -> 0x24.
- 0x23 slide (0x14F74): a puff a frame (300), pitch +0xFA, roll +0x1E, an explosion every 6 frames, both
  ground speeds 0x50 nearer 0 a frame; stopped -> 0x24.
- 0x25 skid (0x14FFA): a puff a frame, level, heading +5, speeds 0x23 nearer 0; stopped -> 0x24.
- 0x24 settle (0x15178): pitch and roll 0x50 nearer level a frame; level -> 0x3E (0x151E0: +$66 = -1, the
  vehicle is gone; 0x128DE = 2).

Smoke (0x1F1AC, 0x1D212, drawn at 0xDEAE): 80 puff records of 0x14 bytes at 0x10F750 used in turn: a
position, a size and a pointer into a list of colour words (0x1F232: 40 words, grey thinning out; 0x1F2C8:
dark brown first). Every frame each puff takes the next word (zero: gone), rises 100, drifts 8 west and 20
north, and grows by 6; it is drawn as a filled disc (0x7E1E) of its size in that colour word's fill.
0x1F1AC (a puff at the record's position; +$00 st.b so the pass takes it, +$10 the list) is called from the
wreck states of every record, so the wrecks nobody drives smoke in the same 80 records; 0x1D212 runs once a
world pass, after the 48 computer records (0x1D070), so a new puff reads its list's first word in the same
pass and moves at once. Port: the pool is `Combat.puffs`, moved in `Game.world_pass`; the 3D view draws all
80 (shot_smoke). The port had read from the second word on until milestone 48. The other callers (milestone
59, shot_trails): a rocket every frame of its flight before it moves (0x13D02: size 0x46, list 0x1F282); a
mini rocket every fourth frame of its 20-frame boost only (0x13D6C: +$94 & 3 = 0, size 0x28, the same list);
the homing missile every frame after its steering, before the move (0x1A8CE: size 0x64, list 0x1F27A, two
bright words and then the rockets' list), and the cruise missiles too (states 24 and 25 run into that tail at
0x1A854); a damaged computer aircraft going home (state 23, 0x1419E, +$78 not 9) and a damaged hover craft
travelling (state 14, 0x14412, +$78 not 5) every +$78 frames, when the +$90 count reloads (size 0xC8, the grey
list 0x1F232).

The cockpit camera shakes (0x1E8A2): its y is lifted by (a random word & +$92) x speed >> 16; +$92 is -50
in a spiral or spin, so the view shakes ever harder as the wreck speeds up.

Port: the wreck is drawn from the wreck's own position and attitude; in the cockpit view the panel and
radar stay, and the computer stops attacking it (+$C4 destroyed). Only the view keys and P work in a
wreck (the port also blocks Esc, M and F1-F6). When it is gone the scene waits 20 frames, the slot's
vehicle is lost and the operations screen opens; a test vehicle starts again where the wreck was. The
ground vehicles that hit scenery bump (0x17550). The vehicles nobody is driving get every case above (a wreck,
or the lift's recycle), their failed landings too (milestone 60): the landing checks are part of the state
routines every record runs, so a touchdown that is too hard, at the wrong pitch or banked, or a run on the
ground too fast, starts the same wreck as for the driven one (`Wreck.kind_for`: heavy landing, crash landed,
undercarriage), logged, played out and the slot emptied (`Strategy.slot_pass` -> `Combat.slot_wrecks`;
shot_landings). Until then the port had put them back on the ground (`reset_after_crash`, now unused). A recycled rider's combat body is reset, so a new
launch of the slot starts whole.

### Our vehicles running into each other (0x173CE, every world pass)

Records 0-4 against each later record up to 5, both in a state below 0x26 (so wrecks still moving take part)
and in the same cell (+$14): a hit when the second's origin is within the first's +$44 on x, y and z (on z
the far edge is left out: blt). d0 = |dvx| + |dvy| + |dvz| of their velocity words +$2C..+$30; then each of
the two in turn reacts by its state (below 14; table 0x174A2):

| State | Up to d0 | Within | Faster / always |
|---|---|---|---|
| 0 Vindicator, 1 Seeker, 2 Groundhog, 3 transport, 4 Hovajet | 0x1C2, 0x140, 0x12C, 0xFA, 0xFA | bump (0x17550: the move undone, velocity, +$32..+$36 and the throttle cleared) | "DESTROYED IN VEHICULAR COLLISION", tumble (0x17A76) |
| 7 bomber, 8 fighter, 10 recon unit | | | in the air: "DESTROYED IN MID-AIR COLLISION", explosion, spin (0x17A54); on the ground: "VEHICULAR COLLISION", explosion, gone (0x151E0) |
| 9 Firefly | | | "MID-AIR COLLISION", explosion, spiral (0x17A14) |

Port: `Combat._bumps` marks the records (`bumped`, `collided`) after the triggers, as the game does; the
driven vehicle's scene and `Combat.slot_wrecks` act on them (`GroundVehicle.crash` for a bump, `Wreck.start`
for the rest).

### Ground shake and rivers (0x17B80, every frame for the six player records)

A vehicle on the ground gets the shake mask +$92 = 0x1FFF; inside a surface area of type 6-9 (roads,
runways, tracks) it is cleared; inside one of type 0-4 (rivers and water) +$91 is set and the throttle +$C0
halved (asr). In the air (a hovering Hovajet too) the mask is 0. The cockpit camera rises by (random word &
+$92) x speed >> 16 (0x1E8A2). The areas are built per surface item at 0x22546: type = word at 0x22696 +
code x 4, the corners from the shape's long vertices through table 0x225FE ([0,0x0C], [0,0x0C], [6,0x12],
[0,0x0C], [6,0x12], [0,0], [0,0x0C], [0,0x0C], [6,0x12], [0,0x0C] by type); the tests are a rectangle (0, 6),
the diagonal halves (1/7, 2/8, 3, 4) and a diamond (9) (`WorldMap.surface_at`; 3661 areas in 1885 cells).
Port: a vehicle on a lift has no shake.

### Lifts (0x10FEF6: nine 0x18-byte records, the class -1 structures; loop 0x1D24C)

+$00 byte negative: destroyed; +$01 state (0 standing at the top, 1 going down, -1 coming up); +$02 x;
+$06 y (0 at the top .. 2000 at the hangar); +$0A z; +$10 the vehicle on it. Each world pass a lift going
down moves 100, and its rider too if +$8D = 1; at 2000 it takes a vehicle waiting there (+$8D = 2, a launch:
+$8D = 1 and it comes up with it) or leaves the one it brought down (retrieval: state 0x3F "RETRIEVED AND
RECYCLED" 0xCF2E through 0x10FFA; otherwise "(n) RETRIEVED INTO BASE" 0xCDAC, vehicle state -1, back in the
hangar 0x11C20, and if it was the one driven 0x12968 = 5) and comes up empty. Coming up it lifts its rider
100 a pass; at the top the rider is free (+$8D = 0) and the lift view (kind 4) gives way to the cockpit.

Launch (0x107FE): the lift goes down empty (+$01 = 1), the vehicle waits at the bottom (+$8D = 2), 0x1E832
points at the lift for the lift view. L (0x20CC2): the vehicle must be in one of the three base cells (the
words at 0x10FDA4 / 0x10FDC2 / 0x10FDE0), standing (+$C2 = 0) and no more than 500 up; a standing,
undestroyed lift must hold its footprint (d2 = min(+$44 x 3/4, 1000), inside the lift's x and z +-1500);
no other player vehicle within +-0xBB8 of it (the loop counts the vehicle itself). Then 0x11B84 = -1 (not
driven), the engine stops, the lift goes down with it (+$8D = 1).

Port (`Strategy.lift_pass`, `retrieve_on_lift`): the 3D view now runs the strategy's world pass (pods,
lifts, the clock at 5 vertical blanks a game frame); the lifts' platforms are their own nodes, lowered by
+$06; things below the ground are drawn over it, as the game's painter does (the ground is the sky
background); retrieval puts the slot back in the hangar with what it carries (the state 0x3F recycling is not
ported) and the driven vehicle's retrieval goes to OPS; a vehicle on a lift takes no controls.

### Fuel (`fuel.gd`; 0xBF40 every frame from each state routine)

At launch (0x1C388): capacity +$E2 = fuel +$7A = the design stage's word +$0C << 8; dial scale +$BC =
0x1000000 / that word; burn rate +$BE = stage word +$0E x 0x726A >> 4, 0x726A = (difficulty word 0xE750 >> 4)
+ 4; total +$D2 = fuel + the fuel tanks (0x11E48: type 7 entries, their long +$0E). A tank holds (capacity
high word x its stage word +$0C) << 8 + (low word x the same) >> 8 (0x11B38), about capacity x n / 256.

Each frame: d2 = |+$C2| + +$C6 (shield charge) + +$B6 (the leak, 0x15E more per fuel system hit at 0x19B9C /
0x19D00) + 2 with the engine on + (+$11 x 16 when cloaked); d2 &= 0x7266 (0xFFFF; a cheat toggles it to 0);
d2 = d2 x +$BE >> 8, taken from +$D2 and from the tank in use (+$D6 >= 0, the first with fuel left, found
by 0x11DFA) or else from +$7A. Fuel 0: +$B4 = -1, +$7A and +$D2 cleared, the cloak drops (0x21496). No
fuel means no drive (0x14E7C), no engine start (0x20C1E), no shield charging (0x20C80) and no cloak
(0x171CC). The dial is min((fuel >> 6) x +$BC >> 16, 0x400) (0x1FCDA); below 0x100 the low-fuel sample
(0x6ECE) plays every 0x200 vertical blanks, below 0x80 every 0x100; empty, 0x6ED2 every 0x100.

Fuel pods (records 51-53, 0x112DA0): a fuel pod is let go as a bomb; above 0x280 it becomes a pod (0x1B510:
state 0x37, +$7A = the item stage's long +$0C, 500000 or 1000000, the count one less), which falls 20
faster a frame up to 400 and rests at 0x280 up (state 0x39). Lower down it is lost and the count kept. F
without Shift (0x214FC) makes the next live pod the second target +$98 (none: -1); key 0 / Shift+0 (0x211FE)
view it like 9 / Shift+9. Shift+F sets 0x1D200; the next pass (0x1D0C2 -> 0x21556) takes min(2000,
capacity - fuel) from a pod within 0x39D0 on x, y and z; a pod that gives its last is gone.

Weight: the movement routines that divide forces by the mass (the Hovajet 0x13B06, the jets 0x15A10 /
0x15E8E, the rotorcraft 0x166FC / 0x16962) all use one word, d2 = (+$D2 >> 8) + +$CE (add.w into the long),
the jets then taking off (0x1400 or 0x1E00 + y) when that is not negative (sub.w), divided unsigned by
0x1C664. +$CE at launch is the design stage's word +$04 (0x1C39E) plus each load entry's count x its stage
word +$04 (0x1C440); firing takes the weight of what went off (0x19CC2), the hangar adds and removes (0x11B72,
0x104E6, 0x11984), every press of fire takes +$D8 off before the launch routine runs (0x1ABCE) and the laser puts it back (0x1B004).
+$D8 is not the cloak's: it is the armed entry's round mass (its stage word +$04), set when an entry is armed
(0x17120). So a press that lets nothing go still lightens the vehicle: a bomb or fuel pod too low, equipment
with no launch routine (and no reload, so every frame fire is held). So fuel lightens
a vehicle as it burns and the load as it is used. Being a word, it wraps: a fighter on the runway with less
than about 400 of fuel weight (1/8 of a tank) comes out near 65000 and hardly moves (kept). The tracked and
wheeled ground vehicles do not divide by the mass. Port: the weights are set every frame from the fuel and
the load as they stand (`Strategy.burn` and `load_weight` for the slots, `_burn` for the driven vehicle), less
the masses of the presses that let nothing go (`Body.mass_off`).

Port: the speech samples are played (see "Sound"); running dry turns the engine
off; the leak comes from system damage (see "System damage"); Shift+F held refuels every frame (the game takes the
key once, 2000 a press); the tactical map shows teleport pods (a small cross) and fuel pods (a small
square), which the game's map (0x4964, the six vehicles only) does not: the game lists teleport pods on the
cockpit's teleport panel (0x61EE). The vehicles the port drives off-screen burn fuel too.

### Option keys (3D view)

| Key | Variable | Effect |
|---|---|---|
| H / Shift+H | 0x219BC, 0x611..0xF11 by 0x100 (0x208A6); alone brighter, with Shift dimmer | the HUD colour the copper list sets in the 3D view (0x219FE; 0x211 less on alternate frames) |
| C / Shift+C | 0x209AC, default 2 (0x20920) | alone: next control mode, 0 "MOUSE ON" 0x4CA8, 1 "A-JOYSTICK ON" 0x4CB2 (also sets 0x1FD8E..), 2 "KEYBOARD ON" 0x4C9B, 3 "JOYSTICK ON" 0x4C8E; with Shift the same mode again; the CONFIG page's controller icon shows it |
| F7 / Shift+F7 | 0x1CAAC cloud level 0..5 (0x208D8); set at start to 5 - min(x >> 13, 5) (0x21E30) | F7 more clouds (level down), Shift fewer |
| F8 / Shift+F8 | 0xBA58 view level 0..8, default 2 (0xB9B6); alone up, with Shift down | "VIEW LEVEL n"; every shape's +$28 = (long +$1E x word 0x1C740[level], 40..120) >> 3; the pair at 0x1C71C to 0x1C752 / 0x1C754 |
| F9 / Shift+F9 | 0x136E8 time factor 1, 2, 4, 8 (0x20B5A; not when 0xFCF8 < 0); alone doubled, with Shift halved | "TIME FACTOR *n"; that many world passes per drawn frame (0x153F0), the clock 0x21B66 counts n per blank |
| F10 | 0x4374 (0x4286) | "LOW RESOLUTION" / "HIGH RESOLUTION", tables 0x50B70 / 0x50806 |

The starting cloud and view levels come from a speed test (0x21E02): a busy loop counted over one frame
(d1). Cloud level = 5 - min(d1 >> 13, 5), view level = min(d1 >> 12, 8) (through 0xB9F2). A faster Amiga
starts with more clouds and more distant objects, which is why an accelerated machine's screenshots look busier
than an A500's. Port choice: it starts as an Amiga about four times an A500's speed (count 20480: cloud level
3, view level 5; `World viewer.cloud_level`, `view_level`); F7 and F8 change them as in the game.

### The lift view and the lift shaft

The lift view (0x1E7D0) watches the lift the vehicle was launched from (0x1E832, set at 0x10862): the camera
is 3000 west and 3000 north of it (x - 0xBB8, z + 0xBB8) at y -1000, and turns by the lift record's +$14
pitch 0xAA and +$16 heading 0xFD00 (set for every lift at 0x223A4) through 0x1E604 and 0x1EECE; it does not
follow the vehicle. Port: `Views.LIFT_PITCH`, `LIFT_HEADING`, the basis from `Aircraft.matrix_words`.

A lift below the ground (y > 0) gets its shaft drawn (0x1D468): shape 71 (type -0x258), the one-sided walls,
and shape 70 (type -0x260), ground-coloured faces round the mouth that cover whatever the painter drew
there. Both are drawn without a matrix of their own (a6 = -1, 0x1F636), so the draw list is picked by
octant: k = 4 (x >= 0) + 2 (y >= 0) + (z >= 0) of the object less the camera, in game axes. Port: each list
is its own mesh (`Shapes.for_list`) and the octant picks one each frame; with a depth buffer the skirt is
not needed, so it is left hidden and the walls are clipped to the mouth instead (a fragment whose ray from
the camera crosses the ground outside the 3000-unit square is dropped). Since the game draws a lift after
the ground surfaces, a road or runway does not cover a lowered lift: the port keeps the lowered lifts'
mouths in global shader parameters (`lift_mouth_0`..`8`, declared in project.godot) and map faces lying on
the ground leave those squares out.

Port choice (milestone 56, `Display`, `World viewer._apply_resolution`): the screens are laid out at 320 x 200 and
scaled to the window (stretch mode canvas_items, aspect kept, nearest-neighbour textures). The two 3D views,
the full screen and the cockpit's 320 x 109 window, are drawn into render targets of that size times a factor
(F11: 1, 2, 3, 4, or the window's own scale; kept in user://display.cfg) and shown over the layout (linear
filtering above 1x). Each target has its own horizon (0x6BE) at its size, the centre and focal length scaled.
The fill patterns stay at the original's pixel: the shader divides the viewport by the global `pixel_scale`
(the factor) before the screen word and row arithmetic and before d5, so a pattern cell is one original pixel
whatever the factor, and the blitter test (shot_patterns) still matches pixel for pixel at 1x. Godot 4.3's
Compatibility renderer has no 3D resolution scaling, hence the render targets.

Port choice (milestone 57, `Display.far_view`, Ctrl+F8, on by default): the far view puts the game's limits aside
(F8's per-shape +$28 distance and the near/far cell spiral) for one distance, and adds fog: from FOG_START
(1,200,000 game units, about where the game's farthest cells end) to FOG_END (3,000,000) a polygon's colour
goes over to the backdrop behind it, the horizon's ground colour below the game's horizon line (0x6BE: 5000
ahead at -(y >> 9) - 0x39 from the eye) and the sky's above, so far things fade into the scenery; objects
whose origin is past 1.5 x FOG_END are not drawn. Shader globals fog_on, fog_start, fog_end, fog_sky,
fog_ground, horizon_slope (set each frame for the camera on show). Off, the game's own limits as above.

Port addition (milestone 58, `Compass`, `World viewer._compass_frame`, N; `Display.compass`, on by default): a
compass strip, 150 x 9 pixels of the 320 x 200 layout at the top centre (row 10, under the cockpit's clock bar),
180 degrees across, for the camera on show in every 3D view and the tower watch. Its bearing is the game's
HEADING sense (0 north, +z; 90 east, +x). Ticks every 15 degrees, N E S W in the small font (0x27FCA + code x 6,
N in the HUD colour). Markers within range: enemy units (combat units, 800,000), enemy-held structures (classes
16-31), our control towers (class 0), fuel and teleport pods (1,200,000); bigger and brighter when nearer, the
one nearest the centre within 6 degrees bracketed. Not in the game. Milestone 62: in an aircraft's cockpit view the strip moves up to
row 0 where the canopy leaves room above its frame (the first opaque row of the cockpit overlay in the
strip's columns, worked out once a design); where the frame comes too close for the notch under the
strip (designs 6 and 7), the notch is drawn inside it. Designs 5 and 8 and the other views keep row 10.

Port addition (milestone 62, `World viewer._auto_target`, `TARGETING`): a modern flight sim's targeting
over the game's own target (+$94) and lock. In the cockpit view, every enemy unit on the radar's list
(Cockpit.targets, the things inside its box) that is ahead and inside the window gets a white box,
sized by distance. The one within the armed weapon's reach (`Combat.weapon_reach`: laser (its speed +
ours) x life; rockets and missiles their flight stepped through from our speed: rockets 0x13CF2, +100
a frame, at the top -100 after the 20 boost frames; missiles 0x1A7DA, 12 frames of +100 then life
frames of 50 toward top + 0x6A4, which for the stores' missile is only about 34,000 units; shells
speed x 40) and nearest the window's centre
becomes the target, as T would make it, and its box is green. With a missile armed a diamond is drawn
where the game's lock icon is (it slides onto the target 4 pixels a frame and sets the lock on arrival,
0x1CD3C); the diamond and the box turn red once the lock is set and a missile is ready (rounds left,
reload done). A missile fired (`Combat.fired_at`) keeps that target (sticky), as does a T / Shift+T
pick, until it dies or leaves the window; then the automatic picking starts again. The missile homes
on its target wherever it goes, in view or not (0x1A7DA). The game's own target box and icon sprites
are not drawn while this is on.

Port addition (milestone 63, `Combat._port_message`, `Cockpit.note`, `KILL_MESSAGES`): HUD messages,
centred in the window one text row above the weapon's name, in the HUD colour, for 50 frames (blinking
for the last eight). A computer vehicle destroyed by one of our shots (records 0-19, a direct hit
0x17818 or a blast 0x18352) gives "<KIND> DESTROYED" (AIRCRAFT, HOVER CRAFT, TANK, PATROL, CRUISE
MISSILE, TURRET). Each missile we fire is followed: when it is spent, one that hit its target without
destroying it gives TARGET HIT; one that ran out of time, struck the ground or hit something else gives
MISSILE MISSED, unless its target was destroyed meanwhile by something else (a falling wreck counts as
destroyed here, though the game's own checks still treat it as there). The game has no such messages.
The vehicle's own message line (channel 0, at the record's +$2C) is at the top of the screen in some
cockpits; while it shows there the compass strip goes back down to row 10.

Port addition (milestone 65, `Backdrop`, `Display.ground_texture`, Ctrl+F7, on by default): a textured
desert ground. The horizon backdrop (0x6BE's fill, as above) gets a shader: each pixel the horizon made
ground sends a ray from the camera; where it meets level ground (y 0) a seamless sand texture is
sampled at two scales, 131,072 game units across (colour drifts) and 16,384 near the camera (grain,
gone by 120,000), and multiplied into the game's ground colour over the texture's mean, so the palette
(day, dusk, night) still sets the colour. With the far view it fades into the fog's ground colour as
objects do; rays above the true horizon (the game's line sits a little above it) take that colour.
The 3D world is drawn over the backdrop as before. While it is on, 0xEAA4's ground marks (the dots
on a lattice every 0x8000, EORed into plane 2: blue on the ground) are left out; the stars are kept.
The texture (textures/desert_ground.png, 1024 x 1024) is made by tools/make_desert.py: spectral
fractal noise (tiles exactly), wind ripples, gravel patches and small stones; no outside source.

Port addition (milestone 66, `Backdrop`, `Display.sky_texture`, Ctrl+F6, on by default): a textured
sky on the same backdrop. The pixels the horizon filled with the sky colour get that colour at the
horizon, deepening to 0.72 of it straight up, and a high cloud deck: where the pixel's ray meets a
plane 400,000 game units up, a seamless cloud texture 1,600,000 across is sampled (textures/
sky_clouds.png from tools/make_sky.py: spectral noise drawn out along one axis; R cover, G shading),
so the deck slides past as the camera moves. The cloud is the sky colour lightened by the sky's own
brightness, so it is faint at dusk and gone at night (the stars, 0xEA20, still show), and it thins
into the haze from 1,350,000 to 9,000,000 along the ray. With the far view the base is the fog's sky
colour. The game's own clouds (shapes in the world, 0x1C960, F7) are drawn over it as before.

Port fix (milestone 67, `Views.blend`, `_between`): the views turn smoothly between game frames. The
game turns the external views' direction (+$A0) and the cockpit's look (+$1C) once a frame
(Views.tick, an eighth of the way a frame); the port draws at the display's rate and blends the vehicle
between game frames, so with the angles unblended the camera stepped 10 times a second while the
vehicle, centred, stayed smooth: the background juddered in any turn. The angles are now kept a frame
back (prev_dir, prev_look) and blended the short way round; snaps (Shift with ; ', the keypad) set both.
The ground vehicle's height (+$xx, `altitude`) is blended too (`prev_altitude`). Test: shot_smooth.

Port addition (milestone 67, `Display.rock_texture`, Ctrl+F5, on by default): textured hills. The
hills are scenery shapes 132-143 (12,000 to 50,000 game units across, thousands placed, their faces
dithered in the browns by routines 1 and 4; 128-131 are small scenery and keep their fills). With the
option on, their materials (World viewer.HILL_SHAPES, the shapes' shader `terrain`) drop the dither:
each face takes its fill's two colours mixed in their share (from the palette as it is now, so time of
day still applies) and is scaled by a detail texture projected from three sides in world space
(textures/rock_detail.png, tools/make_rock.py: R sandstone beds, G fractured rock, B scree; one
repeat 12,000 game units). Each hill mixes the three its own way by a hash of where it stands, and
scree gathers below 4,000 up and on flat tops. Fix found on the way: `Shapes.fill` took a two-row
dither's planes from word bits 0-4 (bits 2-4 are the routine number) where the game and the shader
use bits 0, 1, 14 and 15; the commonest colour mostly came out right, the second did not.

Port addition (milestone 68, with `Display.ground_texture`, Ctrl+F7): the ground surfaces (section 2
of the map) textured in place of their dither and plain colours, by shape (World viewer.SURFACE_KINDS,
the shapes' shader `surface_kind`; textures/surface_detail.png from tools/make_surface.py: R tarmac,
G ripples, B blotches; one repeat 16,000 game units):
  1 roads and runways (87-100: fill 0x8000, colour 0; markings 0xC403, colour 1, kept nearly plain):
    tarmac grain, cracks and patch repairs, lifted a little off black.
  2 water (102-119: 0x7000, colour 12; area types 0-4): two ripple samples drifting against each other
    (TIME), with a few glints.
  3 the large ground patches (78, 80, 82: 1,400 placed; dithers 0xD147 and 0xCD07, two solid colours)
  4 the pads (84-86, dithered): the fill's two colours meet in blotches in the dither's share; where the
    two are far apart (black and white, a dither for grey) their mixed tone with grain instead. Single
    colour faces get a wash and grain.
Line segments (no fill word) are left as they are. Test: shot_surface.

Port addition (milestone 69, `Display.structure_texture`, Ctrl+F4, on by default): textured structures.
The structures are section 1 of the map: shapes 144-201 and the flat 72 and 180 (about 500 placed;
greys 2-4 mostly, colours 6, 7, 9, 11-14, black 0; two-row dithers between greys on about half).
With the option on their materials (the shapes' shader `structure`) drop the dither, each face taking
its fill's mixed tone from the palette as it is now, and add detail projected from three sides in world
space (textures/structure_detail.png from tools/make_structure.py: R cast concrete panels with joints,
board marks and stains running down; G metal plate with lapped seams and rivets; B corrugated sheet
with rust streaks; one repeat 2,400 game units). Which, by the face: grey walls and floors concrete;
grey faces facing up above the ground (roofs) corrugated sheet; coloured faces (saturation over 0.15)
painted plate (sheet on top); near-black faces (doors, windows, vents) dark metal with a little sheen.
The small structures (under 600 across: 146, 150, 179, 201) are metal all over (`SMALL_STRUCTURES`).
Also: the ground surfaces' blotches (milestone 68) now only join two colours that are close (distance
under 0.14 to 0.24); a grey and yellow-green dither (a base's hardstanding) gives its mixed tone.

Port addition (milestone 70, `Display.vehicle_texture`, Ctrl+F3, on by default): textured vehicles.
The player's vehicle, the enemy's units and our other vehicles out on the map get their own copies of
their shapes' materials (World viewer._skin_vehicle; shots, blasts and smoke keep the shared ones)
with the shader's `vehicle` set. The dither goes (a face takes its fill's mixed tone from the palette
as it is now) and the detail is projected from three sides in the model's own space, so it rides
with the vehicle (structure_detail.png's metal plate, G; one repeat 650 game units). By the face:
blue (colours 9, 0xAAAAFF, and 12, 0x1155AA: canopies and windows, often dithered with grey) is
glass: darkened, reflecting a sky-to-ground gradient by the view direction (more at a glancing
angle), with a highlight band; near-black (13 and 0: tracks, tyres, vents, barrels) dark rubber and
metal; the rest metal plate with a soft sheen from a light above. At the game's own 320 x 200 a
vehicle is a few dozen pixels across and the plate detail mostly melts into the mipmaps; it shows
from 2x up.

Clouds (0x1C960, with each map cell drawn): the cell's entry in 0x1CAAE, by (((cell >> 5) & 0xF8) + cell)
& 0x3F, is a count and a list offset (lists from 0x1CAAE + 0x80, 14 bytes: type offset word, x, y, z longs,
cell-local); count - level + 1 of them are drawn. At level 5 (the default) there are none.

Port key change (ground vehicles, `World viewer.GROUND_THROTTLE_STEP`): W / S (the cursor keys, + / -)
move the wanted speed by 0x30 a game frame instead of the game's full stick (127 added to +$B6 each
frame, 0 to full 0x400 in 8 frames, under a second at 10 frames a second, so it acted as on / off);
full speed now takes about two seconds of holding, so a speed can be set (shot_realkeys). A hit's steering pull
(0xFD36) is scaled with it.

Port key change (aircraft): A and D work the rudder and "," "." bank (the game's < > are the rudder and the
cursor keys bank), so the mouse's bank and pitch and WASD's rudder can be used together; the arrow keys
still bank (shot_planekeys).

Port: C only shows the message and the CONFIG icon (the keyboard always works; the game's own mouse and
joystick modes are not done). The port adds its own mouse control instead (milestone 55, `World viewer`
"Mouse control"): while driving, the right button held captures the pointer and the movement since the last
game frame becomes a stick value (12.7 a pixel, added to the keys' and held to 127): sideways the turn, up and
down an aircraft's pitch (up = nose down, as a stick; MOUSE_INVERT_Y) or a ground vehicle's gun (24 a frame at full, the keys' Tab / Caps
Lock move 8); a right click without moving (under 6 pixels and 350 ms) works the highlighted entry as S (E),
the left button fires as the fire button, the wheel steps the payload list (down as W (Q), up backwards);
F8 compares +$28 box-wise as the game does (0x1F566: each of |dx|, |dy|, |dz| against it) and culls by map
cell: the cells are the spiral at 0x1C688 (37 entries), and per level 0x1C71C gives (near-1, far-1)
[(0,-1),(0,7),(8,-1),(8,11),(20,-1),(20,3),(24,-1),(24,11),(36,-1)]; near cells draw everything, far cells
(flag 0x1C888) only surfaces and clouds. The port does this in the shape shader (uniforms draw_limit,
map_kind, near_n, far_n, a 7x7 spiral rank) with a material copy per node; MultiMesh custom data is not
used, since in the compatibility renderer it turned the vertex colours black. F10 (0x4286) rebuilds the
shape table 0x113214 from list 0x50806 (high) or 0x50B70 (low) via 0x2320A, and 0x23274 copies +$1A / +$22
from the high shapes so collisions don't change; 0x42BC then sets entries 62-67 (types -0x338..-0x324) by the
clock: day if "06:3" <= "HH:M" < "21:2", shapes 95/96/97 high by day, 120/121/122 low, 123/124/125 at
night (also called on entering the 3D view, 0x10646 / 0x12E0E, and at 0x1FBF6). The port swaps the drawn
shape ids the same way (`WorldMap.set_detail`) and rebuilds the scene; H colours the sight sprites; the settings are kept between
visits to the 3D view.

### Saving (0x232D8)

SAVE GAME / LOAD GAME panel: boxes (98,40) 140x130 colour 17, (100,42) colour 19, the list (119,63) colour
20, the name line (119,135) colour 23; texts in the 8x8 printer (0x5188, font 0x27E8A): the title at
(132,50), " SAVE | CANCEL " (110,154), eight 12-character slot names at (120, 64 + 8k) (selected 0x9F, others
0x0A), the edit line at (120,136) with the cursor character in 0x9F. Keys (0x23454): Return, Backspace,
Delete (clear), cursor keys, A-Z 0-9 space - _ . Clicks: the list picks a slot (copying its name), the name
line moves the cursor. The game writes its memory out with the names in AG2.DIR and the state in AG2SAVE.0-7,
and relocates pointers on load (0x23954); the port saves the strategy state and the structures' state as
values (`Strategy.save_state`, Godot's own variant format, user://saves), including which launch site the
game kept so the map is rebuilt the same way, and the 3D world (`WorldSave`): every script variable of
records 0-53 (our six vehicles with their damage, shields, system damage and rounds; the computer's ten
units; the shots in flight), the directors' counters (Enemy), the combat's own counters, each slot's running
vehicle (its sim, so an aircraft in the air stays up) and the wrecks of the vehicles nobody drives. Links
are kept as references (a record by slot or index, a structure by index, a rendezvous point by value) and
made again on load, with each turret or patrol back as its structure's unit.

### The two-player serial link (0xFA36, 0xFB9E..0x10672)

One campaign on both machines, run in step: every pass each sends its stick and buttons (0xFE78: code 2, or 0x82
with fire, then the four stick and throttle bytes, from 0x1D1F2 / 0x1D1FA) and, as they happen, codes for what the
player did (0xFAE2, nothing without a link: 0xFCF8 clear). The reader (0xFED6) takes codes until the other's stick has
come (57 of them, table 0xFEF6; more is "SYNC COMMAND ERROR", none for 150 blanks "SYNC TIME OUT ERROR", 0xFCA8 on)
and then the pass runs with both. Both use the same random table position (0x2483E, sent at the start).
- 2 PLAYERS sends code 0x0A with the checksum of a loaded save (0x23AEA), the random position, the four difficulty
  words and the testers' flag; 0x10578 refuses a different save, answers, and the game starts when both have clicked.
- 0xFCFC is the slot the other drives, 0xFEAA its record; 0xFCFA a slot it is about to take. Neither can be picked
  (0x1205E, 0x16E3A, 0x114D6). The slot buttons' overlay 0x207C42 is on the slot 0xFCFC (0x1B790, from 0x11B88).
- The second player's words are 0x1D204..0x1D210, its burst 0x1D210, fire 0x1D20C, flare 0x1D20F, refuel 0x1D20E.
- Shots: 0-9 and 10-19 (0x11172A), except teleport and fuel pods (0x1AB7E, 0x1AB86). No time factor (0x20B60).
- Pause (0x10304) shows "Player 2 Game paused". 0x1038E compares position bytes and sets 0x24514 when they differ.
The port works another way (one machine runs the world, `scripts/net.gd`).

## Roadmap

1. Shape format: done (model viewer). Still open: fill routines, header fields, which draw list is used when.
2. Map: done (world viewer). Still open: structure classes, player start, sky and ground colours.
3. Renderer: original field of view, sky/ground colours and day-to-night palettes done in the world viewer. The horizon (0x6BE) and the fill patterns (routines 1, 4, 5, 7) done (milestone 46); F8 cells and F10 detail tables done.
4. Vehicles: all nine vehicle types are controllable; the aircraft autopilot is ported. Fuel, fuel and load weight, system damage done. The fixed-wing attitude in the game's integer arithmetic done (milestone 45).
5. Weapons, damage, enemy behaviour: player weapons, hits, damage, shields, ground defences, the strategic directors and all computer unit states done. System damage and structure shapes done. The 0x10FD90 base list done.
6. Strategy layer: data model (sites, manufacture, research, recycling, clock, rocket race, missions), the text
   printers, the hub, manufacture, R&D, hangar and OPS screens, loadouts, launching from the lifts, the
   message log, slot routes with the TACT / NAV panel, the ground autopilot, vehicles running on their own,
   the cockpit keys, the cockpit frame with its dials and radar, and saving done. Open: the rest of the
   cockpit (lights, payload and target panels, small screen, views), the cockpit functions behind the
   unported keys. The end sequences (AG2EXTRO), the tower watch and the controller icon done.
7. Sound: the 3D world's sound and speech, and the intro's and end sequences' sound, done.
8. Enhancements, behind options so the 1:1 mode stays intact.
