class_name GameFiles
extends RefCounted
## Locates the original Amiga game files. Nothing from the original game is
## shipped inside the Godot project: files are read at run time from an
## "original" folder next to the project (or next to the exported binary),
## or from the folder given with  --  --game-dir=<path>.

static var _dir := ""


static func dir() -> String:
	if _dir != "":
		return _dir
	var candidates: Array[String] = []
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
