class_name GameFiles
extends RefCounted
## Locates the original Amiga game files. Nothing from the original game is
## shipped inside the Godot project: files are read at run time from an
## "original" folder next to the project (or next to the exported binary),
## or from the folder given with  --  --game-dir=<path>.

static var _dir := ""
static var test_place := ""  # shot_files.gd

## What the game cannot start without; AG2 (the end card), AG2INTRO, AG2EXTRO
## and the .CD files (the intro and the endings) can be left out.
const NEEDED := ["AG2.EXE", "themap.68k", "RESRC12.SQ3", "MANU9c.SQ3", "R&D6.SQ3", "CPBOT1.SQ3", "CPBOT3.SQ3", "NCP2R6.SQ3"]
const AG2_MD5 := "1dbc83bc834de7e967b6652c5ff4c6a8"  # the version all the addresses are from


## Where the files are, or should go: the folder beside the program (beside
## the project when run from Godot).
static func place() -> String:
	if test_place != "":
		return test_place
	if dir() != "":
		return _dir
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://").path_join("../original").simplify_path()
	return OS.get_executable_path().get_base_dir().path_join("original")


static func missing() -> Array:
	var at := place()
	if not DirAccess.dir_exists_absolute(at):
		return NEEDED.duplicate()
	return NEEDED.filter(func(n): return find_in(at, n) == "")


## An AG2.EXE, but not the one the remake is made from.
static func other_version() -> bool:
	return path("AG2.EXE") != "" and FileAccess.get_md5(path("AG2.EXE")) != AG2_MD5


static func dir() -> String:
	if _dir != "":
		return _dir
	var candidates: Array[String] = []
	if test_place != "":
		return test_place if find_in(test_place, "AG2.EXE") != "" else ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--game-dir="):
			candidates.append(a.trim_prefix("--game-dir="))
	candidates.append(ProjectSettings.globalize_path("res://").path_join("../original"))
	candidates.append(OS.get_executable_path().get_base_dir().path_join("original"))
	for cnd in candidates:
		if DirAccess.dir_exists_absolute(cnd) and find_in(cnd, "AG2.EXE") != "":
			_dir = cnd.simplify_path()
			return _dir
	return ""


## Case-insensitive lookup (Amiga file names are not case sensitive).
static func find_in(folder: String, name: String) -> String:
	var d := DirAccess.open(folder)
	if d == null:
		return ""
	for f in d.get_files():
		if f.to_lower() == name.to_lower():
			return folder.path_join(f)
	return ""


static func path(name: String) -> String:
	return find_in(dir(), name)


static func bytes(name: String) -> PackedByteArray:
	var p := path(name)
	return FileAccess.get_file_as_bytes(p) if p != "" else PackedByteArray()
