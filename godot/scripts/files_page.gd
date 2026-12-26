class_name FilesPage
extends Control
## Port only: shown at the start when the original game's files are not there
## (none come with the remake), some are missing, or AG2.EXE is another
## version: what is needed and where it goes. Enter or the pad's A looks
## again, Esc or B closes the game.

signal done

const TITLE := Color(1, 0.72, 0.2)
const BODY := Color(0.93, 0.93, 0.88)
const DIM := Color(0.65, 0.67, 0.62)
const LEFT := 16.0
const WIDE := 288.0
const BREAKS := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE

var gone: Array = []
var other := false
var looks := 0  # how often it has looked again
var bottom := 0.0


func _init() -> void:
	size = Vector2(320, 200)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look()


func _look() -> void:
	gone = GameFiles.missing()
	other = gone.is_empty() and GameFiles.other_version()
	queue_redraw()


## [text, colour, size, space above]
func rows() -> Array:
	var at := GameFiles.place()
	if other:
		return [["A DIFFERENT AG2.EXE", TITLE, 11, 0.0],
			["The AG2.EXE in this folder is not the version the remake is made for, so the game may stop or go wrong:", BODY, 8, 5.0],
			[at, TITLE, 8, 3.0],
			["The one it needs has the md5 %s." % GameFiles.AG2_MD5, BODY, 8, 4.0],
			["ENTER or A: play anyway          ESC or B: close", BODY, 8, 10.0]]
	var out := [["ORIGINAL GAME FILES NEEDED", TITLE, 11, 0.0]]
	if gone.size() == GameFiles.NEEDED.size():
		out.append_array([["This remake needs the files of your own copy of Armour-Geddon II (Amiga). None are included.", BODY, 8, 5.0],
			["1.  Make this folder:", BODY, 8, 5.0], [at, TITLE, 8, 1.0],
			["2.  Put these files from your game disks in it:", BODY, 8, 5.0],
			["AG2.EXE   AG2   AG2INTRO   AG2EXTRO   themap.68k\nand every .SQ3 and .CD file", TITLE, 8, 1.0]])
	else:
		out.append_array([["Some of the original game's files are not in this folder yet:", BODY, 8, 5.0], [at, TITLE, 8, 2.0],
			["Missing:", BODY, 8, 5.0], ["   ".join(gone), TITLE, 8, 1.0]])
	out.append(["ENTER or A: look again          ESC or B: close", BODY, 8, 10.0])
	if looks > 0:
		out.append(["Looked again: still not all there.", DIM, 7, 3.0])
	return out


func _draw() -> void:
	draw_rect(Rect2(0, 0, 320, 200), Color(0.035, 0.05, 0.035))
	var f := HudKit.font()
	var y := 14.0
	for r in rows():
		y += r[3]
		draw_multiline_string(f, Vector2(LEFT, y + f.get_ascent(r[2])), r[0], HORIZONTAL_ALIGNMENT_LEFT, WIDE, r[2], -1, r[1], BREAKS)
		y += f.get_multiline_string_size(r[0], HORIZONTAL_ALIGNMENT_LEFT, WIDE, r[2], -1, BREAKS).y
	bottom = y


func _unhandled_input(event: InputEvent) -> void:
	var yes: bool = event is InputEventKey and event.pressed and not event.echo and not event.alt_pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER] \
		or event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START]
	var no: bool = event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE \
		or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
	if no:
		get_tree().quit()
	elif yes:
		get_viewport().set_input_as_handled()  # not the intro's skip too
		if other:
			_finish()
			return
		looks += 1
		_look()
		if gone.is_empty() and not other:
			_finish()


func _finish() -> void:
	queue_free()
	done.emit()
