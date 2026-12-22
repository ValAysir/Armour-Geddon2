# Two-player Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Two machines play one campaign over a home network or the internet.

**Architecture:** The host runs `Game.world_pass` as now and sends the state after each pass as differences; the guest
applies them to its own Combat / Strategy / WorldMap objects in place of running a pass, so the existing drawing and
blending work unchanged. The guest runs the vehicle it drives and sends its state; changes on the screens go through
`Net.act`, done locally at once and replayed on the host.

**Tech Stack:** Godot 4.7, GDScript, ENetMultiplayerPeer. Tests: `shot_*.gd` scripts; two processes on localhost.

**Spec:** `docs/superpowers/specs/2026-12-22-two-player-design.md`

## Global Constraints
- With no partner every existing test prints what it printed before (timing lines aside).
- Port 41994 (game), 41995 (search). One guest. `bytes_to_var` only, never with objects. Only listed commands.
- 10 passes a second while either drives, 50 when both are on the screens; time factor 1.
- Shots: host 0-9, guest 10-19.

## Review Focus
- The guest's connection drops while it is driving, on a lift, or a wreck: the host plays on; the vehicle is not stuck.
- Both take one vehicle in the same moment: one drives it, never both.
- The guest's vehicle is destroyed / recycled / retrieved by the host: the guest lands on OPS, no crash.
- Garbage or oversized packets on the port: ignored.
- The host loads a save or surrenders while the guest is in the 3D view.

### Task 1: State as differences — `scripts/net_state.gd`
**Produces:** `class_name NetState`; `static capture() -> Dictionary` (section -> property -> value);
`static diff(was, now) -> Dictionary`; `static apply(d: Dictionary, mine := -1) -> void` (skips what the driver of slot
`mine` owns); `static vehicle(k) -> Dictionary`, `static apply_vehicle(k, d)`.
- [ ] Test `shot_netstate.gd`: play 600 passes, capture, rebuild the game from it, capture again: equal; a diff of two
  captures applied to the first gives the second; print size and milliseconds.
- [ ] Implement on WorldSave's encoding, with the property lists cached.

### Task 2: The link — `scripts/net.gd` (`class_name Net`, autoload `NetNode`)
**Produces:** `static host(internet) -> String`, `join(address) -> String`, `leave()`, `search()`, `found: Array`,
`linked() / hosting() / guest() -> bool`, `my_slot`, `partner_slot`, `paused`, `act(name, args) -> Variant`,
`guest_pass(...)`, `after_pass()`, `slow() -> bool`, `event(...)`.
- [ ] Test `shot_net.gd -- host` / `-- guest`: joining, states equal after 100 passes, version refused, a second guest
  refused, garbage ignored.
- [ ] Implement.

### Task 3: The second driver — `combat.gd`, `strategy.gd`, `game.gd`
**Consumes:** Task 1, 2. **Produces:** `Combat.guest_fire(k, fire, decoy, lock)`, `Combat.is_driven(b)`,
`Combat.sync_load(k)`, `Strategy.recycle_slot(k)`.
- [ ] Test: the guest drives; the host has it within a frame's travel; its shots use records 10-19; it is hit; it is
  destroyed and both see the slot empty; both grab one slot.
- [ ] Implement.

### Task 4: The 3D view — `world_viewer.gd`, `compass.gd`, `cockpit.gd`
- [ ] Test: enter, drive, fly, lift, teleport, refuel, crash, partner's slot refused, pause both, marks.
- [ ] Implement.

### Task 5: The screens — `strategy_screen.gd`, `scripts/net_panel.gd`
- [ ] Test: HOST and JOIN by clicks; orders, links, research, loadout, launch and routes by the guest reach the host.
- [ ] Implement.

### Task 6: Ends — drop, rejoin, save, load, surrender, game over
- [ ] Test each from both sides. Regression: every existing test against the untouched copy.
- [ ] README, HANDOFF, FORMATS. Builds for the Deck and Windows.
