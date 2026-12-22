# Controller Support Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Full gamepad play: vehicles, radial menus, views, and every strategy screen.

**Architecture:** A static helper `Pad` (scripts/pad.gd) reads Godot joypad state (dead zone, stick values in the
game's -127..127). `world_viewer.gd` adds pad values into the existing stick sums and routes pad buttons to the
existing actions (`_cockpit_key` via synthesised key events where a key already exists). A `RadialMenu` Control
draws the L1 / R1 menus. `strategy_screen.gd`'s mouse paths are split into `_pointer_move / _pointer_press /
_pointer_release(at: Vector2i)` so the pad drives them as a drawn pointer, or — in the hangar and R&D — by
jumping focus between hot-spot rectangles.

**Tech Stack:** Godot 4.7, GDScript. Tests: headless scripts like the existing `shot_*.gd`, fed with
`Input.parse_input_event(InputEventJoypadButton / InputEventJoypadMotion)`.

**Spec:** `docs/superpowers/specs/2026-12-18-controller-design.md`

## Global Constraints
- Keyboard and mouse behaviour unchanged; all existing `shot_realkeys.gd`, `shot_mouse.gd`, `shot_hangar.gd`,
  `shot_input.gd` checks still pass.
- Dead zone 0.2; radial pick needs stick length > 0.5; R2 weapon camera after 1.0 s held.
- No git in this project: a backup of `scripts/` is at `remake/backup/scripts-before-controller/`.

## Review Focus
- Pad unplugged mid-drive: sticks read 0, no stuck fire / brake / radial.
- Radial open while autopilot or riding a lift: menu still works, nothing steers.
- R2 held with no shot in flight: no view change; released: back to the view held before.
- Two pads connected: either drives (largest stick wins, buttons from any).
- Pointer at screen edges: clamped to 0..319 / 0..199; drag released when A is released off-map.

---

### Task 1: Pad helper
**Files:** Create `scripts/pad.gd` (class_name Pad). Test: `scripts/shot_pad.gd`.
**Produces:** `static func axis(a: JoyAxis) -> int` (-127..127, dead zone 0.2, any connected pad, largest wins);
`static func held(b: JoyButton) -> bool`; `static func stick(left: bool) -> Vector2` (raw, dead-zoned, -1..1).
- [ ] Test: parsed motion 0.1 -> axis 0; 1.0 -> 127; -0.6 -> about -76; button held/released.
- [ ] Implement; run `xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_pad.gd` -> all PASS.

### Task 2: Sticks in the vehicles
**Files:** Modify `world_viewer.gd` `_drive`, `_fly`, `_combat_frame`. Test: extend `shot_pad.gd`.
- Ground: sx += Pad left X; sy (set-speed step) += -left Y; gun += right Y * 8 / 127 per frame.
- Air: rudder = left X; pitch sy += left Y (forward = nose down); bank sx += right X; power += -right Y;
  right Y back with `plane.speed == 0` holds `plane.brake` while held.
- Sticks read as 0 while a radial menu is open.
- [ ] Tests: ground vehicle turns and its set speed rises with left stick up; gun rises with right stick up;
  fighter's throttle rises with right stick up; heading changes with left X (rudder).
- [ ] Run shot_pad + shot_realkeys -> PASS.

### Task 3: Buttons in the vehicles
**Files:** Modify `world_viewer.gd` `_unhandled_input` (+ `_pad_button(e: InputEventJoypadButton)`), `game.gd`
(`SCREEN_HANGAR`, `static var hangar_slot := -1`), `strategy_screen.gd` `_ready` (opens the hangar on it).
- R2: fire flag while held (axis > 0.5, or button on pads without an analogue trigger); with a kit entry
  highlighted, press = `_payload_select()` instead. Held 1.0 s and a shot of ours in flight -> weapon view
  (KEY_4 path); release -> the view before.
- D-pad up/down: `_pad_payload(step: int)`: payload display, next/previous entry with stock, weapon armed at once.
- D-pad left/right: cycle COCKPIT, NOSE, SATELLITE, EXTERNAL_1-3, FLYBY, TARGET (skipped without a target),
  through the same key paths (1-3, 5-9).
- A: `_pad_context()`: lift (`_lift_key`) if on a free lift; else teleport if `strategy.pod_over` (to the
  highlighted pod or the next one); else refuel (`_refuel = true` each frame while held).
- X: `decoy_pressed = true`. Start: `_to_screens(Game.SCREEN_OPS)`. Select: hangar on the current slot.
- [ ] Tests: X drops a flare; D-pad down arms a weapon (p.sel set); D-pad right goes cockpit -> nose; Start ->
  strategy scene mode OPS; Select -> mode HANGAR with hg_slot = slot.

### Task 4: Radial menus
**Files:** Create `scripts/radial_menu.gd` (class_name RadialMenu extends Control: `open(items: Array[String])`,
`close()`, `pick(dir: Vector2) -> void`, `var chosen: int`). Modify `world_viewer.gd`.
- L1 held: ENGINE, AUTOPILOT WAYPOINT, AUTOPILOT BEACON -> `\`, `_next_target(false)`, `_next_beacon()`.
- R1 held: VEHICLE 1-6 (name or EMPTY) -> `_switch_slot(k)`; if not deployed -> hangar on slot k.
- A while open activates and closes; releasing the shoulder closes.
- [ ] Tests: L1 + left stick to the ENGINE item + A toggles `sim.engine`; R1 + slot 2 empty + A -> hangar, slot 1.

### Task 5: Strategy screens
**Files:** Modify `strategy_screen.gd`: split pointer paths; `_pad_pointer(delta)`, drawn arrow cursor; focus lists
`_focus_rects() -> Array[Rect2i]` for HANGAR (6 slot buttons, stores, prev, next, box hardpoints, box, 3 lifts,
OPS) and RESEARCH (prev, next, less, more, recycle, exit); `_focus_move(dir: Vector2i)` picks the nearest rect
in that direction. Start / Select / B as spec.
- Hangar A on stores = press at stores + release at the box centre (place_weapon picks the fitting hardpoint
  nearest the box centre); A on a hardpoint or the box = press there + release on the stores; L1 / R1 slot -/+.
- [ ] Tests: in the hangar, D-pad + A puts a vehicle in slot 1 and a weapon on it; A on the hardpoint returns it;
  R&D: A on MORE adds a scientist; hub: stick moves the pointer, A on RESOURCE switches mode; B on hub -> OPS.

### Task 6: Docs and full regression
- [ ] README controls paragraph for the pad; HANDOFF test line for shot_pad.
- [ ] Run shot_pad, shot_realkeys, shot_mouse, shot_hangar, shot_input, shot_keys -> all PASS.
