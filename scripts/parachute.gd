class_name Parachute
extends Node3D
## Suorakulmainen liitovarjo. Origo on hyppääjän hartioissa, lentosuunta -Z.

const SPAN := 9.4
const CHORD := 3.7
const HEIGHT := 6.6
const CELLS := 9

var _mats: Array[ShaderMaterial] = []
var _slider: Node3D
var _pilot: Node3D
var _risers: Node3D
static var _wing: ArrayMesh
static var _lines: ArrayMesh


func _ready() -> void:
	if _wing == null:
		_wing = _build_wing()
		_lines = _build_lines()
	for i in 2:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/canopy.gdshader") if i == 0 else preload("res://shaders/canopy_lines.gdshader")
		if i == 0:
			m.set_shader_parameter("folds", TextureKit.folds())
			m.set_shader_parameter("stain", TextureKit.grunge())
		_mats.append(m)
		var mi := MeshKit.add(self, _wing if i == 0 else _lines, m)
		mi.extra_cull_margin = 9.0
		if i == 1: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_slider()
	_add_pilot_chute()
	# Kantohihnat ja jarrupunan renkaat
	_risers = Node3D.new()
	add_child(_risers)
	var web := MeshKit.mat(Color(0.20, 0.21, 0.15), 0.9)
	var steel := MeshKit.mat(Color(0.45, 0.45, 0.43), 0.35, 0.8)
	for s in [-1.0, 1.0]:
		for z in [-0.075, 0.055]:
			var strap := MeshKit.box(_risers, Vector3(0.034, 0.56, 0.006), web, Vector3.ZERO)
			var a := Vector3(s * 0.135, 0.0, -0.02)
			var b := Vector3(s * 0.20, 0.56, z)
			var up := (b - a).normalized()
			var side := up.cross(Vector3.BACK).normalized()
			strap.transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.012
		ring.outer_radius = 0.019
		MeshKit.add(_risers, ring, steel, Vector3(s * 0.20, 0.51, 0.02), Vector3(0, 0, 90))


## Varavarjo on vaaleaa kangasta, joten sen erottaa päävarjosta.
func set_cloth(cloth: Color, glow: Color) -> void:
	_mats[0].set_shader_parameter("cloth", cloth)
	_mats[0].set_shader_parameter("glow", glow)


## Lentävä varjo. twist = punosten kierre (rad), streamer = 1, kun kangas ei täyty.
func set_shape(inflate: float, left: float, right: float, twist := 0.0, streamer := 0.0) -> void:
	_pilot.visible = inflate > 0.55
	_pilot.position = _surface(0.5, 0.55, true)
	_risers.rotation = Vector3(0, twist, 0)
	_slider.rotation = Vector3(0, twist, 0)
	# Liuku valuu punoksia pitkin alas varjon täyttyessä
	var down := smoothstep(0.15, 0.95, inflate)
	if absf(twist) > 0.5: down *= 0.3
	_slider.position = Vector3(0, lerpf(3.2, 0.80, down), 0.02)
	_slider.scale = Vector3(lerpf(0.75, 1.0, down), 1.0, lerpf(1.3, 1.0, down))
	for m in _mats:
		m.set_shader_parameter("inflate", inflate)
		m.set_shader_parameter("brake_l", left)
		m.set_shader_parameter("brake_r", right)
		m.set_shader_parameter("twist", twist)
		m.set_shader_parameter("streamer", streamer)
		m.set_shader_parameter("ground", 0.0)


## Varjo lysähtää maahan hyppääjän taakse, amount 0..1. Origon täytyy olla maan yläpuolella ja kierto vain pystyakselin ympäri.
func collapse(amount: float) -> void:
	var at := func(x: float, z: float) -> float:
		var p := global_transform * Vector3(x, 0, z)
		return TerrainMath.ground(p.x, p.z) - global_position.y
	# Maa on lähes tasainen kankaan kokoisella alalla, joten taso riittää.
	var near: float = at.call(0.0, 2.0)
	var pz: float = (at.call(0.0, 7.0) - near) / 5.0
	var px: float = (at.call(3.0, 5.0) - at.call(-3.0, 5.0)) / 6.0
	var base := near - pz * 2.0
	for m in _mats:
		m.set_shader_parameter("ground", amount)
		m.set_shader_parameter("floor_plane", Vector3(base, px, pz))
	var k := smoothstep(0.0, 0.7, amount)
	_risers.rotation = Vector3(1.9 * smoothstep(0.0, 0.6, amount), 0, 0)
	_slider.position = Vector3(0, 0.80, 0.02).lerp(Vector3(0.15, base + pz * 1.7 + 0.05, 1.7), k)
	_pilot.position = _surface(0.5, 0.55, true).lerp(Vector3(0.4, base + pz * 6.9 + 0.12, 6.9), k)


## Liuku: kangassuorakaide, jonka läpi punokset kulkevat.
func _add_slider() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(x: int, z: int) -> Vector3:
		var p := Vector2(x / 8.0 - 0.5, z / 5.0 - 0.5)
		return Vector3(p.x * 0.74, 0.07 * (1.0 - 4.0 * p.x * p.x) + 0.02 * sin(p.y * 14.0 + p.x * 5.0), p.y * 0.36)
	for x in 8:
		for z in 5:
			for c in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.add_vertex(at.call(x + c[0], z + c[1]))
	st.index()
	st.generate_normals()
	var cloth := MeshKit.fabric(Color(0.30, 0.29, 0.20))
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	_slider = MeshKit.add(self, st.commit(), cloth, Vector3(0, 0.80, 0.02))
	var steel := MeshKit.mat(Color(0.5, 0.5, 0.47), 0.35, 0.8)
	for x in [-0.35, 0.35]:
		for z in [-0.16, 0.16]:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.016
			ring.outer_radius = 0.028
			ring.rings = 12
			ring.ring_segments = 5
			MeshKit.add(_slider, ring, steel, Vector3(x, 0.0, z))


## Apuvarjo jää laahaamaan siiven taakse vetohihnansa päähän.
func _add_pilot_chute() -> void:
	_pilot = Node3D.new()
	_pilot.position = _surface(0.5, 0.55, true)
	add_child(_pilot)
	var tape := MeshKit.fabric(Color(0.34, 0.33, 0.24))
	var last := Vector3.ZERO
	for i in range(1, 7):
		var t := i / 6.0
		var p := Vector3(0.05 * sin(t * 7.0), 0.10 + 0.32 * t - 0.25 * t * t, 2.9 * t)
		MeshKit.rod(_pilot, last, p, 0.009, tape)
		last = p
	var cloth := MeshKit.fabric(Color(0.27, 0.28, 0.18))
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	MeshKit.add(_pilot, MeshKit.organic([[0.0, 0, 0, 0.02, 0.02], [0.18, 0, 0.01, 0.10, 0.07], [0.38, 0.01, 0, 0.20, 0.14], [0.52, 0, 0, 0.16, 0.12], [0.58, 0, 0, 0.03, 0.03]], 14, 3, 2.0, 0.03),
			cloth, last, Vector3(80, 0, 0))


## u = jänneväli 0..1, v = jänne 0..1, top = yläpinta
static func _surface(u: float, v: float, top: bool) -> Vector3:
	var a := (u - 0.5) * SPAN / HEIGHT * 0.92
	# Kantavat saumat vetävät kankaan alas, ja välissä kenno pullistuu ilmasta. Keskellä on kevyempi sauma.
	var bulge := 0.125 * pow(absf(sin(u * CELLS * PI)), 0.65) + 0.030 * pow(absf(sin(u * CELLS * TAU)), 0.7)
	bulge *= 1.0 - 0.7 * v * v
	var thick := 0.90 * sqrt(v + 0.10) * (1.0 - v)
	var r := HEIGHT + (thick + bulge if top else -bulge * 0.45)
	var chord := CHORD * (1.0 - 0.14 * pow(absf(u - 0.5) * 2.0, 3.0))
	# Etureunan ilma-aukot: alapinta alkaa hieman taaempaa
	var z := v if top else lerpf(0.035, 1.0, v)
	return Vector3(sin(a) * r, cos(a) * r - 0.25 * v, (z - 0.36) * chord)


static func _build_wing() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := CELLS * 12
	var nv := 14
	for top in [true, false]:
		for i in nu:
			for j in nv:
				var q := []
				for c in [[0, 0], [1, 0], [1, 1], [0, 1]]:
					var u := float(i + c[0]) / nu
					var v := pow(float(j + c[1]) / nv, 1.5)
					var p := _surface(u, v, top)
					# Normaali pinnan omista suunnista, jotta kangas kaartuu pehmeästi. Sauma jää taitteeksi.
					var mid := (i + 0.5) / nu
					var du := _surface(lerpf(u, mid, 0.5) + 0.0015, v, top) - _surface(lerpf(u, mid, 0.5) - 0.0015, v, top)
					var dv := _surface(u, minf(1.0, v + 0.01), top) - _surface(u, maxf(0.0, v - 0.01), top)
					var n := dv.cross(du).normalized()
					q.append([p, Vector2(u, v), n if top else -n])
				_quad(st, q, 0.0)
	# Kennojen väliseinät näkyvät ilma-aukoista, uloimmat ovat siiven päädyt
	for i in CELLS * 2 + 1:
		var u := float(i) / (CELLS * 2)
		var tip := i == 0 or i == CELLS * 2
		var out := Vector3(-1.0 if i == 0 else 1.0, 0, 0)
		for j in nv:
			var v0 := pow(float(j) / nv, 1.5)
			var v1 := pow(float(j + 1) / nv, 1.5)
			_quad(st, [[_surface(u, v0, true), Vector2(u, v0), out], [_surface(u, v1, true), Vector2(u, v1), out],
					[_surface(u, v1, false), Vector2(u, v1), out], [_surface(u, v0, false), Vector2(u, v0), out]], 0.0 if tip else 1.0)
			if tip and v1 < 0.9:
				# Vakautinpaneeli roikkuu siiven päädystä
				var drop := func(v: float) -> Vector3: return Vector3(out.x * 0.04, -0.55 * sin(PI * clampf(v / 0.9 + 0.12, 0.0, 1.0)), 0)
				_quad(st, [[_surface(u, v0, false), Vector2(u, v0), out], [_surface(u, v1, false), Vector2(u, v1), out],
						[_surface(u, v1, false) + drop.call(v1), Vector2(u - out.x * 0.05, v1), out], [_surface(u, v0, false) + drop.call(v0), Vector2(u - out.x * 0.05, v0), out]], 0.0)
	st.generate_tangents()
	return st.commit()


## Nelikulmio pisteistä [paikka, uv, normaali]. inside = 1 kennon sisäpinnoilla.
static func _quad(st: SurfaceTool, q: Array, inside: float) -> void:
	var out: Vector3 = q[0][2] + q[2][2]
	var flip: bool = (q[1][0] - q[0][0]).cross(q[2][0] - q[0][0]).dot(out) > 0.0
	for i in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
		st.set_normal(q[i][2])
		st.set_uv(q[i][1])
		st.set_uv2(Vector2(1, inside))
		st.add_vertex(q[i][0])


## Punokset haarautuvat vähän ennen kangasta, kuten oikeassa liitovarjossa.
static func _build_lines() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	for i in CELLS + 1:
		var u := float(i) / CELLS
		var side := -1.0 if u < 0.5 else 1.0
		for pair in [[0.05, 0.32], [0.60, 0.98]]:
			var v: float = (pair[0] + pair[1]) * 0.5
			var knot := Vector3(side * 0.20, 0.55, (v - 0.4) * 0.22)
			var ends := [_surface(u, pair[0], false), _surface(u, pair[1], false)]
			var fork: Vector3 = knot.lerp((ends[0] + ends[1]) * 0.5, 0.76)
			# Pitkä osuus jaetaan pätkiin, jotta punos voi kiertyä ja roikkua
			var parts := []
			for i2 in 10:
				for e in 2:
					var t := (i2 + e) / 10.0
					parts.append([knot.lerp(fork, t), 0.76 * t, v])
			for e in 2: parts.append_array([[fork, 0.76, v], [ends[e], 1.0, pair[e]]])
			for p in parts:
				st.set_uv(Vector2(u, p[2]))
				st.set_uv2(Vector2(p[1], 0))
				st.add_vertex(p[0])
	return st.commit()
