# Picking the work up in a new session

Read `README.md` (status, controls) and `docs/FORMATS.md` (everything reverse-engineered so far) first.

## Rebuilding the working files

The disassembly is not stored; it is rebuilt from `original/AG2.EXE`:

    pip install capstone pillow numpy
    cd tools
    python load.py          # writes ag2.img (relocated memory image), code.s and chipcode.s

Addresses in `code.s` and in `FORMATS.md` are the same: code and data at 0, bss at 0x100000,
chip data at 0x200000, chip bss at 0x300000. `shapes.py` and `shape_sheet.py` decode and draw the 3D
shapes, `sq3.py` decodes the screens, `adf.py` extracts files from ADF disk images.

## Testing the Godot project without a screen

Godot 4.7 (standard build). From the `godot` folder:

    godot --headless --import
    godot --headless -s scripts/selftest.gd                               # screens
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_world.gd # world views
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_drive.gd # ground vehicles + collision
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_fly.gd        # fighter flight
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_fly.gd -- 5   # bomber flight
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_vtol.gd       # jetheli and recon unit
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_autopilot.gd  # clock + autopilot, all aircraft
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_combat.gd     # weapons, damage, turrets
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_combat_view.gd [-- close]  # fight screenshot
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_enemy.gd      # computer units, directors
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_enemy_view.gd # enemy hover craft screenshot
    godot --headless -s scripts/shot_strategy.gd                                # economy, research, missions, captures
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_strategy_view.gd # hub screenshots
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_screens.gd      # manufacture, R&D, save / load
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_hangar.gd       # hangar, loadouts, lift launch
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_ops.gd          # OPS: start menu, STATS, MESSAGES, MAP, surrender
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_nav.gd          # routes on the hub, ground autopilot
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_input.gd        # real clicks through the window
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_convoy.gd       # vehicles nobody drives: autopilot, rolling, hub, save
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_keys.gd         # cockpit keys, Esc / M / F1-F6 between screens
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_realkeys.gd     # the same keys through Godot's input, held keys too; the ground throttle stepping 0x30 a frame
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_cockpit.gd      # cockpit view, panel, dials, radar for all nine vehicles
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_engine.gd       # engine, brake, T / Shift+T targets, the lights
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_sight.gd        # sight, missile lock, small screen (V / Q / E)
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_instruments.gd  # compass, heading, decoys, arrows, waypoint text, bomb sight
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_views.gd        # messages, look-around, views, teleport pods, recycle pod, mini missiles
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_daylight.gd     # day / night palettes, night sight, satellite palette
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_wreck.gd        # crash and destruction sequences, smoke, shake, self destruct
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_lift.gd         # launch lift ride and lift view, ground shake, L retrieves into the base
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_fuel.gd         # fuel burn, tanks, running dry, fuel pods, F / Shift+F, views 0 / Shift+0
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_away.gd         # combat against the vehicles nobody drives, in the 3D view and on the screens
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_damage.gd       # system damage: the 16 cases, engine, generator, leak, steering, scanner, hardpoints, screen shake
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_buildings.gd    # structure shapes by health: damage, rubble, a base's lifts, repair, capture, save
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_ending.gd       # the end of a game: their rocket on the screens, ours in the 3D view, the cards, a new game
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_saveworld.gd    # the 3D world in a save: records, units, shots, a turret, a wreck, an aircraft in the air
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_sound.gd        # sound: samples, speech, the four loudest, engine pitch, Doppler, the speech hooks
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_opsmap.gd       # OPS MAP: figure, relief / grid / both, spin, following a vehicle, smoke dots, the relief's check, mouse drag, frame edges kept
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_targeting.gd    # radar list order, T on our own vehicle, Shift+B base target, ` past fallen towers
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_icon.gd         # CONFIG controller icon, clicking it
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_watch.gd        # tower watch from OPS
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_extro.gd        # end sequences: both branches blank by blank, pictures, sound, abort
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_messages.gd     # message channels, Shift+V, launch pad, target picture, Shift+F1-F6, radar range per vehicle
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_intro.gd        # the intro blank by blank, pictures, sound; the start scene skipped by a key or the pad's Start
    (the intro and end sequences need AG2INTRO, AG2EXTRO and the .CD files in original/; the game's main
    scene is now intro.tscn)
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_weight.gd       # fuel and load weight in the mass word: take-off runs, Hovajet, the driven bomber
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_options.gd      # H, C, F7 clouds, F8 view level and cells, F9 time factor, F10 detail tables, pods on the tactical map
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_smoke.gd        # the smoke of a wreck nobody drives, in the shared 80 puffs; screenshot
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_laser.gd        # a laser shot takes the beam shape (0xFF98), not the gun from the stores
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_horizon.gd      # the horizon: fill table, line and rows in six attitudes, screenshots
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_patterns.gd     # fill routines 1, 4, 5, 7 checked pixel for pixel against the blitter rules
    godot --headless -s scripts/shot_attitude.gd                                 # the fixed-wing attitude: atan, sqrt, angles read back, turns, touchdown limits
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_gameplay.gd     # fuel dump, fuel tank let go, bump / collision / mid-air, aircraft into scenery, a bomb press too low
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_crashes.gd      # destroyed in a lift (recycled), in water, sunk, booby trap, an undriven tank in the river
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_hud.gd          # the cockpit HUD: speed, height and ladder, weapon name and sight, nose camera sight, ground marks
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_mouse.gd        # port mouse control: right-drag steers, clicks, wheel (flight stepped by the test itself)
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_planekeys.gd    # port aircraft keys: A / D rudder, , / . bank
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_resolution.gd   # port display: the 3D render targets at 1x and 4x
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_fog.gd          # port far view with fog against the original distance
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_compass.gd      # port compass strip: bearings, a marker ahead, N
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_vehicle.gd      # port textured vehicles: three designs on and off, an enemy unit skinned, shots left alone
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_structure.gd    # port textured structures: concrete against the game's fill, a base, painted metal, a small metal one
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_surface.gd      # port textured surfaces: a ground patch, a road, water and a pad, on and off
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_rock.gd         # port textured hills: smooth detail against the dither, a range of hills
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_smooth.gd       # the views turn every display frame (no 10 Hz steps), external and cockpit
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_ground.gd       # port textured ground and sky: textured vs plain in a tank's cockpit and from the air, no ground marks while on, a look up at the cloud deck
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_lock.gd         # port targeting: white / green boxes, the lock diamond green then red, sticky after firing; HUD messages (kill, hit, miss); the compass stepping down for a top message line
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_trails.gd       # smoke trails: rockets, mini rockets, missiles, damaged units going home
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_stars.gd        # the stars by the clock, no ground marks at night
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_landings.gd     # an undriven aircraft's failed landings: heavy, crash landed, undercarriage
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_pad.gd          # game pad: sticks in all vehicles, R2 / D-pad / A / X / Start / Select, L1 and R1 radial menus, hangar and R&D highlight, screen pointer
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_pad_target.gd   # game pad L2: next enemy boxed and in reach, nearest first, wrapping, sticky
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_quicksave.gd    # quick save: Ctrl+S / Ctrl+L (asks first), the pad's L1 menu (YES / NO), in the 3D view and on the screens, back in the driven vehicle
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_radial.gd       # the radial menus and their icons, every menu and vehicle (icons: tools/render_vehicle_icons.gd, then tools/make_icons.py; remake them if a vehicle model changes)
    godot --headless -s scripts/shot_rotor.gd    # the modern look: the helicopter's rotor turns with the engine on, winds down when off, holds while paused
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_lift.gd [-- off | on] [downonly]    # the lifts: a tank on base ALPHA's (clear of the platform), the lift part way down (nothing through the ground); the modern look's shaft, platform and frame
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_model.gd [-- <design> [off | on [rear]]]    # the modern models beside the originals; off: the original only, on: the model only, close up
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_lit.gd [-- quick small]  # the modern look (Ctrl+F2): sun by the clock, sky, clouds, haze, explosions, hangar
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_model.gd [-- design]    # a higher-detail model (models/) beside the original, round about, close up, in the hangar
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_enemies.gd [-- off]     # the computer's models in the world: each unit, an emplacement closed and with its turret up, then the real waves for 6000 game frames
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_sites.gd     # the modern look's buildings: a base, an enemy complex by day and night, captured, damaged; every structure drawn once in its side's colours; triangles a frame
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_exthud.gd [-- off]     # port: the HUD over the external view 1 (external_hud.gd, World viewer._external_hud_frame): radar, picking, lock, payload, arrow, bomb mark, and the aiming cross (_aim_place) against shots really fired
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_lead.gd         # port: the lead mark (Combat.lead) in the cockpit and the external view 1 against shots really fired at crossing targets; run it after changing a shot's flight
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_weapons.gd [-- part]  # port: the modern look's weapons, trails and explosions (part: bomb night tank fighter enemy wreck pods battle; one part alone is drawn at full size)
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_glide.gd        # port: enemies, our undriven vehicles, boxes and the lead mark move evenly every display frame and stay together
    xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_terrain.gd [-- air | near]     # the modern look's terrain: a sculpted hill from the ground (morning, evening) or the air, the floor's relief; near: the rock close up

    godot --headless -s scripts/shot_gun.gd        # port: the tanks' gun: its mark over view 5 for every weapon and height, the modern models' guns, another slot's
    godot --headless -s scripts/shot_netstate.gd                              # two players: the game as values, there and back, sizes
    godot --headless -s scripts/shot_net.gd -- host & godot --headless -s scripts/shot_net.gd -- guest      # two players, two copies: join, screens, driving, shots, pause, wrecks, the same vehicle, a drop, rejoin, load, the end; a number after host / guest holds packets back so many ms
    godot --headless -s scripts/shot_net2.gd -- host & godot --headless -s scripts/shot_net2.gd -- guest    # strangers, nonsense, the hangar, lifts, refuelling, flying, playing on alone
    (shot_net_view.gd the same way under xvfb-run: pictures of the menu and the partner, in user://net_view)

Screenshots go to Godot's `user://selftest/` folder; each script prints its checks.

## Next steps, in order

1. Strategy layer, what is left (done: `strategy.gd`, `game_text.gd`, `strategy_screen.gd`, `model_view.gd`,
   `game.gd` (the shared running game); FORMATS "Strategy layer"):
   - vehicles nobody is driving move and fight (`Strategy.slot_pass`, `Game.world_pass`, FORMATS "Combat
     away from the driven vehicle"); saved with the game (`WorldSave`);
   - cockpit leftovers (FORMATS "Cockpit", "Views"; milestone 42 did the messages, the night sight's wipe,
     the target picture, Shift+F1-F6, launch pads): the radar's +$B1 skip (nothing sets it); milestone 43 did F8's cells and
     box test, F10's tables, the clouds' fill, and the lift / water / sinking / booby-trap crashes;
   - crashes, still open: what a destroyed night sight's +$06 /
     +$90 / 0x3600 do beyond switching it off;
   - the OPS screen is complete (milestone 61 did the MAP page's smoke dots and 0x1F55E's check; the
     controller icon, the end sequences and the tower watch are milestone 40, the intro 41);
   (milestone 44 did fuel dumps, letting fuel tanks go, our vehicles running into each other, aircraft
   into scenery, wrecks into scenery, and the round mass +$D8.)
2. Parity, what is left (milestone 45 did the fixed-wing attitude, 46 the horizon and the fill
   patterns, 47 the structure classes' loader code and the list 0x113052):
   nothing named in this list now (milestone 48 did the wrecks' smoke, 59 the trails, 60 the failed landings
   of the vehicles nobody drives).
3. From the user's Amiga screenshots (milestone 50 did the view scale, the start-up detail levels and the
   lift shaft, 51 the hangar's slot buttons and green outline plan, 52 the cockpit HUD and the outside views'
   texts, 54 the height ladder and the nose camera's sight, 59 the stars, which 0xEA20 turned out to be):
   the long white dashes in the user's Hovajet shot are still unexplained; the wireframe key toggle (raw key
   0x19, 0x10B64) is skipped at the user's choice.
4. Port display: the user finds the dithering odd at the higher resolutions (milestone 56 keeps a pattern
   cell at one original pixel); to revisit.

Note: the disassembly in `code.s` desyncs after data tables between routines (e.g. 0x15B4C shows as
`ori.b`); disassemble from the routine address itself (`m68kdis.dis(mem, start, end)`) to resync.

## Building for the Steam Deck

Godot 4.7 with its export templates. From the `godot` folder:

    godot --headless --export-release "Steam Deck" ../build/<folder>/ArmourGeddon2.x86_64

then copy `original/` beside the program (GameFiles looks there; without it FilesPage, files_page.gd, says what is
needed, test `shot_files.gd`). Anything given to others goes without `original/`. The "Windows" preset makes the PC build the same way
(ArmourGeddon2.exe): two players need the same build on both machines. The Deck runs it at 60 fps in the
modern look. Keep the renderer on Compatibility (`project.godot`): Forward+ was the default before and
added SSAO and glow. Keep the hills' near / far split (`WorldViewer._hill_lod`, HILL_NEAR): sculpting
every hill in the far view was 87 million triangles a frame and 10 fps on the Deck. When adding
detail to anything placed thousands of times, check RENDER_TOTAL_PRIMITIVES_IN_FRAME.

## Version history

`remake` is a git repository, on GitHub as ValAysir/Armour-Geddon2 (private, 26 December 2026). Left out by
`.gitignore`: `original/` (the game's own files), `build/`, `backup/`, `godot/.godot/`, `.superpowers/` and the
pictures in `docs/`, which show the original's artwork. They were taken out of the history too, so commits before
that date have other numbers than in older notes. `.gitattributes` keeps every file byte for byte.

## The enemy models (21 December 2026)

ModernModels.BY_SHAPE maps shapes 18, 19, 20, 22, 24, 43 and 202 to models/enemy_*.gd; all their
colours are in models/enemy_parts.gd. Judge colours in the game (shot_enemies.gd), not on a plain
background: the sun and the grading brighten and saturate reds a lot. The low detail shapes (F10) have no stand-ins.

## The buildings (21 December 2026)

models/buildings.gd has every structure shape by number (SHAPES), built with models/building_kit.gd:
heights from the ground, the three sides' colours, damage (slumped or leaning, scorched, lights out) and
`far`, the plain form. Only the modern look uses them: World viewer._note_building keeps each structure's
shape and side, _split_buildings sorts them into near and far MultiMeshes as the camera moves, a shape
changes (WorldMap.reshaped) or something is captured (WorldMap.captures goes up). They bypass
map.draw_shape: F10's low detail draws them all in the plain form. The side is Buildings.side_of(class):
0-15 ours, 16-39 the computer's; classes 44, 47 and 52 are emplacements that never wake, coloured as the
enemy's because the original draws them the same; the rest is nobody's. The emplacements (146, 201) have a
closed cupola where the original draws a gun, since the live turret (202) appears over it.

## The weapons and explosions (22 December 2026)

ModernModels.WEAPONS maps the weapons', stores' and pods' shapes to names in models/weapons.gd; their glows are a
second surface (shaders/halo.gdshader; none in the screens' windows). World viewer._effects_frame draws the shots
between game frames (_shot_at, the weapon camera too) and tells Effects (scripts/effects.gd) what blew up, where and
how big; an explosion waits for its shot to be drawn arriving. Effects is one MultiMesh used in turn: a particle is
written once and the shader moves it by its age, on the game clock, so it stops with P. To change a blast, edit
Effects.boom. The original look still draws the game's explosion shapes and smoke discs. Everything that
moves is drawn between its last two game frames (World viewer._between: _unit_at, _slot_at, _shot_at; _drawn_pos
for anything), so marks and cameras must use _drawn_pos, not _godot_pos; the game's own sums keep _godot_pos. Not
yet so: our own wrecks as they tumble.

## The modern look's tests without a graphics card

Under a software renderer (llvmpipe) the modern look takes minutes a frame: shot_exthud, shot_lead, shot_rotor, shot_lift,
shot_enemies, shot_weapons, shot_model and shot_lit then print nothing at all before a time limit. Run them with --headless:
the checks work, only the screenshots fail ("SCRIPT ERROR" at save_png). Make sure a test printed something before
calling its output unchanged.

## Two players (22 December 2026)

Net (net.gd, the autoload NetNode moves its packets) and NetState (net_state.gd); the menu is net_panel.gd; design in
docs/superpowers/specs/2026-12-22-two-player-design.md. The host runs Game.world_pass; after it Net.after_pass sends
what changed. On the guest world_pass only takes the next of those (Net.guest_pass). Things to keep in mind:

- Anything a player does to the shared game (Strategy, pods, structures) must go through Net.act, with a line in
  Net._do, ARGS and TOUCHES; done directly it works for the host only and is undone on the guest.
- A new property of a record, a vehicle or a slot travels by itself (NetState reads the script's variables). If its
  driver decides it, add it to BODY_MINE and BODY_SENT, or SLOT_MINE.
- Code in the world pass that asks "is this the driven one" (p == player) needs the partner too: Combat._partner.
- Something shown or played from the pass: Net.event (both, or the one it is for).
- Raise Net.PROTOCOL when what is sent changes.
- Not tried on real routers: opening the port (UPnP).

## The sharp HUD (23 December 2026)

HudKit (hud_kit.gd) draws text and lines as shapes in the 320 x 200 layout, which the window's scaling makes as fine as
the screen; the font is Share Tech (godot/fonts, OFL: its licence is exported with it). Design in
docs/superpowers/specs/2026-12-23-hud-design.md.

- Cockpit.sharp (set each pass by World viewer) leaves the glass, the messages and the view's name out of the game's
  picture; external_hud.gd (view 5) or target_marks.gd (`_glass_frame`, the modern look's cockpit) draws them instead.
- RadarScope: one Kind per shape, its order is which lies on top. `_radar_contacts` says what is there. T and the
  automatic targeting still go by the cockpit's own `_radar`, so what can be picked has not changed.
- Its distances go out as the 0.65th power (CLOSE). Its reach in figures is in the same metres as the target's range,
  so the cockpit's ".5KM" is 1.2 KM there: the game's own two scales do not agree.
- Names.structure keeps quiet about booby traps and minefields, and the radar shows those as plain buildings.
- The compass strip is drawn the same way. Names: Display.names (Shift+N, the pad's L1 menu, last item).
- `tools/make_icons.py <the old sheet> <new sheet>` redraws the drawn icons and keeps the vehicles' pictures.
- The briefings' coordinates, the cockpit's position figures and the NAV boxes are all world >> 10 (8 of the HUD's
  metres). Open missions on the maps: strategy_screen.gd `_mission_marks`; the current one: Strategy.current_mission of
  Game.mission_page; a place of missions 10 and 11 goes when its last target does. Test: `shot_missions.gd`.
- The MISSIONS page is mission_page.gd (MissionPage), over the box the game clears; Strategy.mission_page still gives
  the game's own texts with their codes.
- The pad on TACT: strategy_screen.gd `_pad_waypoint`, `_wp_cancel`. Test: `shot_padnav.gd`.
- Autopilot targets are still the game's (+$1F: 1 = the base, 2.. = placed points, 6.. = vehicles); only the names
  (Strategy.waypoint_name, the messages, the map's labels) and the order (World viewer._next_target) are the port's.
- Guns: World viewer._move_gun, Strategy.has_turret. Test of both: `shot_route.gd`.
- The README's pictures (docs/images) come from `shot_guide.gd` (the numbers on hud.png were added after); controller.svg is
  drawn by hand. When a control changes, change README.md and docs/REFERENCE.md.
- One shot a press, but for the laser: Combat._fire_input (`_spent`), and World viewer._sample_fire for quick presses; the
  partner's press goes over the line as "press". The game fired as fast as it reloaded. Test: `shot_fire.gd`.
- A unit's health is against the most hits it has been seen with (the record holds no maximum).
- Test: `shot_hud2.gd` (headless for the checks; under xvfb, `-- cockpit_plane` etc. for single pictures).

## Things known to be approximate or open

Listed per topic in `FORMATS.md`. The main ones: the jetheli's and recon unit's forces still go to the
world in floating point (their attitude and the turn into the body are exact); the steering's target offset
(0x78E0) is scaled in its own way; map orientation against the in-game map is unchecked.
Checked against the user's Amiga screenshots (milestone 50): the Hovajet came up at the port's lift 1
because only that lift was available in the Amiga game being played, not a lift-order difference; the
Amiga cockpit shot had no canopy frame because the view had been turned (the frame goes when you look
round, as in the port); the round dithered disc in the external view was a smoke puff. The same lift-view shot has VELOCITY at the
left edge where this executable puts it at x 0xF4 (FORMATS "The HUD"): left as the executable has it.
