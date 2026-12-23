# Sharper HUD, radar and names — design

Approved in conversation, 23 December 2026.

**Why:** to fight from the external view without guessing what is what. The HUD is in the game's 4 x 5 pixel font at
320 x 200; every radar contact is the same dot; nothing in view has a name.

**What**
- External view 1 (both looks) and the cockpit's glass (modern look only): text and lines at the screen's own
  resolution, in a squared font (Share Tech, OFL), readable on the Deck. The dashboard and its radar stay the
  original's artwork; the original look's cockpit is untouched.
- Radar (external view): round, larger, heading up, rings with a distance, north, the field of view. Different things
  have different shapes, sizes and colours: enemy vehicles by type, pointing where they head (red); turrets and guns
  (yellow); missiles coming in (magenta, flashing); enemy buildings by type (orange); ours green; pods blue and
  violet; the partner's beating diamond; the waypoint. The target ringed; enemies just out of range as arrows on the
  rim; a count of those in range.
- Names: what is nearest the sight gets its name and distance, three at most, the others fainter; the chosen target
  always, with a health bar. The names are the original's own (table 0x279A8 by structure class). A booby trap is not named.

**Approaches:** 1. a finer bitmap font in the same 320 x 200 picture: still blocky, and every string redrawn into an
image each frame. 2. A second, larger overlay picture: fixed to one size. 3. **Vector drawing in the existing canvas
layers (chosen):** the canvas is already scaled to the window, so text and lines come out sharp at any size.

**Left out:** the other outside views' texts, the radar's own range keys (I, O, K as before), hiding names behind hills.
