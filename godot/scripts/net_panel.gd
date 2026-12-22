class_name NetPanel
extends Control
## Port: what 2 PLAYERS on the CONFIG page opens (Net): host a game or join
## one. Worked by the mouse, the pad's pointer or the keyboard; the strategy
## screen passes the clicks and keys while it is up, as it does for its save
## panel. Buttons are rows of [rectangle, text, what it does, enabled].

const BOX := Rect2(50, 22, 220, 156)
const FG := Color(0.85, 0.85, 0.85)
const HI := Color(1.0, 0.85, 0.2)
const DIM := Color(0.5, 0.5, 0.5)
const DIGITS := "0123456789.:"

enum { MENU, HOSTING, JOIN }
var page := MENU
var address := ""
var message := ""
var pointer := Vector2.ZERO
var buttons: Array = []
var start_game := Callable()  # called when hosting begins and no game is on


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(320, 200)
	visible = false


func open() -> void:
	page = HOSTING if Net.state == Net.WAITING or Net.linked() else MENU
	message = ""
	address = Net.last_address
	visible = true
	_lay_out()


func close() -> void:
	Net.stop_search()
	if Net.state == Net.JOINING:
		Net.leave()
	visible = false


func _add(r: Rect2, text: String, what: Callable, on := true) -> void:
	buttons.append([r, text, what, on])


## The buttons as things stand now.
func _lay_out() -> void:
	buttons = []
	match page:
		MENU:
			_add(Rect2(70, 58, 180, 16), "HOST - HOME NETWORK", _host.bind(false))
			_add(Rect2(70, 80, 180, 16), "HOST - INTERNET", _host.bind(true))
			_add(Rect2(70, 102, 180, 16), "JOIN A GAME", _join_page)
			_add(Rect2(110, 150, 100, 16), "CANCEL", close)
		HOSTING:
			_add(Rect2(62, 150, 92, 16), "BACK TO GAME", close)
			_add(Rect2(166, 150, 92, 16), "LEAVE GAME" if Net.guest() else "STOP HOSTING", _stop)
		JOIN:
			for i in mini(Net.found.size(), 3):
				var f: Array = Net.found[i]
				_add(Rect2(60, 50 + 14 * i, 200, 13), "%s  %s%s" % [f[0], f[1], "  (FULL)" if f[2] else ""],
					_join.bind(f[1]), not f[2] and Net.state != Net.JOINING)
			for i in DIGITS.length():
				_add(Rect2(60 + 22 * (i % 6), 118 + 14 * (i / 6), 20, 12), DIGITS[i], _type.bind(DIGITS[i]))
			_add(Rect2(196, 118, 64, 12), "DELETE", _rub)
			_add(Rect2(196, 132, 64, 12), "JOIN", func(): _join(address), address != "" and Net.state != Net.JOINING)
			_add(Rect2(110, 156, 100, 14), "CANCEL", _back)
	queue_redraw()


func _host(internet: bool) -> void:
	message = Net.host(internet)
	if message != "":
		return
	page = HOSTING
	if not Game.started and start_game.is_valid():
		start_game.call()


func _join_page() -> void:
	page = JOIN
	Net.search()


func _join(to: String) -> void:
	Net.notice = "JOINING %s ..." % to
	var bad: String = Net.join(to)
	message = bad
	if bad == "":
		Net.keep_address()


func _back() -> void:
	Net.stop_search()
	if Net.state == Net.JOINING:
		Net.leave()
	message = ""
	page = MENU


func _stop() -> void:
	var was: bool = Net.guest()
	Net.leave()
	page = MENU
	if was:
		close()


func _type(c: String) -> void:
	if address.length() < 40:
		address += c


func _rub() -> void:
	address = address.left(-1)


func click(at: Vector2) -> void:
	for b in buttons:
		if b[3] and b[0].has_point(at):
			b[2].call()
			break
	if visible:
		_lay_out()


func key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_ESCAPE:
			if page == JOIN:
				_back()
			else:
				close()
		KEY_BACKSPACE:
			if page == JOIN:
				_rub()
		KEY_ENTER, KEY_KP_ENTER:
			if page == JOIN and address != "" and Net.state != Net.JOINING:
				_join(address)
		KEY_V when e.ctrl_pressed:
			if page == JOIN:
				address = DisplayServer.clipboard_get().strip_edges().left(40)
		_:
			var c := char(e.unicode) if e.unicode > 0 else ""
			if page == JOIN and c.length() == 1 and (c in ".:-" or (c >= "0" and c <= "9") or (c.to_lower() >= "a" and c.to_lower() <= "z")):
				_type(c)
	if visible:
		_lay_out()


func _process(_delta: float) -> void:
	if not visible:
		return
	if page == HOSTING and Net.state == Net.OFF:
		page = MENU
	if page == JOIN and Net.state == Net.OFF and Net.notice != "" and message == "" and not Net.notice.begins_with("JOINING"):
		message = Net.notice
		Net.notice = ""
		Net.search()
	_lay_out()


## The lines above the buttons.
func lines() -> Array:
	match page:
		MENU:
			if message != "":
				return [message]
			return ["JOINING REPLACES YOUR GAME: SAVE IT FIRST" if Game.started else "ONE CAMPAIGN, TWO COMMANDERS"]
		HOSTING:
			if Net.linked():
				return ["PLAYING WITH %s" % Net.partner]
			var out := ["WAITING FOR PLAYER 2", "THE GAME GOES ON MEANWHILE", ""]
			for a in Net.home_addresses().slice(0, 3):
				out.append("HOME NETWORK: %s" % a)
			if Net.public_address == "...":
				out.append("ASKING THE ROUTER TO LET PLAYER 2 IN ...")
			elif Net.public_address == "?":
				out.append_array(["THE ROUTER DID NOT ANSWER: OPEN UDP", "PORT %d ON IT BY HAND" % Net.PORT])
			elif Net.public_address != "":
				out.append("INTERNET: %s" % Net.public_address)
			return out
		_:
			var s := message
			if Net.state == Net.JOINING:
				s = Net.notice
			elif s == "" and Net.found.is_empty():
				s = "LOOKING FOR GAMES ON THIS NETWORK ..."
			elif s == "":
				s = "PICK A GAME OR TYPE AN ADDRESS"
			return [s]


func _draw() -> void:
	draw_rect(BOX.grow(2), Color(0.55, 0.55, 0.6))
	draw_rect(BOX, Color(0.03, 0.04, 0.08))
	var font := get_theme_default_font()
	_text(font, Vector2(160, 34), "TWO PLAYERS", HI)
	var y := 47.0 if page != HOSTING else 56.0
	for l in lines():
		_text(font, Vector2(160, y), l, FG)
		y += 12.0
	if page == JOIN:
		draw_rect(Rect2(60, 98, 200, 14), Color(0, 0, 0))
		_text(font, Vector2(160, 108), address + "_", HI)
	for b in buttons:
		var over: bool = b[3] and b[0].has_point(pointer)
		draw_rect(b[0], Color(0.3, 0.25, 0.0) if over else Color(0.12, 0.14, 0.22))
		draw_rect(b[0], HI if over else Color(0.4, 0.4, 0.45), false, 0.5)
		_text(font, Vector2(b[0].get_center().x, b[0].get_center().y + 3), b[1], (HI if over else FG) if b[3] else DIM)


func _text(font: Font, at: Vector2, s: String, c: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	draw_string(font, at - Vector2(w / 2.0, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, c)
