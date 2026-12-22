class_name ModelKit
extends RefCounted
## Port (the modern look): a small kit for building the higher-detail models
## in code (ModernModels): flat-faced parts with outward normals, each face
## in its part's colour. Model units and axes as the original shapes (Godot
## axes, nose toward -z): the model takes the original's place unscaled.

const ALPHA_METAL := 1.0
const ALPHA_GLASS := 0.5
const ALPHA_LIGHT := 0.0

var st := SurfaceTool.new()
## Parts that spin: set before making them, back to ZERO after. y: 1 for a
## rotor (its axis up y, standing at x and z), 2 for a propeller (its axis
## along z, through x and, in the z component, its height y), 3 for a gun
## (raised about the axis across the hull at height x and at z). Kept in every
## vertex's UV (the axis) and UV2.x (the kind) for the shader's rotor_angle
## (modern_model.gdshader).
var spin := Vector3.ZERO


func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


## One triangle, turned so its normal points away from `inside` (Godot's front
## faces are clockwise seen from outside).
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, inside: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-6:
		return
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	n = n.normalized()
	# Clockwise from outside: the cross product points inward.
	for v in [a, c, b]:
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(Vector2(spin.x, spin.z))
		st.set_uv2(Vector2(spin.y, 0.0))
		st.add_vertex(v)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, inside: Vector3) -> void:
	tri(a, b, c, col, inside)
	tri(a, c, d, col, inside)


## Rings of equal size joined in order; `colour.call(i, k, quad_mid)` gives
## each face's colour. Ends closed with fans when `caps`.
func loft(rings: Array, colour: Callable, caps := true) -> void:
	var centre := Vector3.ZERO
	var n := 0
	for r in rings:
		for v in r:
			centre += v
			n += 1
	centre /= n
	for i in rings.size() - 1:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var inside: Vector3 = (_mid(r0) + _mid(r1)) / 2.0
		for k in r0.size():
			var k2 := (k + 1) % r0.size()
			var mid: Vector3 = (r0[k] + r0[k2] + r1[k] + r1[k2]) / 4.0
			quad(r0[k], r0[k2], r1[k2], r1[k], colour.call(i, k, mid), inside)
	if caps:
		for e in [0, rings.size() - 1]:
			var r: Array = rings[e]
			var m := _mid(r)
			var inside := m + (centre - m).normalized() * 1.0
			for k in r.size():
				tri(m, r[k], r[(k + 1) % r.size()], colour.call(-1 if e == 0 else rings.size(), k, m), inside)


## A flat part: a polygon (outline, in order) given thickness per corner along
## `up`, so wings and fins have a top, a bottom and edges.
func slab(outline: Array, thick: Array, up: Vector3, top: Color, bottom: Color, edge: Color) -> void:
	var a: Array = []
	var b: Array = []
	var centre := Vector3.ZERO
	for i in outline.size():
		var o: Vector3 = outline[i]
		a.append(o + up * thick[i] * 0.5)
		b.append(o - up * thick[i] * 0.5)
		centre += o
	centre /= outline.size()
	for i in range(1, outline.size() - 1):
		tri(a[0], a[i], a[i + 1], top, centre)
		tri(b[0], b[i], b[i + 1], bottom, centre)
	for i in outline.size():
		var j := (i + 1) % outline.size()
		quad(a[i], a[j], b[j], b[i], edge, centre)


## A box between two corners (axis-aligned), one colour.
func box(lo: Vector3, hi: Vector3, col: Color) -> void:
	var c := (lo + hi) / 2.0
	var p := []
	for i in 8:
		p.append(Vector3(hi.x if i & 1 else lo.x, hi.y if i & 2 else lo.y, hi.z if i & 4 else lo.z))
	for f in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
		quad(p[f[0]], p[f[1]], p[f[2]], p[f[3]], col, c)


## The same part mirrored across x = 0 is made by calling with `mirror`.
static func mx(v: Vector3, side: float) -> Vector3:
	return Vector3(v.x * side, v.y, v.z)


func _mid(r: Array) -> Vector3:
	var m := Vector3.ZERO
	for v in r:
		m += v
	return m / r.size()


func commit(mat: Material) -> ArrayMesh:
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


## The shared material of the modern models.
static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/modern_model.gdshader")
	m.set_meta("modern", true)
	return m
