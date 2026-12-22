extends SceneTree
## Renders the player's vehicles (models/*.gd) as flat white icons with a few
## tones, on nothing, for tools/make_icons.py. Run with the game's project:
##   xvfb-run -a godot --path godot --rendering-driver opengl3 \
##       -s ../tools/render_vehicle_icons.gd -- --out=<folder>
## Ground vehicles from ahead and to the side, aircraft from above, nose up.

const NAMES := ["heavy_tank", "light_tank", "mdp", "rtv", "hovercraft", "bomber", "fighter", "helicopter", "airship"]
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform vec3 key;
void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = 0.36 + 0.64 * clamp(dot(n, normalize(key)) * 0.5 + 0.5, 0.0, 1.0);
	float lum = dot(COLOR.rgb, vec3(0.33));
	l *= COLOR.a < 0.75 ? 0.45 : mix(0.8, 1.0, clamp(lum * 3.0, 0.0, 1.0));  // windows and lights dark
	ALBEDO = vec3(pow(l, 2.2));
}
"""


func _init() -> void:
	var out := "."
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	await process_frame
	var sv := SubViewport.new()
	sv.size = Vector2i(1024, 1024)
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 10000
	cam.near = 1
	sv.add_child(cam)
	var n := MeshInstance3D.new()
	sv.add_child(n)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = SHADER
	n.material_override = m
	for i in NAMES.size():
		n.mesh = load("res://models/%s.gd" % NAMES[i]).build()
		var b := n.mesh.get_aabb()
		var mid := b.get_center()
		if i < 5:
			cam.look_at_from_position(mid + Vector3(-1.0, 0.42, -0.62).normalized() * 4000, mid)
			m.set_shader_parameter("key", Vector3(-0.5, 1.0, 0.1))
		else:
			cam.look_at_from_position(mid + Vector3(0, 4000, 0), mid, Vector3(0, 0, -1))
			m.set_shader_parameter("key", Vector3(-0.8, 0.7, -0.3))
		cam.size = b.size.length() * 1.05
		for k in 3:
			await process_frame
		sv.get_texture().get_image().save_png(out.path_join(NAMES[i] + ".png"))
	quit()
