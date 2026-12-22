extends Control
## The end of a game. When a rocket reaches 100 % the game leaves at once
## (0x440E / 0x4432: 0x4450 = 1 ours, 2 theirs, then 0x4426 / 0x4444 -> the
## exit 0xBD66, which hands 0x4450 back to the loader). The loader (the AG2
## program) shows its card for the result, then plays the end sequence
## (AG2EXTRO: the win or lose animations, not ported yet) and loads the game
## afresh (its loop at 0xC6), so a new game waits on OPS.
##
## Then the end sequence (CdPlayer: the program's own animations, texts
## and sounds from AG2EXTRO and its .CD files); a key or a click ends it, as
## the fire button and the left mouse button do (0x2398; port: the pad's Start too).
##
## The card is read from the loader file itself: its text blocks in file
## order are the intro's, the game's, the win card (0x187) and the lose card
## (0x20A). Codes: 0x1D x y the position (lines centred on x), 0x1E c the
## colour, 0x19 centre the line and start a new one, 0x15 a new line, below
## 0x15 code x 8 pixels of space, 0 the end. The last two lines are the
## loader's "loading the sequence, please wait"; without the sequence's files
## the port leaves them out. The port draws it with the game's big printer
## (GameText) instead of the loader's own font, and holds it for CARD_HOLD
## seconds (or a key), where the loader shows it while AG2EXTRO loads.

const HOLD := 6.0  # seconds before going on without a key (no sequence)
const CARD_HOLD := 3.0  # with the sequence to follow

var outcome := 0
var view := TextureRect.new()
var _t := 0.0
var _done := false
var extro: CdPlayer = null
var _has_extro := false


func _ready() -> void:
	outcome = Game.strategy.outcome if Game.strategy != null else 0
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.size = Vector2(320, 200)
	add_child(view)
	var buf := PackedByteArray()
	buf.resize(320 * 200)
	_has_extro = GameFiles.path("AG2EXTRO") != ""
	var card := card_text(outcome, _has_extro)
	if not card.is_empty() and Game.exe != null:
		var t := GameText.new(Game.exe)
		t.big = true
		t.at(card[0], card[1])
		t.draw(buf, card[2])
	var pal := PackedColorArray()
	pal.resize(32)
	pal.fill(Color.BLACK)
	pal[1] = Color.WHITE  # the loader's text colour (0x1E 0xF1: colour 1, glyphs only)
	view.texture = ImageTexture.create_from_image(Sq3.to_image(buf, pal))


## [x, y, text in GameText codes] for the loader's card of `result` (1 we
## won, 2 they won), or [] when the loader file is not there.
static func card_text(result: int, loading := false) -> Array:
	var d := GameFiles.bytes("AG2")
	if d.is_empty() or result < 1:
		return []
	var blocks := []
	for p in range(0, d.size() - 4):
		if d[p] == 0x1D and d[p + 3] == 0x1E:
			blocks.append(p)
	var k := 2 if result == 1 else 3
	if blocks.size() <= k:
		return []
	var p: int = blocks[k]
	var x: int = d[p + 1]
	var y: int = d[p + 2]
	var colour: int = d[p + 4]
	var lines: Array[PackedByteArray] = [PackedByteArray()]
	var i := p + 5
	while i < d.size() and d[i] != 0:
		var c := d[i]
		i += 1
		if c == 0x19:
			lines[-1].append(0x0E)  # centre this line and start the next
			lines.append(PackedByteArray())
		elif c == 0x15:
			lines[-1].append(0x0C)
		elif c >= 0x20:
			lines[-1].append(c)
		elif c < 0x15:
			lines[-1].append(mini(c, 0x0B))
	# Without the sequence, drop the loading notice: the last two centred lines
	# and the gaps before them.
	var keep := lines if loading else lines.slice(0, maxi(lines.size() - 3, 1))
	var out := PackedByteArray([0x1E, colour])
	for l in keep:
		out.append_array(l)
	return [x, y, out]


func _process(delta: float) -> void:
	if extro != null:
		return
	_t += delta
	if _t >= (CARD_HOLD if _has_extro else HOLD):
		_next()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed or event is InputEventMouseButton and event.pressed
			or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START):  # port: the pad
		return
	if extro != null:
		extro.abort()
	elif _t > 0.5:
		_next()


## After the card: the sequence, if its files are there, else the new game.
func _next() -> void:
	if not _has_extro or extro != null or outcome < 1:
		_finish()
		return
	var e := AmigaExe.new()
	if not e.load_file(GameFiles.path("AG2EXTRO")):
		_finish()
		return
	extro = CdPlayer.new(e, outcome)
	add_child(extro)
	extro.drawn.connect(func(): view.texture = ImageTexture.create_from_image(extro.image))
	extro.done.connect(_finish)
	extro.play()


## The loader loads the game again: a new one waits on OPS.
func _finish() -> void:
	if _done:
		return
	_done = true
	Game.end_game()
	Game.screen = Game.SCREEN_OPS
	Game.last_slot = -1
	if is_inside_tree():
		get_tree().change_scene_to_file("res://strategy.tscn")
