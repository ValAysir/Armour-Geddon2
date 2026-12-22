# Two players — design

Approved in conversation, 22 December 2026.

## Intent
Play the campaign with someone else, one on the Deck and one on a PC, or on any two machines. The original had this
over a serial cable (2 PLAYERS on CONFIG): one shared campaign, each driving a different vehicle.

## What the original does (read from AG2.EXE)
- 0xFA36 starts the link; both machines run the same game in step. Each pass sends the stick and commands (0xFAE2,
  0xFE78); the commands are a table of 57 at 0xFEF6. Saves on both sides must match (checksum 0x23AEA at 0x105C4).
- 0xFCFC / 0xFCFA: the partner's vehicle slot, refused to us (0x1205E, 0x16E3A, 0x114D6).
- Shots 0-19 are split 10 / 10 (0x1AA42, 0x1AB76; not teleport and fuel pods). The time factor key is off (0x20B60).
- The partner's pause shows as "Player 2 Game paused". A position check (0x1038E) flags "out of sync".

## Goals
- 2 PLAYERS offers HOST and JOIN, all of it usable with the pad's pointer. JOIN lists games found on the network, or
  takes a typed address.
- The host's difficulty and campaign (new or saved) are used; the guest receives them on joining, at any time.
- Each player moves freely between the screens and any vehicle the other is not driving. The partner's vehicle is
  marked on the map, radar and compass, and moves smoothly.
- Both can change factories, research, routes and loadouts; the last change wins.
- Friendly fire stays on.
- The world runs at driving speed (10 passes a second) while either is in a vehicle, at the screens' speed (50) only
  when both are on the screens.
- Either pauses both. The host saves, and the save also works for one player.
- A lost connection leaves both playing on alone; the partner's vehicle carries on as any left vehicle. The guest can
  rejoin the host's game.
- The host's game settles any difference. Each player picks the modern or original look.

## Non-goals
Versus, more than two players, split screen, voice or text chat, Steam invitations.

## Anti-goals
Single player must not change in any way. No save-and-reload cure for games drifting apart.

## Approaches
1. **Lockstep, as the original.** Tiny traffic, but the port uses floating point and draws random numbers from display
   code, so two machines would drift; and the slower connection holds up both. Rejected.
2. **The host runs everything, the guest sends its stick.** One truth, but the guest's steering lags by the round
   trip. Rejected.
3. **The host runs the world, each player runs the vehicle they drive (chosen).** Steering is immediate; the host owns
   shots, damage, enemies and the economy. Cost: the guest's shots appear one round trip after the button. Trusts the
   partner, which is fine for co-op.

## How it behaves at the edges
- Both take the same vehicle at once: the host's own pick wins; the guest is returned to OPS with a message.
- The guest changes something on a screen: it shows at once, is replayed on the host, and the host's state comes back.
- SURRENDER: the host's ends the game for both. The guest's only leaves the host's game.
- Save, load and quick save / load by the guest: "ONLY THE HOST CAN SAVE" / "... LOAD". A load by the host brings the
  guest along, to OPS.
- A different version of the game or of AG2.EXE: refused, with a message.
- A second guest: refused.

## Builder's calls
- UDP through Godot's ENet, port 41994; games are found by a broadcast on port 41995.
- Hosting for the internet asks the router to open the port (UPnP) and shows the address to give the partner. Hosting
  for the home network never touches the router.
- Plain values only cross the network (never objects), and only listed commands are obeyed.
- The world is sent once a game frame as the differences from the last; everything is sent again every 10 seconds.
