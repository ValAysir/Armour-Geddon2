# Controller support — design

## Intent
Make the port fully playable from a gamepad (Xbox layout names below; Godot's SDL mapping covers
PlayStation and others) on Windows and Linux. Keyboard and mouse keep working unchanged; the pad adds to them.

## Goals / non-goals / anti-goals
- Goals: drive and fly every vehicle, fight, switch views and vehicles, reach OPS / hangar, and work every
  strategy screen from the pad.
- Non-goals: rebinding UI, rumble, two-player split.
- Anti-goals: the pad must not change keyboard / mouse behaviour or the original's game logic
  (the pad feeds the same stick values, -127..127, and the same actions the keys do).

## Approaches considered
1. **One `Pad` helper script + hooks in the existing input handlers (chosen).** A static helper reads
   Godot's joypad state (dead zone, edge detection, hold timers) and the radial menu; `world_viewer.gd`
   and `strategy_screen.gd` call it where they read keys. Small, matches how the project reads keys today.
2. Godot InputMap actions for everything, keys rebound through actions. Cleaner long-term but touches
   every key path and risks changing keyboard behaviour; rejected for now.
3. Translate pad input into fake key events. Cheap, but analogue sticks and held buttons map badly to keys.

## In a vehicle (3D view)
| Control | Ground vehicle | Aircraft |
|---|---|---|
| Left stick X | turn | rudder |
| Left stick Y | up raises the set speed, down lowers it (proportional) | pitch: forward = nose down (as the mouse) |
| Right stick X | — | bank / turn |
| Right stick Y | gun up / down | throttle up / down; pulled back at zero power: wheel brake held |
| R2 | fire; with a kit item highlighted, switches it on / off instead. Held > 1 s: weapon camera when one of our shots is in flight (back to the previous view on release) | same |
| D-pad up / down | next / previous payload entry; a weapon is armed at once | same |
| D-pad left / right | previous / next view: cockpit, nose, satellite, external 1-3, fly-by, target (if any) | same |
| A | context: on a base's free lift, standing still -> back into the base; under a teleport pod -> teleport to the next pod; near a fuel pod -> refuel while held | same |
| X | flare | same |
| L1 (hold) | radial: ENGINE on/off, AUTOPILOT: WAYPOINT, AUTOPILOT: BEACON | same |
| R1 (hold) | radial: vehicle slots 1-6; picking one jumps into it, or to the hangar on that slot if it is empty / not deployed | same |
| Start / Select | OPS / hangar (on the current vehicle's slot) | same |

Radial menus: while the shoulder button is held the vehicle keeps its controls neutral (stick input goes to the
menu); either stick points at an item; A activates it; releasing the shoulder button closes the menu.
Drawn in the 320x200 overlay with the game's font.

## Strategy screens
- **Hangar and R&D: focus navigation** (no pointer). D-pad / left stick moves a highlight between the
  screen's hot spots; A presses; B goes back (hangar -> OPS, R&D -> hub).
  Hangar: A on the stores fits the shown item (vehicle into an empty slot, a weapon onto the first hardpoint
  that takes it — new helper next to `place_weapon`); A on a loaded hardpoint or the vehicle returns it to the
  stores; L1 / R1 previous / next slot.
- **Everything else** (hub / TACT map, RESOURCE, MISSIONS, manufacture, OPS pages, save panel): a pad
  pointer. Left stick moves it (right stick: fine), A is the left button (hold to drag), B is Esc.
- Start -> OPS, Select -> hangar from any screen.

## Builder's calls
Dead zone 0.2; radial selection needs stick > 0.5; pointer speed ~200 screen px/s at full tilt.
Pad state helper lives in `scripts/pad.gd`; tests in `scripts/shot_pad.gd` using `Input.parse_input_event`
with InputEventJoypadMotion / Button.

## Revision 2 (2026-12-18, approved)
- Aircraft: left stick X = bank, right stick X = rudder (Y axes unchanged: left pitch, right throttle / brake).
- Y in any vehicle: shield charge rate (`p.power`, as Insert / Delete) ramps while held, 0 -> max in ~1.5 s,
  stopping at the end or on release; each hold goes the other way; at an end the hold turns round.
- L2 in a vehicle: next target among enemies on screen and within weapon reach (nearest first, wraps), only with
  two or more; cockpit view only (the boxes' list); the pick sticks as T's does.
- Menus: L2 / R2 = previous / next of TACT -> RESOURCE -> MISSIONS -> R&D -> HANGAR -> OPS (manufacture counts as
  RESOURCE); not on the start menu or with the save panel open.
- Menus: R1 held = the vehicle radial (as in the 3D view): deployed -> its cockpit, otherwise the hangar on that slot.
  The hangar's L1 / R1 slot stepping is removed.
Approaches: same as revision 1 (Pad helper + hooks); RadialMenu reused on the screens.
