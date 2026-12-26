extends SceneTree
## Test (port only): the start without the original's files (FilesPage). Needs
## a copy of them to work with:
##   godot --headless -s scripts/shot_files.gd -- <folder with the files> <an empty folder>
## Pictures, when not --headless: files_<name>.png.

var bad := 0


func _say(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s %s" % [what, "ok" if good else "FAIL"])


func _press(page: FilesPage, k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	page._unhandled_input(e)


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute("user://selftest")
		root.get_texture().get_image().save_png("user://selftest/files_%s.png" % name)


func _init() -> void:
	await process_frame
	var from: String = OS.get_cmdline_user_args()[0]
	var to: String = OS.get_cmdline_user_args()[1]
	GameFiles.test_place = to
	var ended := [0]
	var page := FilesPage.new()
	page.done.connect(func(): ended[0] += 1)
	root.add_child(page)
	_say("nothing there: all %d missing" % page.gone.size(), page.gone.size() == GameFiles.NEEDED.size())
	await _save("none")
	_say("it fits (%.0f of 200)" % page.bottom, page.bottom < 198 or DisplayServer.get_name() == "headless")
	_press(page, KEY_ENTER)
	_say("Enter with nothing there: stays", ended[0] == 0 and page.looks == 1)
	for n in GameFiles.NEEDED:
		if n != "themap.68k":
			DirAccess.copy_absolute(GameFiles.find_in(from, n), to.path_join(n.to_lower()))
	_press(page, KEY_ENTER)
	_say("one left: %s" % [page.gone], page.gone == ["themap.68k"] and ended[0] == 0)
	await _save("some")
	var f := FileAccess.open(to.path_join("ag2.exe"), FileAccess.READ_WRITE)
	f.seek_end()
	f.store_8(0)
	f.close()
	DirAccess.copy_absolute(GameFiles.find_in(from, "themap.68k"), to.path_join("THEMAP.68K"))
	_press(page, KEY_ENTER)
	_say("all there, but another AG2.EXE: says so", page.other and ended[0] == 0)
	await _save("other")
	DirAccess.copy_absolute(GameFiles.find_in(from, "AG2.EXE"), to.path_join("ag2.exe"))
	page._look()
	_press(page, KEY_ENTER)
	_say("the right one: on with the game", ended[0] == 1)
	print("files page: %d failed" % bad)
	quit()
