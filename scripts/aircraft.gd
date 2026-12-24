class_name Aircraft
extends Node3D
## C-130-kuljetuskone. Nokka -Z, lattia y = 0, ramppi alkaa kohdasta z = RAMP_Z.

const RAMP_Z := 5.0
const RAMP_LEN := 4.2
const EXIT_Z := RAMP_Z + RAMP_LEN
const FLOOR_FRONT := -9.2
const MODEL := preload("res://models/c130.glb")

var ramp_open := 0.0:
	set(v):
		ramp_open = v
		_update_ramp()
var _ramp: Node3D
var _ramp_model: MeshInstance3D
static var _materials := {}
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
	_build_model()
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
	_material("Lamp").emission = color
	for l in _lamps:
		l.light_color = color
		l.light_energy = energy


## Runko, siivet, moottorit ja potkurit mallista (C-130 Transport, hjmediastudios, CC BY 3.0).
func _build_model() -> void:
	var root: Node3D = MODEL.instantiate()
	root.position.z = RAMP_Z
	add_child(root)
	var blur := StandardMaterial3D.new()
	blur.albedo_color = Color(0.12, 0.12, 0.12, 0.10)
	blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blur.cull_mode = BaseMaterial3D.CULL_DISABLED
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			mi.set_surface_override_material(k, _material(mi.mesh.surface_get_material(k).resource_name))
		if mi.name.begins_with("Prop"):
			_props.append(mi)
			MeshKit.cylinder(mi, 2.35, 2.35, 0.01, blur, Vector3.ZERO, Vector3(90, 0, 0), 32)
		elif mi.name == "Ramp":
			_ramp_model = mi


static func _material(id: String) -> Material:
	if _materials.has(id): return _materials[id]
	var m: StandardMaterial3D
	match id:
		"Fuselage": m = _paint(preload("res://models/c130_fuselage.png"))
		"Wings": m = _paint(preload("res://models/c130_wings.png"))
		"Engine": m = _paint(preload("res://models/c130_engine.png"))
		"Hull": m = MeshKit.worn_metal(Color(0.32, 0.34, 0.35), 0.6, 0.15, 0.5)
		"Dark Hull": m = MeshKit.mat(Color(0.06, 0.065, 0.07), 0.7)
		"Window": m = MeshKit.mat(Color(0.03, 0.035, 0.04), 0.08, 0.5)
		"Light": m = MeshKit.mat(Color(0.7, 0.7, 0.7), 0.15, 0.8)
		"Prop Tip": m = MeshKit.mat(Color(0.65, 0.50, 0.06), 0.6)
		"Red Light": m = MeshKit.glow_mat(Color(1.0, 0.06, 0.03), 3.0)
		"Green Light": m = MeshKit.glow_mat(Color(0.05, 1.0, 0.2), 3.0)
		"Lamp": m = MeshKit.glow_mat(Color(1.0, 0.87, 0.70), 0.35)
		"Strut":
			m = MeshKit.worn_metal(Color(0.20, 0.205, 0.19), 0.7, 0.2)
			m.disable_ambient_light = true
		"Interior":
			m = MeshKit.quilted(Color(0.235, 0.24, 0.215))
			m.uv1_scale = Vector3.ONE * 1.5
			m.normal_scale = 0.32
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.disable_ambient_light = true      # hyppääjät piirtyvät rampin vastavaloon
		"Interior Floor":
			m = MeshKit.worn_metal(Color(0.13, 0.13, 0.12), 0.55, 0.4, 0.8)
			m.disable_ambient_light = true
		_: m = MeshKit.mat(Color(0.05, 0.05, 0.05), 0.6, 0.3)
	_materials[id] = m
	return m


static func _paint(texture: Texture2D) -> StandardMaterial3D:
	var m := MeshKit.mat(Color(0.62, 0.62, 0.60), 0.62, 0.1)
	m.albedo_texture = texture
	m.roughness_texture = TextureKit.grunge()
	return m


func _build_cabin() -> void:
	# Matkustamon pinnat eivät saa taivaan hajavaloa, joten hyppääjät piirtyvät vastavaloon.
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

	# Mallin katosta puuttuu kaistale etuosasta
	MeshKit.box(self, Vector3(1.1, 0.04, 9.4), _material("Interior"), Vector3(0, 3.19, FLOOR_FRONT + 4.6))
	MeshKit.box(self, Vector3(0.8, 1.9, 0.06), rib, Vector3(0, 0.95, FLOOR_FRONT + 0.1))
	MeshKit.box(self, Vector3(3.05, 0.12, RAMP_Z - FLOOR_FRONT), floor_mat, Vector3(0, -0.064, (RAMP_Z + FLOOR_FRONT) * 0.5))
	for s in [-1.0, 1.0]:
		MeshKit.box(self, Vector3(0.42, 0.05, 12.0), web, Vector3(s * 1.32, 0.45, -2.6))
		MeshKit.box(self, Vector3(0.03, 0.75, 12.0), web, Vector3(s * 1.60, 0.95, -2.6), Vector3(0, 0, s * -8))
		MeshKit.rod(self, Vector3(s * 1.12, 0.45, -8.6), Vector3(s * 1.12, 0.45, 3.4), 0.022, steel)
		for i in 9:
			MeshKit.rod(self, Vector3(s * 1.12, 0.0, -8.6 + i * 1.5), Vector3(s * 1.12, 0.45, -8.6 + i * 1.5), 0.016, steel)
		# Laukaisuvaijerit ja putkistoa katossa
		MeshKit.rod(self, Vector3(s * 0.75, 2.55, FLOOR_FRONT), Vector3(s * 0.75, 2.55, 6.4), 0.012, steel)
		MeshKit.rod(self, Vector3(s * 1.35, 2.62, FLOOR_FRONT), Vector3(s * 1.35, 2.62, 5.0), 0.045, rib)
		MeshKit.rod(self, Vector3(s * 1.62, 2.20, FLOOR_FRONT), Vector3(s * 1.62, 2.20, 4.9), 0.035, rib)
		MeshKit.rod(self, Vector3(s * 0.95, 0.012, FLOOR_FRONT), Vector3(s * 0.95, 0.012, RAMP_Z), 0.03, steel)
		MeshKit.capsule(self, 0.09, 0.55, crate, Vector3(s * 1.58, 1.55, 4.1))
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
	_ramp_model.reparent(_ramp, false)
	_ramp_model.position = Vector3(0, -0.23, 0)
	MeshKit.box(_ramp, Vector3(2.5, 0.14, RAMP_LEN), seam, Vector3(0, -0.085, RAMP_LEN * 0.5))
	# Levyt, saumat ja kiinnitysrenkaat
	var cols := 6
	var rows := 7
	for c in cols:
		for r in rows:
			var x := -1.18 + (c + 0.5) * 2.36 / cols
			var z := 0.04 + (r + 0.5) * (RAMP_LEN - 0.08) / rows
			MeshKit.box(_ramp, Vector3(2.36 / cols - 0.035, 0.02, (RAMP_LEN - 0.08) / rows - 0.035), plate, Vector3(x, -0.008, z))
			if (c + r) % 2 == 0:
				var t := TorusMesh.new()
				t.inner_radius = 0.035
				t.outer_radius = 0.058
				t.rings = 14
				t.ring_segments = 6
				MeshKit.add(_ramp, t, ring_mat, Vector3(x, 0.006, z))
	for s in [-1.0, 1.0]:
		MeshKit.box(_ramp, Vector3(0.10, 0.10, RAMP_LEN), skin, Vector3(s * 1.25, 0.03, RAMP_LEN * 0.5))
		_struts.append(MeshKit.cylinder(self, 0.035, 0.035, 1.0, ring_mat, Vector3.ZERO))
		_struts.append(MeshKit.cylinder(self, 0.022, 0.022, 1.0, ring_mat, Vector3.ZERO))
	_door = Node3D.new()
	_door.position = Vector3(0, 2.62, 11.9)
	add_child(_door)
	MeshKit.box(_door, Vector3(2.0, 0.08, 3.1), skin, Vector3(0, 0, -1.55))


func _update_ramp() -> void:
	if _ramp == null:
		return
	var k := smoothstep(0.0, 1.0, ramp_open)
	_ramp.rotation_degrees.x = lerpf(-24.0, 0.0, k)
	_door.rotation_degrees.x = lerpf(-16.0, -1.0, k)
	_daylight.light_energy = _daylight_energy * k
	var i := 0
	for s in [-1.0, 1.0]:
		var foot: Vector3 = _ramp.transform * Vector3(s * 1.22, 0.05, 3.3)
		MeshKit.place_rod(_struts[i], Vector3(s * 1.31, 1.62, 8.4), foot)
		MeshKit.place_rod(_struts[i + 1], Vector3(s * 1.36, 0.98, 7.3), foot)
		i += 2
