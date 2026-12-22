extends SceneTree
## Headless check:  godot --headless --path godot -s scripts/selftest.gd
## Decodes every screen and writes PNGs to user://selftest/.

func _init() -> void:
	var exe := AmigaExe.new()
	var ok := exe.load_file(GameFiles.path("AG2.EXE"))
	print("exe: ", ok, " ", exe.error, " hunks=", exe.hunk_sizes)
	DirAccess.make_dir_recursive_absolute("user://selftest")
	for s in ["CPBOT1.SQ3", "CPBOT3.SQ3", "NCP2R6.SQ3", "MANU9c.SQ3", "R&D6.SQ3", "RESRC12.SQ3"]:
		var idx := Sq3.decode(GameFiles.bytes(s))
		var p := 0x25A8A if s in ["MANU9c.SQ3", "R&D6.SQ3", "RESRC12.SQ3"] else 0x3946
		var img := Sq3.to_image(idx, exe.palette(p))
		img.save_png("user://selftest/%s.png" % s.get_basename())
		print(s, " -> ", idx.size(), " px, checksum ", hash(idx))
	print("out: ", ProjectSettings.globalize_path("user://selftest"))
	quit(0 if ok else 1)
