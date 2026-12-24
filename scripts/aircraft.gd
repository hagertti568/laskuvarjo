class_name Aircraft
extends Node3D
## C-130-tyyppinen nelimoottorinen kuljetuskone. Nokka -Z, lattia y = 0, ramppi alkaa kohdasta z = RAMP_Z.

const RAMP_Z := 5.0
const RAMP_LEN := 4.2
const EXIT_Z := RAMP_Z + RAMP_LEN
const FLOOR_FRONT := -9.5

var ramp_open := 0.0:
	set(v):
		ramp_open = v
		_update_ramp()
var _ramp: Node3D
var _door: Node3D
var _props: Array[Node3D] = []
var _lamps: Array[OmniLight3D] = []
var _signal: OmniLight3D
var _daylight: OmniLight3D
var _daylight_energy := 1.0
var _signal_red: MeshInstance3D
var _signal_green: MeshInstance3D
var _struts: Array[MeshInstance3D] = []


func _ready() -> void:
	_build_hull()
	_build_wings()
	_build_cabin()
	_build_ramp()
	set_signal(0)
	_update_ramp()


func _process(dt: float) -> void:
	for p in _props:
		p.rotate_z(dt * 47.0)


## 0 = pimeä, 1 = punainen, 2 = vihreä
func set_signal(state: int) -> void:
	_signal_red.visible = state == 1
	_signal_green.visible = state == 2
	_signal.light_color = Color(0.1, 1.0, 0.25) if state == 2 else Color(1.0, 0.08, 0.04)
	_signal.light_energy = [0.0, 0.9, 0.6][state]


## Matkustamon valot ja rampilta tuleva päivänvalo.
func set_lamps(color: Color, energy: float, sky: Color, sky_energy: float) -> void:
	_daylight.light_color = sky
	_daylight_energy = sky_energy
	for l in _lamps:
		l.light_color = color
		l.light_energy = energy


func _build_hull() -> void:
	var skin := MeshKit.hull(Color(0.36, 0.38, 0.36))
	var dark := MeshKit.mat(Color(0.03, 0.035, 0.04), 0.15, 0.4)
	MeshKit.add(self, MeshKit.loft([
		[-15.6, 0.62, 0.05, 0.05], [-15.4, 0.65, 0.42, 0.40], [-14.7, 0.75, 0.95, 0.90], [-13.6, 0.98, 1.45, 1.42],
		[-12.4, 1.22, 1.86, 1.86], [-11.0, 1.35, 2.12, 2.10], [-8.0, 1.35, 2.15, 2.15], [5.0, 1.35, 2.15, 2.15],
	]), skin)
	# Takarunko jää alta auki: aukko kapenee ylöspäin kuten oikeassa koneessa.
	MeshKit.add(self, MeshKit.loft([
		[5.0, 1.35, 2.15, 2.15, -39, 219], [7.0, 1.46, 2.10, 2.04, -39, 219], [9.2, 1.72, 1.94, 1.80, -36, 216],
		[11.6, 2.12, 1.56, 1.40, -30, 210], [14.0, 2.56, 1.00, 0.94, -30, 210], [16.4, 2.98, 0.24, 0.42, -60, 240],
	]), skin)
	var windows := MeshKit.loft([[-14.05, 0.90, 1.31, 1.27, 38, 142], [-13.1, 1.09, 1.68, 1.66, 34, 146], [-12.75, 1.17, 1.78, 1.77, 44, 136]])
	MeshKit.add(self, windows, dark)
	for s in [-1.0, 1.0]:
		var pod := MeshKit.loft([[-4.2, 0.1, 0.1, 0.1], [-3.4, 0.0, 0.40, 0.60], [-2.0, -0.05, 0.56, 0.78], [2.2, -0.05, 0.56, 0.78], [3.6, 0.0, 0.34, 0.45], [4.4, 0.2, 0.05, 0.05]], 16, false, s * 2.36)
		MeshKit.add(self, pod, skin)


func _build_wings() -> void:
	var skin := MeshKit.hull(Color(0.35, 0.37, 0.35), 1.0)
	var metal := MeshKit.mat(Color(0.09, 0.09, 0.09), 0.5, 0.5)
	var blur := StandardMaterial3D.new()
	blur.albedo_color = Color(0.12, 0.12, 0.12, 0.10)
	blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blur.cull_mode = BaseMaterial3D.CULL_DISABLED
	MeshKit.add(self, MeshKit.loft([[-5.4, 3.60, 0.3, 0.08], [-4.4, 3.78, 1.1, 0.32], [-1.0, 3.80, 1.2, 0.36], [1.4, 3.66, 0.7, 0.16], [2.2, 3.58, 0.1, 0.05]], 18), skin)
	for s in [-1.0, 1.0]:
		MeshKit.add(self, MeshKit.foil(Vector3(0, 3.88, -4.6), 4.9, Vector3(s * 20.2, 4.25, -3.7), 2.4, 0.075, Vector3.UP), skin)
		MeshKit.add(self, MeshKit.foil(Vector3(0, 3.62, 12.6), 3.3, Vector3(s * 8.0, 3.66, 14.1), 1.8, 0.06, Vector3.UP), skin)
		MeshKit.add(self, MeshKit.loft([[-4.6, 3.2, 0.04, 0.04], [-3.8, 3.2, 0.38, 0.38], [-0.5, 3.2, 0.38, 0.38], [0.8, 3.2, 0.04, 0.04]], 14, false, s * 7.6), skin)
		for x in [5.0, 10.2]:
			var nx: float = s * x
			MeshKit.add(self, MeshKit.loft([[-7.9, 3.45, 0.42, 0.42], [-7.4, 3.4, 0.58, 0.68], [-5.5, 3.4, 0.62, 0.78], [-3.0, 3.5, 0.55, 0.62], [-0.6, 3.6, 0.18, 0.2]], 18, false, nx), skin)
			var prop := Node3D.new()
			prop.position = Vector3(nx, 3.45, -8.05)
			add_child(prop)
			_props.append(prop)
			MeshKit.sphere(prop, 0.4, metal, Vector3.ZERO, Vector3(1, 1, 1.5))
			for i in 4:
				var hub := Node3D.new()
				hub.rotation_degrees.z = i * 90.0
				prop.add_child(hub)
				MeshKit.box(hub, Vector3(0.34, 1.75, 0.05), metal, Vector3(0, 1.15, 0), Vector3(0, 28, 0))
			MeshKit.cylinder(prop, 2.05, 2.05, 0.01, blur, Vector3.ZERO, Vector3(90, 0, 0), 32)
	MeshKit.add(self, MeshKit.foil(Vector3(0, 3.5, 9.6), 6.4, Vector3(0, 10.2, 13.6), 2.6, 0.045, Vector3.RIGHT), skin)
	MeshKit.add(self, MeshKit.foil(Vector3(0, 3.52, 5.0), 6.0, Vector3(0, 4.6, 11.0), 1.2, 0.03, Vector3.RIGHT), skin)


func _build_cabin() -> void:
	# Matkustamon pinnat eivät saa taivaan hajavaloa, joten hyppääjät piirtyvät vastavaloon.
	var liner := MeshKit.quilted(Color(0.215, 0.22, 0.195))
	liner.disable_ambient_light = true
	var rib := MeshKit.worn_metal(Color(0.11, 0.115, 0.105), 0.7, 0.3)
	rib.disable_ambient_light = true
	var floor_mat := MeshKit.worn_metal(Color(0.13, 0.13, 0.12), 0.55, 0.4, 0.8)
	floor_mat.disable_ambient_light = true
	var web := MeshKit.webbing(Color(0.30, 0.055, 0.04))
	web.disable_ambient_light = true
	var steel := MeshKit.mat(Color(0.30, 0.30, 0.29), 0.4, 0.7)
	steel.disable_ambient_light = true
	var crate := MeshKit.mat(Color(0.14, 0.15, 0.10), 0.8)
	crate.disable_ambient_light = true

	MeshKit.add(self, MeshKit.loft([[FLOOR_FRONT, 1.35, 1.98, 1.98, -43, 223], [5.0, 1.35, 1.98, 1.98, -43, 223], [7.0, 1.46, 1.96, 1.92, -41, 221],
			[9.2, 1.72, 1.82, 1.70, -38, 218], [11.6, 2.12, 1.45, 1.30, -32, 212], [14.0, 2.56, 0.92, 0.86, -32, 212]], 28, true), liner)
	MeshKit.cylinder(self, 2.0, 2.0, 0.1, liner, Vector3(0, 1.35, FLOOR_FRONT), Vector3(90, 0, 0), 28)
	MeshKit.box(self, Vector3(0.8, 1.9, 0.06), rib, Vector3(0, 0.95, FLOOR_FRONT + 0.1))
	MeshKit.box(self, Vector3(3.05, 0.12, RAMP_Z - FLOOR_FRONT), floor_mat, Vector3(0, -0.06, (RAMP_Z + FLOOR_FRONT) * 0.5))
	for i in 15:
		var z := FLOOR_FRONT + 0.6 + i * 1.0
		var ring := MeshKit.loft([[z, 1.35, 1.90, 1.90, -43, 223], [z + 0.09, 1.35, 1.90, 1.90, -43, 223]], 24, true)
		MeshKit.add(self, ring, rib)
	for s in [-1.0, 1.0]:
		MeshKit.box(self, Vector3(0.42, 0.05, 12.0), web, Vector3(s * 1.32, 0.45, -2.6))
		MeshKit.box(self, Vector3(0.03, 0.75, 12.0), web, Vector3(s * 1.60, 0.95, -2.6), Vector3(0, 0, s * -8))
		MeshKit.rod(self, Vector3(s * 1.12, 0.45, -8.6), Vector3(s * 1.12, 0.45, 3.4), 0.022, steel)
		for i in 9:
			MeshKit.rod(self, Vector3(s * 1.12, 0.0, -8.6 + i * 1.5), Vector3(s * 1.12, 0.45, -8.6 + i * 1.5), 0.016, steel)
		# Laukaisuvaijerit ja putkistoa katossa
		MeshKit.rod(self, Vector3(s * 0.75, 2.55, FLOOR_FRONT), Vector3(s * 0.75, 2.55, 6.4), 0.012, steel)
		MeshKit.rod(self, Vector3(s * 1.35, 2.62, FLOOR_FRONT), Vector3(s * 1.35, 2.62, 5.0), 0.045, rib)
		MeshKit.rod(self, Vector3(s * 1.62, 2.20, FLOOR_FRONT), Vector3(s * 1.62, 2.20, 7.5), 0.035, rib)
		MeshKit.rod(self, Vector3(s * 0.95, 0.012, FLOOR_FRONT), Vector3(s * 0.95, 0.012, RAMP_Z), 0.03, steel)
		for z in [4.1, 5.6]:
			MeshKit.capsule(self, 0.09, 0.55, crate, Vector3(s * 1.66, 1.55, z))
		MeshKit.box(self, Vector3(0.30, 0.55, 0.65), crate, Vector3(s * 1.52, 1.0, 4.85))
	# Turvavyö aukon yli, roikkuu hieman kuten referenssikuvassa
	for i in 8:
		var a := -1.0 + i * 0.25
		var b := a + 0.25
		MeshKit.box(self, Vector3(0.44, 0.05, 0.012), rib, Vector3((a + b) * 0.5 * 1.68, 1.02 + 0.10 * pow((a + b) * 0.5, 2.0), 4.62), Vector3(0, 0, (b * b - a * a) * 0.1 / 0.42 * 57.3)).visible = absf(a + b) > 1.0
	# Pölyinen ilma, jossa rampilta tulevat valonsäteet näkyvät
	var dust := FogVolume.new()
	dust.size = Vector3(4.2, 4.0, 19.0)
	dust.position = Vector3(0, 1.6, 0.6)
	var dm := FogMaterial.new()
	dm.density = 0.05
	dm.albedo = Color(0.8, 0.8, 0.78)
	dm.edge_fade = 0.2
	dust.material = dm
	add_child(dust)
	for z in [-7.5, -3.5, 0.5]:
		var l := OmniLight3D.new()
		l.position = Vector3(0, 2.75, z)
		l.omni_range = 7.5
		l.omni_attenuation = 1.3
		add_child(l)
		_lamps.append(l)
		MeshKit.box(self, Vector3(0.12, 0.05, 0.4), steel, Vector3(0, 3.18, z))
	_daylight = OmniLight3D.new()
	_daylight.position = Vector3(0, 1.9, 9.6)
	_daylight.omni_range = 13.0
	_daylight.omni_attenuation = 0.9
	_daylight.light_specular = 0.6
	add_child(_daylight)
	_signal = OmniLight3D.new()
	_signal.position = Vector3(1.35, 2.2, 5.0)
	_signal.omni_range = 4.5
	add_child(_signal)
	MeshKit.box(self, Vector3(0.10, 0.34, 0.20), rib, Vector3(1.66, 2.1, 5.15))
	_signal_red = MeshKit.sphere(self, 0.06, MeshKit.glow_mat(Color(1, 0.05, 0.02), 6.0), Vector3(1.60, 2.19, 5.15))
	_signal_green = MeshKit.sphere(self, 0.06, MeshKit.glow_mat(Color(0.05, 1, 0.15), 6.0), Vector3(1.60, 2.02, 5.15))


func _build_ramp() -> void:
	var plate := MeshKit.worn_metal(Color(0.13, 0.128, 0.115), 0.55, 0.4, 1.7)
	var seam := MeshKit.mat(Color(0.035, 0.035, 0.033), 0.8)
	var ring_mat := MeshKit.mat(Color(0.42, 0.42, 0.40), 0.35, 0.8)
	var skin := MeshKit.hull(Color(0.36, 0.38, 0.36))
	_ramp = Node3D.new()
	_ramp.position = Vector3(0, 0, RAMP_Z)
	add_child(_ramp)
	MeshKit.box(_ramp, Vector3(3.1, 0.14, RAMP_LEN), seam, Vector3(0, -0.085, RAMP_LEN * 0.5))
	MeshKit.box(_ramp, Vector3(3.1, 0.03, RAMP_LEN), skin, Vector3(0, -0.17, RAMP_LEN * 0.5))
	# Levyt, saumat ja kiinnitysrenkaat
	var cols := 6
	var rows := 7
	for c in cols:
		for r in rows:
			var x := -1.42 + (c + 0.5) * 2.84 / cols
			var z := 0.04 + (r + 0.5) * (RAMP_LEN - 0.08) / rows
			MeshKit.box(_ramp, Vector3(2.84 / cols - 0.035, 0.02, (RAMP_LEN - 0.08) / rows - 0.035), plate, Vector3(x, -0.008, z))
			if (c + r) % 2 == 0:
				var t := TorusMesh.new()
				t.inner_radius = 0.035
				t.outer_radius = 0.058
				t.rings = 14
				t.ring_segments = 6
				MeshKit.add(_ramp, t, ring_mat, Vector3(x, 0.006, z))
	for s in [-1.0, 1.0]:
		MeshKit.box(_ramp, Vector3(0.10, 0.10, RAMP_LEN), skin, Vector3(s * 1.52, 0.03, RAMP_LEN * 0.5))
		_struts.append(MeshKit.cylinder(self, 0.035, 0.035, 1.0, ring_mat, Vector3.ZERO))
		_struts.append(MeshKit.cylinder(self, 0.022, 0.022, 1.0, ring_mat, Vector3.ZERO))
	_door = Node3D.new()
	_door.position = Vector3(0, 1.80, 14.2)
	add_child(_door)
	MeshKit.box(_door, Vector3(1.9, 0.08, 4.9), skin, Vector3(0, 0, -2.45))


func _update_ramp() -> void:
	if _ramp == null:
		return
	var k := smoothstep(0.0, 1.0, ramp_open)
	_ramp.rotation_degrees.x = lerpf(-19.0, 0.0, k)
	_door.rotation_degrees.x = lerpf(-5.0, 5.0, k)
	_door.position.y = lerpf(1.80, 2.85, k)
	_daylight.light_energy = _daylight_energy * k
	var i := 0
	for s in [-1.0, 1.0]:
		var foot: Vector3 = _ramp.transform * Vector3(s * 1.5, 0.05, 2.5)
		MeshKit.place_rod(_struts[i], Vector3(s * 1.66, 1.75, 7.2), foot)
		MeshKit.place_rod(_struts[i + 1], Vector3(s * 1.62, 1.10, 5.3), foot)
		i += 2
