extends Control
## The start: the loader (AG2) runs AG2INTRO before AG2.EXE, so the intro
## plays first (CdPlayer with the intro's script); a key or a click skips it
## (the fire button and the left mouse button, 0x26C0; port: the pad's Start), then the OPS start
## screen. Without AG2INTRO and its .CD files, or with  -- --skip-intro  on the
## command line (port only), the game goes straight to OPS. Without the
## original's files at all, FilesPage says what to do.

var view := TextureRect.new()
var player: CdPlayer = null
var _left := false


func _ready() -> void:
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.size = Vector2(320, 200)
	add_child(view)
	if not GameFiles.missing().is_empty() or GameFiles.other_version():
		var page := FilesPage.new()
		page.done.connect(_play)
		add_child(page)
		return
	_play()


func _play() -> void:
	var path := GameFiles.path("AG2INTRO")
	if path == "" or "--skip-intro" in OS.get_cmdline_user_args():
		_leave.call_deferred()
		return
	var e := AmigaExe.new()
	if not e.load_file(path):
		_leave.call_deferred()
		return
	player = CdPlayer.new(e, 0)
	add_child(player)
	player.drawn.connect(func(): view.texture = ImageTexture.create_from_image(player.image))
	player.done.connect(_leave)
	player.play()


func _unhandled_input(event: InputEvent) -> void:
	if player != null and (event is InputEventKey and event.pressed or event is InputEventMouseButton and event.pressed
			or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START):  # port: the pad
		player.abort()


func _leave() -> void:
	if _left:
		return
	_left = true
	if is_inside_tree():
		get_tree().change_scene_to_file("res://strategy.tscn")
