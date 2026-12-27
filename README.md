# Armour-Geddon II remake

An unofficial remake of Armour-Geddon II: Codename Hellfire (Psygnosis, 1994, Amiga) in Godot 4,
for Windows, Linux and the Steam Deck, built by reverse-engineering the original program.

- The whole original game: the campaign, its missions, research and manufacturing, nine vehicles to drive and
  fly, the intro and both endings.
- The original look, or a modern one with new models, lighting, weather and effects (Ctrl+F2 switches).
- A sharp HUD with a radar, names and mission markers; keyboard and mouse or a game pad throughout.
- Two-player co-op over a network.

**You need your own copy of the original game.** None of its files are here, and the remake does not run without them:
see "The original game's files" below.

This is a fan project, not connected with or endorsed by the game's authors, publisher or rights holders.


[![Watch the port in action on YouTube](https://img.youtube.com/vi/qA2MvH8hKK4/hqdefault.jpg)](https://youtu.be/qA2MvH8hKK4)
[▶ Watch on YouTube](https://youtu.be/qA2MvH8hKK4)

## The original game's files

Take the files out of your own disks' ADF images (`tools/adf.py` does it) and put them in a folder named `original`,
beside `godot/`, or beside the program in an exported build:

`AG2.EXE`, `AG2`, `AG2INTRO`, `AG2EXTRO`, `themap.68k`, and all the `.SQ3` and `.CD` files.

Started without them, the game says what is missing and where it goes. "Which game files", at the end, says which version of `AG2.EXE` works.

## Keyboard and mouse

**Getting going:** pick a difficulty and click **1 PLAYER**. Click **EQUIP** for the hangar, drag a vehicle from the left
box to the right one, drag weapons onto it, then click one of the three lifts at the top. Once you are up, press `\`
to start the engine, then `Q` and `E` to pick and arm a weapon: nothing is armed at the start.

### Driving and flying

| | Tanks and other ground vehicles | Aircraft |
|---|---|---|
| `W` / `S` | Raise / lower the set speed | Nose down / up |
| `A` / `D` | Turn | Rudder |
| `+` / `-` | Raise / lower the set speed | Throttle |
| `←` / `→` | Turn | Bank (also `,` and `.`) |
| Hold right mouse button and move | Turn; the two tanks' guns go up and down too | Bank, nose up and down |
| `Tab` / `Caps Lock` | Gun up / down (the two tanks only) | |

| Key | What it does |
|---|---|
| `\` | Engine on or off |
| `Backspace` | Brake on or off |
| `L` | Take the lift down into the base (stand still on a free lift) |
| `F` (hold) | Refuel from a fuel pod close by |
| `Alt`+`A` | Autopilot to the next waypoint on your route, then home |
| `Ctrl`+`A` | Autopilot to the next vehicle with its beacon on |
| `Shift`+`A` | Autopilot off |
| `B` | Your beacon on or off |
| `F1`-`F6` | Switch to vehicle 1-6 |
| `P` | Pause |
| `Shift`+`Esc` | Self-destruct |

### Fighting

| Key | What it does |
|---|---|
| `Space` or left mouse button | Fire: one shot a press; the laser goes on while you hold it |
| `Q` or mouse wheel | Go through your weapons and equipment |
| `E` or a quick right click | Arm the one highlighted, or switch the equipment on or off |
| `T` / `Shift`+`T` | Next target / next building (the nearest your sight is picked for you) |
| `Right Alt` or `Right Ctrl` | Drop a flare against a missile |
| `Insert` / `Delete` | Raise / lower the shield charge |
| `V` | Switch the list between target, weapons and teleports |

**Missiles** need a lock: keep the target in view until its box turns red. **Teleports:** press `V` for the list, `Q` to pick a
pod, and `E` to go to it while you stand under another.

### What you see

![The outside view with its parts numbered](docs/images/hud.png)

1. Where you are, and where the current mission is, in the same coordinates as the briefing
2. The compass, with what lies ahead of you
3. Your weapons and equipment; green is armed
4. Names and distances of what is near your sight, with the target's health
5. Where your shots will go; it turns green when they would hit
6. Aim here to hit a moving target
7. The radar, with the way you face at the top
8. The target, your weapon, speed and heading
9. Throttle, fuel, shield charge and shields. The letters light up for engine, cloak, brake, radar warning, missile
   warning, beacon and autopilot

**On the radar:** red is enemy vehicles, pointing where they head; yellow is turrets and guns; orange is enemy buildings;
green is yours; a flashing pink dart is a missile coming at you. The green ring is your target, and arrows on the rim are
enemies further out.

### Views and display

| Key | What it does |
|---|---|
| `1` / `5` | Cockpit / the outside view above |
| `2`, `3`, `4` | Nose camera, satellite, behind your shot in flight |
| `6`, `7`, `8` | More outside views, fly-by |
| `9` | The target (`Shift`+`9`: from the target) |
| `` ` `` | From a base's control tower |
| `I` / `O` | Radar range in the cockpit; camera nearer / further outside |
| `N` / `Shift`+`N` | Compass / names on or off |
| `Ctrl`+`F2` | Modern look or the original's |
| `F11` | Sharper or coarser 3D picture |
| `Alt`+`Enter` | Full screen or window |

### Screens and saving

| Key | What it does |
|---|---|
| `Esc` | The operations screen (OPS) |
| `M` | The tactical map (TACT) |
| `Tab` on a screen | Back into the vehicle you left |
| `Ctrl`+`S` / `Ctrl`+`L` | Quick save / quick load (press it twice to load) |
| `S` / `L` on a screen | The save / load panel |

The screens work with the mouse. **To plan a route** on TACT, pick a vehicle with the six small buttons, click its base (H) on
the map, move the mouse and click again to place the waypoint. Click a waypoint to add another after it, or drag one to move it.
**To put a mine to work** on RESOURCE, drag it onto one of your factories. On MISSIONS, click the top or bottom half of the page
for the previous or next briefing; the one you looked at last is the one the HUD points to.

## Controller

Works with the Steam Deck and with Xbox-style and other pads. The keyboard and mouse keep working beside it.

![A controller with what each button does while driving or flying](docs/images/controller.svg)

- **R2** fires one shot a press; the laser goes on while you hold it. Holding it after a shell, rocket or missile follows the shot.
- **Weapons** picked with the D-pad are armed at once. Equipment, such as the cloak, is switched on and off with **R2**.
- **A** does whatever fits where you are: takes the lift down if you stand still on one, teleports if you are under a pod, or
  refuels from a fuel pod while you hold it.
- **The brake** on an aircraft: pull the right stick back on the ground with the throttle at zero.
- There is no pause button; the war goes on while you look at the screens, too.

### The L1 and R1 menus

Hold the button, point with either stick, and press **A**. Let go to close the menu.

![The L1 control menu and the R1 vehicle menu](docs/images/pad-menus.png)

- **L1**, from the top clockwise: engine, autopilot to the next waypoint, autopilot to the next beacon, autopilot off, quick
  save, quick load, modern or original look, names on or off. Start the engine here when you come up on the lift.
- **R1**: your six vehicles. A dimmed one with a small hangar beside it is not out yet, and takes you to the hangar.

### On the screens

| Button | What it does |
|---|---|
| Left stick | Move the pointer (right stick: slowly) |
| **A** | Click; hold to drag |
| **B** | Back |
| **L2** / **R2** | Previous / next screen |
| **L1** (hold) | Quick save and quick load |
| **R1** (hold) | The vehicle menu |
| **Start** / **Select** | OPS / the hangar |

- **Hangar and R&D:** a yellow highlight moves between the buttons instead of a pointer. In the hangar, **A** on the left box puts
  what it shows onto your vehicle, and **A** on something fitted takes it off again.
- **TACT map:** **Y** adds a waypoint at the pointer, **X** removes one, and holding **A** on one moves it. Pick the vehicle with the
  six small buttons first, or it plans for the one you last drove.

Every key, screen and setting, and how to play with **two players**, is in [docs/REFERENCE.md](docs/REFERENCE.md).

## Layout

| Folder | Contents |
|---|---|
| `godot/` | Godot 4.7 project (GDScript). Open `godot/project.godot`. |
| `original/` | Not included: the original game's files, which you supply. Read at run time; nothing original is embedded in the project. |
| `tools/` | Python reverse-engineering tools (ADF reader, executable loader, 68000 disassembler wrapper, SQ3 decoder). |
| `docs/` | `REFERENCE.md`: every control and feature in detail. `FORMATS.md`: everything learned so far about the files and the program. |

To run it from the source, install Godot 4.7 (the standard build), open `godot/project.godot` and press F5.

## Status

Milestone 1 (done): original files load in Godot; executable parsed and relocated; the six
.SQ3 screens decode pixel-for-pixel; palettes read from the executable.

Milestone 2 (done): all 208 original 3D shapes decoded and shown in a model viewer.

Milestone 3 (done): world map decoded; all 15041 objects placed in a fly-over world viewer.

Milestone 4 (done): world viewer uses the game's field of view, sky/ground colours and day-to-night palettes.

Milestone 5 (done): a tracked ground vehicle drivable in the world viewer, movement ported from the original (top speed and frame rate still placeholders).

Milestone 6 (done): original speed values for the three tracked vehicles, scenery collisions, smooth drawing between game frames; structure positions corrected.

Milestone 7 (done): wheeled transport and Hovajet movement ported; all five ground vehicles drivable.

Milestone 8 (done): the fighter's flight model ported (take-off, flight, stall, landing checks).

Milestone 9 (done): the bomber's flight model ported (same routine as the fighter with its own constants).

Milestone 10 (done): the Firefly jetheli and recon unit ported (own models); all nine vehicle types controllable.

Milestone 11 (done): one game clock for all vehicles; the original's frame timing traced (no limiter in the 3D view); the aircraft steer-to-target mode (autopilot) ported.

Milestone 12 (done): weapons, projectiles, hits, blast and shield damage, structure damage, and the ground defences (flak and missile turrets that come up when you enter an enemy-defended map cell).

Milestone 13 (done): the computer's own forces: attack waves, raids on structures and cruise missiles sent by the three strategic directors, units from enemy bases, and their aircraft, hover craft, tank and patrol behaviour and weapons.

Milestone 14 (done, first pass of the strategy layer): mines, factories and their supply chains, manufacturing, research, recycling, the game clock, the rocket race and the missions (briefings, targets, completion and the unlock chain) ported; the game's two text fonts; the strategy hub with the RESOURCE and MISSIONS views. Capturing enemy mines, factories and complexes and destroying mission targets work in the 3D world too.

Milestone 15 (done, first half of the second strategy pass): the manufacture and R&D screens with their rotating 3D item models, and save / load of the strategy state.

Milestone 16 (done): the hangar: six vehicle slots, vehicles and weapons dragged from the stores onto the hardpoints, and the lifts that send a vehicle into the 3D world with its real load. The screens now share one running game.

Milestone 17 (done): the OPS screen: the start menu with the difficulty presets and sliders, STATS, MESSAGES with the game's event log, a MAP view, SURRENDER, and the save disk.

Milestone 18 (done): vehicle routes: the TACT / NAV panel on the hub, and the autopilot following them in the 3D view, with the ground vehicles' obstacle avoidance.

Milestone 19 (done): every deployed vehicle runs each world pass, driven or not: put one on autopilot (Alt+A), leave it (F1-F6 for another slot, a test vehicle, or Esc / M to the screens) and it drives to its waypoint on its own, shown in the 3D view and on the hub map; one left rolling keeps going.

Milestone 20 (done): the 3D view's keys follow the game's key map and the manual (WASD for the cursor keys, Ctrl for the Amiga key): autopilot, beacons and homing on them, switching vehicles with F1-F6, Esc / M to the screens, pause, self destruct.

Milestone 21 (done, first cockpit pass): the cockpit view for all nine vehicles: the world in the game's 320x109 window from the pilot's eye, the instrument panel from the three cockpit pictures, the four dials (throttle, fuel, shield charge rate, shields) and the radar with its range; structures seen on the radar become known on the hub map.

Milestone 22 (done): engine (\), brake (Backspace) and target selection (T / Shift+T) from the radar, with the ECBRM, beacon and autopilot lights and the target blinking on the radar; missiles go for the chosen target.

Milestone 23 (done): the sight (target box, the icon drifting onto the target and the missile lock) and the small screen (V: target range and picture, payload list, teleports; Q/E move and arm).

Milestone 24 (done): the panel's compass tape, heading and decoy counter, the arrows pointing to the target, the waypoint and its range over the world, and the bomb sight.

Milestone 25 (done): the cockpit pieces over the world window: window and canopy frames, pillars and the top strip of each cockpit.

Milestone 26 (done): graphics: the dithered and patterned faces drawn as a grain in their two colours (or see-through grain for the masked ones, such as water), roads and fields no longer flicker where they overlap, and a narrower view (1.75 times closer in than the game's, `Cockpit.ZOOM`).

Milestone 27 (done): the rest of the cockpit: the game's two message channels printed in the cockpit (the old status line is off, F12), looking around, all the camera views (nose, satellite, weapon, three external, fly-by, target, tower), teleport pods (the first pod, the teleport list, teleporting, a bomber dropping one), the recycle pod and the self-firing mini missiles.

Milestone 28 (done): day and night in the 3D view: the world and the cockpit panel take the game's palettes for the time of day (twelve steps, dusk from 20:00, dawn from 06:00), the night sight turns the cockpit window green, and the satellite view has its own palette.

Milestone 29 (done): crashes and destruction: a vehicle shot to pieces tumbles (ground) or spirals or spins in (aircraft), bad landings collapse the undercarriage, skid or crash-land, Shift+Esc self-destructs; smoke, explosions, the cockpit shake and the game's messages, then the vehicle is lost and the operations screen opens.

Milestone 30 (done): lifts, fuel and the option keys: a launched vehicle rides up on its lift (lift view), L takes one back down into the base; the ground shake (off on roads, throttle halved in rivers); fuel burns, tanks first, and runs dry; fuel pods drop from aircraft, F picks one as second target (view with 0 / Shift+0) and Shift+F refuels from it; H (HUD colour), C (control mode), F7 (clouds), F8 (view level), F9 (time factor), F10 (resolution); pods on the tactical map.

Milestone 31 (done): fuel and load weight: the aircraft, rotorcraft and Hovajet get lighter as they burn fuel and use up their load (the mass word of the original, wrap-round included).

Milestone 32 (done): combat away from you: the computer's waves, patrols, turrets and shots go after all six of your vehicles, driven or not, and the fighting goes on while you are on the management screens; an undriven vehicle can be destroyed (wreck, log entry, slot emptied); your own shots can hit your other vehicles. The 3D view no longer runs the world twice a frame (the clock, pods and lifts were going double speed).

Milestone 33 (done): system damage: a hit that gets through the shields damages a random system, as in the original: the engine (lower top speed, dead after 8 hits), the power generator (less shield power), a fuel leak, the scanner (blanks out), the steering (pulls to one side, or wanders), or something on a hardpoint (weapons lose half their rounds, the night sight and cloaker are knocked out); "(n) HIT AND DAMAGED" is logged and the screen judders.

Milestone 34 (done): buildings change shape with their health, as in the original: damaged stages, rubble when destroyed, the captured shapes of a complex, the rocket growing on the launch site; a damaged base loses its lifts one by one (in an order chosen at the start) and gets them back as it is repaired; all structures slowly repair themselves; rubble collides as rubble.

Milestone 35 (done): the end of a game: when a rocket reaches 100 % the game ends at once, as in the original, and shows the loader's "Game over" card for the result (read from the AG2 loader file), then a new game waits on OPS. The animated end sequences (AG2EXTRO) are next.

Milestone 36 (done): saving the 3D world: a save now keeps everything in the world, as the original's does: your vehicles' damage, system damage, shields and rounds, aircraft in the air, the computer's units, turrets and shots in flight, wrecks in progress and the directors' counters.

Milestone 37 (done): sound, as the original makes it: every vehicle, shot and explosion near the camera sounds from its own sample (read from AG2.EXE), the four loudest on the Amiga's four channels (left, right, right, left), engines rising with speed and silent when off, Doppler as things fly past; the speech warnings (fuel low, out of fuel, nothing left to fire) and the lock click. The management screens are silent, as in the original.

Milestone 38 (done): the OPS MAP page, as the original draws it: the map square seen from the original's camera, which glides to a vehicle you follow and back; the relief, the grid or both (the view button); SPIN; the line figure before a game; sites, vehicles and units with their lines and symbols, shots as dots.

Milestone 39 (done): the player's targeting completed: the radar lists things in the original's order (your vehicles, the computer's, then the buildings cell by cell), so T can pick one of your own vehicles and missiles will lock onto it; Shift+B makes base ALPHA's tower the second target for the 0 views (always ALPHA, as in the original); ` steps through the bases and passes over destroyed control towers.

Milestone 40 (done): the end sequences, the tower watch and the controller icon. After the win or lose card the original's own end sequence plays from AG2EXTRO and its .CD files: the typed red texts, the animations (320 x 100 doubled, a palette per row) with their fades, and their sound effects on four channels; a key or click cuts it short. ` on OPS or TACT in a game watches the world from a base's control tower ("Tower View ALPHA"; ` the next tower, [ ] and the keypad to look round, F1-F6 into a vehicle, Esc back). The CONFIG page shows the controller icon, and clicking it or pressing C steps the control mode. Fixes found on the way: Shift on H, C, F, F7, F8 and F9 was the wrong way round (the game's key bytes are 0 while held), and the OPS MAP line figure belongs to a game in progress, not the start screen.

Milestone 41 (done): the intro. The game now starts with the original intro from AG2INTRO and its .CD files: the Psygnosis and title pictures, the story texts and the five animations with their sound, about two and a half minutes; any key or click skips to the OPS screen (or start with `-- --skip-intro`).

Milestone 42 (done): the rest of the cockpit. The two message lines now show the game's own texts at their own places ("VIEW LEVEL 3", "V3 WP-3 REACHED", "AUTOPILOT LOST", "BASE BADLY DAMAGED", "CRUISE MISSILE DETECTED", "TARGETS REMAINING 2", ...) and nothing the game doesn't say (no more port wordings like "BEACON ON"); Shift+V names your vehicle. A transport carrying building materials unloads them at a launch pad ("UNLOADING" / "EMPTY"). The target display draws the target as the game does, from your vehicle, in its own orientation. The night sight's greens wipe down the screen and back up, panel included. Shift+F1-F6 makes another vehicle the second target for the 0 views, and the radar range is kept per vehicle.

Milestone 43 (done): the remaining crashes and the detail tables. A vehicle destroyed on its lift is carried back down and recycled into the mine; a ground vehicle that stops in a river is lost ("DESTROYED IN WATER"); an aircraft touching down in water sinks; a class 55 booby trap throws the vehicle high into the air before it blows up ("THAT GUYS OUT OF HERE"). Vehicles nobody drives suffer the same. Clouds are white stipple as in the game. F8 draws by map cell and box distance as the game does; F10 swaps in the game's low-detail shapes and the day/night variants. A renderer bug that drew all world objects black is fixed.

Milestone 44 (done): the missing gameplay. Driving or flying into one of the enemy's fuel dumps (the three-drum structures) fills your main tank and uses the dump up. A fuel tank (Fatman) can be let go with fire: it tumbles down and explodes like a bomb, close enough to hurt a ground vehicle that drops it. Our own vehicles run into each other: slowly they just stop, faster they're destroyed ("DESTROYED IN VEHICULAR COLLISION"), and aircraft in the air go down in a mid-air collision. An aircraft that flies into scenery explodes ("DESTROYED AFTER COLLISION") instead of crash-landing, and a falling wreck that hits scenery explodes. A fire press that lets nothing go (a bomb too low, say) still lightens the vehicle by a round, as in the game.

Milestone 45 (done): the fighter and bomber now turn exactly as the game does. Their attitude is three angles and a fixed-point matrix, turned each frame through the game's own routine (0x16006) with its square root and arctangent table, and the forces go through the game's integer maths. Flying feels the same, but a given set of inputs now gives the game's numbers, including its small quirks (a lift that wraps above forward speed 4096, angles that read back a unit off).

Milestone 46 (done): the horizon and the fill patterns. The sky and the ground are now drawn the way the game draws them: a line through two points 5000 ahead, which sits a little above eye level on the ground and sinks as you climb, filled row by row with the game's own tables, clipping and quirks. The dithered and patterned faces (sand, fields, clouds, smoke) now show the game's real patterns from its memory, lined up with the screen and with each face's lowest row as the blitter does, instead of a random grain.

Milestone 47 (done): the structure classes' own code, and two fixes. The structure loader's class branches are all read: only control towers, factories, mines and complexes go in the game's 75-entry structure list, which the repairs, the raids and the cruise missiles all work through (the port had been using every structure); the lifts are not structures at all, so nothing bumps into them. The shapes in the hangar (stores window, vehicle box and floor) are now the right size: the game draws them with every depth quartered, four times as big as the port showed. And a laser now fires its beam shape instead of the laser gun model from the stores.

Milestone 48 (done): the wrecks of the vehicles nobody is driving now smoke. The 80 smoke puffs are one pool for every wreck, as in the game, moved once every world pass, so a fighter of another slot shot down in the distance trails its smoke while you drive. A puff now starts on the first colour of its list (the port had skipped it).

Milestone 49 (done): the hangar's models are turned the way the game turns them (its own matrix from the three angles), so the vehicle in the box under the armament slots faces its nose hardpoint, and the vehicle on the floor and the item in the stores window turn as in the game.

Milestone 50 (done): the 3D world is seen at the game's real scale. Every in-world view has a focal length of 159 pixels (the port had read it as 99 and zoomed in 1.75 times), so the view is narrower and flatter and shows more of the distant mountains, and the hangar's views use their own focal lengths. The cloud and view levels start where a fast Amiga starts them (the game sets them from a speed test at start-up), so there are clouds and more distant objects from the start. The lift view now looks from where the game puts it, and a lowered lift shows its shaft through the mouth, with no road or runway painted over it.

Milestone 51 (done): the hangar's slot buttons and vehicle plan. The six buttons under the arrows now show what the game shows: the vehicle's icon in a filled slot, "NA" in an empty one, a lit icon for the slot on show and a mark on the one you are driving. The vehicle box draws the vehicle as the game does, a green hidden-line plan seen from above with the hardpoint icons on it, instead of a shaded model.

Milestone 52 (done): the cockpit HUD. In the cockpit view the speed figure sits at the top right, aircraft also show their height, and the selected weapon's name and sight are drawn as the game draws them (the laser's red circle, a cross with nothing selected; a turret gun's sight follows the gun), all under the canopy frame and in the H key's colour. The outside views name themselves at the top left ("Lift View", "External View 1", ...) and show the VELOCITY / HEADING line along the bottom, with ALTITUDE for aircraft, in white. Near the ground the game's lattice of ground marks is drawn for a sense of speed.

Milestone 53 (done): buildings stand on the ground again. Since milestone 47 every structure was drawn with its middle at ground level, so the control tower and the rest were sunk by half their height; they now stand on their bases as in the game.

Milestone 54 (done): the rest of the HUD. Aircraft show the game's scrolling height ladder down the left of the canopy, a tape of marks with figures that count down past a fixed pointer, and the nose camera (key 2) has its sight at the centre of the screen: the selected weapon's mark, or the cross.

Milestone 55 (done): mouse control. While driving, hold the right mouse button and move the mouse to steer, MMO style: sideways turns, up and down pitches an aircraft or moves a tank's gun. A quick right click arms the highlighted weapon, the left button fires and the wheel scrolls through the payload. The keys still work alongside.

Milestone 56 (done): adjustable resolution. The window scales freely (the 320 x 200 screens keep their proportions and sharp pixels), Alt+Enter goes full screen, and F11 picks how finely the 3D world is drawn: the original 320 x 200, 2x, 3x, 4x, or as fine as the window. Polygon edges and the horizon get sharp while the dither patterns keep the size of an original pixel, so the look stays the game's.

Milestone 57 (done): the far view with fog. Objects are drawn well past the game's own limits and fade into the sky and ground with distance, so they come in gradually instead of popping in, and the far world is hidden in haze rather than all on show. Ctrl+F8 switches back to the original's view distance.

Milestone 58 (done): a compass strip. Across the top of every 3D view (N switches it off and on), it shows the view's bearing with N, E, S and W and a tick every 15 degrees, and marks what is near and in front: enemy units (red), enemy-held structures (orange), our bases (green), fuel pods (blue) and teleport pods (violet). Nearer marks are bigger and brighter, and the one you are facing is bracketed.

Milestone 59 (done): smoke trails and stars. Rockets, mini rockets, homing and cruise missiles leave the game's trails of smoke, and damaged enemy aircraft and hover craft smoke on their way home. What the roadmap had down as lines near the bases turned out to be the night sky: the game plots up to 40 stars, coming out from 20:00 and fading by 07:40, and leaves out the ground marks on a dark night.

Milestone 60 (done): the vehicles nobody is driving crash their landings. An aircraft left to itself that comes down too hard, lands banked or at the wrong pitch, or runs along the ground too fast is wrecked as the driven one would be (a heavy landing, a crash landing, a collapsed undercarriage), with its log message, instead of being put back on the ground.

Milestone 61 (done): the OPS map page is complete, with the smoke of wrecks and missiles shown as dots and the relief's draw-distance check, and the vehicles in the hangar and the other screens' windows have their right colours (the game draws them in the screen's upper sixteen colours, with their dither patterns).

Milestone 62 (done): targeting like a modern flight sim. In the cockpit, enemy units on the radar and in view get white boxes; the one within your weapon's reach and nearest the centre is picked as the target, with a green box. With a missile armed a green diamond slides onto it, and the box and diamond turn red once the missile is locked and ready. After you fire, that target stays picked until it dies or leaves the view. The OPS map can be turned by dragging it with the mouse and no longer spills over the sides of its frame, and in aircraft the compass strip sits higher, clear of the canopy frame.

Milestone 63 (done): HUD messages. Destroying an enemy shows what it was (AIRCRAFT DESTROYED, TANK DESTROYED and so on) in the middle of the HUD, and every missile you fire reports TARGET HIT if it damaged its target without killing it, or MISSILE MISSED if it ran out of time or hit something else. The green target box now only appears within the missile's real range, which is short (about 34,000 units: it starts at your speed and only reaches top speed late in its 28 frames of flight).

Milestone 64 (done): in ground vehicles W and S raise and lower the set speed gradually (about two seconds from stop to full), so you can pick a speed rather than only full or stop.

Milestone 65 (done): a textured desert ground. The ground below the horizon is sand with drifts of colour, wind ripples, gravel and small stones, in place of the plain colour and the lattice of blue marks the game drew for a sense of speed; it still follows the time of day and fades into the fog. Ctrl+F7 switches back to the original's ground.

Milestone 66 (done): a textured sky. The sky deepens from the horizon colour to a richer blue overhead, with a high deck of wispy cloud that drifts past as you move, fades into the haze toward the horizon, and dims away at dusk and night so the stars still show. The game's own clouds are drawn in front as before. Ctrl+F6 switches back to the original's plain sky.

Milestone 67 (done): the external and cockpit views turn smoothly between game frames, so the background no longer judders when you turn; and textured hills in place of the dithering, with sandstone beds, fractured rock and scree mixed differently on each hill, in the game's own colours. Ctrl+F5 switches back to the original's dithered hills.

Milestone 68 (done): the rest of the ground textured. Roads and runways are worn tarmac with their markings, rivers and lakes ripple gently, the large dithered ground patches become natural clumps of their two colours, and the pads are grained concrete. Ctrl+F7 switches all of the ground, surfaces included, back to the original.

Milestone 69 (done): textured structures. Buildings lose their dithering: walls and floors are cast concrete with panel joints and rain stains, roofs corrugated sheet, coloured parts painted metal plate with seams and rivets, doors and windows dark metal, and small structures such as fuel tanks metal all over, all in the game's own colours. Ctrl+F4 switches back to the original's fills.

Milestone 70 (done): textured vehicles. Your vehicles and the enemy's lose their dithering: bodywork is metal plate with seams, rivets and a soft sheen, canopies and windows are glass that reflects the sky, and tracks, tyres and vents are dark rubber and metal, all in the game's own colours and riding with the vehicle as it moves. Ctrl+F3 switches back to the original's fills.

Weapons and explosions (port only, the modern look; Ctrl+F2 or L1 for the original's): every weapon, store and pod has a model of its own (`models/weapons.gd`, in the stores' windows too); our bolts are cyan and the computer's red; explosions are fire, smoke, sparks and dust, sized by what blew up, with a burnt mark left on the ground; rockets and missiles trail smoke, and wrecks burn on their way down (`scripts/effects.gd`). Shots, the computer's units and our vehicles nobody drives move smoothly between game frames in both looks, the target boxes, the lock diamond and the lead mark with them. What hits, how far a blast reaches and when are the game's own as before.

Steam Deck (port only): a native Linux build runs on the Deck at 60 fps with the modern look. The project's renderer is set to Compatibility (`project.godot`); Forward+ stays available with `--rendering-method forward_plus`. The "Steam Deck" export preset (`godot/export_presets.cfg`, Linux x86_64, the test scripts left out) makes `ArmourGeddon2.x86_64`; put the `original` folder beside it. `build/ArmourGeddon2-SteamDeck.tar.gz` holds a build with start scripts (`start.sh`: modern look, full screen; `start_lite.sh`: the 3D at 2x; `start_original.sh`: the original look; `start_full.sh`: Forward+). In the modern look the sculpted hills (about 1,400 triangles each) are drawn only within 3.8 km of the camera (`WorldViewer.HILL_NEAR`), the original shapes beyond; the buildings likewise have plain forms beyond 1.5 km (`BUILDING_NEAR`), and nothing distant casts shadows; all the hills sculpted was some 87 million triangles a frame with shadows, 10 fps on the Deck.

Two players (port, 22 December 2026): the original's 2 PLAYERS over a home network or the internet; see 7 above.

Next: see the roadmap in `docs/FORMATS.md`.

## Which game files

`original/AG2.EXE` comes from the disk image marked `[cr CLS][f CLS]` (md5 `1dbc83bc834de7e967b6652c5ff4c6a8`).
The `[cr CLS]` Disk 2 image without `[f CLS]` holds a damaged AG2.EXE (md5 `a51aae38...`) that cannot load; do not use it.
The end-of-game card is read from the loader program `AG2` from the same disks (optional: without it the card is blank).
