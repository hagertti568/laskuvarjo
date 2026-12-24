class_name Parachute
extends Node3D
## Suorakulmainen liitovarjo. Origo on hyppääjän hartioissa, lentosuunta -Z.

const SPAN := 9.4
const CHORD := 3.7
const HEIGHT := 6.6

var _mats: Array[ShaderMaterial] = []
static var _wing: ArrayMesh
static var _lines: ArrayMesh


func _ready() -> void:
	if _wing == null:
		_wing = _build_wing()
		_lines = _build_lines()
	for i in 2:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/canopy.gdshader")
		m.set_shader_parameter("lines", float(i))
		_mats.append(m)
		var mi := MeshKit.add(self, _wing if i == 0 else _lines, m)
		mi.extra_cull_margin = 3.0
		if i == 1: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_shape(inflate: float, left: float, right: float) -> void:
	for m in _mats:
		m.set_shader_parameter("inflate", inflate)
		m.set_shader_parameter("brake_l", left)
		m.set_shader_parameter("brake_r", right)


## u = jänneväli 0..1, v = jänne 0..1, top = yläpinta
static func _surface(u: float, v: float, top: bool) -> Vector3:
	var a := (u - 0.5) * SPAN / HEIGHT * 0.92
	var bulge := 0.09 * absf(sin(u * 9.0 * PI))          # kennojen pullistuma
	var thick := 0.42 * pow(sin(PI * clampf(pow(v, 0.62), 0.0, 1.0)), 0.8) + (0.16 if v < 0.01 else 0.0)
	var r := HEIGHT + ((thick + bulge * (1.0 - v * 0.5)) if top else -bulge * 0.4)
	var chord := CHORD * (1.0 - 0.14 * pow(absf(u - 0.5) * 2.0, 3.0))
	return Vector3(sin(a) * r, cos(a) * r - 0.25 * v, (v - 0.36) * chord)


static func _build_wing() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 72
	var nv := 9
	for top in [true, false]:
		for i in nu:
			for j in nv:
				var q := []
				for c in [[0, 0], [1, 0], [1, 1], [0, 1]]:
					var u := float(i + c[0]) / nu
					var v := pow(float(j + c[1]) / nv, 1.4)
					q.append([_surface(u, v, top), Vector2(u, v)])
				_quad(st, q, Vector3.UP if top else Vector3.DOWN)
	for u in [0.0, 1.0]:
		for j in nv:
			var v0 := pow(float(j) / nv, 1.4)
			var v1 := pow(float(j + 1) / nv, 1.4)
			_quad(st, [[_surface(u, v0, true), Vector2(u, v0)], [_surface(u, v1, true), Vector2(u, v1)],
					[_surface(u, v1, false), Vector2(u, v1)], [_surface(u, v0, false), Vector2(u, v0)]], Vector3(u * 2.0 - 1.0, 0, 0))
	return st.commit()


static func _quad(st: SurfaceTool, q: Array, out: Vector3) -> void:
	var n: Vector3 = (q[2][0] - q[0][0]).cross(q[3][0] - q[1][0]).normalized()
	if n.dot(out) < 0.0: n = -n
	var flip: bool = (q[1][0] - q[0][0]).cross(q[2][0] - q[0][0]).dot(n) > 0.0
	for i in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
		st.set_normal(n)
		st.set_uv(q[i][1])
		st.set_uv2(Vector2(1, 0))
		st.add_vertex(q[i][0])


static func _build_lines() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	for i in 10:
		var u := i / 9.0
		var side := -1.0 if u < 0.5 else 1.0
		for v in [0.06, 0.34, 0.62, 0.98]:
			var knot := Vector3(side * 0.20, 0.55, (v - 0.4) * 0.22)
			for e in [[knot, 0.0], [_surface(u, v, false), 1.0]]:
				st.set_uv(Vector2(u, v))
				st.set_uv2(Vector2(e[1], 0))
				st.add_vertex(e[0])
	for s in [-1.0, 1.0]:          # kantohihnat
		for z in [-0.08, -0.03, 0.03, 0.08]:
			for e in [Vector3(s * 0.15, 0.0, 0.02), Vector3(s * 0.20, 0.55, z)]:
				st.set_uv(Vector2(0.5, 0))
				st.set_uv2(Vector2.ZERO)
				st.add_vertex(e)
	return st.commit()
