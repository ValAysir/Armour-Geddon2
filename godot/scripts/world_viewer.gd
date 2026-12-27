extends Node3D
## The 3D world: the original map with every object in place, and the vehicles.
## Cockpit keys follow the game's key map (0x20502, actions 0x20796; see
## FORMATS "Cockpit keys" and "Views"), with WASD instead of the cursor keys
## (which still work), Q/E for the payload keys W/S, Ctrl for the Amiga key,
## Shift+A for A on its own, Caps Lock for lowering the gun, Insert for Help:
##   W/S throttle (aircraft: nose down/up), A/D turn or bank, +/- throttle,
##   , . rudder, Space fire, V small screen, Q next entry, E use it, Tab/Caps
##   Lock gun, \ engine, Backspace brake, T / Shift+T target, Right Alt or
##   Right Ctrl flare, Insert/Delete shield charge rate, B beacon, Alt+A /
##   Ctrl+A / Shift+A autopilot, F1-F6 vehicles, M map, Shift+M last message,
##   Esc operations screen, Shift+Esc self destruct, P pause;
##   views: 1 cockpit, 2 nose, 3 satellite, 4 weapon, 5-7 external, 8 fly-by,
##   9 target (Shift: from it), ` tower; [ ] ; ' and the keypad turn the view,
##   I/O/K distance (cockpit: radar range), J/U camera down/up.
## Port only: F12 shows a status line. Without a vehicle (only the tests
## start it so) the view is a free camera: WASD move, Q/E down/up, arrow keys
## or right mouse look, Shift fast, Tab or Esc to the screens.
## Uses the game's own field of view and its sky and ground palette colours.

## Palettes by daylight step (Strategy.daylight, 0 day .. 11 night; 0x3600 /
## 0x36A4): the world's 16 colours (the upper 16 repeat them), the cockpit
## panel's 32, the night sight's greens for the cockpit window, and the
## satellite view's own.
const PAL_WORLD_TABLE := 0x3886
const PAL_SIGHT_TABLE := 0x38B6
const PAL_PANEL_TABLE := 0x38E6
const PAL_SIGHT_PANEL_TABLE := 0x3916  # the night sight's panel colours (32)
const PAL_SATELLITE := 0x4266
var _pal_key := []
var _world_colours := PackedColorArray()
var _panel_colours := PackedColorArray()
const COLOUR_GROUND := Horizon.GROUND  # the horizon fill (0x6BE): plane 3 set, plane 0 sky
const COLOUR_SKY := Horizon.SKY
## The game projects with a focal length of 99 pixels in both directions on its
## 320x200 screen (view descriptor at 0x249F6), i.e. about 90 degrees vertically.

var exe: AmigaExe
var shapes: Array[Shapes.Shape] = []
var map: WorldMap
var slot := -1  # the player vehicle slot being driven (from the hangar's lifts)
var pal := 0
var camera := Camera3D.new()
var label := Label.new()
var holder := Node3D.new()
var yaw := 0.0
var pitch := -0.25
var env := Environment.new()
## The sky and the ground (0x6BE), one per view: the full screen (descriptor
## 0x249F6, centre 159, 99) and the cockpit window (0x249DA, centre 159, 54).
## Drawn as the canvas background of each viewport, behind the 3D world.
var horizon: Horizon
var window_horizon: Horizon
var _sky_col := Color.SKY_BLUE
var _ground_col := Color.DARK_OLIVE_GREEN
var sky_mat := ProceduralSkyMaterial.new()
var vehicle: GroundVehicle
var vehicle_node := MeshInstance3D.new()
var driving := false
var clock := GameClock.new()
var home := Vector2i.ZERO  # where driving started: the autopilot's waypoint
var prev_pos := Vector2.ZERO
var prev_heading := 0.0
var prev_altitude := 0.0  # port: the height is blended between game frames too
var crashes := 0
var bumps := 0  # bumps into our other vehicles (test counter)
var dumps_taken := 0  # fuel dumps driven into (test counter)
var plane: Aircraft
var prev_plane_pos := Vector3.ZERO
var prev_plane_basis := Basis()
var last_crash := ""
var combat: Combat
var strategy: Strategy  # the economy and missions run under the 3D view too
var combat_node := Node3D.new()
var combat_meshes := {}  # shape index -> mesh
var unit_nodes: Array[MeshInstance3D] = []
var shot_nodes: Array[MeshInstance3D] = []
var decoy_pressed := false
var paused := false
## Views (keys 1 and 5): the cockpit (view kind 0, 0x1E868) or the port's chase camera.
const VIEW_COCKPIT := Views.COCKPIT
var views := Views.new()
var view: int:
	get:
		return views.kind
var label_on := false  # F12: the port's own status line (not in the game)
var pod_nodes: Array[MeshInstance3D] = []
## The option keys' settings, kept between visits to the 3D view.
static var hud := 0xF11  # H (0x208A6): 0x219BC, 0x611..0xF11 in steps of 0x100
static var control := 2  # C (0x20920): 0x209AC, 0 mouse, 1 A-joystick, 2 keyboard, 3 joystick
## The game sets both at start from the speed of the machine (0x21E02): it
## counts a busy loop through one frame, d1, and takes cloud level 5 -
## min(d1 >> 13, 5) and view level min(d1 >> 12, 8). An A500 counts a few
## thousand (no clouds, view level 1); a faster Amiga gets clouds and a longer
## view. Port choice: the settings of an Amiga about four times an A500's
## speed (a count of 20480: cloud level 3, view level 5), which is what the
## clouds in screenshots from an emulated Amiga look like; F7 and F8 change
## them as in the game.
static var cloud_level := 3  # F7 (0x208D8): 0x1CAAC, 0..5; fewer clouds the higher
static var view_level := 5  # F8 (0xB9B6): 0xBA58, 0..8
static var time_factor := 1  # F9 (0x20B5A): 0x136E8, 1/2/4/8 world passes per frame
static var low_res := false  # F10 (0x4286): 0x4374
const CONTROL_TEXTS := [0x4CA8, 0x4CB2, 0x4C9B, 0x4C8E]  # 0x20998
const VIEW_RANGES := 0x1C740  # words 40..120 by view level
const VIEW_CELLS := 0x1C71C  # per level: the near and far cell counts - 1 (-1: none)
const CLOUD_CELLS := 0x1CAAE  # 64 x [count, list offset]; the lists from +0x80
var cloud_holder := Node3D.new()
var fuel: Fuel = null  # the driven vehicle's fuel (the slot's own)
var second = null  # +$98: the second target, a fuel pod or a base record (Strategy.Pod)
var _refuel := false  # 0x1D200: F asked for fuel
var _teleport = null  # [from pod, to pod] while one is under way (vehicle state 0x1E)
var _shape_at := {}  # shape address -> index
var _towers: Array = []  # the control towers' camera points
const RADAR_CELLS := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 1),
	Vector2i(-1, 1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, -1)]  # 0x1DA42: (dx, dz)
## Crashes and destruction (Wreck): the wreck that takes over from the vehicle,
## the frames since it was gone, and the smoke puffs (0x10F750: 80 records of
## position, size and a list of colour words, one a frame, 0x1D212).
var wreck: Wreck = null
var lift_nodes: Array = []
## 0x1D468: while a lift is below the ground (+$06 > 0) its shaft is drawn
## too, the shapes of the type offsets at 0x1133EC and 0x1133E4 (-0x258,
## -0x260: 70 and 71, the walls), each at half its height (+$22) below the
## ground, after the lift (priorities 0x1F6DA + 1, - 3). They go in the
## surfaces' later pass, last, so the ground and roads do not cover them.
var pit_nodes: Array = []
var lift_frames: Array = []  # port, the modern look: each lift's frame round its mouth (models/lift.gd)
const PIT_TYPES := [-0x258, -0x260]
const LIFT_SINK := 0.03  # Godot units: a lift's platform under ground level (the shaders hide past 0.06)
var _struct_at := {}  # structure index -> [shape, instance] in the shape's MultiMesh
var _struct_mm := {}  # shape -> its MultiMesh
var _struct_nodes := {}  # structure index -> its own node once its shape has changed  # the lifts' platforms, by Strategy.lifts index
var leaving := false
var sound: Sound  # the game's sound (0x668A)
var _was_locked := false
var _layer: CanvasLayer  # the screen: shaken sideways by a damaging hit (Combat.judder)
var _blank_time := 0.0
var _taking := -1  # the slot _take_slot is taking over  # off to the screens (the scene is about to change)
var shake_mask := 0  # +$92 of the driven vehicle (Strategy.surface_pass)
var _wreck_gone := 0
var _wreck_boom := false
const WRECK_HOLD := 20  # port: game frames the scene stays after the wreck is gone
var puffs: Array[Combat.Puff]:  # the smoke (Combat.puffs, shared with the wrecks nobody drives)
	get:
		return combat.puffs
## Port (Display.lit): the modern look's explosions, trails and smoke.
var fx: Effects = null
var _shot_prev: Array = []  # by shot: where it was a game frame ago (Vector3), or null if it was not in flight
var _shot_seen: Array = []  # by shot: [state, shape offset, mesh] as last drawn
var _wreck_seen := {}  # wrecks (Wreck, or a unit's record) whose first explosion is done
var puff_nodes: Array[MeshInstance3D] = []
var _puff_mats := {}
var cockpit: Cockpit
var panel := TextureRect.new()
var main_vp := SubViewport.new()  # the full screen's world (port: at Display's resolution)
var main_rect := TextureRect.new()
var _horizon_rects: Array[TextureRect] = []
var compass := Compass.new()  # port: the compass strip (N)
var _display_version := -1
var window_vp := SubViewport.new()  # the 320x109 window on the world
var window_cam := Camera3D.new()
var window_rect := TextureRect.new()
var _panel_key := []
var text_printer: GameText
var _ground_brake := false  # +$D0 of a ground vehicle: lights B, does nothing
var sight_rect := TextureRect.new()  # the sight's sprites over the world window
var screen_ctrl := Control.new()  # holds the small screen's picture of the target
var screen_model: ModelView
var _armed := {}  # load entry -> true: the +6 flag of the non-weapon kit (cloak, night sight...)
var _frames := 0
## The other deployed slots' vehicles, which drive themselves (Strategy.slot_pass):
## a node each, and where they were a game frame ago for blending.
var slot_nodes: Array[MeshInstance3D] = []
var slot_prev: Array = []  # by slot: where the vehicle was a game frame ago (Transform3D), or null
var _unit_prev: Array = []  # the same for the computer's units
var marks := preload("res://scripts/target_marks.gd").new()  # port: the targeting display's marks in the cockpit
var slot_shown: Array = []  # design shown on each node


func _ready() -> void:
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky_mat.sun_angle_max = 0.0
	sky_mat.sky_curve = 0.0001
	sky_mat.ground_curve = 0.0001
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 250.0
	add_child(sun)
	_make_shadow_catcher()
	_apply_lighting()
	add_child(holder)
	camera.near = 1.0
	camera.far = 90000.0
	camera.fov = rad_to_deg(2.0 * atan(100.0 / Cockpit.VIEW_FOCAL))  # 320x200, focal 159 (Cockpit.FOCAL)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	# Port: the full screen's world is drawn into its own render target, so it
	# can be finer than the 320 x 200 the screens are laid out at (Display).
	main_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	main_vp.add_child(camera)
	add_child(main_vp)
	var main_layer := CanvasLayer.new()
	add_child(main_layer)
	main_rect.texture = main_vp.get_texture()
	# The texture is Display's size; it is shown over the 320 x 200 layout.
	main_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	main_rect.stretch_mode = TextureRect.STRETCH_SCALE
	main_rect.size = Vector2(320, 200)
	main_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_layer.add_child(main_rect)
	var layer := CanvasLayer.new()
	_layer = layer
	add_child(layer)
	var radial_layer := CanvasLayer.new()  # port: the pad's radial menus, over everything
	radial_layer.layer = 10
	add_child(radial_layer)
	radial = RadialMenu.new()
	radial_layer.add_child(radial)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	window_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	window_cam.near = camera.near
	window_cam.far = camera.far
	window_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	# Focal length 54 over 109 rows: vertical field 2 x atan(54.5 / 54).
	window_cam.fov = rad_to_deg(2.0 * atan(Cockpit.WINDOW_H * 0.5 / Cockpit.VIEW_FOCAL))
	window_vp.add_child(window_cam)
	for vp in [main_vp, window_vp]:
		var bg := CanvasLayer.new()
		bg.layer = -1
		var tr := TextureRect.new()
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.material = Backdrop.material()  # port: the textured ground and sky (Display)
		bg.add_child(tr)
		vp.add_child(bg)
		_horizon_rects.append(tr)
	_apply_resolution()
	RenderingServer.frame_pre_draw.connect(_draw_horizon)
	add_child(window_vp)
	window_rect.texture = window_vp.get_texture()
	window_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	window_rect.stretch_mode = TextureRect.STRETCH_SCALE
	window_rect.size = Vector2(320, Cockpit.WINDOW_H)
	window_rect.visible = false
	window_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(window_rect)
	marks.visible = false
	layer.add_child(marks)
	sight_rect.size = Vector2(320, Cockpit.WINDOW_H)
	sight_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sight_rect.visible = false
	layer.add_child(sight_rect)
	compass.visible = false
	layer.add_child(compass)
	external_hud.exe = Game.exe
	external_hud.visible = false
	layer.add_child(external_hud)
	panel.position = Vector2(0, Cockpit.PANEL_Y)
	panel.size = Vector2(320, 200 - Cockpit.PANEL_Y)
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(panel)
	screen_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_ctrl.size = Vector2(320, 200)
	layer.add_child(screen_ctrl)
	screen_model = ModelView.new(screen_ctrl)
	layer.add_child(label)
	label.visible = false
	if not Game.ensure():
		label.visible = true
		label.text = Game.error
		return
	exe = Game.exe
	shapes = Game.shapes
	map = Game.map
	strategy = Game.strategy
	add_child(cloud_holder)
	_set_detail()
	_build()
	_start_position()
	add_child(vehicle_node)
	vehicle_node.visible = false
	combat = Game.combat  # the world's records live on across the screens
	sound = Sound.new(exe)
	add_child(sound)
	combat.on_speech = sound.say
	combat.on_jettison = func(k: int) -> void:
		if fuel != null:
			fuel.jettison(k)
	combat.auto_lock = false  # the cockpit's T picks the target
	strategy = Game.strategy
	combat.use_strategy(strategy)
	Game.on_message = _on_message
	combat.on_note = func(text: String) -> void:
		if cockpit != null:
			cockpit.note(text, 0x32)
	for i in shapes.size():
		_shape_at[shapes[i].addr] = i
	for st in map.structures:
		if st.cls == 0:  # 0x22316: a control tower's camera, 0xE00 up
			_towers.append(Vector3(st.x, Views.TOWER_HEIGHT, -st.z) * WorldMap.GODOT_SCALE)
	for k in 8:  # 5 teleport pods, then 3 fuel pods
		var n := MeshInstance3D.new()
		n.visible = false
		add_child(n)
		pod_nodes.append(n)
	for k in Combat.PUFFS:
		var n := MeshInstance3D.new()
		n.visible = false
		add_child(n)
		puff_nodes.append(n)
	combat.set_difficulty(Game.difficulty)
	add_child(combat_node)
	for i in Combat.UNITS + Combat.ALL_SHOTS:
		var n := MeshInstance3D.new()
		n.visible = false
		combat_node.add_child(n)
		if i < Combat.UNITS:
			unit_nodes.append(n)
			_unit_prev.append(null)
		else:
			shot_nodes.append(n)
			_shot_prev.append(null)
			_shot_seen.append([-1, 0, null])
	for k in Strategy.SLOTS:
		var n := MeshInstance3D.new()
		n.visible = false
		add_child(n)
		slot_nodes.append(n)
		slot_prev.append(null)
		slot_shown.append(-1)
	if Net.taken(Game.launch_slot):  # port, two players: the partner was quicker
		Game.launch_slot = -1
		Net._say("THE OTHER PLAYER HAS THAT VEHICLE")
		_to_screens.call_deferred(Game.SCREEN_OPS)
	elif Game.launch_slot >= 0:
		_take_slot(Game.launch_slot)
		Game.launch_slot = -1
	elif Game.watch:
		_start_watch()


func _build() -> void:
	for c in holder.get_children():
		c.queue_free()
	var colours := _world_pal()
	env.ambient_light_color = Color.WHITE
	_sky_col = colours[COLOUR_SKY]
	_ground_col = colours[COLOUR_GROUND]
	sky_mat.sky_top_color = colours[COLOUR_SKY]
	sky_mat.sky_horizon_color = colours[COLOUR_SKY]
	sky_mat.ground_bottom_color = colours[COLOUR_GROUND]
	sky_mat.ground_horizon_color = colours[COLOUR_GROUND]
	Shapes.patterns = exe
	var by_shape := {}
	var surface_order := {}  # surface shapes in the order the map first lists them
	_struct_at.clear()
	_struct_nodes.clear()
	_struct_mm.clear()
	map.reshaped.clear()
	_bld.clear()
	_bld_nodes.clear()
	_bld_dirty = true
	# The lifts move, so each is its own node (Strategy.lift_states).
	var lift_of := {}
	for i in strategy.lifts.size():
		lift_of[strategy.lifts[i].index] = i
	lift_nodes.clear()
	lift_nodes.resize(strategy.lifts.size())
	pit_nodes.clear()
	pit_nodes.resize(strategy.lifts.size())
	lift_frames.clear()
	lift_frames.resize(strategy.lifts.size())
	for it in map.items:
		if it.structure >= 0 and lift_of.has(it.structure):
			var ln := MeshInstance3D.new()
			ln.mesh = Shapes.build_mesh(shapes[map.draw_shape(it.shape)], colours)
			ln.transform = Transform3D(Basis.from_scale(Vector3.ONE * WorldMap.GODOT_SCALE), it.pos * WorldMap.GODOT_SCALE)
			# Port: its face just under ground level (the game's is at it), so a
			# vehicle standing on it is not drawn into it.
			ln.set_meta("top", ln.position.y - LIFT_SINK)
			holder.add_child(ln)
			lift_nodes[lift_of[it.structure]] = ln
			var walls := []
			if Shapes.lit:
				# The modern look: its own shaft (shown while the lift is down, as
				# the original's walls) and a frame round the mouth (always).
				var at := Vector3(it.pos.x, 0, it.pos.z) * WorldMap.GODOT_SCALE
				var shaft := MeshInstance3D.new()
				shaft.mesh = LiftModel.shaft()
				shaft.transform = Transform3D(Basis.from_scale(Vector3.ONE * WorldMap.GODOT_SCALE), at)
				shaft.set_meta("skirt", false)
				shaft.visible = false
				holder.add_child(shaft)
				walls.append(shaft)
				var fr := MeshInstance3D.new()
				fr.mesh = LiftModel.frame()
				fr.transform = shaft.transform
				holder.add_child(fr)
				lift_frames[lift_of[it.structure]] = fr
				pit_nodes[lift_of[it.structure]] = walls
				continue
			for j in PIT_TYPES.size():
				var pid := map.draw_shape(map.shape_for_type(PIT_TYPES[j]))
				var pn := MeshInstance3D.new()
				var lists := []
				for k in 8:  # one mesh per draw list, picked by the camera's octant
					lists.append(Shapes.build_mesh(Shapes.for_list(exe, shapes[pid], k), colours, true, 127 - 4 * j))
				pn.set_meta("lists", lists)
				# Shape 70 (-0x260) is ground-coloured faces outside the walls, drawn
				# before them (priority - 3) by the game's painter: they cover what of
				# the shaft would show outside its mouth. With a depth buffer they
				# would cover the mouth as well, so the port leaves them out.
				pn.set_meta("skirt", PIT_TYPES[j] == -0x260)
				pn.mesh = lists[0]
				var h := exe.s32(shapes[pid].addr + 0x22)
				pn.transform = Transform3D(Basis.from_scale(Vector3.ONE * WorldMap.GODOT_SCALE),
					Vector3(it.pos.x, -(h >> 1), it.pos.z) * WorldMap.GODOT_SCALE)
				pn.visible = false
				var mm := (lists[0] as ArrayMesh).surface_get_material(0).duplicate() as ShaderMaterial
				var half := 1500.0 * WorldMap.GODOT_SCALE  # the lift's mouth (shape 72: +-1500)
				mm.set_shader_parameter("mouth", Vector3(it.pos.x * WorldMap.GODOT_SCALE, it.pos.z * WorldMap.GODOT_SCALE, half))
				pn.material_override = mm
				holder.add_child(pn)
				walls.append(pn)
			pit_nodes[lift_of[it.structure]] = walls
			continue
		if Display.lit and it.structure >= 0 and _note_building(map.structures[it.structure]):
			continue  # the modern look's buildings (_split_buildings)
		var id := map.draw_shape(it.shape)
		var pos := it.pos
		if it.structure >= 0:  # its shape as it is now: damaged, rubble, captured
			var st: WorldMap.Structure = map.structures[it.structure]
			if st.shape < 0:
				continue  # a used fuel dump (WorldMap.take)
			id = map.draw_shape(st.shape)
			# Standing on the ground by its shape as it is now: half that
			# shape's height (+$22) up. The record's +$06 holds the same after
			# a reshape (0x180B2), but is the kind's +$0A (0 for every kind)
			# until the first one, which sank whole buildings by half their
			# height.
			pos.y = exe.s32(shapes[st.shape].addr + 0x22) >> 1
		if not by_shape.has(id):
			by_shape[id] = []
		if it.structure >= 0:
			_struct_at[it.structure] = [id, by_shape[id].size()]
		by_shape[id].append(pos * WorldMap.GODOT_SCALE)
		if it.section == 2 and not surface_order.has(id):
			surface_order[id] = surface_order.size()
	var basis := Basis.from_scale(Vector3.ONE * WorldMap.GODOT_SCALE)
	_hill_pos.clear()
	_hill_mm.clear()
	_hill_at = Vector3.INF
	for id in by_shape:
		if Display.lit and id in HILL_SHAPES:  # sculpted near the camera, the original beyond (_hill_lod)
			var near_far := []
			for sculpt in [true, false]:
				var hm := MultiMesh.new()
				hm.transform_format = MultiMesh.TRANSFORM_3D
				hm.mesh = Shapes.build_mesh(shapes[id], colours, false, 0, sculpt)
				var hn := MultiMeshInstance3D.new()
				hn.multimesh = hm
				hn.custom_aabb = AABB(Vector3(-1e6, -1e5, -1e6), Vector3(2e6, 2e5, 2e6))
				hn.set_meta("shape", id)
				hn.set_meta("kind", 1)
				if not sculpt:  # all far past the shadows' reach
					hn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(hn)
				near_far.append(hm)
			_hill_mm[id] = near_far
			_hill_pos[id] = PackedVector3Array(by_shape[id])
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		if surface_order.has(id):
			mm.mesh = Shapes.build_mesh(shapes[id], colours, true, -120 + surface_order[id])
		else:
			mm.mesh = Shapes.build_mesh(shapes[id], colours)
		var list: Array = by_shape[id]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, Transform3D(basis, list[i]))
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.custom_aabb = AABB(Vector3(-1e6, -1e5, -1e6), Vector3(2e6, 2e5, 2e6))
		node.set_meta("shape", id)
		node.set_meta("kind", 2 if surface_order.has(id) else 1)
		holder.add_child(node)
		_struct_mm[id] = mm
	_build_clouds()
	_apply_options()


## F8 (0xB9B6..0xBA54): every shape's draw distance +$28 = (its long +$1E x
## the level's range word) >> 3. The port measures it from the camera to the
## object's origin; how the game compares +$28 is not traced. The pairs at
## 0x1C71C the level also sets (0x1C752 / 0x1C754) are not ported.
## Port: the hills (scenery shapes 132-143: each 12,000 to 50,000 game units
## across, thousands placed, faces dithered in the browns; 128-131 are the
## small scenery and keep their fills) and their detail texture (Shapes'
## shader, `terrain`; textures/rock_detail.png from tools/make_rock.py).
const HILL_SHAPES := [132, 133, 134, 135, 136, 137, 138, 139, 140, 141, 142, 143]
# --- Port (Display.lit): the buildings (models/buildings.gd) -------------------
#
# Every structure on the map in the modern look: by the shape it has now
# (damage, rubble, the rocket's stages) and by whose it is (its class), so a
# captured one turns from red to blue. One pair of MultiMeshes for each shape
# and side: the full models within BUILDING_NEAR of the camera, plain ones
# without shadows beyond (all plain with F10's low detail).
const Buildings := preload("res://models/buildings.gd")
const BUILDING_NEAR := 200000.0  # game units (about 1.5 km)
const BUILDING_STEP := 10000.0
var _bld := {}  # structure index -> [shape, side, place (Godot units)]
var _bld_nodes := {}  # shape * 4 + side -> [near node, far node]
var _bld_dirty := true
var _bld_at := Vector3.INF
var _bld_captures := 0


## Takes a structure down as it is now; false when the modern look has no model of it.
func _note_building(st: WorldMap.Structure) -> bool:
	if st.shape < 0:  # a used fuel dump (WorldMap.take)
		_bld.erase(st.index)
		return true
	if not Buildings.has(st.shape):
		return false
	var h := exe.s32(shapes[st.shape].addr + 0x22) >> 1
	_bld[st.index] = [st.shape, Buildings.side_of(st.cls), Vector3(st.x, h, -st.z) * WorldMap.GODOT_SCALE]
	return true


func _split_buildings(cam: Vector3) -> void:
	if _bld.is_empty() and _bld_nodes.is_empty():
		return
	var sc := WorldMap.GODOT_SCALE
	if map.captures != _bld_captures:
		_bld_captures = map.captures
		for i in _bld:
			_bld[i][1] = Buildings.side_of(map.structures[i].cls)
		_bld_dirty = true
	var flat := Vector3(cam.x, 0, cam.z)
	if not _bld_dirty and flat.distance_to(_bld_at) < BUILDING_STEP * sc:
		return
	_bld_dirty = false
	_bld_at = flat
	var r2 := 0.0 if low_res else BUILDING_NEAR * sc * BUILDING_NEAR * sc
	var bufs := {}  # shape * 4 + side -> [near, far] instance transforms
	for i in _bld:
		var b: Array = _bld[i]
		var p: Vector3 = b[2]
		var key: int = b[0] * 4 + b[1]
		if not bufs.has(key):
			bufs[key] = [PackedFloat32Array(), PackedFloat32Array()]
		var dx := p.x - cam.x
		var dz := p.z - cam.z
		bufs[key][0 if dx * dx + dz * dz < r2 else 1].append_array([sc, 0.0, 0.0, p.x, 0.0, sc, 0.0, p.y, 0.0, 0.0, sc, p.z])
	var fresh := false
	for key in bufs:
		if _bld_nodes.has(key):
			continue
		fresh = true
		var pair := []
		for k in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = Buildings.mesh_for(key / 4, key % 4, k == 1)
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			n.custom_aabb = AABB(Vector3(-1e6, -1e5, -1e6), Vector3(2e6, 2e5, 2e6))
			n.set_meta("shape", key / 4)
			n.set_meta("kind", 1)
			if k == 1:
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(n)
			pair.append(n)
		_bld_nodes[key] = pair
	for key in _bld_nodes:
		for k in 2:
			var n: MultiMeshInstance3D = _bld_nodes[key][k]
			var buf: PackedFloat32Array = bufs[key][k] if bufs.has(key) else PackedFloat32Array()
			n.visible = not buf.is_empty()
			if buf.is_empty():
				continue
			if n.multimesh.instance_count != buf.size() / 12:
				n.multimesh.instance_count = buf.size() / 12
			n.multimesh.buffer = buf
	if fresh:
		_apply_view_level()  # the new nodes' draw distances


## Port (Display.lit): the sculpted hills (SculptedHills, about 1,400
## triangles each, where the original has 4 to 18) are drawn only within
## HILL_NEAR of the camera, the original shapes beyond: with thousands of hills
## in the far view, all sculpted was some 15 million triangles a frame (10 fps
## on a Steam Deck). The split is made again when the camera has moved
## HILL_STEP; a hill near the line is drawn once, in one or the other.
const HILL_NEAR := 500000.0  # game units (about 3.8 km)
const HILL_STEP := 40000.0
var _hill_pos := {}  # hill shape -> its places (Godot units)
var _hill_mm := {}  # hill shape -> [near MultiMesh (sculpted), far MultiMesh (original)]
var _hill_at := Vector3.INF  # where the camera was at the last split


func _hill_lod(cam: Vector3) -> void:
	if _hill_mm.is_empty():
		return
	var sc := WorldMap.GODOT_SCALE
	var flat := Vector3(cam.x, 0, cam.z)
	if _hill_at != Vector3.INF and flat.distance_to(_hill_at) < HILL_STEP * sc:
		return
	_hill_at = flat
	var r2 := HILL_NEAR * sc * HILL_NEAR * sc
	for id in _hill_mm:
		var places: PackedVector3Array = _hill_pos[id]
		var bufs := [PackedFloat32Array(), PackedFloat32Array()]
		for p in places:
			var dx := p.x - cam.x
			var dz := p.z - cam.z
			var b: PackedFloat32Array = bufs[0 if dx * dx + dz * dz < r2 else 1]
			b.append_array([sc, 0.0, 0.0, p.x, 0.0, sc, 0.0, p.y, 0.0, 0.0, sc, p.z])
		for k in 2:
			var mm: MultiMesh = _hill_mm[id][k]
			mm.instance_count = bufs[k].size() / 12
			if mm.instance_count > 0:
				mm.buffer = bufs[k]
const ROCK_TEXTURE := "res://textures/rock_detail.png"
const ROCK_TEXTURE_HD := "res://textures/rock_detail_hd.png"  # the modern look's (tools/make_rock_hd.py)
const ROCK_TILE := 12000.0  # game units across the texture
const SCREE_TOP := 4000.0  # game units up: the scree gathers below
static var _rock: Texture2D
static var _rock_hd: Texture2D
## Port: the ground surfaces by shape (section 2 of the map; their area types
## 0x225FE beside): 1 roads and runways (87-100, fill 0x8000, black, the
## markings 0xC403), 2 water (102-119, 0x7000, colour 12; area types 0-4),
## 3 the large ground patches (78, 80, 82: 1,400 placed, dithers 0xD147
## and 0xCD07 and two solid colours), 4 the pads (84-86, dithered).
const SURFACE_KINDS := {78: 3, 80: 3, 82: 3, 84: 4, 85: 4, 86: 4,
	87: 1, 89: 1, 91: 1, 93: 1, 95: 1, 96: 1, 97: 1, 98: 1, 100: 1,
	102: 2, 103: 2, 104: 2, 105: 2, 107: 2, 109: 2, 111: 2, 112: 2, 113: 2, 114: 2,
	116: 2, 117: 2, 118: 2, 119: 2}
const SURFACE_TEXTURE := "res://textures/surface_detail.png"
const SURFACE_TILE := 16000.0  # game units across the texture
static var _surface: Texture2D
## Port: the structures (section 1 of the map: shapes 144-201 and the flat
## 72 and 180) and their detail texture (textures/structure_detail.png from
## tools/make_structure.py). The small ones (under 600 game units across:
## 146, 150, 179, 201) are metal all over.
const SMALL_STRUCTURES := [146, 150, 179, 201]
const STRUCTURE_TEXTURE := "res://textures/structure_detail.png"
const STRUCTURE_TILE := 2400.0  # game units across the texture
static var _structure: Texture2D


## Port: the vehicles' own copies of their shapes' materials, with the
## shader's `vehicle` set (Display.vehicle_texture): the player's vehicle,
## the enemy's units and our other vehicles out on the map. Keyed by the
## shared material, made once.
var _vehicle_mats := {}


## Gives `n` (a vehicle's node) the vehicle copies of its mesh's
## materials, or (on false) the shared ones back.
func _skin_vehicle(n: MeshInstance3D, on := true) -> void:
	var m := n.mesh
	for i in n.get_surface_override_material_count():
		n.set_surface_override_material(i, null)
	if not on or m == null:
		return
	for i in m.get_surface_count():
		var orig := m.surface_get_material(i)
		if not (orig is ShaderMaterial) or orig.has_meta("modern"):
			continue  # the modern models have their own material
		if not _vehicle_mats.has(orig):
			var dup: ShaderMaterial = orig.duplicate()
			dup.set_shader_parameter("structure_tex", _structure_tex())
			dup.set_shader_parameter("vehicle", 1 if Display.vehicle_texture else 0)
			_vehicle_mats[orig] = dup
		n.set_surface_override_material(i, _vehicle_mats[orig])


static func _structure_tex() -> Texture2D:
	if _structure == null:
		_structure = Backdrop.load_mipmapped(STRUCTURE_TEXTURE)[0]
	return _structure


static func _surface_tex() -> Texture2D:
	if _surface == null:
		_surface = Backdrop.load_mipmapped(SURFACE_TEXTURE)[0]
	return _surface


static func _rock_tex() -> Texture2D:
	if _rock == null:
		_rock = Backdrop.load_mipmapped(ROCK_TEXTURE)[0]
	return _rock


static func _rock_hd_tex() -> Texture2D:
	if _rock_hd == null:
		_rock_hd = Backdrop.load_mipmapped(ROCK_TEXTURE_HD)[0]
	return _rock_hd


func _apply_view_level() -> void:
	for dup in _vehicle_mats.values():  # port: Display.vehicle_texture
		dup.set_shader_parameter("vehicle", 1 if Display.vehicle_texture else 0)
	# Port: the far view (Display) puts the limits aside for the fog's distance
	# (the shapes' shader); the game's own limits otherwise.
	var far: bool = Display.far_view
	var sc := WorldMap.GODOT_SCALE
	RenderingServer.global_shader_parameter_set("fog_on", 1.0 if far else 0.0)
	RenderingServer.global_shader_parameter_set("fog_start", Display.FOG_START * sc)
	RenderingServer.global_shader_parameter_set("fog_end", Display.FOG_END * sc)
	var d2 := exe.u16(VIEW_RANGES + view_level * 2)
	var near := exe.s16(VIEW_CELLS + view_level * 4)  # 0x1C752: cells - 1 drawn whole
	var far_cells := exe.s16(VIEW_CELLS + view_level * 4 + 2)  # 0x1C754: - 1 more, surfaces and clouds only
	for n in holder.get_children() + cloud_holder.get_children():
		if n.has_meta("shape"):
			var a: int = shapes[n.get_meta("shape")].addr
			var d := (exe.u32(a + 0x1E) * d2) >> 3
			var mm: MultiMesh = n.multimesh
			# The shape's own copy of its material, with the limit as a uniform.
			var base := mm.mesh.surface_get_material(0) as ShaderMaterial
			if base == null:
				continue  # lines only: drawn at any distance
			var mat := n.material_override as ShaderMaterial
			if mat == null or mat.shader != base.shader:
				mat = base.duplicate()
				n.material_override = mat
			mat.set_shader_parameter("draw_limit", d * WorldMap.GODOT_SCALE)
			mat.set_shader_parameter("map_kind", n.get_meta("kind", 1))
			mat.set_shader_parameter("near_n", near + 1)
			mat.set_shader_parameter("far_n", far_cells + 1 if far_cells >= 0 else 0)
			# Port: the hills textured in place of their dither (Display.rock_texture).
			var hill: bool = n.get_meta("shape") in HILL_SHAPES
			mat.set_shader_parameter("terrain", 1.0 if hill and Display.rock_texture and _rock_tex() != null else 0.0)
			# Port: the structures textured (Display.structure_texture).
			var st: int = 0
			var sid: int = n.get_meta("shape")
			if n.get_meta("kind", -1) == 1 and (sid >= 144 or sid == 72 or sid == 180):
				st = 2 if sid in SMALL_STRUCTURES else 1
			mat.set_shader_parameter("structure", st if Display.structure_texture and _structure_tex() != null else 0)
			if st > 0:
				mat.set_shader_parameter("structure_tex", _structure_tex())
				mat.set_shader_parameter("structure_tile", STRUCTURE_TILE * sc)
			# Port: the ground surfaces textured (Display.ground_texture).
			var sk: int = SURFACE_KINDS.get(n.get_meta("shape"), 0)
			mat.set_shader_parameter("surface_kind", sk if Display.ground_texture and _surface_tex() != null else 0)
			if sk > 0:
				mat.set_shader_parameter("surface_tex", _surface_tex())
				mat.set_shader_parameter("surface_tile", SURFACE_TILE * sc)
			if hill:
				mat.set_shader_parameter("rock_tex", _rock_tex())
				mat.set_shader_parameter("rock_hd", _rock_hd_tex())
				mat.set_shader_parameter("rock_tile", ROCK_TILE * sc)
				mat.set_shader_parameter("scree_top", SCREE_TOP * sc)


## The clouds (0x1C960, drawn with each map cell): the cell's entry in the
## 64-entry table 0x1CAAE (by ((cell >> 5) & 0xF8) + cell, & 0x3F) gives a
## count and a list; count - level + 1 clouds of the list are drawn (none when
## below 0), each a shape (type offset word) at a cell-local x, y, z (longs).
func _build_clouds() -> void:
	for c in cloud_holder.get_children():
		c.queue_free()
	var by_shape := {}
	for cell in map.width * map.height:
		var i := ((((cell >> 5) & 0xF8) + cell) & 0x3F) * 2
		var n := exe.u8(CLOUD_CELLS + i) - cloud_level
		if n < 0:
			continue
		var a := CLOUD_CELLS + 0x80 + exe.u8(CLOUD_CELLS + i + 1)
		var ox := (cell / map.height) * map.cell_size
		var oz := (cell % map.height) * map.cell_size
		for j in n + 1:
			var id := map.draw_shape(map.shape_for_type(exe.s16(a)))
			if id >= 0:
				if not by_shape.has(id):
					by_shape[id] = []
				by_shape[id].append(Vector3(ox + exe.s32(a + 2), -exe.s32(a + 6), -(oz + exe.s32(a + 10))))
			a += 14
	var basis := Basis.from_scale(Vector3.ONE * WorldMap.GODOT_SCALE)
	for id in by_shape:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Shapes.build_mesh(shapes[id], _world_pal())
		var list: Array = by_shape[id]
		mm.instance_count = list.size()
		for k in list.size():
			mm.set_instance_transform(k, Transform3D(basis, list[k] * WorldMap.GODOT_SCALE))
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.custom_aabb = AABB(Vector3(-1e6, -1e5, -1e6), Vector3(2e6, 2e5, 2e6))
		node.set_meta("shape", id)
		node.set_meta("kind", 3)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # Display.lit: no cloud shadows
		cloud_holder.add_child(node)


## F10's detail (0x4374) and the clock's day / night forms (0x42BC, also on
## entering the 3D view, 0x12E0E).
func _set_detail() -> void:
	var day := true
	if strategy != null:
		day = WorldMap.is_day(strategy.hour, strategy.minute)
	map.set_detail(low_res, day)


## The option settings as they stand: view range, time factor, resolution,
## HUD colour.
func _apply_options() -> void:
	_apply_view_level()
	clock.passes = 1 if Net.linked() else time_factor  # 0x20B60: not over the link
	if cockpit != null:
		var c := hud
		cockpit.hud_colour = Color8(((c >> 8) & 15) * 17, ((c >> 4) & 15) * 17, (c & 15) * 17)


## H, C, F7-F10: the option keys. The key bytes 0x247BA are 0 while held and
## -1 when up, so the handlers' test (both Shift bytes ANDed, negative) means
## "no Shift": alone H brightens, C steps the mode, F7 adds cloud, F8 and F9 go
## up; with Shift the other way (C: the same mode again).
func _option_key(k: int, shift: bool) -> bool:
	match k:
		KEY_H:
			hud = clampi(hud + (-0x100 if shift else 0x100), 0x611, 0xF11)
		KEY_C:
			if not shift:  # with Shift it only sets the current mode again
				control = (control + 1) % 4
				Game.message(0, CONTROL_TEXTS[control], 0x14)  # 0x20954
		KEY_F7:
			cloud_level = clampi(cloud_level + (1 if shift else -1), 0, 5)
			_build_clouds()
		KEY_F8:
			view_level = clampi(view_level + (-1 if shift else 1), 0, 8)
			Game.message(0, 0x4C4F, 0x14, {0x0C: 0x30 + view_level})  # 0xB9B6
		KEY_F9:
			if Net.linked():
				return true
			time_factor = maxi(time_factor >> 1, 1) if shift else mini(time_factor * 2, 8)
			Game.message(0, 0x4C7E, 0x14, {0x0E: 0x30 + time_factor})  # 0x20B8A
		KEY_F10:  # 0x4286: the shape table from the other list (low / high detail models)
			low_res = not low_res
			Game.message(0, 0x4C5D if low_res else 0x4C6D, 0x14)  # 0x42A8
			_set_detail()
			_build()
			combat_meshes.clear()
			slot_shown.fill(-1)
		_:
			return false
	_apply_options()
	return true


## The night sight (item kit 1, +$90) is on: an armed entry of it.
func _night_sight() -> bool:
	if not driving or slot < 0:
		return false
	var load: Array = strategy.slots[slot].load
	var es := _entries()
	for k in load.size():
		if _armed.get(k, false) and load[k][0] >= 0 and _kit(load[k][0]) == 1 and not _entry_destroyed(es[k]):
			return true
	return false


## 0x36A4: the palettes for this daylight step. The world: 15 words from the
## table 0x3886 (colour 15 stays the display green), or the satellite view's
## (0x4266). The night sight's greens (0x38B6 for the window, 0x3916 for the
## panel) are a second copper list that takes over the screen's lines above
## night_line (0x219B6), which moves 4 lines a blank toward 200 when the sight
## is on in the cockpit view and 0 when off (0x21A3A): they wipe down the
## screen and back up. Returns true if the palettes changed.
func _palettes() -> bool:
	var d: int = strategy.daylight if strategy != null else 0
	var mode := 0
	if driving and views.kind == Views.SATELLITE:
		mode = 2
	var key := [d, mode]
	if key == _pal_key:
		return false
	_pal_key = key
	var at: int = PAL_SATELLITE if mode == 2 else exe.u32((PAL_SIGHT_TABLE if mode == 1 else PAL_WORLD_TABLE) + d * 4)
	var c := exe.palette(at, 16)
	if mode == 0:
		c[15] = exe.palette(0x3946, 16)[15]
	_world_colours = c.duplicate()
	_world_colours.append_array(c)
	_panel_colours = exe.palette(exe.u32(PAL_PANEL_TABLE + d * 4), 32)
	_night_window = exe.palette(exe.u32(PAL_SIGHT_TABLE + d * 4), 16)
	_night_panel = exe.palette(exe.u32(PAL_SIGHT_PANEL_TABLE + d * 4), 32)
	_night_shader_colours()
	return true


var night_line := 0  # 0x219B6: the screen lines the night sight's colours cover
var _night_window := PackedColorArray()
var _night_panel := PackedColorArray()
var _night_mat: ShaderMaterial = null
const NIGHT_SHADER := """
shader_type canvas_item;
// The night sight's copper list over the top night_line lines of the window:
// each world colour (flat, unlit) becomes the sight's green of the same index.
uniform vec3 day[16];
uniform vec3 night[16];
uniform float line_frac;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (UV.y < line_frac) {
		int best = 0;
		float bd = 9.0;
		for (int i = 0; i < 16; i++) {
			vec3 d = c.rgb - day[i];
			float e = dot(d, d);
			if (e < bd) { bd = e; best = i; }
		}
		c.rgb = night[best];
	}
	COLOR = c;
}
"""


func _night_shader_colours() -> void:
	if _night_mat == null:
		var sh := Shader.new()
		sh.code = NIGHT_SHADER
		_night_mat = ShaderMaterial.new()
		_night_mat.shader = sh
		window_rect.material = _night_mat
	var day := PackedVector3Array()
	var night := PackedVector3Array()
	for i in 16:
		var a: Color = _world_colours[i]
		var b: Color = _night_window[i]
		day.append(Vector3(a.r, a.g, a.b))
		night.append(Vector3(b.r, b.g, b.b))
	_night_mat.set_shader_parameter("day", day)
	_night_mat.set_shader_parameter("night", night)
	_night_mat.set_shader_parameter("line_frac", night_line / float(Cockpit.WINDOW_H))


## 0x21A3A, once a blank (five a game frame): the line 4 nearer its target.
func _night_wipe(blanks: int) -> void:
	var to := 200 if driving and views.kind == Views.COCKPIT and _night_sight() else 0
	var was := night_line
	for i in blanks:
		if night_line < to:
			night_line = mini(night_line + 4, to)
		elif night_line > to:
			night_line = maxi(night_line - 4, to)
	if night_line != was:
		if _night_mat != null:
			_night_mat.set_shader_parameter("line_frac", night_line / float(Cockpit.WINDOW_H))
		_panel_key = []


func _world_pal() -> PackedColorArray:
	if _world_colours.is_empty():
		_palettes()
	return _world_colours


func _panel_pal() -> PackedColorArray:
	if _panel_colours.is_empty():
		_palettes()
	return _panel_colours


## Once a game frame: when the palettes change, everything drawn with them
## is made again.
func _daylight() -> void:
	if not _palettes():
		return
	_build()
	combat_meshes.clear()
	slot_shown.fill(-1)
	_panel_key = []
	if driving:
		var id: int = plane.shape if plane != null else vehicle.shape
		vehicle_node.mesh = Shapes.build_mesh(shapes[id], _world_pal())
		_skin_vehicle(vehicle_node)


func _start_position() -> void:
	# Start above the structure nearest the middle of the map.
	var centre := Vector3(map.width, 0, -map.height) * map.cell_size * 0.5
	var best := centre
	var best_d := INF
	for it in map.items:
		if it.section == 1 and it.pos.distance_to(centre) < best_d:
			best_d = it.pos.distance_to(centre)
			best = it.pos
	camera.position = best * WorldMap.GODOT_SCALE + Vector3(0, 120, 400)


func _toggle_drive() -> void:
	if driving:
		_leave_slot()
	driving = not driving
	vehicle_node.visible = driving
	if driving:
		home = Vector2i(int(camera.position.x / WorldMap.GODOT_SCALE),
			int(-camera.position.z / WorldMap.GODOT_SCALE))
	if driving and vehicle == null and plane == null:
		_new_vehicle(1, int(camera.position.x / WorldMap.GODOT_SCALE),
			int(-camera.position.z / WorldMap.GODOT_SCALE), 0)


## A vehicle from the hangar: on its lift (0x107FE) or where it was left,
## with its load.
func _take_slot(k: int) -> void:
	var v: Strategy.VehicleSlot = strategy.slots[k]
	if v.design < 0:
		return
	driving = true
	vehicle_node.visible = true
	home = Vector2i(v.x, v.z)
	# The slot's running vehicle, as it is: still moving, still on autopilot;
	# and its record, as it is: damage, shields and rounds.
	var sim = strategy.slot_sim(v, shapes)
	_taking = k
	if sim is GroundVehicle:
		plane = null
		_new_vehicle(v.design, v.x, v.z, v.heading, v.load, sim)
	else:
		_new_plane(v.design, v.x, v.z, v.heading, v.load, sim)
	_taking = -1
	slot = k
	Net.take(k)
	if v.fuel == null:
		v.fuel = strategy.new_fuel(v)
	fuel = v.fuel
	if v.lift != 0:
		views.select(Views.LIFT)  # 0x10862: launched, we watch it come up


## The driven vehicle's record: a slot's own (drive_record), or for a test
## vehicle a new one (which also clears the world).
## The world outlives the 3D view: its messages stop coming here.
func _view_camera() -> Camera3D:
	return window_cam if window_rect.visible else camera


var sun := DirectionalLight3D.new()  # Display.lit only


## Port (Display.lit, trial): a sun with shadows, a sky-coloured ambient and
## filmic grading; off: everything as the original's flat colours.
var _lit_built := Display.lit  # Display.lit when the meshes were built


func _apply_lighting() -> void:
	if _lit_built != Display.lit:
		_lit_built = Display.lit
		_pal_key = []  # the meshes are made again with the other shader (_daylight)
		if fx != null:
			fx.clear()
	sun.visible = Display.lit
	_shadow_catcher.visible = Display.lit
	_ground_glow.visible = Display.lit
	cloud_holder.visible = not Display.lit  # the physical sky replaces the dithered clouds
	if Display.lit:
		RenderingServer.global_shader_parameter_set("cloud_tex", Backdrop.cloud_texture())
	# Colour grading: AgX tone mapping, a touch more contrast and colour, and
	# a gentle split tone (cool shadows, warm highlights) from a 3D table.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX if Display.lit else Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = GRADE_EXPOSURE if Display.lit else 1.0
	env.adjustment_enabled = Display.lit
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12
	env.adjustment_color_correction = _grade_lut() if Display.lit else null
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.7, 0.82)
	# Godot's full renderer (Forward+, `--rendering-method forward_plus`):
	# ambient occlusion in the creases and glow on the brightest light.
	var full := RenderingServer.get_current_rendering_method() == "forward_plus"
	env.ssao_enabled = Display.lit and full
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.glow_enabled = Display.lit and full  # the basic renderer drops the backdrop under its glow
	env.glow_intensity = 0.5
	env.glow_hdr_threshold = 1.1
	sun.shadow_blur = 1.5 if full else 1.0
	RenderingServer.global_shader_parameter_set("haze_on", 1.0)
	if Display.lit:
		_sun_frame()


## Port (Display.lit): the sun by the game clock. It rises in the east at
## 06:00 (the night palette starts to lift then, Strategy._set_daylight), is
## highest at 13:30 and sets in the west at 21:00; its strength follows the
## game's own daylight step (0 day .. 11 night), so it fades with the palette,
## and the sky's light makes up the rest, so a face in shade, or anything at
## night, keeps its palette colour. Low, it is warm and its shadows long.
const SUN_HIGHEST := 62.0  # degrees above the horizon at 13:30
const SUN_ENERGY := 1.0
## The cloud deck (Display.lit): how much of the sky it covers, and the wind
## that carries it, Godot units a game second (it stops with the game: P).
const CLOUD_COVER := 0.52
const CLOUD_WIND := Vector2(16.0, 6.0)
var _cloud_drift := Vector2.ZERO


func _cloud_deck() -> Vector4:
	var sc := WorldMap.GODOT_SCALE
	return Vector4(Backdrop.SKY_HEIGHT * sc, Backdrop.SKY_TILE * sc, _cloud_drift.x, _cloud_drift.y)
const GRADE_EXPOSURE := 1.25
const GRADE_NIGHT_EXPOSURE := 2.6
static var _lut: ImageTexture3D


## A 17-point 3D colour table: shadows a little cooler, highlights a little warmer.
static func _grade_lut() -> ImageTexture3D:
	if _lut != null:
		return _lut
	const N := 17
	var layers: Array[Image] = []
	for bz in N:
		var img := Image.create(N, N, false, Image.FORMAT_RGB8)
		for gy in N:
			for rx in N:
				var c := Color(rx / (N - 1.0), gy / (N - 1.0), bz / (N - 1.0))
				var lum := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
				var lo := (1.0 - lum) * (1.0 - lum)
				var hi := lum * lum
				c.r += -0.025 * lo + 0.035 * hi
				c.g += 0.004 * lo + 0.012 * hi
				c.b += 0.035 * lo - 0.03 * hi
				img.set_pixel(rx, gy, Color(clampf(c.r, 0, 1), clampf(c.g, 0, 1), clampf(c.b, 0, 1)))
		layers.append(img)
	_lut = ImageTexture3D.new()
	_lut.create(Image.FORMAT_RGB8, N, N, N, false, layers)
	return _lut
const SKY_LIGHT := 0.28  # the fill on faces in shade, by day (1.0 at night: the palette's own colour)
func _sun_frame() -> void:
	var h := 13.5
	var bright := 1.0
	if strategy != null:
		h = strategy.hour + strategy.minute / 60.0
		bright = (11 - strategy.daylight) / 11.0
	var t := clampf((h - 6.0) / 15.0, 0.0, 1.0)
	var elev := deg_to_rad(SUN_HIGHEST) * sin(t * PI)
	var az := lerpf(PI / 2, PI * 1.5, t)  # east, south, west
	# Map north is Godot -z and east -x (the compass, _heading).
	var flat := Vector3(-sin(az), 0.0, -cos(az))
	var to_sun := flat * cos(elev) + Vector3.UP * maxf(sin(elev), 0.02)
	sun.basis = Basis.looking_at(-to_sun.normalized(), Vector3.UP if absf(to_sun.y) < 0.99 else Vector3.FORWARD)
	var up := smoothstep(0.0, deg_to_rad(10.0), elev) * bright
	sun.light_energy = SUN_ENERGY * up
	sun.light_color = Color(1.0, 0.62, 0.4).lerp(Color(1.0, 0.96, 0.88), smoothstep(deg_to_rad(4.0), deg_to_rad(30.0), elev))
	env.ambient_light_energy = lerpf(1.0, SKY_LIGHT, up)
	# The sky (atmosphere.gdshaderinc) follows the sun below the horizon too,
	# for the twilight; the painted ground gets the light an upward face does.
	var t_sky := (h - 6.0) / 15.0
	var elev_sky := deg_to_rad(SUN_HIGHEST) * sin(t_sky * PI)
	var az_sky := lerpf(PI / 2, PI * 1.5, clampf(t_sky, -0.3, 1.3))
	var to_sky := Vector3(-sin(az_sky), 0.0, -cos(az_sky)) * cos(elev_sky) + Vector3.UP * sin(elev_sky)
	RenderingServer.global_shader_parameter_set("sky_sun", Vector4(to_sky.x, to_sky.y, to_sky.z, up))
	# The grading's exposure opens up as the night comes on, so the game's
	# dark palette still reads as it does in the original.
	env.tonemap_exposure = lerpf(GRADE_NIGHT_EXPOSURE, GRADE_EXPOSURE, up)
	var amb := env.ambient_light_color * env.ambient_light_energy
	var direct := sun.light_color * sun.light_energy * maxf(sin(elev), 0.0)
	Backdrop.ground_light = Vector3(amb.r + direct.r, amb.g + direct.g, amb.b + direct.b)
	Backdrop.ground_sun = Vector3(direct.r, direct.g, direct.b)
	RenderingServer.global_shader_parameter_set("cloud_deck", _cloud_deck())
	RenderingServer.global_shader_parameter_set("cloud_cover", CLOUD_COVER)
	(_ground_glow.mesh.material as ShaderMaterial).set_shader_parameter("strength", lerpf(0.5, 0.3, up))
	_shadow_catcher.visible = up > 0.05


## Port (Display.lit): the ground is the backdrop, drawn behind the 3D world,
## so a flat sheet at ground level follows the camera and only darkens what
## is behind it where the sun's shadow falls.
const SHADOW_CATCHER := """
shader_type spatial;
render_mode blend_mul, depth_draw_never, cull_disabled, specular_disabled, ambient_light_disabled;
void fragment() {
	ALBEDO = vec3(1.0);
}
void light() {
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, vec3(mix(0.4, 1.0, ATTENUATION)));
}
"""
var _shadow_catcher := MeshInstance3D.new()
## The same for the explosions' and shots' lights: a sheet that only adds
## their light, in the desert's colour, over the backdrop's ground.
const GROUND_GLOW := """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, specular_disabled, ambient_light_disabled, shadows_disabled;
uniform float strength = 1.0;  // by day the sun drowns most of it
void fragment() {
	ALBEDO = vec3(0.62, 0.5, 0.34) * strength;
}
void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0);
	}
}
"""
var _ground_glow := MeshInstance3D.new()


func _make_shadow_catcher() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	var sh := Shader.new()
	sh.code = SHADOW_CATCHER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 120  # after the ground surfaces (roads, pads)
	pm.material = m
	_shadow_catcher.mesh = pm
	_shadow_catcher.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_catcher.position.y = 0.01
	add_child(_shadow_catcher)
	var gm := PlaneMesh.new()
	gm.size = Vector2(600, 600)
	var gs := Shader.new()
	gs.code = GROUND_GLOW
	var gmat := ShaderMaterial.new()
	gmat.shader = gs
	gmat.render_priority = 121
	gm.material = gmat
	_ground_glow.mesh = gm
	_ground_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_glow.position.y = 0.02
	add_child(_ground_glow)


## Port: the render targets at Display's resolution, the horizons drawn at it
## too (the game's own routine, with the centre and focal length scaled), and
## nearest-neighbour when it is the original's own size.
func _apply_resolution() -> void:
	_display_version = Display.version
	Display.apply_globals()
	var f: float = Display.factor()
	main_vp.size = Display.render_size(Vector2i(320, 200))
	window_vp.size = Display.render_size(Vector2i(320, Cockpit.WINDOW_H))
	horizon = Horizon.new(Game.exe, main_vp.size.x, main_vp.size.y, roundi(159 * f), roundi(99 * f))
	window_horizon = Horizon.new(Game.exe, window_vp.size.x, window_vp.size.y, roundi(159 * f), roundi(54 * f))
	for i in 2:
		var hz: Horizon = [horizon, window_horizon][i]
		_horizon_rects[i].texture = hz.texture
		_horizon_rects[i].size = Vector2(hz.width, hz.height)
	var filter := CanvasItem.TEXTURE_FILTER_NEAREST if f == 1.0 else CanvasItem.TEXTURE_FILTER_LINEAR
	main_rect.texture_filter = filter
	window_rect.texture_filter = filter


## 0x6BE for the views on show, with their cameras as placed this frame.
func _draw_horizon() -> void:
	if not is_inside_tree():
		return
	if _display_version != Display.version:
		_apply_resolution()
		_apply_view_level()
		_apply_lighting()
	_fog_frame()
	_compass_frame()
	_external_hud_frame()
	_marks_frame()
	if Display.lit:
		var cam := window_cam if window_rect.visible else camera
		_shadow_catcher.position = Vector3(cam.global_position.x, 0.01, cam.global_position.z)
		_ground_glow.position = Vector3(cam.global_position.x, 0.02, cam.global_position.z)
		RenderingServer.global_shader_parameter_set("view_camera", cam.global_position)
		_hill_lod(cam.global_position)
		_split_buildings(cam.global_position)
		_sun_frame()
	if window_rect.visible:
		_horizon_for(window_horizon, window_cam, window_horizon.height, _horizon_rects[1])
	else:
		_horizon_for(horizon, camera, horizon.height, _horizon_rects[0])


## Port: the strip's place. In an aircraft's cockpit it goes above the canopy
## shell when the cockpit's overlay leaves room there (the open rows above the
## first opaque one across the strip's width: the fighters' nine), so it does
## not sit on the frame and the HUD figures under it; otherwise, and in the
## other views, at Compass.TOP (under the clock bar where that is on top).
var _compass_room := {}  # design -> clear rows above the overlay's shell
func _compass_place() -> void:
	var top := Compass.TOP
	var room := true
	var p: Combat.Body = combat.player if combat != null else null
	if views.kind == Views.COCKPIT and plane != null and p != null and cockpit != null and cockpit._overlay_img != null:
		if not _compass_room.has(p.design):
			var img: Image = cockpit._overlay_img
			var first := img.get_height()
			for y in img.get_height():
				var hit := false
				for x in range(160 - Compass.WIDTH / 2, 160 + Compass.WIDTH / 2):
					if img.get_pixel(x, y).a > 0.5:
						hit = true
						break
				if hit:
					first = y
					break
			_compass_room[p.design] = first
		var free: int = _compass_room[p.design]
		# The vehicle's own message line (channel 0, often at the top of the
		# screen) keeps the row: while one shows there the strip steps down.
		var line: bool = cockpit.message_frames[0] >= 0 and not cockpit.message[0].is_empty() \
			and cockpit.message_at[0].y < Compass.HEIGHT
		if free >= Compass.HEIGHT and not line:
			top = 0
			room = free >= Compass.HEIGHT + 3
	compass.place(top, room)


## Port: the compass strip (Compass) for the camera on show: its bearing in
## the game's sense (forward is (-sin h, 0, cos h): bearing atan2(x, z) of the
## forward, as the HEADING line shows it) and the markers in range: enemy
## units within COMPASS_UNITS, enemy-held structures (classes 16-31) and our
## bases' control towers (class 0) and the fuel and teleport pods within
## COMPASS_SITES. Nearness is 1 at the camera, 0 at the range.
const COMPASS_UNITS := 800000.0
const COMPASS_SITES := 1200000.0
func _compass_frame() -> void:
	compass.visible = Display.compass and (driving or watching) and map != null and not map.items.is_empty()
	if not compass.visible:
		return
	_compass_place()
	var cam := _view_camera()
	var sc := WorldMap.GODOT_SCALE
	var f := -cam.global_transform.basis.z
	compass.bearing = rad_to_deg(atan2(f.x, -f.z))
	var cx := cam.global_position.x / sc
	var cz := -cam.global_position.z / sc
	var out: Array = []
	var add := func(x: float, z: float, rng: float, kind: int) -> void:
		var d := Vector2(x - cx, z - cz)
		var dist := d.length()
		if dist > rng or dist < 1.0:
			return
		out.append([rad_to_deg(atan2(d.x, d.y)), 1.0 - dist / rng, kind])
	if combat != null:
		for u in combat.units:
			if u.active and not u.destroyed:
				var at := _drawn_pos(u) / sc
				add.call(at.x, -at.z, COMPASS_UNITS, Compass.Kind.ENEMY)
	if Net.linked() and Net.partner_slot >= 0:  # port, two players: the other one, however far
		var pv: Strategy.VehicleSlot = strategy.slots[Net.partner_slot]
		if pv.sim != null and pv.deployed:
			add.call(pv.sim.x, pv.sim.z, 1.0e9, Compass.Kind.PARTNER)
	for st in map.structures:
		if st.dead or st.health < 0:
			continue
		if st.cls >= 16 and st.cls <= 31:
			add.call(st.x, st.z, COMPASS_SITES, Compass.Kind.ENEMY_SITE)
		elif st.cls == 0:
			add.call(st.x, st.z, COMPASS_SITES, Compass.Kind.BASE)
	if strategy != null:
		for pd in strategy.pods:
			if pd.state >= 0:
				add.call(pd.x, pd.z, COMPASS_SITES, Compass.Kind.FUEL if pd.fuel >= 0 else Compass.Kind.TELEPORT)
	compass.markers = out
	compass.hud_colour = cockpit.hud_colour if cockpit != null and cockpit.hud_colour != null else Color8(255, 80, 80)
	compass.queue_redraw()


# --- Port: the cockpit's information over the external view (key 5) -------------
#
# External view 1 follows the vehicle from behind, so it can be driven and
# fought from; the game shows only its speed line there. ExternalHud draws the
# rest; for it the radar and the target picking (_auto_target) go on as in the
# cockpit, looking down the nose. The boxes and the bombs' landing place are
# put where they are in this view's own picture, every display frame.
const EXTERNAL_HUD_VIEWS := [Views.EXTERNAL_1]
var external_hud := preload("res://scripts/external_hud.gd").new()
var _hud_throttle := 0


func _external_hud_on() -> bool:
	return driving and not watching and wreck == null and cockpit != null and views.kind in EXTERNAL_HUD_VIEWS


## A place in the external view's picture, in the 320 x 200 layout; null behind the camera.
func _on_screen(at: Vector3):
	if camera.is_position_behind(at):
		return null
	return camera.unproject_position(at) * 320.0 / main_vp.size.x


func _external_hud_frame() -> void:
	var h := external_hud
	h.visible = _external_hud_on()
	if not h.visible:
		return
	if h.exe == null:
		h.exe = exe
	var c := cockpit
	var p := combat.player
	h.colour = c.hud_colour if c.hud_colour != null else Color8(255, 80, 80)
	h.scope = _radar_contacts()
	h.radar_range = HudKit.distance(h.scope["reach"])
	h.speed_text = "%d MPH    HEADING %03d" % [(p.speed * 0x2BF2) >> 16, (((-p.heading) & 0x7FF) * 45) >> 8]
	if p.aircraft:
		h.speed_text += "    %d FT" % ((maxi(-p.y, 0) / 33) & 0xFFFF)
	h.view_name = "EXTERNAL VIEW 1"
	h.place_text = "POSITION  %05d,%05d" % [clampi(p.x >> 10, 0, 0x7FFF), clampi(p.z >> 10, 0, 0x7FFF)]  # as 0x6470
	h.mission_text = ""
	var mission := strategy.current_mission(Game.mission_page)
	if mission >= 0:
		var here := Vector2i(p.x >> 10, p.z >> 10)
		var to := strategy.mission_places(mission)
		to.sort_custom(func(a, b): return (a - here).length_squared() < (b - here).length_squared())
		h.mission_text = "MISSION %d  %05d,%05d  %s" % [mission + 1, to[0].x, to[0].y,
			HudKit.distance(maxi(absi(to[0].x - here.x), absi(to[0].y - here.y)) * 1024.0)]
	for k in 2:
		h.messages[k] = HudKit.plain(c.message[k]) if c.message_frames[k] >= 0 else ""
	h.bars = [["SPEED", _hud_throttle / 1024.0, -1.0], ["FUEL", (fuel.dial() if fuel != null else 0x400) / 1024.0, 0.2],
		["CHARGE", float(p.power) / maxf(p.power_max, 1), -1.0], ["SHIELD", float(p.shields) / Combat.SHIELD_MAX, 0.3]]
	var amber := Color(1, 0.72, 0.2)
	var green := Color(0.3, 1, 0.3)
	h.lights = []
	for l in [["E", Cockpit.LIGHT_E, green], ["C", Cockpit.LIGHT_C, green], ["B", Cockpit.LIGHT_B, amber], ["R", Cockpit.LIGHT_R, amber],
			["M", Cockpit.LIGHT_M, Cockpit.BOX_RED], ["BCN", Cockpit.LIGHT_BEACON, green], ["AP", Cockpit.LIGHT_AUTO, green]]:
		h.lights.append([l[0], c.light_on[l[1]], l[2]])
	h.decoys = p.decoys
	# The weapon.
	h.weapon = ""
	h.weapon_out = false
	var missile := false
	if p.sel >= 0 and p.sel < p.slots.size():
		var laser: bool = p.slots[p.sel][1] == Combat.W.LASER
		missile = p.slots[p.sel][1] == Combat.W.MISSILE
		h.weapon_out = p.slots[p.sel][2] <= 0
		h.weapon = combat.weapon_name(p.sel) + ("" if laser else "  %d" % maxi(p.slots[p.sel][2], 0))
	h.locked = missile and p.slots[p.sel][2] > 0 and p.reload <= 0 and c.locked and c.target != null
	# The target, and a box on each enemy the radar has.
	var sim = plane if plane != null else vehicle
	h.target_text = ""
	h.arrow = null
	h.boxes = []
	for t in c.targets:
		if t is Combat.Body and t != c.target and combat.units.has(t) and _target_alive(t):
			_external_box(t, Cockpit.BOX_WHITE)
	if c.target != null and _target_alive(c.target):
		var t = c.target
		h.target_text = "%s   %s" % [_name_of(t), HudKit.distance(maxi(absi(sim.x - t.x), absi(sim.z - t.z)))]
		if not _external_box(t, Cockpit.BOX_RED if h.locked else Cockpit.BOX_GREEN):
			var l := camera.global_transform.affine_inverse() * _drawn_pos(t)
			var d := Vector2(l.x, -l.y)
			if l.z > 0.0:
				d = Vector2(-1.0 if l.x < 0.0 else 1.0, 0.25)  # behind the camera: the shorter way round
			h.arrow = d.normalized() if d.length() > 0.001 else Vector2.DOWN
	# The lock's diamond: as far from the target here as the game's icon is from
	# it down the nose, where it slides and locks (Cockpit.sight).
	h.diamond = []
	if not c.lock_diamond.is_empty() and _lock_now.size() > 0 and _lock_now[0] == c.target:
		var on = _on_screen(_drawn_pos(c.target))
		if on != null:
			var off: Vector2 = _lock_now[1]
			if _lock_was.size() > 0 and _lock_was[0] == c.target:
				off = _lock_was[1].lerp(off, clock.blend())
			h.diamond = [on + off.limit_length(120.0), Cockpit.BOX_RED if h.locked else Cockpit.BOX_GREEN]
	h.bomb = null
	if p.sel >= 0 and p.sel < p.slots.size() and p.slots[p.sel][1] == Combat.W.BOMB:
		var at = _bomb_ground()
		h.bomb = _on_screen(at) if at != null else null
	h.aim = null
	h.gun = _gun_mark()
	h.land_text = ""
	h.lead = []
	h.aim_kind = h.AIM_NOSE
	var lead := _lead()
	if not lead.is_empty():  # ahead of the target as it is drawn, by a lead on its way from the last one
		var ahead: Vector3 = lead[0] - _game_place(c.target)
		if _lead_was.size() > 0 and _lead_was[0] == c.target and _lead_was[1] == p.sel:
			ahead = _lead_was[2].lerp(ahead, clock.blend())
		var from := _drawn_pos(c.target) / WorldMap.GODOT_SCALE
		lead[0] = Vector3(from.x, -from.y, -from.z) + ahead
	var aim := _aim_place(lead)
	if not aim.is_empty():
		h.aim = _on_screen(aim[0])
		if aim[1] and p.slots[p.sel][1] == Combat.W.SHELLS:
			h.land_text = "%d M" % (int(aim[0].distance_to(vehicle_node.global_position) / WorldMap.GODOT_SCALE) >> 7)
		h.aim_kind = h.AIM_SHOT if aim[1] else h.AIM_NOSE
		if not lead.is_empty():  # on the mark, not on the target, is what hits
			var g: Vector3 = lead[0]
			var on = _on_screen(Vector3(g.x, -g.y, -g.z) * WorldMap.GODOT_SCALE)
			var from = _on_screen(_drawn_pos(c.target))
			if on != null and from != null and Rect2(0, 0, 320, 200).has_point(on):
				h.lead = [on, from]
				if h.aim != null and h.aim.distance_to(on) <= _lead_radius(lead[0]):
					h.aim_kind = h.AIM_ON
		elif h.aim != null and aim[1]:
			for b in h.boxes:
				if b[2] == Cockpit.BOX_GREEN and absf(h.aim.x - b[0].x) <= b[1] and absf(h.aim.y - b[0].y) <= b[1]:
					h.aim_kind = h.AIM_ON
	h.sight = h.gun[0] if not h.gun.is_empty() and h.gun[2] else (h.aim if h.aim != null else Vector2(160, 100))
	h.labels = _name_labels(_on_screen, h.sight)
	h.waypoint_text = ""
	if c.waypoint != 0:
		h.waypoint_text = "%s  %s" % [Strategy.waypoint_name(c.waypoint),
			"- -" if c.waypoint_range > 0xFDE8 else HudKit.distance(c.waypoint_range << 7)]
	h.note = c.hud_note if c.hud_note_frames >= 0 and not (c.hud_note_frames < 8 and (c.hud_note_frames & 2) != 0) else ""
	h.list = _external_list()
	h.queue_redraw()


## Where the armed weapon's shots go, for the external view's cross:
## [place (Godot space), true for a weapon's or false for only where the nose
## points]. Bolts and rockets leave the muzzle straight ahead (an aircraft's
## along its nose, a ground vehicle's laser by the gun's elevation; Combat
## ._launch): the place as far along as the target is, else AIM_FAR (within
## the weapon's reach), or where they meet the ground before that. Shells fall
## 8 faster a frame: where they come down. Missiles steer themselves and
## bombs have their own mark: with a missile, or nothing armed, the nose.
## The vehicle as drawn this display frame, not as at the last game frame, so
## the cross moves as smoothly as the view.
## With a lead (Combat.lead) the place is as far along as the target will be
## (a shell at something flying: where it is by then), so that the cross on
## the lead mark is a hit.
const AIM_FAR := 60000.0  # game units


# --- Port: the gun going up and down ------------------------------------------
#
# A ground vehicle's gun (+$48, 0 level .. -280, 49 degrees up; Tab and Caps
# Lock, the mouse, the pad's right stick) fires its lasers and shells; its
# rockets and missiles leave along the nose. The external view 1 marks where
# the gun points (External hud .gun), whatever is armed; the modern tanks'
# guns go up with it (_raise_guns). Both move between the game frames.
var _gun_was := 0  # the driven vehicle's, at the last game frame
var _slot_gun_was: Array = [0, 0, 0, 0, 0, 0]
const GUN_TOP := 38.0  # the highest its mark goes in the 320 x 200 layout: below the compass strip


## Port: only what has a turret can raise its gun: a hardpoint with bit 0 of its
## mask (0x19CC2's table), which only the two tanks have. The others' lasers
## fire level, where the vehicle points (shells fit turrets only).
func _move_gun(by: int) -> void:
	var p := combat.player
	p.gun = clampi(p.gun + by, -280, 0) if Game.strategy.has_turret(p.design) else 0


## The driven vehicle's gun as drawn now.
func _gun_now() -> float:
	return lerpf(_gun_was, combat.player.gun, clock.blend())


## Where it points, in the game's axes (ground vehicles stand level).
func _gun_axis() -> Vector3:
	var a := combat._axes(0, combat.player.heading, 0)
	var up := -_gun_now() * TAU / 2048.0
	return (a[2] * cos(up) - a[1] * sin(up)).normalized()


## The gun's mark in the external view (External hud .gun), or [].
func _gun_mark() -> Array:
	var p := combat.player
	if vehicle == null or p.aircraft:
		return []
	var armed: bool = p.sel >= 0 and p.sel < p.slots.size() and p.slots[p.sel][1] in [Combat.W.LASER, Combat.W.SHELLS] \
		and p.slots[p.sel][2] > 0
	# (A vehicle with no gun of its own shows none until it is raised.)
	if not armed and p.gun == 0 and not Game.strategy.hardpoints(p.design).any(func(h): return (h[3] & 1) != 0):
		return []
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, -v.z)
	var body := Combat.godot_basis(p.right, p.down, p.fwd).orthonormalized()
	var drawn := vehicle_node.global_transform.basis.orthonormalized() * body.inverse()
	var m := p.muzzle
	var from: Vector3 = vehicle_node.global_position + drawn * flip.call(p.right * m.x + p.down * m.y + p.fwd * m.z) * WorldMap.GODOT_SCALE
	var on = _on_screen(from + drawn * flip.call(_gun_axis()) * AIM_FAR * WorldMap.GODOT_SCALE)
	if on == null or on.x < 0 or on.x >= 320 or on.y >= 200:
		return []
	return [Vector2(on.x, maxf(on.y, GUN_TOP)), on.y < GUN_TOP, armed]


## The modern models' guns (a mesh with the meta "gun"): ours, and by its
## record each other slot's, the partner's among them.
func _raise_guns() -> void:
	if not Display.lit or combat == null:
		return
	if driving and vehicle != null:
		_raise_gun(vehicle_node, _gun_now())
	for k in slot_nodes.size():
		if slot_nodes[k].visible:
			_raise_gun(slot_nodes[k], lerpf(_slot_gun_was[k], combat.players[k].gun, clock.blend()))


func _raise_gun(n: MeshInstance3D, gun: float) -> void:
	if n.mesh != null and n.mesh.has_meta("gun"):
		n.set_instance_shader_parameter("gun_angle", -gun * TAU / 2048.0)


func _aim_place(lead := []) -> Array:
	var p := combat.player
	var kind: int = p.slots[p.sel][1] if p.sel >= 0 and p.sel < p.slots.size() and p.slots[p.sel][2] > 0 else -1
	if kind in [Combat.W.BOMB, Combat.W.SLOW_BOMB]:
		return []
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, -v.z)  # game axes to Godot's
	var shell: bool = kind == Combat.W.SHELLS
	var axis: Vector3 = p.fwd
	if shell or (kind == Combat.W.LASER and not p.aircraft):
		axis = _gun_axis()
	var m := p.muzzle
	var body := Combat.godot_basis(p.right, p.down, p.fwd).orthonormalized()
	var drawn := vehicle_node.global_transform.basis.orthonormalized() * body.inverse()
	var dir: Vector3 = (drawn * flip.call(axis)).normalized()
	var from: Vector3 = vehicle_node.global_position / WorldMap.GODOT_SCALE \
		+ drawn * flip.call(p.right * m.x + p.down * m.y + p.fwd * m.z)
	if shell:
		from += dir * exe.s16(p.slots[p.sel][3] + 0x0C)  # the barrel
		if from.y <= 0.0:
			return []
		if not lead.is_empty() and lead[0].y < -LEAD_FLYING:
			var k: float = lead[2]
			var by := from + dir * 1500.0 * k - Vector3(0, combat.shot_drop(k), 0)
			if by.y > 0.0:
				return [by * WorldMap.GODOT_SCALE, true]
		var vy := -dir.y * 1500.0 + 4.0  # down: after n frames vy n + 4 n^2
		var n := (-vy + sqrt(vy * vy + 16.0 * from.y)) / 8.0
		return [Vector3(from.x + dir.x * 1500.0 * n, 0.0, from.z + dir.z * 1500.0 * n) * WorldMap.GODOT_SCALE, true]
	var straight: bool = kind in [Combat.W.LASER, Combat.W.ROCKET, Combat.W.MINI_ROCKET]
	var far := AIM_FAR
	if straight:
		far = minf(far, combat.weapon_reach())
		var t = cockpit.target
		if t != null:
			var there := _drawn_pos(t) / WorldMap.GODOT_SCALE
			if not lead.is_empty():
				there = flip.call(lead[0])
			var d := (there - from).dot(dir)
			if d > 0.0:
				far = minf(d, combat.weapon_reach())
	if dir.y < 0.0 and from.y > 0.0:
		far = minf(far, from.y / -dir.y)
	return [(from + dir * far) * WorldMap.GODOT_SCALE, straight]


# --- Port: the lead mark ------------------------------------------------------
#
# Where to aim at the picked enemy so that a bolt, rocket or shell meets it if
# it holds its course (Combat.lead works the shot's own flight out frame by
# frame). In the cockpit the mark is where the weapon's sight has to be, in
# the external view 1 where the target will be, for the cross. It turns green
# when the shots would hit. Missiles steer and bombs have their own mark.
const LEAD_FLYING := 3000.0  # game units up: not on the ground


var _lock_now: Array = []  # [the target, how far the lock's icon is from it] at the last game frame
var _lock_was: Array = []  # and at the one before
var _lead_now: Array = []  # [the target, the weapon, how far ahead of it] at the last game frame
var _lead_was: Array = []  # and at the one before


static func _game_place(t) -> Vector3:
	return Vector3(t.x, t.y, t.z)


func _lead() -> Array:
	var t = cockpit.target
	if not (t is Combat.Body) or not combat.units.has(t) or not _target_alive(t) or t.state == Combat.S_WRECK:
		return []
	return combat.lead(t)


## How near the mark counts as on it, in pixels: the size of the target's hit
## box at that distance (never less than 2).
func _lead_radius(at: Vector3) -> float:
	var p := combat.player
	var d := at.distance_to(Vector3(p.x, p.y, p.z))
	return clampf(cockpit.target.size * Cockpit.VIEW_FOCAL / maxf(d, 1.0), 2.0, 12.0)


## The cockpit's mark: [place, on it, the target's place or null], or [].
## An aircraft's sight is straight ahead; a ground vehicle's moves half a
## pixel for each unit of the gun (0x12C96), so the mark is that much above or
## below it as the gun is out.
func _cockpit_lead() -> Array:
	if views.kind != Views.COCKPIT or views.look != 0:
		return []
	var lead := _lead()
	if lead.is_empty():
		return []
	var p := combat.player
	var dir: Vector3 = lead[1]
	var x := dir.dot(p.right)
	var y := dir.dot(p.down)
	var z := dir.dot(p.fwd)
	if z <= 0.05:
		return []
	var sight := Vector2(159, Cockpit.CENTRE_Y)
	var at := Vector2(159 + x / z * Cockpit.VIEW_FOCAL, Cockpit.CENTRE_Y + y / z * Cockpit.VIEW_FOCAL)
	if not p.aircraft:
		if _sel_turret():
			sight.y += p.gun >> 1
		at.y = sight.y + (atan2(dir.y, Vector2(dir.x, dir.z).length()) * 1024.0 / PI - p.gun) / 2.0
	if at.x < 0 or at.x >= 320 or at.y < 0 or at.y >= Cockpit.WINDOW_H:
		return []
	var on := _target_on_screen(cockpit.target)
	return [Vector2i(at.round()), at.distance_to(sight) <= _lead_radius(lead[0]), on[0] if not on.is_empty() else null, at]


var _marked: Array = []  # [target, colour] boxed in the cockpit's window (_auto_target)
var _mark_was: Array = []  # [the target, the weapon, the lead mark, the lock icon] a game frame ago
## The cockpit's marks for this display frame: the boxes on their targets as
## drawn; the lead mark and the lock's icon, which the game frames move, on
## their way from the last place to this one.
func _marks_frame() -> void:
	var c := cockpit
	marks.visible = views.kind == Views.COCKPIT and driving and not watching and wreck == null and c != null and c.modern_targeting
	if not marks.visible:
		return
	marks.boxes = []
	for e in _marked:
		var at := _drawn_pos(e[0])
		var on = _in_window(at)
		if on != null:
			var d := window_cam.global_position.distance_to(at) / WorldMap.GODOT_SCALE
			marks.boxes.append([on, clampf(TARGET_RADIUS * Cockpit.VIEW_FOCAL / maxf(d, 1.0), 4.0, 24.0), e[1]])
	var t := clock.blend()
	var same: bool = _mark_was.size() > 0 and _mark_was[0] == c.target and _mark_was[1] == combat.player.sel
	marks.lead = []
	if not c.lead_mark.is_empty() and c.target != null:
		var at: Vector2 = c.lead_mark[3]
		if same and not _mark_was[2].is_empty():
			at = _mark_was[2][3].lerp(at, t)
		marks.lead = [at + Vector2(1, 0.5), c.lead_mark[1], _in_window(_drawn_pos(c.target))]  # (the window's middle is at 160, 54.5)
	marks.diamond = []
	if not c.lock_diamond.is_empty() and c.target != null:
		var at := Vector2(c.icon)
		if same:
			at = Vector2(_mark_was[3]).lerp(at, t)
		at += Vector2(8, 7.5)
		var on = _in_window(_drawn_pos(c.target))
		marks.diamond = [on if c.locked and on != null else at, c.lock_diamond[1]]
	_glass_frame()
	marks.queue_redraw()


## A place in the cockpit's window, in the 320 x 200 layout; null when it is not in it.
func _in_window(at: Vector3):
	if window_cam.is_position_behind(at):
		return null
	var p := window_cam.unproject_position(at) * 320.0 / window_vp.size.x
	return p if Rect2(0, 0, 320, Cockpit.WINDOW_H).has_point(p) else null


## The armed weapon's hardpoint is a turret (mask bit 0): its sight follows the gun.
func _sel_turret() -> bool:
	var p := combat.player
	var hp: Array = Game.strategy.hardpoints(p.design)
	var k: int = p.slots[p.sel][4]
	return k >= 0 and k < hp.size() and (hp[k][3] & 1) != 0


# --- Port: names and the external view's radar ---------------------------------------

const NAME_REACH := 400000.0  # game units (3.1 km): nothing further is named
const SITE_REACH := 200000.0  # buildings
const SMALL_REACH := 80000.0  # the small things, a dot beyond this
const SMALL_KINDS := [RadarScope.Kind.DRUM, RadarScope.Kind.STORAGE, RadarScope.Kind.BUILDING, RadarScope.Kind.OTHER]
const NAME_NEAR := 58.0  # how near the sight on the screen, in the 320 x 200 layout
const NAMES_AT_ONCE := 3
var _health_seen := {}  # a computer vehicle's record -> [its state's kind, the most hits it has had left]
var _radar_blank := false


func _name_of(t) -> String:
	if t is WorldMap.Structure:
		return Names.structure(exe, t)
	if t is Combat.Body and combat.units.has(t):
		return Names.unit(exe, combat, t)
	for k in strategy.slots.size():
		var v: Strategy.VehicleSlot = strategy.slots[k]
		if v.design >= 0 and (is_same(t, v.sim) or is_same(t, combat.players[k])):
			return Net.partner if Net.taken(k) and Net.partner != "" else "%s %d" % [strategy.items[v.design].name.to_upper(), k + 1]
	return "OUR VEHICLE"


## 0..1, or -1 for what has none to show.
func _health_of(t) -> float:
	if t is WorldMap.Structure:
		return clampf(float(t.health + 1) / (t.health_max + 1), 0.0, 1.0) if t.health_max > 0 else -1.0
	if t is Combat.Body and combat.units.has(t):
		if t.state == Combat.S_TURRET:
			return -1.0  # the first hit destroys it
		var kind: String = combat.enemy._kind_name(t)
		var seen: Array = _health_seen.get(t, ["", 0])
		if seen[0] != kind or t.hp > seen[1]:
			seen = [kind, maxi(t.hp, 0)]
			_health_seen[t] = seen
		return clampf(float(t.hp + 1) / (seen[1] + 1), 0.0, 1.0)
	return -1.0


## The names to show (HudKit.labels): the chosen target's, then what is
## nearest `sight` on the screen. `where` puts a place (Godot space) on it, or
## gives null.
func _name_labels(where: Callable, sight: Vector2) -> Array:
	if not Display.names:
		return []
	var p := combat.player
	var target = cockpit.target if cockpit.target != null and _target_alive(cockpit.target) else null
	var found := []
	var look := func(t, top: Vector3, x: float, z: float, colour: Color, less: float) -> void:
		var d := maxf(absf(x - p.x), absf(z - p.z))
		var chosen := is_same(t, target)
		if d > NAME_REACH and not chosen:
			return
		var on = where.call(top)
		if on == null or not Rect2(0, 0, 320, 200).has_point(on):
			return
		var off: float = on.distance_to(sight)
		if off > NAME_NEAR and not chosen:
			return
		var name := _name_of(t)
		if name != "":
			found.append([-1.0 if chosen else off + less, [on, name, HudKit.distance(d), colour, chosen, _health_of(t) if chosen else -1.0]])
	for u in combat.units:
		if u.active and not u.destroyed and u.state != Combat.S_WRECK:
			look.call(u, _drawn_pos(u) + Vector3.UP * u.size * WorldMap.GODOT_SCALE, u.x, u.z, RadarScope.ENEMY, 0.0)
	for k in strategy.slots.size():
		var v: Strategy.VehicleSlot = strategy.slots[k]
		if v.sim != null and v.deployed and v.design >= 0 and v.wreck == null and not (k == slot and driving):
			look.call(v.sim, _slot_at(k).origin + Vector3.UP * 200.0 * WorldMap.GODOT_SCALE, v.sim.x, v.sim.z, RadarScope.WHITE if Net.taken(k) else RadarScope.OURS, 0.0)
	for st in map.structures:
		if absi(st.x - p.x) > SITE_REACH or absi(st.z - p.z) > SITE_REACH or st.dead or st.cls < 0:
			if not is_same(st, target):
				continue
		var kind: int = RadarScope.BY_CLASS.get(st.cls, RadarScope.Kind.OTHER)
		if kind in SMALL_KINDS and maxf(absf(st.x - p.x), absf(st.z - p.z)) > SMALL_REACH and not is_same(st, target):
			continue
		look.call(st, Vector3(st.x, minf(-2.0 * st.y, 6000.0), -st.z) * WorldMap.GODOT_SCALE, st.x, st.z, RadarScope.colour_of(kind, st.cls), 12.0)
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found.slice(0, NAMES_AT_ONCE).map(func(f): return f[1])


## What the external view's radar shows (RadarScope.draw), as things are drawn
## this display frame. Its reach follows the radar range keys (I, O, K).
func _radar_contacts() -> Dictionary:
	var K := RadarScope.Kind
	var c := cockpit
	var reach := float(c.radar_centre.y << (c.range_step + 1))
	var me := vehicle_node.global_position / WorldMap.GODOT_SCALE
	var ahead := -vehicle_node.global_transform.basis.z
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	var right := Vector3(-ahead.z, 0, ahead.x)
	var target = c.target
	var out := []
	var add := func(kind: int, at: Vector3, facing, colour: Color, t) -> void:
		var d := at - me
		var place := Vector2(d.dot(right), d.dot(ahead))
		if place.length() > reach * 2.5 and not is_same(t, target) and kind != K.PARTNER and kind != K.WAYPOINT:
			return
		var h = atan2(facing.dot(right), facing.dot(ahead)) if facing != null else null
		out.append([kind, place, h, colour, t != null and is_same(t, target)])
	var godot := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, -v.z)
	for st in map.structures:
		if absf(st.x - me.x) > reach or absf(-st.z - me.z) > reach or st.dead or st.cls < 0:
			if not is_same(st, target):
				continue
		var kind: int = K.BUILDING if st.cls in [Names.BOOBY_TRAP, Names.MINEFIELD] else RadarScope.BY_CLASS.get(st.cls, K.OTHER)
		add.call(kind, Vector3(st.x, 0, -st.z), null, RadarScope.colour_of(kind, st.cls), st)
	for pod in strategy.pods:
		if pod.state >= 0:
			add.call(K.TELEPORT, Vector3(pod.x, 0, -pod.z), null, RadarScope.VIOLET, pod)
	for pod in strategy.fuel_pods:
		if pod.state >= 0:
			add.call(K.FUEL_POD, Vector3(pod.x, 0, -pod.z), null, RadarScope.BLUE, pod)
	for k in strategy.slots.size():
		var v: Strategy.VehicleSlot = strategy.slots[k]
		if v.sim == null or not v.deployed or v.design < 0 or v.wreck != null or (k == slot and driving):
			continue
		var at := _slot_at(k)
		var kind: int = K.PARTNER if Net.taken(k) else (K.OUR_AIR if v.design >= 5 else K.OUR_GROUND)
		add.call(kind, at.origin / WorldMap.GODOT_SCALE, -at.basis.z, RadarScope.WHITE if kind == K.PARTNER else RadarScope.OURS, v.sim)
	var count := 0
	for i in combat.units.size():
		var u := combat.units[i]
		if not u.active or u.destroyed or u.state == Combat.S_WRECK:
			continue
		var at := _unit_at(i)
		var kind: int = {"tank": K.TANK, "hover craft": K.HOVER, "patrol": K.HOVER, "cruise missile": K.CRUISE}.get(combat.enemy._kind_name(u), K.AIRCRAFT)
		if u.state == Combat.S_TURRET:
			kind = K.LIVE_TURRET
		var place := at.origin / WorldMap.GODOT_SCALE
		add.call(kind, place, -at.basis.z, RadarScope.INCOMING if kind == K.CRUISE else (RadarScope.DEFENCE if kind == K.LIVE_TURRET else RadarScope.ENEMY), u)
		if Vector2(place.x - me.x, place.z - me.z).length() <= reach:
			count += 1
	for i in combat.shots.size():
		var s := combat.shots[i]
		if s.state < 0 or Combat.BOOMS.has(s.state):
			continue
		var theirs: bool = i >= Combat.PLAYER_POOL
		var missile: bool = s.state in [Combat.S_MISSILE, Combat.S_ROCKET, Combat.S_MINI_ROCKET]
		add.call((K.MISSILE if theirs else K.OUR_MISSILE) if missile else (K.SHOT if theirs else K.OUR_SHOT), _shot_at(i) / WorldMap.GODOT_SCALE,
			godot.call(s.fwd), RadarScope.INCOMING if theirs else RadarScope.OUTGOING, s)
	var sim = plane if plane != null else vehicle
	if sim.target != 0:
		add.call(K.WAYPOINT, Vector3(sim.target_x, 0, -sim.target_z), null, RadarScope.WHITE, null)
	var view := -camera.global_transform.basis.z
	var turn := atan2(view.dot(right), view.dot(ahead))
	var half := atan(160.0 / Cockpit.VIEW_FOCAL)
	return {"reach": reach, "contacts": out, "north": atan2(-right.z, -ahead.z), "fov": [turn - half, turn + half], "count": count, "blank": _radar_blank}


var glass_shown := false  # tests: in the original look too


func _glass_sharp() -> bool:
	return (Display.lit or glass_shown) and views.kind == Views.COCKPIT and not watching


## The cockpit's glass in the modern look (target_marks.gd), in place of the
## game's pixels: the speed, an aircraft's height, the weapon and its sight,
## the messages, the waypoint, the names.
func _glass_frame() -> void:
	var c := cockpit
	var p := combat.player
	var col: Color = c.hud_colour if c.hud_colour != null else Color8(255, 80, 80)
	marks.texts = []
	marks.sight = {}
	marks.tape = {}
	marks.bomb = []
	marks.labels = []
	if not _glass_sharp():
		return
	var put := func(at: Vector2, s: String, colour: Color, size := HudKit.NORMAL, align := 0.0) -> void:
		marks.texts.append([at, s, colour, size, align])
	if c.speed_at >= 0:
		put.call(Vector2((c.speed_at % 40) * 8 + 16, c.speed_at / 40 - 1), "%d" % ((p.speed * 0x2BF2) >> 16), col, HudKit.BIG, 1.0)
	if c.ladder_at >= 0:
		var feet := maxi(-p.y, 0) / 33.0
		marks.tape = {"at": Vector2((c.ladder_at % 40) * 8 + 9, c.ladder_at / 40 + 24), "height": feet, "colour": col}
		put.call(Vector2((c.height_at % 40) * 8 + 20, c.height_at / 40 - 1), "%d" % int(feet), col, HudKit.NORMAL, 1.0)
	var kind := -1
	var at := Vector2(160, 54.5)
	if c.hud_item >= 0:
		kind = p.slots[p.sel][1]
		if c.hud_turret:
			at.y += _gun_now() / 2.0
		put.call(Vector2(160, c.name_at.y - 1), _item_name(c.hud_item).strip_edges() + ("" if kind == Combat.W.LASER else "  %d" % maxi(p.slots[p.sel][2], 0)), col, HudKit.NORMAL, 0.5)
	if c.bomb_point != null:
		marks.bomb = [Vector2(159.5, 55.5), Vector2(c.bomb_point), col]
	elif views.look == 0:
		marks.sight = {"at": at, "kind": kind, "colour": Color(col, 0.9)}
	if c.hud_note_frames >= 0 and not (c.hud_note_frames < 8 and (c.hud_note_frames & 2) != 0):
		put.call(Vector2(160, c.name_at.y - 11), c.hud_note, col, HudKit.BIG, 0.5)
	for k in 2:
		if c.message_frames[k] >= 0:
			put.call(Vector2(160, 14 + 10 * k), HudKit.plain(c.message[k]), HudKit.WHITE, HudKit.NORMAL, 0.5)
	if c.waypoint != 0:
		put.call(Vector2(40, 30), "%s  %s" % [Strategy.waypoint_name(c.waypoint),
			"- -" if c.waypoint_range > 0xFDE8 else HudKit.distance(c.waypoint_range << 7)], col)
	marks.centre = at
	marks.labels = _name_labels(_in_window, at)


## A box over `t` in the external view; false when it is out of the picture.
func _external_box(t, colour: Color) -> bool:
	var at := _drawn_pos(t)
	var on = _on_screen(at)
	if on == null or on.x < 0 or on.x >= 320 or on.y < 0 or on.y >= 200:
		return false
	var d := camera.global_position.distance_to(at) / WorldMap.GODOT_SCALE
	external_hud.boxes.append([on, clampf(TARGET_RADIUS * Cockpit.VIEW_FOCAL / maxf(d, 1.0), 4.0, 30.0), colour])
	return true


## The small screen's payload or teleport list (_screen_texts), while V or Q has it up.
func _external_list() -> Array:
	var c := cockpit
	var out := []
	if c.display == Cockpit.SHOW_PAYLOAD:
		var es := _entries()
		for k in es.size():
			var e: Array = es[k]
			if e[1] <= 0:
				out.append(["EMPTY", Color(1, 1, 1, 0.35), k == c.highlight])
			else:
				out.append(["%-14s %3d" % [_item_name(e[0]).strip_edges(), e[1]],
					Color(0.3, 1, 0.3) if _entry_armed(k, e) else Color(1, 1, 1), k == c.highlight])
	elif c.display == Cockpit.SHOW_TELEPORTS:
		var n := 0
		for k in 5:
			var pod: Strategy.Pod = strategy.pods[k]
			if pod.state < 0:
				continue
			n += 1
			out.append(["T%d %05d-%05d" % [n, clampi(pod.x >> 10, 0, 0xFFFF), clampi(pod.z >> 10, 0, 0xFFFF)], Color(1, 1, 1), k == c.pod])
		if n == 0:
			out.append(["NO TELEPORTS", Color(1, 1, 1, 0.5), false])
	return out


## Port: the fog's backdrop this frame, for the active camera: the sky and
## ground colours as the horizon draws them, and the slope of the game's
## horizon line below level (0x6BE puts it 5000 ahead at -(y >> 9) - 0x39).
func _fog_frame() -> void:
	if not Display.far_view:
		return
	var cam := _view_camera()
	var y := roundi(-cam.global_position.y / WorldMap.GODOT_SCALE)
	var yb := -(y >> 9) - 0x39  # game y of the horizon point, down positive, from the eye
	RenderingServer.global_shader_parameter_set("horizon_slope", float(yb) / 5000.0)
	RenderingServer.global_shader_parameter_set("fog_sky", Vector3(_sky_col.r, _sky_col.g, _sky_col.b))
	RenderingServer.global_shader_parameter_set("fog_ground", Vector3(_ground_col.r, _ground_col.g, _ground_col.b))


func _horizon_for(hz: Horizon, cam: Camera3D, rows: int, rect: TextureRect) -> void:
	if hz._exe == null:
		hz._exe = Game.exe
		if hz._exe == null:
			return
	var t := cam.global_transform
	var focal := rows * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
	hz.update(t.basis, roundi(-t.origin.y / WorldMap.GODOT_SCALE), focal, _sky_col, _ground_col)
	if rect.material is ShaderMaterial:
		Backdrop.update(rect.material, cam, Vector2(hz.width, hz.height), Vector2(hz.cx, hz.cy), focal, _ground_col, _sky_col)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("haze_on", 0.0)  # Display.lit: no haze in the screens' windows
	_mouse_release()
	if RenderingServer.frame_pre_draw.is_connected(_draw_horizon):
		RenderingServer.frame_pre_draw.disconnect(_draw_horizon)
	Net.release()  # port, two players: the vehicle is free again
	Net.view_wreck = null
	if combat != null:
		combat.on_speech = Callable()
		combat.on_jettison = Callable()
		combat.on_note = Callable()
	Game.on_message = Callable()


func _set_record(design: int, load) -> void:
	if _taking >= 0:
		combat.drive_record(_taking, design, load)
	else:
		combat.new_player(design, load)


## Our vehicle was destroyed: it is logged and its slot is empty again
## ("(n) DESTROYED", 0xCF52); the viewer goes on with a test vehicle.
func _slot_lost(log := true) -> void:
	if slot < 0:
		return
	if log:
		strategy.log_event(Strategy.LOG_DESTROYED, slot)
	if Net.guest():  # port: the host's wreck of it empties the slot
		slot = -1
		return
	var v: Strategy.VehicleSlot = strategy.slots[slot]
	v.design = -1
	v.deployed = false
	v.load = []
	v.sim = null
	v.target = 0
	combat.players[slot] = Combat.empty_body()
	slot = -1


## Back to the hangar: the slot keeps where the vehicle is and what it has left.
func _leave_slot() -> void:
	if slot < 0 or not driving:
		return
	strategy.slot_keep(slot)  # it drives on by itself from here
	_sync_load()


## The driven slot's payload rounds from its record's weapons.
func _sync_load() -> void:
	if slot < 0 or not driving:
		return
	var v: Strategy.VehicleSlot = strategy.slots[slot]
	for e in v.load:
		e[1] = 0
	for w in combat.player.slots:
		if w[4] >= 0:
			v.load[w[4]][1] = w[2]


# --- Port: the quick save (Ctrl+S, Ctrl+L, the pad's L1; Game.quick_save) --------

var _quick_ask_until := 0  # Time.get_ticks_msec(): a second Ctrl+L before this loads


func _quick_note(text: String) -> void:
	port_note = text
	if cockpit != null:
		cockpit.note(text, 0x40)


## Not while a wreck plays out or in the tower watch's free camera.
func quick_save() -> void:
	if Net.guest():
		_quick_note("ONLY THE HOST CAN SAVE")
		return
	if wreck != null or not Game.started:
		_quick_note("CANNOT SAVE NOW")
		return
	_sync_load()
	_quick_note("QUICK SAVED" if Game.quick_save(slot if driving else -1) else "QUICK SAVE FAILED")


## Ctrl+L: the first asks, a second within Game.QUICK_CONFIRM_MS loads.
func quick_load_key() -> void:
	if Net.guest():
		_quick_note("ONLY THE HOST CAN LOAD")
		return
	if not Game.quick_exists():
		_quick_note("NO QUICK SAVE")
		return
	if Time.get_ticks_msec() < _quick_ask_until:
		_quick_ask_until = 0
		quick_load_now()
		return
	_quick_ask_until = Time.get_ticks_msec() + Game.QUICK_CONFIRM_MS
	_quick_note("CTRL+L AGAIN TO LOAD")


## The game as it was: back in the vehicle that was being driven (the 3D
## view starts again on it), else the operations screen.
func quick_load_now() -> void:
	if Net.guest():
		_quick_note("ONLY THE HOST CAN LOAD")
		return
	Net.release()
	var k := Game.quick_load()
	if k == -2:
		_quick_note("QUICK SAVE UNREADABLE")
		return
	if k >= 0:
		Game.launch_slot = k
		get_tree().change_scene_to_file("res://world_viewer.tscn")
	else:
		Game.last_slot = -1
		Game.screen = Game.SCREEN_OPS
		get_tree().change_scene_to_file("res://strategy.tscn")


func _new_vehicle(design: int, x: int, z: int, heading: int, load = null, sim = null) -> void:
	if sim != null:
		vehicle = sim
	else:
		vehicle = GroundVehicle.new(exe, map, shapes, design)
		vehicle.x = x
		vehicle.z = z
		vehicle.heading = heading
	vehicle_node.mesh = Shapes.build_mesh(shapes[vehicle.shape], _world_pal())
	_skin_vehicle(vehicle_node)
	vehicle_node.scale = Vector3.ONE * WorldMap.GODOT_SCALE
	clock.reset()
	crashes = 0
	_set_record(design, load)
	_new_cockpit(design)
	_remember()


## A message for the cockpit's channels (Game.message).
func _on_message(ch: int, b: PackedByteArray, frames: int) -> void:
	if cockpit != null:
		cockpit.say(ch, b, frames)


## Port (the modern look): the helicopters' rotors (a model whose mesh has
## the meta "rotor", ModernModels): each node's own turn, up to ROTOR_SPEED
## while its engine runs and down to a stop when it does not (ROTOR_SPIN_UP
## a second either way); still while paused (not called).
const ROTOR_SPEED := 14.0  # radians a second
const ROTOR_SPIN_UP := 7.0  # radians a second, each second


func _spin_rotors(delta: float) -> void:
	if not Display.lit:
		return
	if driving:
		_spin_rotor(vehicle_node, plane != null and plane.engine, delta)
	for k in slot_nodes.size():
		var n: MeshInstance3D = slot_nodes[k]
		if n.visible:
			var sim = strategy.slots[k].sim if strategy != null else null
			_spin_rotor(n, sim != null and sim is Aircraft and sim.engine and strategy.slots[k].wreck == null, delta)
	for n in unit_nodes:
		if n.visible:
			_spin_rotor(n, true, delta)  # the computer's are always under way


func _spin_rotor(n: MeshInstance3D, on: bool, delta: float) -> void:
	if n.mesh == null or not n.mesh.has_meta("rotor"):
		return
	var speed: float = move_toward(n.get_meta("rotor_speed", 0.0), ROTOR_SPEED if on else 0.0, ROTOR_SPIN_UP * delta)
	var angle: float = fposmod(n.get_meta("rotor_angle", 0.0) + speed * delta, TAU)
	n.set_meta("rotor_speed", speed)
	n.set_meta("rotor_angle", angle)
	n.set_instance_shader_parameter("rotor_angle", angle)


## The port's own status texts (not shown in the cockpit: the game has no
## message for these), kept for the status line and the tests.
var port_note := ""


func _msg(_k: int, text: String) -> void:
	port_note = text


func _new_cockpit(design: int) -> void:
	night_line = 0  # 0x12E8A: a new cockpit starts without the sight's colours
	var old := cockpit
	cockpit = Cockpit.new(exe, design)
	if old != null:
		cockpit.message = old.message
		cockpit.message_frames = old.message_frames
		cockpit.hud_note = old.hud_note
		cockpit.hud_note_frames = old.hud_note_frames
	views = Views.new()
	fuel = Fuel.new(exe, design, 0, Game.difficulty[2])  # a test vehicle's; a slot brings its own
	_apply_options()
	second = null
	_teleport = null
	_panel_key = []
	_armed = {}
	combat.player.sel = -1  # 0x10732: a vehicle starts with nothing armed
	cockpit.range_step = combat.player.range_step  # +$AA is the record's: kept per vehicle


## Places the camera for the current view (Views). The cockpit view (kind 0,
## 0x1E868) is drawn by its own camera into the 320x109 window of descriptor
## 0x249DA, with the panel under it; the others fill the screen. A view that
## has lost its subject goes back to the one before.
func _camera(pos: Vector3, basis: Basis) -> void:
	views.blend = clock.blend()  # port: the views turn between game frames too
	var c := cockpit
	var target = _drawn_pos(c.target) if c.target != null else null
	var sh = views.shot
	if sh != null and sh.state < 0:
		sh = null
	var tr = null
	var t2 = _second_target()
	views.target2 = _drawn_pos(t2) if t2 != null else null
	var lf := strategy.lift_for(slot) if slot >= 0 else -1
	views.lift_at = Vector3(strategy.lifts[lf].x, 0, -strategy.lifts[lf].z) * WorldMap.GODOT_SCALE if lf >= 0 else null
	for attempt in 2:
		tr = views.camera(pos, basis, c.eye, float(_shake()), target, _towers,
			sh.heading if sh != null else 0, _shot_at(combat.shots.find(sh)) if sh != null else null,
			Combat.godot_basis(sh.right, sh.down, sh.fwd) if sh != null else Basis(),
			sh != null and sh.state == Combat.S_MISSILE, WorldMap.GODOT_SCALE)
		if tr != null:
			break
		views.kind = views.previous
	var inside: bool = views.kind == Views.COCKPIT
	if inside:
		window_cam.transform = tr
	camera.transform = tr
	vehicle_node.visible = not inside and views.kind != Views.NOSE
	window_rect.visible = inside
	panel.visible = inside
	sight_rect.visible = true
	if not inside:
		screen_model.hide_shape()


## 0xBF40 for the driven vehicle, then a refuel asked for by F
## (0x1D0C2 -> 0x21556). The game's speech samples for low fuel (0x6ECE) and
## empty (0x6ED2) are shown as messages (the port has no speech).
## The collision pass for the driven vehicle (0x1758C): driving into a fuel
## dump fills the main tank and takes the dump (Strategy.take_dump);
## otherwise true on a hit.
func _dump_or_hit(x: int, z: int, altitude: int, radius: int) -> bool:
	var st := map.entered(x, z, altitude, radius)
	if st != null:
		if strategy != null and slot >= 0:
			Net.act("take_dump", [slot, st.index])
		elif strategy != null:
			strategy.take_dump(st, fuel)
		else:
			fuel.fill()
			map.take(st)
		dumps_taken += 1
		return false
	return map.collides(x, z, altitude, radius)


func _burn() -> void:
	var sim = plane if plane != null else vehicle
	var p := combat.player
	var cloak: int = (p.vtype & 0xFF) if p.cloaked else 0  # +$11: the low byte of +$10
	fuel.leak = p.leak  # +$B6 from hits on the fuel system (Combat._system_hit)
	var said: String
	if slot >= 0:
		said = strategy.burn(strategy.slots[slot], sim, p.power, cloak)
		fuel = strategy.slots[slot].fuel
	else:
		said = fuel.burn(sim.speed, p.power, sim.engine, cloak)
		if fuel.fuel <= 0 and fuel.tank < 0:
			sim.engine = false
			sim.throttle = 0
	sim.fuel_weight = fuel.total >> 8
	# The load as it stands: the combat entries carry the counts in flight.
	var lw := 0
	for e in p.slots:
		if e[2] > 0:
			lw += e[2] * exe.u16(e[3] + 4)
	sim.load_weight = lw - p.mass_off  # the word wraps as the game's does (Aircraft mass)
	if fuel.fuel <= 0 and fuel.tank < 0:
		p.cloaked = false  # 0x21496
		p.power = 0
	if said == "out":
		sound.say(-10)  # 0xC01A: out of fuel
	elif said == "low":
		sound.say(-9)  # 0xBFE2: fuel low
	if _refuel or (Input.is_key_pressed(KEY_F) and not Input.is_key_pressed(KEY_SHIFT)) \
			or (Pad.held(JOY_BUTTON_A) and not _radial_open()):  # port: the pad's A refuels while held
		_refuel = false
		var y: int = plane.y if plane != null else -vehicle.altitude
		if slot >= 0:
			Net.act("refuel", [slot, sim.x, y, sim.z])
		else:
			strategy.refuel(fuel, sim.x, y, sim.z)


## +$98 while its pod is still there.
func _second_target():
	if second != null and second.state < 0:
		second = null
	if second is Combat.Body and second.design < 0 and combat.players.has(second):
		second = null  # an empty slot's record (+$66 negative)
	return second


## The driven vehicle is on a lift (+$8D): it takes no controls.
func _riding() -> bool:
	return slot >= 0 and driving and strategy.slots[slot].lift != 0


## L (0x20CC2): onto a lift to be taken down into the base, if it may.
func _lift_key() -> bool:
	if slot < 0 or wreck != null or _teleport != null or _riding():
		return false
	var sim = plane if plane != null else vehicle
	var moving: bool = plane.forward_speed != 0 if plane != null else vehicle.step != 0
	var above: int = (-plane.y - plane.half_height) if plane != null else (vehicle.altitude - vehicle._base_altitude)
	if moving or above > 500:
		return false
	if Net.act("retrieve", [slot, sim.x, sim.z, sim.radius]) < 0:
		return false
	sim.engine = false  # 0x20DEA
	sim.throttle = 0
	_leave_slot()  # what it still carries goes back with it
	views.select(Views.LIFT)
	return true


## 0x1E8A2: the cockpit camera lifted by (a random word & +$92) x speed >> 16.
func _shake() -> int:
	if wreck != null:
		return wreck.shake()
	var speed: int = absi(plane.forward_speed) if plane != null else absi(vehicle.step)
	return ((randi() & 0xFFFF) & shake_mask) * speed >> 16


func _chase_camera() -> void:
	vehicle_node.visible = driving
	window_rect.visible = false
	panel.visible = false
	sight_rect.visible = false
	if screen_model != null:
		screen_model.hide_shape()


## The vehicle's heading in game units (0x800 a turn).
func _heading() -> int:
	if plane != null:
		return roundi(atan2(-plane.fwd.x, plane.fwd.z) / Aircraft.UNIT) & 0x7FF
	return vehicle.heading & 0x7FF


## Redraws the panel when a needle moved (the game redraws a dial only then,
## 0x12534..0x12596) or the palette changed. Fuel is not ported: full.
func _update_panel(throttle: int) -> void:
	if _external_hud_on():  # port: the radar works there too (_external_hud_frame)
		_hud_throttle = throttle
		_radar()
		return
	if view != VIEW_COCKPIT or cockpit == null:
		return
	var p := combat.player
	cockpit.set_values(throttle, fuel.dial() if fuel != null else 0x400, p.power, p.shields)
	_radar()
	cockpit.screen_texts = _screen_texts()
	_screen_picture()
	var key := [Array(cockpit.values), _pal_key, cockpit.dots.duplicate(), cockpit.range_step,
		cockpit.light_on.duplicate(), cockpit.screen_texts.duplicate(), cockpit.arrow, cockpit.compass,
		cockpit.degrees, cockpit.decoys]
	if key == _panel_key:
		return
	_panel_key = key
	if text_printer == null:
		text_printer = GameText.new(exe)
	panel.texture = ImageTexture.create_from_image(
		cockpit.panel_image(_panel_pal(), text_printer, _night_panel if night_line > Cockpit.PANEL_Y else PackedColorArray(), night_line))


## The radar's dots (0x1D91C): our vehicles, the computer's, the shots by
## group, then the structures in the 3 x 3 map cells round us, which become
## known when they show (0x1DAE2: +$11 bit 6, the sites on the hub map).
## A hit scanner (+$B0 = n) is not drawn when a random nibble is below 4n
## (0x1D940): it flickers, and from four hits on it stays blank. The one-frame
## skip +$B1 and the blinking of the target are not ported.
func _radar() -> void:
	var p := combat.player
	var c := cockpit
	c.radar_begin()
	_radar_blank = p.scanner > 0 and (combat._rand() & 0xF) < ((p.scanner << 2) & 0xFF)
	if _radar_blank:
		return
	# 0x1D986: the record groups of table 0x1DC80 in order: records 0-5 (our
	# vehicles, listed when up a lift and not us) and 6-15 (the computer's),
	# then the shots, pods and fuel pods (not listed).
	if slot < 0:
		c.plot(0, 0, p.right, p.fwd, Cockpit.DOT_OURS)
	var recs := combat.records()
	for k in Strategy.SLOTS:
		var v: Strategy.VehicleSlot = strategy.slots[k]
		var b: Combat.Body = recs[k]
		if v.sim != null and v.deployed and v.design >= 0 and b != p:
			var at: Vector2i = Vector2i(b.x, b.z) if b.active else Vector2i(v.sim.x, v.sim.z)
			c.plot(at.x - p.x, at.y - p.z, p.right, p.fwd, Cockpit.DOT_PARTNER if Net.taken(k) else Cockpit.DOT_OURS, b, true)
	for u in combat.units:
		if u.active:
			c.plot(u.x - p.x, u.z - p.z, p.right, p.fwd, Cockpit.DOT_ENEMY, u, u.state != Combat.S_WRECK)
	for i in combat.shots.size():
		var sh := combat.shots[i]
		if sh.state < 0:
			continue
		var col := Cockpit.DOT_OUR_SHOT if i < 20 else (Cockpit.DOT_ENEMY_SHOT if i < 30 else (Cockpit.DOT_46 if i < 35 else Cockpit.DOT_51))
		c.plot(sh.x - p.x, sh.z - p.z, p.right, p.fwd, col)
	for pod in strategy.pods:
		if pod.state >= 0:
			c.plot(pod.x - p.x, pod.z - p.z, p.right, p.fwd, Cockpit.DOT_46)
	# 0x1D9C6: the structures of the nine cells round ours, in the order of the
	# table at 0x1DA42 (ours, east, west, then the row north, then south), each
	# cell's list in map order; a cell byte outside 0..0x3F is passed over.
	var cx := p.x >> 19
	var cz := p.z >> 19
	for d in RADAR_CELLS:
		var x: int = cx + d.x
		var z: int = cz + d.y
		if x < 0 or x >= 0x40 or z < 0 or z >= 0x40:
			continue
		for st in map.structures_in(x * map.height + z):
			if c.plot(st.x - p.x, st.z - p.z, p.right, p.fwd, Cockpit.DOT_STRUCTURE, st, not st.dead):
				if not st.known:
					st.known = true
					Net.know(st)


func _remember() -> void:
	_gun_was = combat.player.gun
	prev_pos = Vector2(vehicle.x, vehicle.z)
	prev_heading = vehicle.heading_radians()
	prev_altitude = vehicle.altitude


## Port: W / S (and the cursor keys, + / -) on a ground vehicle step its
## wanted speed (+$B6) by this much a game frame: 0 to full (0x400) in about
## two seconds, so a speed can be picked.
const GROUND_THROTTLE_STEP := 0x30


func _drive(delta: float) -> void:
	var sx := (_key(KEY_D) | _key(KEY_RIGHT)) - (_key(KEY_A) | _key(KEY_LEFT))
	var sy := clampi((_key(KEY_W) | _key(KEY_UP)) - (_key(KEY_S) | _key(KEY_DOWN)) + _throttle_keys(), -1, 1)
	# Port: the pad's left stick turns and moves the set speed, in proportion.
	var pad_x := _pad(JOY_AXIS_LEFT_X)
	var pad_y := -_pad(JOY_AXIS_LEFT_Y)
	# The game logic runs in whole original frames; drawing blends between the
	# last two frames so the picture stays smooth at the display rate.
	var frames := clock.advance(delta)
	var ms := _mouse_stick(frames)
	for i in frames:
		_remember()
		if wreck != null:
			if _wreck_frame():
				return
			continue
		shake_mask = strategy.surface_pass(vehicle) if strategy != null else 0
		if _riding():
			shake_mask = 0  # the lift moves it (Strategy.lift_pass)
		elif _teleport != null:
			pass  # state 0x1E: the vehicle waits for the pods
		elif vehicle.target != 0 and (slot < 0 or strategy.slot_target(slot)):
			var ap := vehicle.autopilot(_target_reached)
			vehicle.tick(ap.x, ap.y)
		else:
			# Port: the mouse (right button held) adds to the stick sideways and
			# moves the gun up and down (as Tab / Caps Lock do).
			_move_gun(ms.y * MOUSE_GUN / 127)
			var st := combat.steer(combat.player, clampi(sx * 127 + ms.x + pad_x, -127, 127),
				clampi(sy * 127 + pad_y, -127, 127))  # 0xFD36: a hit steering pulls
			vehicle.throttle_max = combat.player.throttle_max
			# Port: the keys move the wanted speed by GROUND_THROTTLE_STEP a
			# frame (the game: the full stick, 127, so full speed in 8 frames).
			vehicle.tick(st.x, st.y * GROUND_THROTTLE_STEP / 127)
		if not _riding() and _dump_or_hit(vehicle.x, vehicle.z, vehicle.altitude, vehicle.radius):
			vehicle.crash()
			crashes += 1
		if not _riding():
			_burn()
		if vehicle.drowned:
			_wreck_start("water")
		elif _combat_frame():
			_lost("destroyed")
		elif combat.player.trapped:
			_wreck_start("booby trap")
		elif combat.player.collided != "":
			_wreck_start(combat.player.collided)  # 0x173CE: too fast into another of ours
		elif combat.player.bumped and not _riding():
			vehicle.crash()  # 0x17550
			bumps += 1
		if leaving:
			return
	if wreck != null:
		_draw_wreck(clock.blend())
		return
	var t := clock.blend()
	var p := prev_pos.lerp(Vector2(vehicle.x, vehicle.z), t)
	var h := lerp_angle(prev_heading, vehicle.heading_radians(), t)
	var pos := Vector3(p.x, lerpf(prev_altitude, vehicle.altitude, t), -p.y) * WorldMap.GODOT_SCALE
	vehicle_node.position = pos
	vehicle_node.rotation = Vector3(0, h, 0)
	_camera(pos, Basis(Vector3.UP, h))
	_update_panel(vehicle.throttle)
	var kmh := GameClock.kmh(vehicle.step)
	label.text = "%s  speed %d/%d (%d km/h)  bumps %d  cell %d,%d\n%s" % [
		GroundVehicle.NAMES[vehicle.design], vehicle.speed, GroundVehicle.MAX_THROTTLE,
		int(kmh), crashes, vehicle.x >> 19, vehicle.z >> 19, _autopilot_text() + "\n" + _combat_text()]
	_draw_combat()
	_draw_slots(t)
	_draw_puffs()
	_external_hud_frame()
	_marks_frame()


func _where() -> Array:
	if plane != null:
		return [plane.x, plane.z, roundi(atan2(-plane.fwd.x, plane.fwd.z) / Aircraft.UNIT) & 0x7FF]
	return [vehicle.x, vehicle.z, vehicle.heading]


func _new_plane(design: int, x: int, z: int, heading: int, load = null, sim = null) -> void:
	vehicle = null
	if sim != null:
		plane = sim
	else:
		if design == Rotorcraft.HELI or design == Rotorcraft.RECON:
			plane = Rotorcraft.new(exe, map, shapes, design)
		else:
			plane = Aircraft.new(exe, map, shapes, design)
		plane.x = x
		plane.z = z
		plane.heading = heading
		plane._set_ground_axes()
	vehicle_node.mesh = Shapes.build_mesh(shapes[plane.shape], _world_pal())
	_skin_vehicle(vehicle_node)
	vehicle_node.scale = Vector3.ONE
	clock.reset()
	crashes = 0
	last_crash = ""
	_set_record(design, load)
	_new_cockpit(design)
	_remember_plane()


func _plane_pos() -> Vector3:
	return Vector3(plane.x, -plane.y, -plane.z) * WorldMap.GODOT_SCALE


func _remember_plane() -> void:
	prev_plane_pos = _plane_pos()
	prev_plane_basis = plane.godot_basis()


func _key(k: int) -> int:
	if k == KEY_S and Input.is_key_pressed(KEY_CTRL):  # Ctrl+S is the quick save, not the throttle
		return 0
	return int(Input.is_key_pressed(k))


# --- Port: the game pad (Pad, docs/superpowers/specs/2026-12-18-controller-design.md) ---

var _pad_braking := false  # the wheel brake is held by the pad's right stick
var radial: RadialMenu  # L1 / R1 held
var _radial_button_held := -1  # the shoulder button that opened it


## A pad axis in stick units; nothing while a radial menu has the sticks.
func _pad(a: JoyAxis) -> int:
	if _radial_open():
		return 0
	return Pad.axis(a)


func _radial_open() -> bool:
	return radial != null and radial.visible


var _pad_fire := false  # R2 held, firing
var _pad_in_range: Array = []  # [unit, distance] boxed and within reach, nearest first (_auto_target)
var _pad_l2 := false  # L2 was held last frame
var _pad_shield_dir := 0  # Y held: +1 charging the shields up, -1 down
var _pad_shield_last := -1  # the last hold's way
var _pad_shield_acc := 0.0
const PAD_SHIELD_TIME := 1.5  # seconds from none to full
var _pad_fire_time := 0.0  # how long R2 has been held
var _pad_view_before := -1  # the view R2's weapon camera came from (-1: not on it)
const PAD_WEAPON_VIEW_HOLD := 0.35  # seconds of R2 before the weapon camera (a press is one shot: a shell may be down in one)
const PAD_VIEWS := [Views.COCKPIT, Views.NOSE, Views.SATELLITE, Views.EXTERNAL_1, Views.EXTERNAL_2,
	Views.EXTERNAL_3, Views.FLYBY, Views.TARGET]
const PAD_VIEW_KEYS := [KEY_1, KEY_2, KEY_3, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]


## L2: the next enemy boxed on the screen and within reach (nearest first,
## round again), when there are two or more; it stays picked as T's does.
func _pad_next_target() -> void:
	var c := cockpit
	if c == null or _pad_in_range.size() < 2:
		return
	var i := -1
	for k in _pad_in_range.size():
		if _pad_in_range[k][0] == c.target:
			i = k
	var t = _pad_in_range[(i + 1) % _pad_in_range.size()][0]
	c.target = t
	_sticky = t


## Y held: the shield charge rate (as Insert / Delete) moves to its end.
func _pad_shield_frame(delta: float) -> void:
	if _pad_shield_dir == 0:
		return
	if not Pad.held(JOY_BUTTON_Y) or not _pad_driving():
		_pad_shield_dir = 0
		return
	var p := combat.player
	_pad_shield_acc += _pad_shield_dir * p.power_max * delta / PAD_SHIELD_TIME
	var n := int(_pad_shield_acc)
	_pad_shield_acc -= n
	p.power = clampi(p.power + n, 0, p.power_max)


## Once a display frame: the radial menu's pick, L2, Y, R2 (fire, the kit, the weapon camera).
func _pad_frame(delta: float) -> void:
	var l2 := Pad.value(JOY_AXIS_TRIGGER_LEFT) > 0.4
	if l2 and not _pad_l2 and _pad_driving() and not _radial_open():
		_pad_next_target()
	_pad_l2 = l2
	_pad_shield_frame(delta)
	if _radial_open():
		if not _pad_driving() or not Pad.held(_radial_button_held):  # left, or the pad unplugged
			radial.close()
		else:
			var l := Pad.stick(true)
			var r := Pad.stick(false)
			radial.pick(l if l.length() >= r.length() else r)
	var r2 := Pad.fire_held() and _pad_driving() and not _radial_open()
	if r2 and _pad_fire_time == 0.0 and _pad_kit_highlighted():
		_payload_select()  # a kit entry: R2 works it instead of firing
		_pad_fire_time = -1.0
	if _pad_fire_time < 0.0:
		if not r2:
			_pad_fire_time = 0.0
		_pad_fire = false
		return
	_pad_fire = r2
	if not r2:
		_pad_fire_time = 0.0
		if _pad_view_before >= 0:
			if views.kind == Views.WEAPON:
				views.select(_pad_view_before)
			_pad_view_before = -1
		return
	_pad_fire_time += delta
	# Held: behind our shot in flight, another when it is gone if there is one.
	if _pad_fire_time >= PAD_WEAPON_VIEW_HOLD and views.kind != Views.WEAPON:
		var was: int = views.kind
		if _weapon_view() and _pad_view_before < 0:
			_pad_view_before = was


func _pad_driving() -> bool:
	return driving and not watching and wreck == null and (vehicle != null or plane != null)


func _pad_kit_highlighted() -> bool:
	if cockpit == null or cockpit.display != Cockpit.SHOW_PAYLOAD:
		return false
	var es := _entries()
	if cockpit.highlight < 0 or cockpit.highlight >= es.size():
		return false
	return _kit(es[cockpit.highlight][0]) != 0


## A pad button pressed.
func _pad_button(b: int) -> void:
	if b == JOY_BUTTON_START or b == JOY_BUTTON_BACK:
		if paused or wreck != null:
			return
		if watching:
			_watch_leave(Game.SCREEN_OPS)
			return
		if b == JOY_BUTTON_START:
			_to_screens(Game.SCREEN_OPS)
		else:
			Game.hangar_slot = slot if driving and slot >= 0 else -1
			_to_screens(Game.SCREEN_HANGAR)
		return
	if paused or watching or not driving:
		return
	if _radial_button(b):
		return
	if wreck != null and b != JOY_BUTTON_DPAD_LEFT and b != JOY_BUTTON_DPAD_RIGHT:
		return
	match b:
		JOY_BUTTON_X:
			decoy_pressed = true
		JOY_BUTTON_Y:  # the shields: each hold the other way; at an end, back from it
			var p := combat.player
			var d := -_pad_shield_last
			if p.power >= p.power_max:
				d = -1
			elif p.power <= 0:
				d = 1
			_pad_shield_dir = d
			_pad_shield_last = d
			_pad_shield_acc = 0.0
		JOY_BUTTON_A:
			_pad_context()
		JOY_BUTTON_DPAD_DOWN:
			_pad_payload(1)
		JOY_BUTTON_DPAD_UP:
			_pad_payload(-1)
		JOY_BUTTON_DPAD_RIGHT:
			_pad_view(1)
		JOY_BUTTON_DPAD_LEFT:
			_pad_view(-1)


## The L1 menu: what each item would do now (stop a running engine, leave the modern look).
static func control_icons(engine: bool) -> Array[String]:
	return ["engine_off" if engine else "engine_on", "waypoint", "beacon", "autopilot_off", "save", "load",
		"look_original" if Display.lit else "look_modern", "names_off" if Display.names else "names_on"]


static func control_items(engine: bool) -> Array[String]:
	return ["ENGINE " + ("OFF" if engine else "ON"), "AUTOPILOT: WAYPOINT", "AUTOPILOT: BEACON", "AUTOPILOT: OFF",
		"QUICK SAVE", "QUICK LOAD", "LOOK: " + ("ORIGINAL" if Display.lit else "MODERN"), "NAMES: " + ("OFF" if Display.names else "ON")]


## L1 / R1 open their menu; A while one is open does its item.
func _radial_button(b: int) -> bool:
	if _radial_open():
		if b == JOY_BUTTON_A:
			var k := radial.chosen
			var which := _radial_button_held
			radial.close()
			if k >= 0:
				_radial_do(which, k)
			return true
		return b == JOY_BUTTON_LEFT_SHOULDER or b == JOY_BUTTON_RIGHT_SHOULDER
	if wreck != null:
		return false
	if b == JOY_BUTTON_LEFT_SHOULDER:
		var sim = plane if plane != null else vehicle
		radial.open("CONTROL", control_items(sim.engine), control_icons(sim.engine))
		_radial_confirm = false
	elif b == JOY_BUTTON_RIGHT_SHOULDER:
		radial.open_vehicles(strategy)
	else:
		return false
	_radial_button_held = b
	return true


var _radial_confirm := false  # the L1 menu is asking whether to quick load


func _radial_do(which: int, k: int) -> void:
	if which == JOY_BUTTON_LEFT_SHOULDER and _radial_confirm:
		_radial_confirm = false
		if k == 0:
			quick_load_now()
		return
	if which == JOY_BUTTON_LEFT_SHOULDER:
		match k:
			0:  # as \ (0x20C08)
				var e := InputEventKey.new()
				e.keycode = KEY_BACKSLASH
				e.pressed = true
				_cockpit_key(e)
			1:
				_next_target(false)  # as Alt+A
			2:
				_next_beacon()  # as Ctrl+A
			3:
				_next_target(true)  # as Shift+A
			4:
				quick_save()
			5:  # asks again (YES / NO) while L1 is still held
				if not Game.quick_exists():
					_quick_note("NO QUICK SAVE")
				elif Pad.held(JOY_BUTTON_LEFT_SHOULDER):
					var yes_no: Array[String] = ["YES", "NO"]
					var ticks: Array[String] = ["yes", "no"]
					radial.open("QUICK LOAD?", yes_no, ticks)
					_radial_button_held = JOY_BUTTON_LEFT_SHOULDER
					_radial_confirm = true
			6:
				Display.toggle_lit()  # as Ctrl+F2
			7:
				Display.toggle_names()  # as Shift+N
		return
	var v: Strategy.VehicleSlot = strategy.slots[k]
	if v.design >= 0 and v.deployed:
		_switch_slot(k)
	else:
		Game.hangar_slot = k
		_to_screens(Game.SCREEN_HANGAR)


func _pad_release(b: int) -> void:
	if _radial_open() and b == _radial_button_held:
		radial.close()


## A: the lift, else a teleport pod overhead, else a fuel pod (refuels while
## A is held, in _burn).
func _pad_context() -> void:
	if _lift_key():
		return
	var sim = plane if plane != null else vehicle
	if strategy == null or cockpit == null or _teleport != null:
		return
	var under = strategy.pod_over(sim.x, sim.z)
	if under == null:
		return
	# To the highlighted pod, or the next one there is that is not overhead.
	var k: int = cockpit.pod
	if k < 0 or strategy.pods[k] == under or strategy.pods[k].state < 0:
		for i in 5:
			k = (maxi(k, -1) + 1) % 5
			if strategy.pods[k].state >= 0 and strategy.pods[k] != under:
				break
	if strategy.pods[k].state < 0 or strategy.pods[k] == under:
		return
	cockpit.pod = k
	_teleport_key(false)


## D-pad up / down: the previous / next payload entry with something in it;
## a weapon is armed at once (the kit waits for R2).
func _pad_payload(step: int) -> void:
	var c := cockpit
	if c == null:
		return
	c.display = Cockpit.SHOW_PAYLOAD
	var es := _entries()
	if es.is_empty():
		return
	var k := c.highlight
	if k < 0:
		k = -1 if step > 0 else 0
	var found := -1
	for i in es.size():
		k = (k + step + es.size()) % es.size()
		if es[k][1] > 0 and not _entry_destroyed(es[k]):
			found = k
			break
	if found < 0:
		return
	c.highlight = found
	var e: Array = es[found]
	if _kit(e[0]) == 0 and not _entry_armed(found, e):
		combat.player.sel = e[2]
		c.icon = Cockpit.ICON_RESET


## D-pad left / right: the views in turn (the target view only with a target),
## through their keys.
func _pad_view(step: int) -> void:
	var i: int = PAD_VIEWS.find(views.kind)
	if i < 0:
		i = 0 if step > 0 else 1
		i -= step
	for n in PAD_VIEWS.size():
		i = (i + step + PAD_VIEWS.size()) % PAD_VIEWS.size()
		if PAD_VIEWS[i] == Views.TARGET and (cockpit == null or cockpit.target == null):
			continue
		break
	var e := InputEventKey.new()
	e.keycode = PAD_VIEW_KEYS[i]
	e.pressed = true
	_cockpit_key(e)


## Right stick back at no power on the ground: the brake, held only as long as the stick.
func _pad_brake_frame(on: bool) -> void:
	if on and not _pad_braking:
		plane.brake = true
	elif not on and _pad_braking:
		plane.brake = false
	_pad_braking = on


## + and - (main keyboard or keypad): throttle up / down.
func _throttle_keys() -> int:
	return (_key(KEY_EQUAL) | _key(KEY_PLUS) | _key(KEY_KP_ADD)) \
		- (_key(KEY_MINUS) | _key(KEY_KP_SUBTRACT))


func _fly(delta: float) -> void:
	# Port: A / D are the rudder and < > bank (the Amiga had them the other way
	# round), so the mouse and WASD can turn and use the rudder together; the
	# arrow keys still bank.
	var sx := (_key(KEY_PERIOD) | _key(KEY_RIGHT)) - (_key(KEY_COMMA) | _key(KEY_LEFT))
	var sy := (_key(KEY_S) | _key(KEY_DOWN)) - (_key(KEY_W) | _key(KEY_UP))  # back = nose up
	var rudder := clampi(_key(KEY_D) * 127 - _key(KEY_A) * 127 + _pad(JOY_AXIS_RIGHT_X), -127, 127)
	var power := clampi(_throttle_keys() * 127 - _pad(JOY_AXIS_RIGHT_Y), -127, 127)
	# Port: the pad. Left stick: bank and pitch (forward = nose down, as a
	# stick); right stick: rudder, and the throttle (back at no power on the
	# ground: the wheel brake, while held).
	var pad_x := _pad(JOY_AXIS_LEFT_X)
	var pad_y := _pad(JOY_AXIS_LEFT_Y)
	_pad_brake_frame(_pad(JOY_AXIS_RIGHT_Y) > 64 and plane.on_ground and plane.throttle == 0)
	var frames := clock.advance(delta)
	var ms := _mouse_stick(frames)
	for i in frames:
		_remember_plane()
		if wreck != null:
			if _wreck_frame():
				return
			continue
		var was := plane.target
		if was != 0 and slot >= 0:
			strategy.slot_target(slot)
		shake_mask = strategy.surface_pass(plane) if strategy != null else 0
		if _riding():
			shake_mask = 0
		elif _teleport == null:
			# Port: the mouse (right button held) adds to the stick: up pushes the
			# nose down, as a stick does (MOUSE_INVERT_Y false for the other way).
			var my := -ms.y if MOUSE_INVERT_Y else ms.y
			var st := combat.steer(combat.player, clampi(sx * 127 + ms.x + pad_x, -127, 127),
				clampi(sy * 127 - my + pad_y, -127, 127))  # 0xFD36: a hit steering pulls
			plane.throttle_max = combat.player.throttle_max
			plane.tick(st.x, st.y, rudder, power)
		if was > 0 and plane.target < 0:
			_target_reached()
		if not _riding():
			_burn()
		if plane.crashed == "" and not _riding() and _dump_or_hit(plane.x, plane.z, -plane.y, plane.radius):
			plane.crashed = "after collision"  # 0x17806
		var hit_down := _combat_frame()  # the world pass too, every frame
		if plane.crashed == "" and hit_down:
			plane.crashed = "destroyed"
		if plane.crashed == "" and combat.player.trapped:
			plane.crashed = "booby trap"
		if plane.crashed == "" and combat.player.collided != "":
			plane.crashed = combat.player.collided  # 0x173CE
		if plane.crashed != "":
			last_crash = plane.crashed
			crashes += 1
			if plane.crashed == "destroyed":
				_lost("destroyed")
				plane.crashed = ""
			elif plane.crashed in ["booby trap", "after collision", "mid-air", "ground collision"]:
				_wreck_start(plane.crashed)
			else:
				_wreck_start(_crash_kind(plane.crashed))
		if leaving:
			return
	if wreck != null:
		_draw_wreck(clock.blend())
		return
	var t := clock.blend()
	var pos := prev_plane_pos.lerp(_plane_pos(), t)
	var basis := Basis(Quaternion(prev_plane_basis.orthonormalized()).slerp(
		Quaternion(plane.godot_basis().orthonormalized()), t))
	vehicle_node.transform = Transform3D(basis.scaled(Vector3.ONE * WorldMap.GODOT_SCALE), pos)
	_camera(pos, basis)
	_update_panel(plane.throttle)
	var kmh := GameClock.kmh(plane.forward_speed)
	label.text = "%s  power %d/%d  %d km/h  height %d m  climb %d  attack %d  %s%s" % [
		Aircraft.NAMES[plane.design], plane.speed, Aircraft.MAX_THROTTLE, int(kmh),
		int(GameClock.metres(-plane.y - plane.half_height)), -plane.velocity().y, plane.attack,
		("on ground" if plane.on_ground else "flying") + _autopilot_text(),
		("  crashes %d (%s)" % [crashes, last_crash]) if crashes > 0 else ""]
	label.text += "\n" + _combat_text()
	_draw_combat()
	_draw_slots(t)
	_draw_puffs()
	_external_hud_frame()
	_marks_frame()


## Which crash an aircraft's landing checks found (0x157A6.., 0x15886..,
## 0x16874..): on the ground too fast collapses the undercarriage, a hard
## touchdown is a heavy landing (both skid on the belly); a bad attitude is a
## crash landing, and the helicopters' checks all crash-land. The port's own
## Hitting scenery is "DESTROYED AFTER COLLISION" (0x17806, handled before).
func _crash_kind(why: String) -> String:
	return Wreck.kind_for(why, plane is Rotorcraft)


## 0x19D2E: destroyed (or self-destructed); on a lift (+$8D) it becomes
## state 0x3F instead, "DESTROYED IN LIFT" (0xCEEF) and no wreck: the lift
## takes it down and it is recycled (Strategy._recycle_rider).
func _lost(kind: String) -> void:
	if slot >= 0 and _riding():
		var v: Strategy.VehicleSlot = strategy.slots[slot]
		if not v.dead_in_lift:
			Net.lost(kind, true)
			v.dead_in_lift = true
			combat.player.destroyed = true
			strategy.log_event(Wreck.MESSAGES["lift"], slot)
		return
	_wreck_start(kind)


## The vehicle becomes a wreck (0x19D2E and the landing checks): the message,
## then the wreck's state routines take over (Wreck); the vehicle is lost when
## they are done.
func _wreck_start(kind: String) -> void:
	var w := Wreck.new(combat)
	var p := combat.player
	if plane != null:
		combat.sync_air(plane)
		w.x = plane.x
		w.y = plane.y
		w.z = plane.z
		w.vel = plane.velocity()
		w.size = plane.half_height
		w.speed = plane.forward_speed
	else:
		combat.sync_ground(vehicle)
		w.x = vehicle.x
		w.y = -vehicle.altitude
		w.z = vehicle.z
		w.vel = Vector3i(vehicle.vel_x, 0, vehicle.vel_z)
		w.size = vehicle.altitude
		w.speed = vehicle.step
	w.heading = p.heading
	w.pitch = p.pitch
	w.roll = p.roll
	var design: int = plane.design if plane != null else vehicle.design
	w.radius = plane.radius if plane != null else vehicle.radius
	w.start(kind, Strategy.state_of(design))
	wreck = w
	Net.view_wreck = w
	Net.lost(kind)
	_wreck_gone = 0
	p.destroyed = true  # the computer stops shooting at it
	if plane != null:
		plane.target = 0
	else:
		vehicle.target = 0
	var text := ""
	var a: int = Wreck.MESSAGES[kind]
	a += 6  # past the time and name codes: " (n) TEXT"
	while exe.u8(a) != 0x0C and exe.u8(a) != 0:
		text += char(exe.u8(a))
		a += 1
	text = text.strip_edges()
	text = text.substr(text.find(")") + 1).strip_edges()
	if slot >= 0:
		if kind != "booby trap":  # Combat._booby_trap logged it
			strategy.log_event(Wreck.MESSAGES[kind], slot)
		text = "%s (%d) %s" % [strategy.items[design].name, slot + 1, text]
	_msg(1, text)


## One game frame of the wreck. True when the scene has been left.
func _wreck_frame() -> bool:
	var w := wreck
	w.tick()
	if w.moving() and map.collides(w.x, w.z, -w.y, w.radius):
		w.burst()  # 0x1758C -> 0x177CC: a wreck that hits scenery explodes
	# Port, two players: the guest's copy of the shots and the smoke is the host's.
	for i in w.explosions if not Net.guest() else 0:  # 0x151F4: a computer shot record becomes an explosion
		var s := combat._free(Combat.PLAYER_POOL, 10, false)
		if s != null:
			s.x = w.x
			s.y = w.y
			s.z = w.z
			s.right = Vector3.RIGHT
			s.down = Vector3.DOWN
			s.fwd = Vector3.BACK
			_wreck_boom = not _wreck_boom  # 0x184E6: rocket and laser explosions in turn
			combat._explode(s, Combat.S_BOOM_ROCKET if _wreck_boom else Combat.S_BOOM_LASER)
	if w.puff.size() > 0 and not Net.guest():  # 0x1F1AC: a new puff every frame, the oldest record reused
		combat.add_puff(w.x, w.y, w.z, w.puff[0], w.puff[1])
	var p := combat.player
	p.x = w.x
	p.y = w.y
	p.z = w.z
	if plane != null:  # the vehicle record is the wreck: the radar and panel follow it
		plane.x = w.x
		plane.y = w.y
		plane.z = w.z
	else:
		vehicle.x = w.x
		vehicle.z = w.z
	_world_frame(false, false)
	if leaving:
		return true
	if w.state == Wreck.GONE:
		_wreck_gone += 1
		if _wreck_gone >= WRECK_HOLD:
			_wreck_end()
			return true
	return false


func _draw_puffs() -> void:
	if Display.lit:  # port: real smoke (Effects) in their place; the trails are the shots' own (_draw_combat)
		for n in puff_nodes:
			n.visible = false
		if fx != null:
			for p in combat.new_smoke:
				fx.smoke(Vector3(p[0].x, -p[0].y, -p[0].z) * WorldMap.GODOT_SCALE, clampf(p[1] * WorldMap.GODOT_SCALE, 1.0, 2.4), p[1] >= 250)
		combat.new_smoke.clear()
		return
	combat.new_smoke.clear()
	var colours := _world_pal()
	var face := camera.global_transform.basis
	for k in puffs.size():
		var pf := puffs[k]
		var n := puff_nodes[k]
		n.visible = pf.table != 0
		if not n.visible:
			continue
		var word := pf.word
		var key := [word, _pal_key]
		if not _puff_mats.has(key):
			_puff_mats[key] = Shapes.disc(word, colours)
		n.mesh = _puff_mats[key]
		n.transform = Transform3D(face.scaled(Vector3.ONE * pf.size * WorldMap.GODOT_SCALE),
			Vector3(pf.at.x, -pf.at.y, -pf.at.z) * WorldMap.GODOT_SCALE)


func _draw_wreck(t: float) -> void:
	var w := wreck
	var a := w.axes()
	var basis := Combat.godot_basis(a[0], a[1], a[2])
	var pos := Vector3(w.x, -w.y, -w.z) * WorldMap.GODOT_SCALE
	vehicle_node.transform = Transform3D(basis.scaled(Vector3.ONE * WorldMap.GODOT_SCALE), pos)
	_camera(pos, basis)
	_update_panel(0)
	if w.state == Wreck.GONE:
		vehicle_node.visible = false
	elif w.state == Wreck.BLAST and Display.lit:
		vehicle_node.visible = false
	elif w.state == Wreck.BLAST:  # the record is drawn as the explosion shape
		vehicle_node.mesh = _combat_mesh(w.blast)
		_skin_vehicle(vehicle_node, false)
	_draw_combat()
	_wreck_fire(w, pos, w.state == Wreck.BLAST, w.state == Wreck.GONE)
	_draw_slots(t)
	_draw_puffs()


## The wreck is gone: the slot's vehicle is lost and the operations screen
## opens; a test vehicle starts again where it was.
func _wreck_end() -> void:
	var w := wreck
	wreck = null
	Net.view_wreck = null
	Net.my_slot = -1
	if slot >= 0:
		_slot_lost(false)
		Game.last_slot = -1
		Game.screen = Game.SCREEN_OPS
		if is_inside_tree():
			get_tree().change_scene_to_file("res://strategy.tscn")
		return
	var design: int = plane.design if plane != null else vehicle.design
	if plane != null:
		_new_plane(design, w.x, w.z, w.heading & 0x7FF)
	else:
		_new_vehicle(design, w.x, w.z, w.heading & 0x7FF)


# Port: the fire button is read every display frame, so that a quick press
# between two game frames still fires, and one let go and pressed again counts
# as a new press (Combat._fire_input).
var _fire_down := false
var _fire_pressed := false


func _sample_fire(down: bool) -> void:
	if down and not _fire_down:
		_fire_pressed = true
	_fire_down = down
	if not driving or wreck != null:
		_fire_pressed = false  # not kept for the next vehicle


## For the next game frame: [held, or pressed since the last one; pressed].
func _fire_input() -> Array:
	var out := [_fire_down or _fire_pressed, _fire_pressed]
	_fire_pressed = false
	return out


## One game frame of weapons and damage, after the player's vehicle has moved.
## Returns true when the player's vehicle has been destroyed.
func _combat_frame() -> bool:
	if plane != null:
		combat.sync_air(plane)
	else:
		combat.sync_ground(vehicle)
	var p := combat.player
	if Input.is_key_pressed(KEY_TAB):
		_move_gun(-8)  # 0x20F36..0x20F5E
	if Input.is_key_pressed(KEY_CAPSLOCK):  # Ctrl in the game
		_move_gun(8)
	if plane == null:  # port: the pad's right stick moves the gun (up raises it)
		_move_gun(_pad(JOY_AXIS_RIGHT_Y) * 8 / 127)
	var f := _fire_input()
	_world_frame(f[0], decoy_pressed, f[1])
	decoy_pressed = false
	return p.destroyed


func _combat_text() -> String:
	var p := combat.player
	var ammo := ""
	if p.sel >= 0 and p.sel < p.slots.size():
		ammo = "" if p.slots[p.sel][1] == Combat.W.LASER else " x%d" % p.slots[p.sel][2]
	var warn := ""
	if p.missile_warning:
		warn = "  MISSILE"
	elif p.targeted:
		warn = "  TARGETED"
	var enemies := 0
	for u in combat.units:
		if u.active and u.state != Combat.S_WRECK:
			enemies += 1
	if enemies > 0:
		warn += "  enemies %d" % enemies
	return "%s%s  shields %d%%  damage %d%%  shield power %d  decoys %d  gun %d%s%s  %s" % [
		combat.weapon_name(p.sel), ammo, p.shields * 100 / Combat.SHIELD_MAX,
		p.hull * 100 / Combat.HULL_LIMIT, p.power, p.decoys, -p.gun,
		"  LOCK" if p.lock != null else "", warn,
		combat.events[-1] if combat.events.size() > 0 else ""]


func _combat_mesh(type_offset: int) -> Mesh:
	var id := map.shape_for_type(type_offset)
	if id < 0 or id >= shapes.size():
		return null
	if not combat_meshes.has(id):
		combat_meshes[id] = Shapes.build_mesh(shapes[id], _world_pal())
	return combat_meshes[id]


func _place(n: MeshInstance3D, type_offset: int, x: int, y: int, z: int, b: Basis, skin := false) -> void:
	var was := n.mesh
	n.mesh = _combat_mesh(type_offset)
	if skin and n.mesh != was:
		_skin_vehicle(n)
	n.visible = n.mesh != null
	n.transform = Transform3D(b.scaled(Vector3.ONE * WorldMap.GODOT_SCALE),
		Vector3(x, -y, -z) * WorldMap.GODOT_SCALE)


func _draw_combat() -> void:
	for i in combat.units.size():
		var u := combat.units[i]
		if not u.active:
			unit_nodes[i].visible = false
			if fx != null:
				fx.trail_end(u)
			_wreck_seen.erase(u)
			continue
		_place(unit_nodes[i], u.shape_off, u.x, u.y, u.z, Combat.godot_basis(u.right, u.down, u.fwd), true)
		var at := _unit_at(i)
		unit_nodes[i].transform = Transform3D(at.basis.scaled(Vector3.ONE * WorldMap.GODOT_SCALE), at.origin)
	if Display.lit:
		_effects_frame()
		_shot_lights()
		return
	for i in combat.shots.size():
		var s := combat.shots[i]
		if s.state < 0:
			shot_nodes[i].visible = false
			continue
		_place(shot_nodes[i], s.shape_off, s.x, s.y, s.z, Combat.godot_basis(s.right, s.down, s.fwd))
		if not Combat.BOOMS.has(s.state):
			shot_nodes[i].position = _shot_at(i)
	_shot_lights()


# --- Port: between the game frames --------------------------------------------
#
# The game moves everything ten times a second. What moves is drawn between
# where it was a game frame ago and where it is, as the driven vehicle and the
# camera are, so it glides, and stays put against the view as both move.

const JUMP := 150.0  # Godot units in one game frame: not flown, put there (a record used again, a teleport)


func _between(was, now: Transform3D) -> Transform3D:
	if was == null or was.origin.distance_to(now.origin) > JUMP:
		return now
	var t := clock.blend()
	return Transform3D(Basis(was.basis.get_rotation_quaternion().slerp(now.basis.get_rotation_quaternion(), t)), was.origin.lerp(now.origin, t))


static func _unit_place(u: Combat.Body) -> Transform3D:
	return Transform3D(Combat.godot_basis(u.right, u.down, u.fwd).orthonormalized(), Vector3(u.x, -u.y, -u.z) * WorldMap.GODOT_SCALE)


static func _sim_place(sim) -> Transform3D:
	if sim is GroundVehicle:
		return Transform3D(Basis(Vector3.UP, sim.heading_radians()), Vector3(sim.x, sim.altitude, -sim.z) * WorldMap.GODOT_SCALE)
	return Transform3D(sim.godot_basis().orthonormalized(), Vector3(sim.x, -sim.y, -sim.z) * WorldMap.GODOT_SCALE)


## Unit i, and the vehicle of slot k that nobody drives, as drawn now.
func _unit_at(i: int) -> Transform3D:
	return _between(_unit_prev[i], _unit_place(combat.units[i]))


func _slot_at(k: int) -> Transform3D:
	return _between(slot_prev[k], _sim_place(strategy.slots[k].sim))


## Where `t` (what _godot_pos takes) is drawn now.
func _drawn_pos(t) -> Vector3:
	if t is Combat.Body:
		var i := combat.units.find(t)
		if i >= 0:
			return _unit_at(i).origin
	if t is Combat.Body or t is Aircraft or t is GroundVehicle:
		for k in strategy.slots.size():
			var v: Strategy.VehicleSlot = strategy.slots[k]
			if v.sim != null and v.wreck == null and v.deployed and not (k == slot and driving) \
					and (is_same(t, v.sim) or is_same(t, combat.players[k])):
				return _slot_at(k).origin
	return _godot_pos(t)


# --- Port (Display.lit): shots, explosions and smoke (Effects) ----------------
#
# The game moves and ends the shots as ever, once a game frame. Here they are
# drawn between where they were and where they are, as the driven vehicle is,
# trailing smoke; a shot that has just exploded is still drawn to the end of
# its way, and the fire starts as it gets there.

## Shot i's place as drawn now (Godot space).
func _shot_at(i: int) -> Vector3:
	var s := combat.shots[i]
	var at := Vector3(s.x, -s.y, -s.z) * WorldMap.GODOT_SCALE
	var was = _shot_prev[i]
	if was == null or was.distance_to(at) > JUMP:
		return at
	return was.lerp(at, clock.blend())


func _effects_frame() -> void:
	if fx == null:
		fx = Effects.new()
		add_child(fx)
	fx.step((clock.frame + clock.blend() * clock.passes) * GameClock.PERIOD, GRADE_EXPOSURE / maxf(env.tonemap_exposure, 0.01))
	var left := (1.0 - clock.blend()) * GameClock.PERIOD
	for i in combat.shots.size():
		var s := combat.shots[i]
		var n := shot_nodes[i]
		var seen: Array = _shot_seen[i]
		if s.state < 0:
			n.visible = false
			if seen[0] >= 0:
				fx.trail_end(s)
				_shot_seen[i] = [-1, 0, null]
			continue
		var at := _shot_at(i)
		var flying: bool = seen[0] >= 0 and not Combat.BOOMS.has(seen[0])  # when last drawn
		if Combat.BOOMS.has(s.state):
			if seen[0] != s.state or s.shape_off < seen[1]:
				var place := Vector3(s.x, -s.y, -s.z) * WorldMap.GODOT_SCALE
				var bolt: bool = seen[0] == Combat.S_BOLT
				var size := Effects.LARGE
				if s.state != Combat.S_BOOM_BOMB:
					# A direct hit takes the rocket's and the laser's explosion in
					# turn (0x184E6): here what hit decides.
					size = Effects.SMALL if bolt or (not flying and s.state == Combat.S_BOOM_LASER) else Effects.MIDDLE
				fx.boom(place, size, left if _shot_prev[i] != null else 0.0, _bolt_light(i) if bolt else Color(1.0, 0.62, 0.22))
			n.visible = _shot_prev[i] != null and seen[2] != null
			n.position = at
			if n.visible and flying and seen[0] != Combat.S_BOLT:
				_shot_trail(s, seen[0], at)
			if _shot_prev[i] == null:
				fx.trail_end(s)
			_shot_seen[i] = [s.state, s.shape_off, seen[2]]
			continue
		n.mesh = ModernModels.weapon("bolt_theirs") if s.state == Combat.S_BOLT and i >= Combat.PLAYER_POOL else _combat_mesh(s.shape_off)
		n.material_override = null
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if s.state == Combat.S_BOLT else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		n.visible = n.mesh != null
		var b := Combat.godot_basis(s.right, s.down, s.fwd)
		n.transform = Transform3D(b.scaled(Vector3.ONE * WorldMap.GODOT_SCALE), at)
		if not flying and s.state in [Combat.S_BOLT, Combat.S_ROCKET, Combat.S_MINI_ROCKET, Combat.S_MISSILE, Combat.S_SHELL]:
			var ahead := -b.orthonormalized().z
			fx.muzzle(at, ahead, _bolt_light(i) if s.state == Combat.S_BOLT else Color(1.0, 0.75, 0.4), s.state != Combat.S_BOLT)
		_shot_trail(s, s.state, at)
		_shot_seen[i] = [s.state, s.shape_off, n.mesh]
	for u in combat.units:
		if not u.active:
			continue
		var at := _drawn_pos(u)
		if u.state == Combat.S_WRECK:
			if not _wreck_seen.has(u):
				_wreck_seen[u] = true
				fx.boom(at, Effects.MIDDLE)
			fx.trail(u, at, Effects.BURNING)
		elif u.state == 24 or u.state == 25:  # cruise missiles
			fx.trail(u, at, Effects.ROCKET)


func _shot_trail(s: Combat.Shot, state: int, at: Vector3) -> void:
	if state in [Combat.S_ROCKET, Combat.S_MINI_ROCKET, Combat.S_MISSILE, Combat.S_SPENT]:
		fx.trail(s, at, Effects.ROCKET)
	elif state == Combat.S_DECOY:
		fx.trail(s, at, Effects.FLARE)


## Our bolts are cyan and the computer's red, as the vehicles' lights are.
func _bolt_light(i: int) -> Color:
	return Color(0.25, 0.75, 1.0) if i < Combat.PLAYER_POOL else Color(1.0, 0.22, 0.12)


## A wreck of ours: an explosion as it is hit, one more where it bursts.
func _wreck_fire(w: Wreck, at: Vector3, blast: bool, gone: bool) -> void:
	if not Display.lit or fx == null or gone:
		return
	if not _wreck_seen.has(w):
		_wreck_seen[w] = false
		if not blast:
			fx.boom(at, Effects.MIDDLE)
	if blast and not _wreck_seen[w]:
		_wreck_seen[w] = true
		fx.boom(at, Effects.LARGE)


# --- Port (Display.lit): light from explosions and shots ---------------------
#
# A pool of point lights goes to the nearest of: explosions (orange, fading as
# their shape animation runs, reach by their blast), the flash of a shot just
# fired (its first frames), rockets' and missiles' motors, and bolts.
const SHOT_LIGHTS := 8
var _lights: Array[OmniLight3D] = []
var _shot_age := {}  # shot record -> display frames since it appeared


func _shot_lights() -> void:
	if _lights.is_empty():
		for i in SHOT_LIGHTS:
			var l := OmniLight3D.new()
			l.shadow_enabled = false
			l.visible = false
			add_child(l)
			_lights.append(l)
	if not Display.lit:
		for l in _lights:
			l.visible = false
		_shot_age.clear()
		return
	var cam := window_cam if window_rect.visible else camera
	var want := []  # [distance, position, colour, energy, range]
	for i in combat.shots.size():
		var s := combat.shots[i]
		if s.state < 0:
			_shot_age.erase(s)
			continue
		var age: int = _shot_age.get(s, -1) + 1
		_shot_age[s] = age
		var at := _shot_at(i)
		var d := at.distance_to(cam.global_position)
		if Combat.BOOMS.has(s.state):
			var b: Array = Combat.BOOMS[s.state]
			var left := 1.0 - clampf(float(s.shape_off - b[0]) / float(b[1] - b[0]), 0.0, 1.0)
			want.append([d, at + Vector3.UP * 1.0, Color(1.0, 0.55, 0.22), 3.5 * left * left + 0.5 * left,
				float(b[2]) * WorldMap.GODOT_SCALE * 0.9 + 4.0])
		elif age < 4 and s.state != Combat.S_DECOY and s.state != Combat.S_TANK:
			want.append([d, at, Color(1.0, 0.85, 0.5), 5.0 * (1.0 - age / 4.0), 10.0])  # the muzzle flash
		elif s.state in [Combat.S_ROCKET, Combat.S_MINI_ROCKET, Combat.S_MISSILE]:
			want.append([d, at, Color(1.0, 0.7, 0.35), 1.6, 5.0])
		elif s.state == Combat.S_BOLT:
			want.append([d, at, _bolt_light(i), 1.6, 7.0])
		elif s.state == Combat.S_DECOY:
			want.append([d, at, Color(1.0, 0.8, 0.5), 2.0, 12.0])
	want.sort_custom(func(a, b): return a[0] < b[0])
	# The night's wider exposure (_sun_frame) would make them blinding.
	var k: float = GRADE_EXPOSURE / maxf(env.tonemap_exposure, 0.01)
	for i in SHOT_LIGHTS:
		var l := _lights[i]
		l.visible = i < want.size()
		if l.visible:
			var w: Array = want[i]
			l.position = w[1]
			l.light_color = w[2]
			l.light_energy = w[3] * k
			l.omni_range = w[4]


func _autopilot_text() -> String:
	var v = plane if plane != null else vehicle
	var s := "" if v.engine else "  ENGINE OFF"
	if cockpit != null and cockpit.target != null:
		var t = cockpit.target
		var d := maxi(absi(t.x - v.x), absi(t.z - v.z))
		var what := "structure" if t is WorldMap.Structure else ("vehicle" if t is Combat.Body else "our vehicle")
		s += "  target: %s %d m" % [what, int(GameClock.metres(d))]
	if v.target == 0:
		return s
	var d := maxi(absi(v.target_x - v.x), absi(v.target_z - v.z))
	return s + "  autopilot: %s, %s %d m" % [Strategy.waypoint_name(v.target),
		"circling, off by" if v.target < 0 else "in", int(GameClock.metres(d))]


## The route the T key steps through: the slot's (0x10FDEE), or for the test
## vehicles just the point where driving started.
func _route_points() -> Array:
	if slot >= 0:
		var out := []
		for p in strategy.slots[slot].route:
			out.append(Strategy.route_world(p))
		return out
	return [home]


## Alt+A (0x20A6C): the next route point. Port: the first is the first one
## placed (the game: target 1, point 0, the base), a reached one goes on to the
## next (the game: back to the start), and the base comes after the last. A on
## its own (Shift+A here) switches it off (0x20A14: +$1F = 0).
func _next_target(off: bool) -> void:
	var v = plane if plane != null else vehicle
	if off:
		v.target = 0
		_msg(0, "AUTO PILOT DISENGAGED")
		if slot >= 0:
			strategy.slot_keep(slot)
		return
	var pts := _route_points()
	var at := absi(v.target)
	var n: int = at + 1 if at >= 1 and at <= 5 else 2
	if n > pts.size():
		n = 1
	var w: Vector2i = pts[n - 1]
	if plane != null:
		plane.set_target(w.x, w.y, n)
	else:
		vehicle.set_target(n, w.x, w.y)
	_msg(0, "AUTO PILOT: HOME BASE" if n == 1 else "AUTO PILOT: WAYPOINT %d" % (n - 1))
	if slot >= 0:
		strategy.slot_keep(slot)


## 0x31E4: "(n) TARGET REACHED" in the log (0xD068) and on screen.
func _target_reached() -> void:
	if slot >= 0:
		var v = plane if plane != null else vehicle
		strategy.target_reached(slot, absi(v.target))


## One game frame for the deployed vehicles we are not driving (and the one we
## are, copied back so the map and saves see it).
## One game frame of the world (Game.world_pass): a game frame here is 5
## vertical blanks of the clock. The driven vehicle has moved already.
func _world_frame(fire: bool, decoy: bool, press := false) -> void:
	strategy.vblank(5)
	for k in Strategy.SLOTS:
		var v: Strategy.VehicleSlot = strategy.slots[k]
		slot_prev[k] = _sim_place(v.sim) if v.sim != null else null
		_slot_gun_was[k] = combat.players[k].gun
	for i in combat.units.size():
		_unit_prev[i] = _unit_place(combat.units[i]) if combat.units[i].active else null
	if slot >= 0 and driving:
		strategy.slot_keep(slot)
	for i in combat.shots.size():
		var s := combat.shots[i]
		_shot_prev[i] = Vector3(s.x, -s.y, -s.z) * WorldMap.GODOT_SCALE if s.state >= 0 and not Combat.BOOMS.has(s.state) else null
	Game.world_pass(slot if driving else -1, fire, decoy, press)
	if Game.ended():  # 0xBD66: straight out of the game
		leaving = true
		if is_inside_tree():
			get_tree().change_scene_to_file("res://game_over.tscn")
		return
	if slot >= 0 and slot in strategy.retrieved:
		strategy.retrieved.clear()
		slot = -1  # 0x1D2CA: retrieved into the base; the game goes to the screens
		leaving = true
		_to_screens(Game.SCREEN_OPS)
		return
	strategy.retrieved.clear()
	if views != null and views.kind == Views.LIFT and not _riding():
		views.select(Views.COCKPIT)  # 0x1D2A4: at the top the lift view ends
	_daylight()
	if driving and cockpit != null:
		_cockpit_frame()


# --- Targeting display (port only) --------------------------------------------
#
# Not the game's: a modern flight sim's targeting over its own target and lock.
# In the cockpit view, enemy vehicles in the radar's list (Cockpit.targets: the
# things in its box, as T steps through) that are in front and inside the
# window get a white box. The one within the armed weapon's reach
# (Combat.weapon_reach) and nearest the window's centre becomes the game's
# target (+$94, as T would set it) and its box is green. With a missile armed
# a diamond is drawn where the game's lock icon is (it slides onto the target
# 4 pixels a frame and sets the lock on arrival, 0x1CD3C); it and the box turn
# red once the lock is set and a missile is ready (rounds, reload done). A
# missile fired keeps that target picked (sticky), as does a T / Shift+T pick,
# until it leaves the window or dies; then the picking starts again. A missile
# fired homes on its target wherever it goes (0x1A7DA). The game's own box and
# icon sprites are left out while this is on.
const TARGETING := true
const TARGET_RADIUS := 1500.0  # game units: a vehicle's box size at distance
var _sticky = null
var _auto_pick = null


func _target_on_screen(t) -> Array:
	var at := _godot_pos(t)
	var l := _eye().affine_inverse() * at
	if -l.z <= WorldMap.GODOT_SCALE * 8:
		return []
	var p := _project(at)
	if p.x < 0 or p.x >= 320 or p.y < 0 or p.y >= Cockpit.WINDOW_H:
		return []
	return [p, -l.z / WorldMap.GODOT_SCALE]


func _auto_target() -> void:
	var c := cockpit
	c.modern_targeting = TARGETING and (views.kind == Views.COCKPIT or _external_hud_on())
	c.target_boxes = []
	c.lock_diamond = []
	c.lead_mark = []
	_marked = []
	if not c.modern_targeting:
		return
	if combat.fired_at != null:
		_sticky = combat.fired_at
		combat.fired_at = null
	# A T / Shift+T pick (anything but what was picked here) stays picked too.
	if c.target != null and c.target != _auto_pick and c.target != _sticky:
		_sticky = c.target
	if _sticky != null and (not _target_alive(_sticky) or _target_on_screen(_sticky).is_empty()):
		_sticky = null
	var p := combat.player
	var reach := combat.weapon_reach()
	var found: Array = []
	for t in c.targets:
		if not (t is Combat.Body) or not combat.units.has(t) or not _target_alive(t):
			continue
		var on := _target_on_screen(t)
		if not on.is_empty():
			found.append([t, on[0], on[1]])
	_pad_in_range = found.filter(func(f): return f[2] <= reach).map(func(f): return [f[0], f[2]])
	_pad_in_range.sort_custom(func(x, y): return x[1] < y[1])
	var pick = _sticky
	if pick == null and reach > 0:
		var best := INF
		for f in found:
			if f[2] > reach:
				continue
			var d := Vector2(f[1] - Vector2i(159, Cockpit.CENTRE_Y)).length()
			if d < best:
				best = d
				pick = f[0]
	if pick != null or c.target == _auto_pick:
		c.target = pick
	_auto_pick = pick
	var missile: bool = p.sel >= 0 and p.sel < p.slots.size() and p.slots[p.sel][1] == Combat.W.MISSILE
	var ready: bool = missile and p.slots[p.sel][2] > 0 and p.reload <= 0 and c.locked and pick != null
	for f in found:
		var half := clampi(int(TARGET_RADIUS * Cockpit.VIEW_FOCAL / maxf(f[2], 1.0)), 4, 24)
		var colour := Cockpit.BOX_WHITE
		if f[0] == pick:
			colour = Cockpit.BOX_RED if ready else Cockpit.BOX_GREEN
		c.target_boxes.append([f[1], half, colour])
		_marked.append([f[0], colour])
	# A sticky target outside the radar's list (a structure picked with
	# Shift+T) still gets its box.
	if pick != null and not found.any(func(f): return f[0] == pick):
		var on := _target_on_screen(pick)
		if not on.is_empty():
			c.target_boxes.append([on[0], clampi(int(TARGET_RADIUS * Cockpit.VIEW_FOCAL / maxf(on[1], 1.0)), 4, 24),
				Cockpit.BOX_RED if ready else Cockpit.BOX_GREEN])
			_marked.append([pick, Cockpit.BOX_RED if ready else Cockpit.BOX_GREEN])
	c.lead_mark = _cockpit_lead()
	if missile and pick != null:
		c.lock_diamond = [c.icon + Vector2i(7, 7), Cockpit.BOX_RED if ready else Cockpit.BOX_GREEN]


## Once a game frame in a vehicle: a target that has died is dropped
## (0x12F56), the missiles aim at the target, the lights follow the flags.
func _cockpit_frame() -> void:
	var c := cockpit
	_night_wipe(5)
	var p := combat.player
	if c.target != null and not _target_alive(c.target):
		c.target = null
	_mark_was = [c.target, p.sel, c.lead_mark, c.icon]
	_auto_target()
	_lead_was = _lead_now
	var lead := _lead()
	_lead_now = [c.target, p.sel, lead[0] - _game_place(c.target)] if not lead.is_empty() else []
	combat.player.lock = c.target if (c.target is Combat.Body or c.target is WorldMap.Structure) else null
	var sim = plane if plane != null else vehicle
	_frames += 1
	views.tick(_heading())
	c.tick_messages()
	_kit_frame()
	_sight()
	_lock_was = _lock_now
	_lock_now = [c.target, Vector2(c.icon - _project(_godot_pos(c.target)) + Vector2i(7, 7))] if c.target != null else []
	c.tick_lights(sim.engine, p.cloaked, plane.brake if plane != null else _ground_brake, p.targeted, p.missile_warning,
		slot >= 0 and strategy.slots[slot].beacon, sim.target != 0)


## The payload list (0x50EDA + +$84): one entry a hardpoint, [item, count,
## index in combat.player.slots or -1]. Test vehicles list their weapons.
func _entries() -> Array:
	var p := combat.player
	var out := []
	if slot >= 0:
		var load: Array = strategy.slots[slot].load
		for k in load.size():
			var e: Array = load[k]
			var j := -1
			for i in p.slots.size():
				if p.slots[i][4] == k:
					j = i
			out.append([e[0], p.slots[j][2] if j >= 0 else e[1], j])
	else:
		for i in p.slots.size():
			out.append([p.slots[i][0], p.slots[i][2], i])
	return out


## An entry's kit class (item +$0C): 0 weapons and pods, 1 night sight,
## 2 recycle pod, 3 mini missiles, 4 cloaker.
func _kit(item: int) -> int:
	return exe.s16(Combat.DESIGNS + item * Combat.DESIGN_SIZE + 0x0C)


func _entry_armed(k: int, e: Array) -> bool:
	if e[2] >= 0 and _kit(e[0]) == 0:
		return e[2] == combat.player.sel
	if _entry_destroyed(e):
		return false  # 0x19CF2 / 0x19D18: a destroyed night sight or cloaker is off
	return _armed.get(k, false)


## The entry's hardpoint was destroyed by a hit (Combat._hardpoint_hit).
func _entry_destroyed(e: Array) -> bool:
	var p := combat.player
	return e[2] >= 0 and e[2] < p.slots.size() and p.slots[e[2]].size() > 6 and p.slots[e[2]][6]


## W (0x16EAA): in the payload display the highlight moves to the next entry
## with something in it (none: -1); from the target display it only switches
## to the payload display. The teleport list has no pods to step through yet.
func _payload_next() -> void:
	var c := cockpit
	if c == null:
		return
	if c.display == Cockpit.SHOW_TELEPORTS:  # 0x16F14: the next pod there is
		var k := c.pod
		for i in 5:
			k = (k + 1) % 5
			if strategy.pods[k].state >= 0:
				c.pod = k
				return
		c.pod = -1
		return
	if c.display != Cockpit.SHOW_PAYLOAD:
		c.display = Cockpit.SHOW_PAYLOAD
		return
	var es := _entries()
	var k := c.highlight
	for i in es.size():
		k = (k + 1) % es.size()
		if es[k][1] > 0:
			c.highlight = k
			return
	c.highlight = -1


## Port (the mouse wheel up): _payload_next backwards.
func _payload_prev() -> void:
	var c := cockpit
	if c == null:
		return
	if c.display == Cockpit.SHOW_TELEPORTS:
		var k := c.pod
		for i in 5:
			k = (k + 4) % 5
			if strategy.pods[k].state >= 0:
				c.pod = k
				return
		c.pod = -1
		return
	if c.display != Cockpit.SHOW_PAYLOAD:
		c.display = Cockpit.SHOW_PAYLOAD
		return
	var es := _entries()
	if es.is_empty():
		return
	var k := maxi(c.highlight, 0)
	for i in es.size():
		k = (k - 1 + es.size()) % es.size()
		if es[k][1] > 0:
			c.highlight = k
			return


## S (0x17082): shows the payload and works the highlighted entry: a weapon
## is armed (any other weapon disarmed; the sight's icon goes back to the
## middle, 0x17162), or disarmed if it was; the cloaker turns the cloak on
## or off; the night sight and mini missiles only flip their flag here.
func _payload_select() -> void:
	var c := cockpit
	if c == null:
		return
	if c.display == Cockpit.SHOW_TELEPORTS:
		_teleport_key(Input.is_key_pressed(KEY_SHIFT))
		return
	c.display = Cockpit.SHOW_PAYLOAD
	var es := _entries()
	if c.highlight < 0 or c.highlight >= es.size():
		return
	var e: Array = es[c.highlight]
	if e[1] <= 0 or _entry_destroyed(e):
		return
	var p := combat.player
	match _kit(e[0]):
		0:
			if _entry_armed(c.highlight, e):
				p.sel = -1
			else:
				p.sel = e[2]
				c.icon = Cockpit.ICON_RESET
		2:
			_recycle()
		4:
			p.cloaked = not p.cloaked
			_armed[c.highlight] = p.cloaked
		_:
			_armed[c.highlight] = not _armed.get(c.highlight, false)


## S in the teleport display (0x16F58). With Shift the highlighted pod is
## destroyed. Otherwise we must be under a pod (within 0x280 of it), and no
## vehicle of either side may be within 0xF00 of the highlighted one; then
## "TELEPORT ACTIVATED", the pods count down from 25 and 30 (lit from 20),
## and when ours reaches 10 we are at the other (0x1B340).
func _teleport_key(destroy: bool) -> void:
	var c := cockpit
	if c.pod < 0 or _teleport != null:
		return
	var to: Strategy.Pod = strategy.pods[c.pod]
	if to.state < 0:
		c.pod = -1
		return
	if destroy:
		Net.act("pod_gone", [c.pod])
		return
	var sim = plane if plane != null else vehicle
	var from = strategy.pod_over(sim.x, sim.z)
	if from == null:
		return
	for v in strategy.slots:
		if v.design < 0 or not v.deployed:
			continue
		var at := Vector2i(v.sim.x, v.sim.z) if v.sim != null else Vector2i(v.x, v.z)
		if absi(at.x - to.x) <= 0xF00 and absi(at.y - to.z) <= 0xF00:
			return
	if slot < 0 and absi(sim.x - to.x) <= 0xF00 and absi(sim.z - to.z) <= 0xF00:
		return
	for u in combat.units:
		if u.active and absi(u.x - to.x) <= 0xF00 and absi(u.z - to.z) <= 0xF00:
			return
	Game.message(0, 0x4D0A, 0x1E)  # 0x1702A
	Net.act("teleport", [strategy.pods.find(from), c.pod])
	_teleport = [from, to]


## Once a game frame: the teleport under way, and the mini missiles (0x5FB0:
## while their entry is armed one leaves every 50 frames for the nearest of
## the computer's vehicles within 0x80000; the game also weighs its own
## choice of target and the nearest shot in our map cell).
func _kit_frame() -> void:
	if wreck != null:
		return
	var sim = plane if plane != null else vehicle
	if _teleport != null and _teleport[0].count <= 10:
		sim.x = _teleport[1].x
		sim.z = _teleport[1].z
		if plane != null:
			plane._v = [0, 0, 0]
		else:
			vehicle.speed = 0
			vehicle.throttle = 0
		_teleport = null
		if plane != null:
			_remember_plane()
		else:
			_remember()
	var es := _entries()
	for k in es.size():
		var e: Array = es[k]
		if e[2] < 0 or _kit(e[0]) != 3 or not _armed.get(k, false):
			continue
		var best = null
		var best_d := 0x80000
		for u in combat.units:
			if u.active and u.state != Combat.S_WRECK:
				var d := maxi(absi(u.x - sim.x), absi(u.z - sim.z))
				if d <= best_d:
					best_d = d
					best = u
		if best != null:
			if Net.guest():
				Net.act("mini", [e[2], combat.units.find(best)])
			else:
				combat.launch_mini(combat.player.slots[e[2]], best)
		if combat.player.slots[e[2]][2] <= 0:
			_armed[k] = false
		break


## The recycle pod (0x17200): every other vehicle of ours within 0x3200 of us
## on all three axes is recycled (0x10FFA): what it carries and the vehicle
## itself go back to the stores' recycling, and its slot is free again.
func _recycle() -> void:
	var sim = plane if plane != null else vehicle
	var my_y: int = plane.y if plane != null else -vehicle.altitude
	for k in Strategy.SLOTS:
		var v: Strategy.VehicleSlot = strategy.slots[k]
		if k == slot or v.design < 0 or not v.deployed or v.sim == null or Net.taken(k):
			continue
		var y: int = v.sim.y if v.sim is Aircraft else -v.sim.altitude
		if absi(v.x - sim.x) > 0x3200 or absi(v.z - sim.z) > 0x3200 or absi(y - my_y) > 0x3200:
			continue
		_msg(0, "%s RECYCLED" % strategy.items[v.design].name)
		Net.act("recycle_slot", [k])


## The pilot's eye now (view 0), in Godot space.
func _eye() -> Transform3D:
	var e: Vector3i = cockpit.eye
	var b: Basis
	var pos: Vector3
	if plane != null:
		b = plane.godot_basis().orthonormalized()
		pos = Vector3(plane.x, -plane.y, -plane.z) * WorldMap.GODOT_SCALE
	else:
		b = Basis(Vector3.UP, vehicle.heading_radians())
		pos = Vector3(vehicle.x, vehicle.altitude, -vehicle.z) * WorldMap.GODOT_SCALE
	var look := 0 if _external_hud_on() else views.look  # port: outside, the sights look down the nose
	return Transform3D(b * Basis(Vector3.UP, look * Views.UNIT),
		pos + b * (Vector3(e.x, -e.y, -e.z) * WorldMap.GODOT_SCALE))


static func _godot_pos(t) -> Vector3:
	if t is GroundVehicle:
		return Vector3(t.x, t.altitude, -t.z) * WorldMap.GODOT_SCALE
	return Vector3(t.x, -t.y, -t.z) * WorldMap.GODOT_SCALE


## 0x1CD3C, once a game frame: the target projected into the world window
## (centre (159, 54), focal 54; behind us its depth counts as 1), then the
## box and the icon; with a bomb selected the bomb sight instead (0x1CED2).
## Then the panel's arrows, compass, heading and decoys, and the waypoint.
func _sight() -> void:
	var c := cockpit
	var p := combat.player
	var bombs: bool = p.sel >= 0 and p.sel < p.slots.size() and p.slots[p.sel][1] == Combat.W.BOMB
	c.bomb_point = _bomb_point() if bombs else null
	if c.target == null or bombs:
		c.sight(null)
	else:
		c.sight(_project(_godot_pos(c.target)) - Vector2i(7, 7))
	combat.lock_flag = c.locked
	# The HUD's figures (0x13072): the record's speed, height, gun elevation
	# and the selected weapon with rounds left (0x12C96 tests +$86 and the
	# load entry's count).
	c.hud_speed = p.speed
	c.hud_y = p.y
	c.hud_gun = p.gun
	c.hud_item = -1
	c.hud_sel_item = -1
	c.hud_turret = false
	c.nose_sight = views.kind == Views.NOSE and not watching
	if p.sel >= 0 and p.sel < p.slots.size():
		c.hud_sel_item = p.slots[p.sel][0]
		if p.slots[p.sel][2] > 0:
			c.hud_item = c.hud_sel_item
		c.hud_turret = _sel_turret()
	# Port: the sharp HUD: the external view 1 in both looks, the cockpit's glass in the modern one.
	c.sharp = _external_hud_on() or _glass_sharp()
	_instruments()
	if text_printer == null:
		text_printer = GameText.new(exe)
	_outside_texts(p)
	_ground_dots()
	var img := c.sight_image(_world_pal(), text_printer, views.kind == Views.COCKPIT)
	sight_rect.texture = ImageTexture.create_from_image(img)  # (first: a control is never smaller than its picture)
	sight_rect.size = Vector2(img.get_size())


## 0x3600, every ten game minutes, sets 0xEAA2 from the clock ("HH" at 0xCC86,
## the tens of minutes at 0xCC89): before 20:00, 0x27, then from 06:00 (9 -
## tens of minutes since 06:00) x 4, which is negative from 07:40 on (hours
## 10-19 come out far negative, being worked on the two characters as a word);
## from 20:00 the tens of minutes since 20:00 x 4, up to 0x27. It is the
## number of stars less one (negative: none).
func star_count() -> int:
	if strategy == null:
		return -1
	var hr: int = strategy.hour
	var tens: int = strategy.minute / 10
	var hw := ((0x30 + hr / 10) << 8) | (0x30 + hr % 10)  # the hour's two characters as a word
	if hw < 0x3230:
		var d1 := hw - 0x3036
		if d1 < 0:
			return 0x27
		return (9 - (d1 * 6 + tens)) * 4
	return mini(((hw - 0x3230) * 6 + tens) * 4, 0x27)


const STARS := 0xEA4A  # star directions: entry k is the words k (x) and k + 3 (z)
## 0xEA20, first in 0xEAA4 when 0xEAA2 is not negative: stars, entry k at
## (word k, -800, word k + 3) turned by the view's rotation only (0x78E4: no
## position, so they stay in the sky), projected (0x7DE8, |x| and |y| within
## z) and plotted as one pixel of colour 14 (0x7E1C with 0x3800: planes 1-3
## set, plane 0 cleared). They are drawn over the world, as the game does.
func _stars(t: Transform3D, n: int, cy: int, h: int, xs: float) -> void:
	var out: Array = []
	cockpit.stars = out
	if n < 0:
		return
	var inv := t.basis.inverse()
	for k in n + 1:
		var gx := exe.s16(STARS + k * 2)
		var gz := exe.s16(STARS + (k + 3) * 2)
		var l := inv * Vector3(gx, 800, -gz)  # game (x, -800, z) in Godot axes
		var z := -l.z * xs
		var x := l.x * xs
		var y := -l.y
		if z <= 0.0 or absf(x) > z or absf(y) > z:
			continue
		var sx := 159 + int(x * Cockpit.VIEW_FOCAL / z)
		var sy := cy + int(y * Cockpit.VIEW_FOCAL * xs / z)
		if sx >= 0 and sx < 320 and sy >= 0 and sy < h:
			if Display.lit and _star_clouded(t.origin, Vector3(gx, 800, -gz)):
				continue  # behind the cloud deck
			out.append(Vector2i(sx, sy))


## Display.lit: a star in direction `dir` from `eye` is hidden where the cloud
## deck is thick enough there.
func _star_clouded(eye: Vector3, dir: Vector3) -> bool:
	var deck := _cloud_deck()
	if dir.y <= 0.0 or eye.y >= deck.x:
		return false
	var at := Vector2(eye.x, eye.z) + Vector2(dir.x, dir.z) * ((deck.x - eye.y) / dir.y)
	return Backdrop.cloud_cover_at(at, deck, CLOUD_COVER) > 0.3


## 0xEAA4, after the world in every view (0x1238C..): while the eye is less
## than 0x28000 above the ground (0x24A6A between -0x28000 and 0), an 8 x 8
## lattice of points on the ground every 0x8000 on x and z, from the eye's
## position rounded down to 0x8000 less 0x20000 plus one step (so 0x18000
## behind to 0x20000 ahead), is turned into the view (in units of 8) and,
## where |x| and |y| are less than z, projected with the view's descriptor
## (0x7D88..) and EORed into plane 2: one pixel from z 0x200 (scaled view
## units) out, two (pattern 0xEC1E) nearer, and two rows too from 0x100 in.
## 0xEA20, a list of lines it draws first when 0xEAA2 is set (below 0x1E
## it still draws the points), is not done by the port.
func _ground_dots() -> void:
	var out: Array = []
	cockpit.ground_dots = out
	var cam := _view_camera()
	var t := cam.global_transform
	var in_cockpit := views.kind == Views.COCKPIT
	var cy := Cockpit.CENTRE_Y if in_cockpit else 99
	var h := Cockpit.WINDOW_H if in_cockpit else 200
	var xs := (5546.0 if in_cockpit else 10220.0) / 16384.0  # the descriptor's x scale
	var stars := star_count()
	_stars(t, stars, cy, h, xs)
	if stars >= 0x1E:  # 0xEAAE: a dark night has no ground marks
		return
	if Display.ground_texture:  # port: the textured ground shows the motion instead
		return
	var eye := t.origin / WorldMap.GODOT_SCALE  # game units, Godot axes
	var gy := -eye.y  # game y of the eye: negative above the ground
	if gy >= 0 or gy < -0x28000:
		return
	var gx := int(eye.x)
	var gz := int(-eye.z)
	var x0 := gx - (gx & 0x7FFF) - 0x20000
	var z0 := gz - (gz & 0x7FFF) - 0x20000
	var inv := t.affine_inverse()
	for i in range(1, 9):
		for j in range(1, 9):
			var w := Vector3(x0 + j * 0x8000, 0, -(z0 + i * 0x8000)) * WorldMap.GODOT_SCALE
			var l := inv * w
			var z := -l.z / WorldMap.GODOT_SCALE / 8.0 * xs
			var x := l.x / WorldMap.GODOT_SCALE / 8.0 * xs
			var y := -l.y / WorldMap.GODOT_SCALE / 8.0
			if not (absf(x) < z and absf(y) < z):
				continue
			var sx := 159 + int(x * Cockpit.VIEW_FOCAL / z)
			var sy := cy + int(y * Cockpit.VIEW_FOCAL * xs / z)
			if sy < 0 or sy >= h:
				continue
			out.append([sx, sy, 1 if z >= 0x200 else 2, 2 if z <= 0x100 else 1])


const VIEW_NAMES := 0x1317A  # longs by view kind: the outside views' names
const OUTSIDE_LINE := 0x1285E  # "VELOCITY .. MPH  HEADING .. DEGREES  ALTITUDE .. FEET"


## 0x13358, every frame of an outside view (the loop at 0x13282): the line
## at the bottom with the speed (record +$28 x 0x2BF2 >> 16, 0x1FD5E), the
## heading in degrees (((-heading) & 0x7FF) x 45 >> 8) and, for aircraft
## (states 7 and up: 0x1288E is 0x1C, else 0 ends the line there), the height
## (-y / 33, 0x1FC3A); then the view's name at the top left with the big
## printer (table 0x1317A by +$18; the tower view names the tower it looks
## from, 0x133B6). Not in the cockpit view.
func _outside_texts(p: Combat.Body) -> void:
	var c := cockpit
	c.small_texts.clear()
	if watching:
		return
	c.extra_texts.clear()
	if views.kind == Views.COCKPIT or c.sharp:
		return
	var t := strategy.text_at(OUTSIDE_LINE)
	Strategy._patch_word(t, 0x12870 - OUTSIDE_LINE, (p.speed * 0x2BF2) >> 16)
	Strategy._patch_word(t, 0x12884 - OUTSIDE_LINE, (((-p.heading) & 0x7FF) * 45) >> 8)
	Strategy._patch_word(t, 0x1289E - OUTSIDE_LINE, (maxi(-p.y, 0) / 33) & 0xFFFF)
	if Strategy.state_of(p.design) < 7:
		t = t.slice(0, 0x1288E - OUTSIDE_LINE)
	c.small_texts.append(t)
	var name := 0
	if views.kind == Views.TOWER:
		name = TOWER_TEXTS[views.tower % 3]
	elif views.kind < 14:
		name = exe.u32(VIEW_NAMES + views.kind * 4)
	if name != 0:
		c.extra_texts.append(strategy.text_at(name))


## A point into the world window (0x9DE): centre (159, 54), focal 54; behind
## the eye its depth counts as 1.
func _project(at: Vector3) -> Vector2i:
	var l := _eye().affine_inverse() * at
	var depth := maxf(-l.z, WorldMap.GODOT_SCALE)
	return Vector2i(clampi(roundi(159 + l.x / depth * Cockpit.VIEW_FOCAL), -0x7FFF, 0x7FFF),
		clampi(roundi(Cockpit.CENTRE_Y - l.y / depth * Cockpit.VIEW_FOCAL), -0x7FFF, 0x7FFF))


## 0x1CED2 (cockpit view only): the bombs fall 50 faster a frame up to 500
## (0x1CEA4 adds up the distance while they speed up from our climb +$2E),
## so they land after (height + that) / 500 frames, where we will have moved
## by our velocity (+$2C, +$30) times that; null if that is not ahead of the
## eye by more than 10.
func _bomb_point():
	if view != VIEW_COCKPIT:
		return null
	var at = _bomb_ground()
	if at == null:
		return null
	var l: Vector3 = _eye().affine_inverse() * at
	if -l.z <= 10 * WorldMap.GODOT_SCALE:
		return null
	return _project(at)


## Where on the ground they would land (Godot space), or null.
func _bomb_ground():
	var vel: Vector3i = plane.velocity() if plane != null else Vector3i(vehicle.vel_x, 0, vehicle.vel_z)
	var y: int = plane.y if plane != null else -vehicle.altitude
	var d0 := vel.y
	var d2 := 0
	var d3 := 0
	if d0 > -500:
		while true:
			d2 += 50
			d3 += d2
			d0 += 50
			if d0 >= 500:
				break
	else:
		d2 -= 50
		d3 += d2
	var t := (-y + d3) / 500
	if absi(t) > 0x7FFF:
		return null
	var x: int = (plane.x if plane != null else vehicle.x) + vel.x * t
	var z: int = (plane.z if plane != null else vehicle.z) + vel.z * t
	return Vector3(x, 0, -z) * WorldMap.GODOT_SCALE


## The panel's moving parts, once a frame: the arrows toward the target
## (0x1270A: the target less us in our axes; off to a side when |x| or |y| is
## more than z / 4), the compass and heading (0x127DC / 0x12802: from
## -heading), the decoys left, and the autopilot's waypoint and its range
## (0x13078..0x130F4, the target point of 0x324E).
func _instruments() -> void:
	var c := cockpit
	var p := combat.player
	var sim = plane if plane != null else vehicle
	var bits := 0
	if c.target != null:
		var d := Vector3(c.target.x - p.x, (c.target.y if not (c.target is GroundVehicle) else -c.target.altitude) - p.y,
			c.target.z - p.z)
		var lx := d.dot(p.right)
		var ly := d.dot(p.down)
		var lz := d.dot(p.fwd) / 4.0
		if lx > lz or lx <= -lz:
			bits |= 4 if lx < 0 else 2
		if ly > lz or ly <= -lz:
			bits |= 8 if ly < 0 else 16
	c.arrow = Cockpit.ARROW_PICTURE[bits]
	var h: int = vehicle.heading if plane == null else roundi(atan2(-plane.fwd.x, plane.fwd.z) / Aircraft.UNIT)
	c.compass = ((-h) & 0x7FE) >> 5
	c.degrees = (((-h) & 0x7FF) * 45) >> 8
	c.decoys = p.decoys
	c.waypoint = sim.target
	if sim.target != 0:
		c.waypoint_range = maxi(absi(sim.x - sim.target_x), absi(sim.z - sim.target_z)) >> 7


## What the small screen prints (0x61BE), as text for GameText.
func _screen_texts() -> Array[PackedByteArray]:
	var c := cockpit
	var out: Array[PackedByteArray] = []
	var v = plane if plane != null else vehicle
	match c.display:
		Cockpit.SHOW_PAYLOAD:
			var t := PackedByteArray([0x1C, c.list_at.x, c.list_at.y, 0x1E, 0xFF, 0x03])
			t.append_array("PAYLOAD INFO".to_ascii_buffer())
			t.append(0x0C)
			var es := _entries()
			for k in es.size():
				var e: Array = es[k]
				var hl := 1 if k == c.highlight else 0
				if e[1] <= 0:
					t.append_array([0x1E, [0xFF, 0xF2][hl]])
					t.append_array("EMPTY..".to_ascii_buffer())
					t.append(0x0C)
					continue
				var colour: int = [0xFF, 0xF2, 0xFE, 0xF1][hl + (2 if _entry_armed(k, e) else 0)]
				t.append_array([0x1E, colour])
				t.append_array(_item_name(e[0]).to_ascii_buffer())
				t.append_array([0x14, 0x0F, 0x1B, 0x02, 0x20, (e[1] >> 8) & 0xFF, e[1] & 0xFF, 0x0C])
			out.append(t)
		Cockpit.SHOW_TELEPORTS:
			var t := PackedByteArray([0x1C, c.list_at.x, c.list_at.y, 0x1E, 0xFF, 0x04])
			t.append_array("TELEPORTS".to_ascii_buffer())
			t.append_array([0x0C, 0x0C])
			var n := 0
			for k in 5:  # 0x61EE: "Tn xxxxx-zzzzz", the highlighted one in 0xFE
				var pod: Strategy.Pod = strategy.pods[k]
				if pod.state < 0:
					continue
				n += 1
				var px := clampi(pod.x >> 10, 0, 0xFFFF)
				var pz := clampi(pod.z >> 10, 0, 0xFFFF)
				t.append_array([0x1E, 0xFE if k == c.pod else 0xFF, 0x54, 0x30 + n, 0x20, 0x1B, 0x05, 0x30,
					px >> 8, px & 0xFF, 0x2D, 0x1B, 0x05, 0x30, pz >> 8, pz & 0xFF, 0x0C])
			out.append(t)
		_:
			if c.target != null:
				var t := PackedByteArray([0x1C, c.range_text_at.x, c.range_text_at.y, 0x1E, 0xFF])
				var r := maxi(absi(v.x - c.target.x), absi(v.z - c.target.z)) >> 7
				if r >= 0xFDE8:
					t.append_array("RANGE  - -  M".to_ascii_buffer())
				else:
					t.append_array("RANGE ".to_ascii_buffer())
					t.append_array([0x1B, 0x05, 0x30, (r >> 8) & 0xFF, r & 0xFF])
					t.append_array(" M".to_ascii_buffer())
				out.append(t)
	# 0x6470: our position, x and z >> 10 (0..0x7FFF), under every display.
	var px := clampi(v.x >> 10, 0, 0x7FFF)
	var pz := clampi(v.z >> 10, 0, 0x7FFF)
	out.append(PackedByteArray([0x1C, c.coords_at.x, c.coords_at.y, 0x1E, 0xFF, 0x1B, 0x05, 0x30,
		px >> 8, px & 0xFF, 0x2D, 0x1B, 0x05, 0x30, pz >> 8, pz & 0xFF]))
	return out


func _item_name(item: int) -> String:
	var rec := Combat.DESIGNS + item * Combat.DESIGN_SIZE
	var a := rec + exe.s16(rec)
	var s := ""
	for k in exe.u8(a):
		s += char(exe.u8(a + 1 + k))
	return s


## The target display's picture of the target (0x63CC..0x6452) in the small
## screen's own 3D window (the view descriptor at the record's +$24): the
## camera at our vehicle looking at the target (0x1ED00: level, no roll), the
## target's shape (its +$12) 8 times its radius ahead (0x1F162: the radius
## word +$16 of the shape, low word as the muls.w takes it, times the view's
## forward row, << 3), in its own orientation (+$38 for a vehicle record;
## a structure has none, so it stands as it does in the world).
func _screen_picture() -> void:
	var c := cockpit
	var id := -1
	if c.display == Cockpit.SHOW_TARGET and c.target != null and view == VIEW_COCKPIT:
		var t = c.target
		if t is Combat.Body and combat.players.has(t):  # one of ours: its vehicle's shape
			var v = strategy.slots[combat.players.find(t)].sim
			id = v.shape if v != null else -1
		elif t is Combat.Body:
			id = map.shape_for_type(t.shape_off)
		elif t is WorldMap.Structure:
			id = t.shape
		else:
			id = t.shape
	if id < 0:
		screen_model.hide_shape()
		return
	var r := exe.u16(shapes[id].addr + 0x18)  # the low word of the long +$16
	if r >= 0x8000:
		r -= 0x10000
	if r <= 0:
		screen_model.hide_shape()
		return
	var p := combat.player
	var t = c.target
	var tp := Vector3(t.x, t.y, t.z)
	var fwd := (tp - Vector3(p.x, p.y, p.z)).normalized()
	if fwd == Vector3.ZERO:
		fwd = Vector3(0, 0, 1)
	var right := Vector3(fwd.z, 0, -fwd.x).normalized() if absf(fwd.x) + absf(fwd.z) > 0.0001 else Vector3(1, 0, 0)
	var down := fwd.cross(right)
	var o_r := Vector3(1, 0, 0)
	var o_d := Vector3(0, 1, 0)
	var o_f := Vector3(0, 0, 1)
	if t is Combat.Body:
		o_r = t.right
		o_d = t.down
		o_f = t.fwd
	var rel := Basis(Vector3(right.dot(o_r), down.dot(o_r), fwd.dot(o_r)),
		Vector3(right.dot(o_d), down.dot(o_d), fwd.dot(o_d)),
		Vector3(right.dot(o_f), down.dot(o_f), fwd.dot(o_f)))
	screen_model.show_shape_basis(c.screen_view, c.screen_focal, shapes, id, _panel_pal(),
		Vector3(0, 0, r * 8), rel)


func _target_alive(t) -> bool:
	if t is Combat.Body:  # 0x12F56: its +$00 negative (our vehicles: destroyed)
		return t.active and not t.destroyed and t.state != Combat.S_WRECK
	if t is WorldMap.Structure:
		return not t.dead
	for v in strategy.slots:  # one of our vehicles: while it is up
		if v.sim == t:
			return v.deployed and v.design >= 0
	return false


func _draw_pods() -> void:
	# Fuel pods: the fuel pod item's own shape (item record +$08), turning.
	var fid := map.shape_for_type(exe.s16(Fuel.DESIGNS + Combat.W_FUEL_POD_ITEM * Fuel.DESIGN_SIZE + 8))
	for k in 3:
		var fp: Strategy.Pod = strategy.fuel_pods[k]
		var fn := pod_nodes[5 + k]
		fn.visible = fp.state >= 0 and fid >= 0
		if not fn.visible:
			continue
		if not combat_meshes.has(fid):
			combat_meshes[fid] = Shapes.build_mesh(shapes[fid], _world_pal())
		fn.mesh = combat_meshes[fid]
		fn.transform = Transform3D(Basis(Vector3.UP, fp.heading * Views.UNIT).scaled(Vector3.ONE * WorldMap.GODOT_SCALE),
			Vector3(fp.x, -fp.y, -fp.z) * WorldMap.GODOT_SCALE)
	for k in 5:
		var pod: Strategy.Pod = strategy.pods[k]
		var n := pod_nodes[k]
		n.visible = pod.state >= 0
		if not n.visible:
			continue
		# 0x1B30C: the lit shape while its counter runs from 20 down.
		var lit: bool = pod.count >= 0 and pod.count <= 0x14
		if Display.lit:
			n.mesh = ModernModels.weapon("teleport_lit" if lit else "teleport")
			n.transform = Transform3D(Basis(Vector3.UP, pod.heading * Views.UNIT).scaled(Vector3.ONE * WorldMap.GODOT_SCALE),
				Vector3(pod.x, -pod.y, -pod.z) * WorldMap.GODOT_SCALE)
			continue
		var id: int = _shape_at.get(Strategy.POD_SHAPE_LIT if lit else Strategy.POD_SHAPE, map.shape_for_type(Strategy.POD_TYPE))
		if id < 0:
			n.visible = false
			continue
		if not combat_meshes.has(id):
			combat_meshes[id] = Shapes.build_mesh(shapes[id], _world_pal())
		n.mesh = combat_meshes[id]
		n.transform = Transform3D(Basis(Vector3.UP, pod.heading * Views.UNIT).scaled(Vector3.ONE * WorldMap.GODOT_SCALE),
			Vector3(pod.x, -pod.y, -pod.z) * WorldMap.GODOT_SCALE)


## Structures whose shape changed (WorldMap.reshape: damage, repair, rubble,
## capture): the old instance is hidden and the structure gets a node of its
## own in the new shape.
func _draw_reshaped() -> void:
	for st in map.reshaped:
		if _bld.has(st.index):
			_note_building(st)
			_bld_dirty = true
			continue
		var at = _struct_at.get(st.index)
		if at != null and _struct_mm.has(at[0]):
			var mm: MultiMesh = _struct_mm[at[0]]
			var tr := mm.get_instance_transform(at[1])
			mm.set_instance_transform(at[1], Transform3D(Basis.from_scale(Vector3.ZERO), tr.origin))
		var n: MeshInstance3D = _struct_nodes.get(st.index)
		if n == null:
			n = MeshInstance3D.new()
			holder.add_child(n)
			_struct_nodes[st.index] = n
		n.visible = st.shape >= 0  # a used fuel dump (WorldMap.take)
		if st.shape < 0:
			continue
		var sid := map.draw_shape(st.shape)
		if not combat_meshes.has(sid):
			combat_meshes[sid] = Shapes.build_mesh(shapes[sid], _world_pal())
		n.mesh = combat_meshes[sid]
		n.transform = Transform3D(Basis.from_scale(Vector3.ONE * WorldMap.GODOT_SCALE),
			Vector3(st.x, -st.y, -st.z) * WorldMap.GODOT_SCALE)
	map.reshaped.clear()


func _draw_slots(t: float) -> void:
	_draw_reshaped()
	_draw_pods()
	for k in lift_nodes.size():
		var ln: MeshInstance3D = lift_nodes[k]
		if ln != null:
			ln.visible = not strategy.lifts[k].dead
			ln.position.y = ln.get_meta("top") - strategy.lift_states[k].y * WorldMap.GODOT_SCALE
			var down: bool = ln.visible and strategy.lift_states[k].y > 0
			if k < Shapes.LIFT_MOUTHS:
				var m := Vector4.ZERO
				if down:
					m = Vector4(ln.position.x, ln.position.z, 1500.0 * WorldMap.GODOT_SCALE, 0)
				RenderingServer.global_shader_parameter_set("lift_mouth_%d" % k, m)
			if lift_frames[k] != null:
				lift_frames[k].visible = ln.visible
			for pn in pit_nodes[k]:
				pn.visible = down and not pn.get_meta("skirt")
				if pn.visible and pn.has_meta("lists"):  # 0x1F636: the list by the camera's octant (game axes)
					var rel: Vector3 = (pn.global_position - _view_camera().global_position) / WorldMap.GODOT_SCALE
					var li := (4 if rel.x >= 0 else 0) + (2 if -rel.y >= 0 else 0) + (1 if -rel.z >= 0 else 0)
					pn.mesh = pn.get_meta("lists")[li]
	for k in Strategy.SLOTS:
		var v: Strategy.VehicleSlot = strategy.slots[k]
		var n := slot_nodes[k]
		if (k == slot and driving) or v.sim == null or not v.deployed:
			n.visible = false
			continue
		var sim = v.sim
		if v.wreck != null:  # destroyed while nobody drove it: the wreck tumbles
			if slot_shown[k] != v.design:
				n.mesh = Shapes.build_mesh(shapes[sim.shape], _world_pal())
				_skin_vehicle(n)
				slot_shown[k] = v.design
			n.visible = true
			var a := v.wreck.axes()
			n.transform = Transform3D(Combat.godot_basis(a[0], a[1], a[2]).scaled(Vector3.ONE * WorldMap.GODOT_SCALE),
				Vector3(v.wreck.x, -v.wreck.y, -v.wreck.z) * WorldMap.GODOT_SCALE)
			_wreck_fire(v.wreck, n.position, v.wreck.state == Wreck.BLAST, v.wreck.state == Wreck.GONE)
			if Display.lit and v.wreck.state == Wreck.BLAST:
				n.visible = false
			continue
		if slot_shown[k] != v.design:
			n.mesh = Shapes.build_mesh(shapes[sim.shape], _world_pal())
			_skin_vehicle(n)
			slot_shown[k] = v.design
		n.visible = true
		var at := _slot_at(k)
		n.transform = Transform3D(at.basis.scaled(Vector3.ONE * WorldMap.GODOT_SCALE), at.origin)
	_raise_guns()


## 0x21A18, once a vertical blank: while 0x219B0 counts down, BPLCON1 takes
## the byte for the count (0x219D0), so the picture jumps right by its low
## nibble in pixels (both playfields alike).
func _judder(delta: float) -> void:
	if combat == null or _layer == null:
		return
	_blank_time += delta
	while _blank_time >= 0.02:
		_blank_time -= 0.02
		if combat.judder > 0:
			combat.judder -= 1
			_layer.offset.x = exe.u8(Combat.JUDDER + combat.judder) & 0xF
	if combat.judder <= 0:
		_layer.offset.x = 0


## The objects of the frame for the sound (Sound.frame): every record that is
## drawn, from where the camera is.
func _sound_frame() -> void:
	if sound == null or combat == null or camera == null:
		return
	var src := []
	var recs := combat.records()
	for k in recs.size():
		var b: Combat.Body = recs[k]
		if not b.active or b.destroyed:
			continue
		var sim = null
		if b == combat.player and driving:
			sim = plane if plane != null else vehicle
		elif k < strategy.slots.size() and strategy.slots[k].sim != null:
			sim = strategy.slots[k].sim
		var c2: int = sim.speed if sim != null else b.speed
		var on: bool = sim.engine if sim != null else true
		src.append([b, b.state, b.x, b.y, b.z, b.speed, c2, on])
	for u in combat.units:
		if u.active:
			src.append([u, u.state, u.x, u.y, u.z, u.speed, u.speed, true])
	for s in combat.shots:
		if s.state >= 0:
			src.append([s, s.state, s.x, s.y, s.z, s.speed, 0, true])
	var p := camera.global_position / WorldMap.GODOT_SCALE
	sound.frame(src, Vector3i(int(p.x), int(-p.y), int(-p.z)))
	if cockpit != null:
		if cockpit.locked and not _was_locked:
			sound.say(-7)  # 0x1CE82: the missile lock
		_was_locked = cockpit.locked


func _process(delta: float) -> void:
	_judder(delta)
	_sound_frame()
	if map.items.is_empty():
		return
	label.visible = label_on or Game.error != ""
	if Net.linked():
		clock.passes = 1
		if paused:  # port: paused already as the partner joined: it is for both now
			paused = false
			if not Net.paused:
				Net.toggle_pause()
	if paused or Net.paused:  # P (0x2104A): the world stops
		clock.reset()
		return
	_cloud_drift += CLOUD_WIND * delta * clock.passes  # Display.lit: the clouds move with the game's time
	_spin_rotors(delta)
	_pad_frame(delta)
	_sample_fire(Input.is_key_pressed(KEY_SPACE) or _mouse_fire or _pad_fire)
	if watching:
		_watch_frame(delta)
		return
	if driving and plane != null:
		_fly(delta)
		return
	if driving:
		_drive(delta)
		return
	for i in clock.advance(delta):
		_world_frame(false, false)
	_draw_slots(clock.blend())
	_chase_camera()
	var turn := 1.2 * delta
	if not Input.is_key_pressed(KEY_CTRL):
		yaw += (float(Input.is_key_pressed(KEY_LEFT)) - float(Input.is_key_pressed(KEY_RIGHT))) * turn
		pitch += (float(Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_DOWN))) * turn
	pitch = clampf(pitch, -1.5, 1.5)
	camera.rotation = Vector3(pitch, yaw, 0)
	var speed := 2000.0 if Input.is_key_pressed(KEY_SHIFT) else 150.0
	var move := Vector3(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	camera.position += camera.basis * move * speed * delta
	camera.position.y = maxf(camera.position.y, 2.0)
	var cell := map.cell_size * WorldMap.GODOT_SCALE
	label.text = "%d objects  cell %d,%d  height %d m  palette %d" % [
		map.items.size(), int(camera.position.x / cell), int(-camera.position.z / cell),
		int(camera.position.y), strategy.daylight]


# --- Mouse control (port only) -------------------------------------------------
#
# Not the game's: its control modes (C, 0x209AC: mouse, analogue joystick,
# keyboard, joystick) are not done by the port. While driving: hold the right
# button and move the mouse to steer (MMO style; the pointer is captured
# meanwhile). Sideways turns; up and down pitches an aircraft (up = nose down)
# and moves a ground vehicle's gun (up = raise). The movement since the last
# game frame becomes a stick value, MOUSE_GAIN per pixel, added to the keys'
# and held to full deflection (127). A right click without moving (under
# MOUSE_CLICK_PX pixels and MOUSE_CLICK_MS) arms or disarms the highlighted
# weapon as E does; the left button fires as Space does; the wheel steps
# through the payload (down as Q, up backwards).
const MOUSE_GAIN := 12.7  # stick units a pixel a game frame: 10 pixels is full
const MOUSE_GUN := 24  # gun elevation a frame at full mouse (the keys move 8)
const MOUSE_INVERT_Y := true  # true (the default, as a flight stick): mouse up puts an aircraft's nose down; false: up = nose up
const MOUSE_CLICK_PX := 6.0
const MOUSE_CLICK_MS := 350
var _mouse_acc := Vector2.ZERO
var _mouse_fire := false
var _right_down_at := -1
var _right_moved := 0.0


## The mouse's stick for this display frame's game frames: the movement since
## the last game frame shared between them (kept when none run), mouse down
## positive. Zero when the right button is not held.
func _mouse_stick(frames: int) -> Vector2i:
	if frames <= 0:
		return Vector2i.ZERO
	var m := _mouse_acc / frames * MOUSE_GAIN
	_mouse_acc = Vector2.ZERO
	return Vector2i(clampi(int(m.x), -127, 127), clampi(int(m.y), -127, 127))


func _mouse_driving() -> bool:
	return driving and not watching and (vehicle != null or plane != null)


## Returns true when the event was the mouse's while driving.
func _mouse_control(event: InputEvent) -> bool:
	if not _mouse_driving():
		_mouse_fire = false
		_mouse_release()
		return false
	if event is InputEventMouseButton:
		var b: InputEventMouseButton = event
		match b.button_index:
			MOUSE_BUTTON_LEFT:
				_mouse_fire = b.pressed
			MOUSE_BUTTON_RIGHT:
				if b.pressed:
					_right_down_at = Time.get_ticks_msec()
					_right_moved = 0.0
					_mouse_acc = Vector2.ZERO
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					if _right_down_at >= 0 and _right_moved < MOUSE_CLICK_PX \
							and Time.get_ticks_msec() - _right_down_at < MOUSE_CLICK_MS and wreck == null:
						_payload_select()
					_mouse_release()
			MOUSE_BUTTON_WHEEL_DOWN:
				if b.pressed and wreck == null:
					_payload_next()
			MOUSE_BUTTON_WHEEL_UP:
				if b.pressed and wreck == null:
					_payload_prev()
			_:
				return false
		return true
	if event is InputEventMouseMotion and _right_down_at >= 0:
		var m: InputEventMouseMotion = event
		_mouse_acc += m.relative
		_right_moved += m.relative.length()
		return true
	return false


func _mouse_release() -> void:
	_right_down_at = -1
	_mouse_acc = Vector2.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_mouse_fire = false
		_mouse_release()


func _unhandled_input(event: InputEvent) -> void:
	if _mouse_control(event):
		return
	if event is InputEventJoypadButton:
		if event.pressed and not map.items.is_empty():
			_pad_button(event.button_index)
		elif not event.pressed:
			_pad_release(event.button_index)
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		yaw -= event.relative.x * 0.004
		pitch -= event.relative.y * 0.004
	if not (event is InputEventKey and event.pressed) or map.items.is_empty():
		return
	var k: int = event.keycode
	if event.echo:  # the game takes each key once (0x246B4 is cleared, st.b)
		return
	if (k == KEY_ALT or k == KEY_CTRL) and event.location == KEY_LOCATION_RIGHT:
		if driving:  # Right Alt / Right Amiga: flare (0x106AC)
			decoy_pressed = true
		return
	if event.ctrl_pressed and (k == KEY_S or k == KEY_L) and event.location != KEY_LOCATION_RIGHT:
		if k == KEY_S:  # port: the quick save
			quick_save()
		else:
			quick_load_key()
		return
	if k == KEY_P and Net.linked():  # both stop, and either starts it again
		paused = false
		Net.toggle_pause()
		return
	if k == KEY_P:
		paused = not paused
		return
	if k == KEY_N and event.shift_pressed:  # port only: the names by the sight
		Display.toggle_names()
		return
	if k == KEY_N:  # port only: the compass strip
		Display.toggle_compass()
		return
	if k == KEY_F12:  # port only: the status line
		label_on = not label_on
		return
	if paused or Net.paused:
		return
	if watching:
		_watch_key(event)
		return
	if k == KEY_TAB and not driving:  # free camera: back to the screens
		_to_screens(Game.SCREEN_TACT)
		return
	if wreck != null and (k == KEY_ESCAPE or k == KEY_M or (k >= KEY_F1 and k <= KEY_F6)):
		return  # port: no leaving while the wreck plays out
	if k >= KEY_F1 and k <= KEY_F6:
		if event.shift_pressed and driving:
			_watch_slot(k - KEY_F1)
		else:
			_switch_slot(k - KEY_F1)
		return
	if driving and _option_key(k, event.shift_pressed):
		return
	match k:
		KEY_ESCAPE:
			if event.shift_pressed:
				_self_destruct()
			else:
				_to_screens(Game.SCREEN_OPS)  # 0xC0B0
		KEY_M:
			if event.shift_pressed:  # 0x1420: the last message again
				if cockpit != null and not cockpit.message[1].is_empty():
					cockpit.message_frames[1] = 0x14
			else:
				_to_screens(Game.SCREEN_TACT)  # 0x142A
		_:
			if driving:
				_cockpit_key(event)


## Key 4 (0x21372): behind our next shot in flight (states 0x2B-0x33).
## False when none of ours is flying.
func _weapon_view() -> bool:
	var from: int = combat.shots.find(views.shot) if views.kind == Views.WEAPON else -1
	for i in Combat.PLAYER_POOL:
		var sh: Combat.Shot = combat.shots[(from + 1 + i) % Combat.PLAYER_POOL]
		if sh.state >= 0x2B and sh.state <= 0x33:
			views.shot = sh
			views.select(Views.WEAPON)
			return true
	return false


## The cockpit keys (map 0x20502) for the vehicle being driven.
func _cockpit_key(event: InputEventKey) -> void:
	if wreck != null and not (event.keycode in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8,
			KEY_9, KEY_QUOTELEFT, KEY_I, KEY_O, KEY_K, KEY_J, KEY_U, KEY_BRACKETLEFT, KEY_BRACKETRIGHT,
			KEY_SEMICOLON, KEY_APOSTROPHE, KEY_NUMBERSIGN, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4,
			KEY_KP_6, KEY_KP_7, KEY_KP_8, KEY_KP_9]):
		return  # a wreck takes no orders, but the views still change
	var p := combat.player
	var sim = plane if plane != null else vehicle
	match event.keycode:
		KEY_BACKSLASH:  # 0x20C08: engine on (if there is fuel) / off, which cuts the throttle
			sim.engine = not sim.engine and (fuel == null or fuel.fuel > 0)
			if not sim.engine:
				sim.throttle = 0
		KEY_BACKSPACE:  # 0x20C42: the brake flag (only the fighter and bomber use it)
			if plane != null:
				plane.brake = not plane.brake
			else:
				_ground_brake = not _ground_brake
		KEY_T:  # 0x20E68 / 0x20E82: next target from the radar (Shift: ground)
			if cockpit != null and cockpit.display != Cockpit.SHOW_TARGET:
				cockpit.display = Cockpit.SHOW_TARGET  # only back to the target display
			elif (view == VIEW_COCKPIT or _external_hud_on()) and cockpit != null:
				cockpit.next_target(event.shift_pressed, func(t): return not (t is WorldMap.Structure))
		KEY_V:  # 0x20BBE: the small screen shows the target, the payload, the teleports
			if cockpit != null and not event.shift_pressed:
				cockpit.display = (cockpit.display + 1) % 3
			elif event.shift_pressed:  # 0x20BE0: the vehicle's name and number (0x4D1E)
				Game.message(0, 0x4D1E, 0x14, {2: p.state & 0xFF, 5: 0x31 + maxi(slot, 0)})
		KEY_Q:  # W in the game (0x16EAA)
			_payload_next()
		KEY_E:  # S in the game (0x17082)
			_payload_select()
		KEY_INSERT, KEY_DELETE:  # Help / Del (0x20C80 / 0x20CA4)
			p.power = clampi(p.power + (4 if event.keycode == KEY_INSERT else -4), 0, p.power_max)  # +$BA (0x20C88)
		KEY_B:  # 0x20E14: beacon; with Shift the first base as second target (0x20E44)
			if event.shift_pressed:
				_base_target()
			else:
				_beacon()
		KEY_I, KEY_O, KEY_K:  # cockpit: radar range; other views: camera distance (0x20F64 / 0x20F92 / 0x20FC0)
			if view != VIEW_COCKPIT:
				views.zoom(event.keycode)
			elif cockpit != null:
				if event.keycode == KEY_K:
					cockpit.range_step = Cockpit.RANGE_MIN
					combat.player.range_step = Cockpit.RANGE_MIN
				else:
					cockpit.range_step = clampi(cockpit.range_step + (1 if event.keycode == KEY_O else -1),
						Cockpit.RANGE_MIN, Cockpit.RANGE_MAX)
				combat.player.range_step = cockpit.range_step
		KEY_J, KEY_U:
			views.zoom(event.keycode)
		KEY_1:
			views.select(Views.COCKPIT)
		KEY_2:
			views.select(Views.NOSE)
		KEY_3:
			views.select(Views.SATELLITE)
		KEY_4:  # 0x21372: our next shot in flight (states 0x2B-0x33)
			_weapon_view()
		KEY_5:
			views.select(Views.EXTERNAL_1)
		KEY_6:
			views.select(Views.EXTERNAL_2)
		KEY_7:
			views.select(Views.EXTERNAL_3)
		KEY_8:  # 0x21196
			if view != Views.FLYBY:
				var b: Basis = plane.godot_basis() if plane != null else Basis(Vector3.UP, vehicle.heading_radians())
				views.set_flyby(_godot_pos(sim), b, plane.forward_speed if plane != null else vehicle.step,
					WorldMap.GODOT_SCALE)
				views.select(Views.FLYBY)
		KEY_9:  # 0x21218: needs a target
			if cockpit != null and cockpit.target != null:
				views.select(Views.TARGET_BACK if event.shift_pressed else Views.TARGET)
		KEY_0:  # 0x211FE: the same for the second target (+$98, a fuel pod)
			if _second_target() != null:
				views.select(Views.TARGET2_BACK if event.shift_pressed else Views.TARGET2)
		KEY_L:
			_lift_key()
		KEY_F:  # 0x214FC: refuel from a pod near (0x21548); Shift: the next fuel pod as second target
			if not event.shift_pressed:
				_refuel = true
			else:
				second = strategy.next_fuel_pod(second)
				if second == null and views.kind in [Views.TARGET2, Views.TARGET2_BACK]:
					views.select(views.previous)
		KEY_QUOTELEFT:  # 0x2130E: the tower view; again (or its tower down): the next base
			if strategy != null and not strategy.base_marks.is_empty():
				if view == Views.TOWER or strategy.bases[strategy.base].health < 0:
					if not strategy.next_base(2):
						return
				views.tower = strategy.base
			elif view == Views.TOWER:
				views.tower += 1
			views.select(Views.TOWER)
		KEY_BRACKETLEFT:
			views.rotate(0x20)
		KEY_BRACKETRIGHT:
			views.rotate(-0x20)
		KEY_SEMICOLON:
			views.step45(true, event.shift_pressed)
		KEY_APOSTROPHE, KEY_NUMBERSIGN:
			views.step45(false, event.shift_pressed)
		KEY_KP_8, KEY_KP_7, KEY_KP_4, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_6, KEY_KP_9:
			var a: int = {KEY_KP_8: 0, KEY_KP_7: 0x100, KEY_KP_4: 0x200, KEY_KP_1: 0x300, KEY_KP_2: 0x400,
				KEY_KP_3: 0x500, KEY_KP_6: 0x600, KEY_KP_9: 0x700}[event.keycode]
			views.direction(a, event.shift_pressed, _heading())
		KEY_A:
			if event.alt_pressed:
				_next_target(false)
			elif event.ctrl_pressed:
				_next_beacon()
			elif event.shift_pressed:
				_next_target(true)


# --- The tower watch (0x136EC) ---------------------------------------------------
#
# From OPS or TACT in a game, ` (0x206BC): the current base 0x10FDEA, or the
# next whose tower stands (0x204E6, three tries; none: nothing happens), is
# made the "driven" record (0x24E62 = the base record) and the world is watched
# from its tower top. Each frame (0x1378C): the keys by map 0x20602, back to OPS
# (0xC0E2) if the tower has fallen (0x137B4), the camera (0x1EDEE: at the
# record's x, -0xE00, z, level, turned by the look angle +$1C easing to +$1A),
# the world (0x12398), "Tower View ALPHA / BETA / DELTA" at the top left
# (0x133B6, text 0x122D7 / 0x122ED / 0x12302), the message channels, the
# world pass (0x153F0). Keys of map 0x20602: ` the next standing base (action
# 13, 0x204C6: two tries), [ ] ; ' and the keypad turn the view, F1-F6 into a
# vehicle (0x16E1A..: straight to 0x16E30), Esc to OPS (0xC0E2), P, C and
# F7-F10. The full screen, no cockpit.
var watching := false
const TOWER_TEXTS := [0x122D7, 0x122ED, 0x12302]
const KEYPAD_ANGLES := {KEY_KP_8: 0, KEY_KP_7: 0x100, KEY_KP_4: 0x200, KEY_KP_1: 0x300, KEY_KP_2: 0x400,
	KEY_KP_3: 0x500, KEY_KP_6: 0x600, KEY_KP_9: 0x700}


func _start_watch() -> void:
	Game.watch = false
	watching = true
	driving = false
	slot = -1
	combat.release()
	if cockpit == null:
		_new_cockpit(0)  # only its message channels and text overlay are used
	views = Views.new()  # kind 0: the look angles +$1A / +$1C
	vehicle_node.visible = false
	window_rect.visible = false
	panel.visible = false
	sight_rect.visible = true
	screen_model.hide_shape()
	_apply_options()


func _watch_frame(delta: float) -> void:
	var st: WorldMap.Structure = strategy.bases[strategy.base]
	if st.health < 0:  # 0x137B4: its tower has gone: back to OPS
		_watch_leave(Game.SCREEN_OPS)
		return
	for i in clock.advance(delta):
		_world_frame(false, false)
		if leaving:
			return
		views.look = Views.approach(views.look_to, views.look)
		cockpit.tick_messages()
	_draw_slots(clock.blend())
	_draw_combat()
	var m: Strategy.Pod = strategy.base_marks[strategy.base]
	camera.transform = Transform3D(Basis(Vector3.UP, views.look * Views.UNIT),
		Vector3(m.x, -m.y, -m.z) * WorldMap.GODOT_SCALE)
	if text_printer == null:
		text_printer = GameText.new(exe)
	cockpit.extra_texts.clear()
	cockpit.extra_texts.append(strategy.text_at(TOWER_TEXTS[strategy.base]))
	sight_rect.texture = ImageTexture.create_from_image(cockpit.sight_image(_world_pal(), text_printer, false))


func _watch_key(event: InputEventKey) -> void:
	var k := event.keycode
	if k != KEY_H and _option_key(k, event.shift_pressed):  # map 0x20602 has no H
		return
	if k >= KEY_F1 and k <= KEY_F6:  # 0x16E1A..: into a vehicle that is up
		var v: Strategy.VehicleSlot = strategy.slots[k - KEY_F1]
		if v.design >= 0 and v.deployed and not Net.taken(k - KEY_F1):
			watching = false
			_take_slot(k - KEY_F1)
		return
	match k:
		KEY_ESCAPE:  # 0xC0E2
			_watch_leave(Game.SCREEN_OPS)
		KEY_QUOTELEFT:  # 0x204C6: the next base whose tower stands
			strategy.next_base(2)
		KEY_BRACKETLEFT:
			views.rotate(0x20)
		KEY_BRACKETRIGHT:
			views.rotate(-0x20)
		KEY_SEMICOLON:
			views.step45(true, event.shift_pressed)
		KEY_APOSTROPHE, KEY_NUMBERSIGN:
			views.step45(false, event.shift_pressed)
		_:
			var a = KEYPAD_ANGLES.get(k)
			if a != null:
				views.direction(a, event.shift_pressed, 0)


func _watch_leave(page: int) -> void:
	watching = false
	leaving = true
	Game.last_slot = -1
	Game.screen = page
	get_tree().change_scene_to_file("res://strategy.tscn")


## For the tests: leave the slot for a test vehicle of `design` (0-8) where we are.
func test_vehicle(design: int) -> void:
	if not driving:
		return
	_leave_slot()
	slot = -1
	var at := _where()
	if design < 5:
		plane = null
		_new_vehicle(design, at[0], at[1], at[2])
	else:
		_new_plane(design, at[0], at[1], at[2])


## Shift+F1-F6 (0x16DD2): vehicle k's record becomes the second target +$98
## (+$9C = k), for the 0 / Shift+0 views; the driven one's own key clears it
## (+$98 and +$9C = -1). The record is taken as it is, even for an empty slot.
func _watch_slot(k: int) -> void:
	var r: Combat.Body = combat.players[k]
	if r == combat.player:
		second = null
		watch_slot = -1
		return
	second = r
	watch_slot = k


var watch_slot := -1  # +$9C


## F1-F6 (0x16DBC..0x16DD0 -> 0x16E30): into the cockpit of vehicle k, if it
## is up and not the one already driven.
func _switch_slot(k: int) -> void:
	var v: Strategy.VehicleSlot = strategy.slots[k]
	if (driving and k == slot) or v.design < 0 or not v.deployed:
		return
	if Net.taken(k):  # port, two players (0x16E3A)
		_quick_note("THE OTHER PLAYER HAS THAT VEHICLE")
		return
	if driving:
		_leave_slot()
		Net.release()
	_take_slot(k)


## Esc and M: back to the screens; the vehicle drives on by itself.
func _to_screens(page: int) -> void:
	_leave_slot()
	Game.last_slot = slot if driving else -1
	Game.screen = page
	get_tree().change_scene_to_file("res://strategy.tscn")


## Shift+Esc (0xC0C4 -> 0x19D2E): the vehicle destroys itself ("HAS SELF
## DESTRUCTED") and goes through the destruction sequence like any other.
func _self_destruct() -> void:
	if not driving or wreck != null:
		return
	_lost("self destruct")


## B (0x20E14): the vehicle's beacon on / off (+$0F), which other vehicles'
## autopilots can home on (Ctrl+A).
## Shift+B (0x20E44): +$98 becomes the base list's first record. The code
## means to step to the next base (it adds 0x1E when +$98 is one of the three)
## but then falls into the line that sets the first, so it is always base
## ALPHA's (kept).
func _base_target() -> void:
	if strategy == null or strategy.base_marks.is_empty():
		return
	second = strategy.base_marks[0]


func _beacon() -> void:
	if slot < 0:
		return
	var v: Strategy.VehicleSlot = strategy.slots[slot]
	v.beacon = not v.beacon
	_msg(0, "BEACON " + ("ON" if v.beacon else "OFF"))


## Ctrl+A (Left Amiga + A, 0x20A0E): autopilot to the next vehicle with its
## beacon on (Strategy.next_beacon).
func _next_beacon() -> void:
	if slot < 0:
		return
	var n := strategy.next_beacon(slot)
	if n == 0:
		return
	if plane != null:
		plane.set_target(0, 0, n)
	else:
		vehicle.set_target(n, 0, 0)
	strategy.slot_target(slot)
	strategy.slot_keep(slot)
	_msg(0, "AUTO PILOT: BEACON %d" % (n - 5))
