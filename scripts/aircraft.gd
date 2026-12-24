class_name Aircraft
extends Node3D
## C-130-kuljetuskone. Nokka -Z, lattia y = 0, ramppi alkaa kohdasta z = RAMP_Z.

const RAMP_Z := 5.0
const MODEL := preload("res://models/c130.glb")
const CABIN := preload("res://models/cabin.glb")
const LAMP_GAIN := 1.15
const DAY_GAIN := 0.5
const CABIN_LAYER := 2          ## Ruuman valo on laskettu valmiiksi, joten hyppääjien valot ohittavat tämän kerroksen

## Ruuman pintakuviot: [normaalikartta, korkeus, toisto metrillä, lian määrä]
const SURFACES := {
	Vinyl = ["folds", 0.8, 0.9, 0.8], Quilt = ["quilt", 0.95, 1.4, 0.8], Frame = ["grit", 0.10, 1.6, 0.55],
	Floor = ["floor", 0.9, 1.0, 0.5], Net = ["webbing", 0.7, 9.0, 0.5], Seat = ["weave", 0.8, 5.0, 0.6],
	Tube = ["grit", 0.10, 1.6, 0.5], Belt = ["webbing", 0.7, 7.0, 0.6], Duct = ["folds", 0.6, 2.2, 0.6],
	Steel = ["grit", 0.15, 1.6, 0.5], Tan = ["webbing", 0.6, 6.0, 0.6], Canvas = ["weave", 0.9, 5.0, 0.6],
	Green = ["grit", 0.22, 1.4, 0.7], Wood = ["grit", 0.45, 1.2, 0.8],
}

# Mitat, jotka vaihtuvat konetyypin mukaan (helicopter.gd)
var ramp_len := 4.2
var ramp_closed := -24.0        ## Rampin kulma kiinni (astetta)
var floor_front := -9.2
var cargo_end := -5.45          ## Kuorma on tämän etupuolella, istuimet takana
var cargo_aisle := 0.36         ## Käytävän puolileveys pelaajalle kuorman kohdalla
var speed := 90.0               ## Lentonopeus hypyn aikana (m/s)
var head_room := 2.45           ## Kameran ylin korkeus ruumassa
var lamp_z := [-7.5, -3.5, 0.5]
var signal_at := Vector3(1.66, 2.1, 5.15)
var strut_top := [Vector3(1.31, 1.62, 8.4), Vector3(1.36, 0.98, 7.3)]
var strut_foot := 3.3

var ramp_open := 0.0:
	set(v):
		ramp_open = v
		_update_ramp()
var _ramp: Node3D
var _ramp_model: MeshInstance3D
static var _materials := {}
var _door: Node3D
var _lamp_glow: StandardMaterial3D
var _props: Array[Node3D] = []
var _lamps: Array[OmniLight3D] = []
var _surfaces: Array[ShaderMaterial] = []
var fill: OmniLight3D            ## Heikko valo kameran vieressä, jotta hyppääjien varusteet erottuvat
var _signal: OmniLight3D
var _daylight: OmniLight3D
var _daylight_energy := 1.0
var _window_glow: StandardMaterial3D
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


## Rampin takareuna, josta hypätään.
func exit_z() -> float:
	return RAMP_Z + ramp_len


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
	_lamp_glow.emission = color
	_window_glow.emission = sky
	_window_glow.emission_energy_multiplier = sky_energy * 1.1
	for m in _surfaces: m.set_shader_parameter("lamp_light", color.srgb_to_linear() * energy * LAMP_GAIN)
	fill.light_color = color.lerp(Color(1.0, 0.86, 0.72), 0.45)
	fill.light_energy = 0.55
	for l in _lamps:
		l.light_color = color
		l.light_energy = energy * 3.2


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
		"Interior": m = MeshKit.worn_metal(Color(0.42, 0.44, 0.42), 0.7, 0.1)
		_: m = MeshKit.mat(Color(0.05, 0.05, 0.05), 0.6, 0.3)
	_materials[id] = m
	return m


static func _paint(texture: Texture2D) -> StandardMaterial3D:
	var m := MeshKit.mat(Color(0.62, 0.62, 0.60), 0.62, 0.1)
	m.albedo_texture = texture
	m.roughness_texture = TextureKit.grunge()
	return m


## Ruuma varusteineen ja valmiiksi laskettuine valoineen (tools/build_cabin.py).
func _build_cabin() -> void:
	_fit_cabin(CABIN, preload("res://models/cabin_lamp.webp"), preload("res://models/cabin_day.webp"))
	_label("HAPPI", Vector3(-1.44, 1.86, -0.75), 90.0, 20)
	_label("ENSIAPU", Vector3(1.340, 0.95, 3.66), -90.0, 26)
	_label("OHJAAMO", Vector3(0, 2.12, -9.0), 0.0, 40)
	for s in [-1.0, 1.0]:
		_label("LASKUVARJOT 4 KPL", Vector3(s * 0.604, 0.29, -7.96 if s < 0.0 else -6.2), -90.0 * s, 34)
	_build_lights()


func _fit_cabin(scene: PackedScene, lamp_map: Texture2D, day_map: Texture2D) -> void:
	var root: Node3D = scene.instantiate()
	add_child(root)
	_window_glow = MeshKit.glow_mat(Color.WHITE, 1.0)
	_lamp_glow = MeshKit.glow_mat(Color(1.0, 0.87, 0.70), 2.2)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.layers = CABIN_LAYER
		for k in mi.mesh.get_surface_count():
			mi.set_surface_override_material(k, _cabin_material(mi.mesh.surface_get_material(k), mi.name == "Pinnat", lamp_map, day_map))


func _build_lights() -> void:
	# Pölyinen ilma, jossa rampilta tulevat valonsäteet näkyvät
	var dust := FogVolume.new()
	dust.size = Vector3(4.2, 4.0, RAMP_Z + ramp_len + 1.0 - floor_front)
	dust.position = Vector3(0, 1.6, (RAMP_Z + ramp_len + 1.0 + floor_front) * 0.5)
	var dm := FogMaterial.new()
	dm.density = 0.018
	dm.albedo = Color(0.8, 0.8, 0.78)
	dm.edge_fade = 0.2
	dust.material = dm
	add_child(dust)
	for z in lamp_z:
		var l := OmniLight3D.new()
		l.position = Vector3(0, head_room + 0.3 if head_room > 2.3 else head_room, z)
		l.omni_range = 7.5
		l.omni_attenuation = 1.3
		l.light_cull_mask = ~CABIN_LAYER
		add_child(l)
		_lamps.append(l)
	fill = OmniLight3D.new()
	fill.omni_range = 5.5
	fill.omni_attenuation = 0.8
	fill.light_specular = 0.25
	fill.light_cull_mask = ~CABIN_LAYER
	add_child(fill)
	_daylight = OmniLight3D.new()
	_daylight.position = Vector3(0, 1.9, exit_z() + 0.4)
	_daylight.omni_range = 13.0
	_daylight.omni_attenuation = 0.9
	_daylight.light_specular = 0.6
	_daylight.light_cull_mask = ~CABIN_LAYER
	add_child(_daylight)
	_signal = OmniLight3D.new()
	_signal.position = signal_at + Vector3(-0.31, 0.1, -0.15)
	_signal.omni_range = 4.5
	add_child(_signal)
	MeshKit.box(self, Vector3(0.10, 0.34, 0.20), MeshKit.mat(Color(0.12, 0.12, 0.12)), signal_at)
	_signal_red = MeshKit.sphere(self, 0.06, MeshKit.glow_mat(Color(1, 0.05, 0.02), 6.0), signal_at + Vector3(-0.06, 0.09, 0))
	_signal_green = MeshKit.sphere(self, 0.06, MeshKit.glow_mat(Color(0.05, 1, 0.15), 6.0), signal_at + Vector3(-0.06, -0.08, 0))


func _cabin_material(source: StandardMaterial3D, mapped: bool, lamp_map: Texture2D, day_map: Texture2D) -> Material:
	var id := source.resource_name
	match id:
		"Lamp": return _lamp_glow
		"Window": return _window_glow
		"GlowRed": return MeshKit.glow_mat(Color(1.0, 0.10, 0.04), 1.6)
		"GlowGreen": return MeshKit.glow_mat(Color(0.2, 1.0, 0.35), 1.2)
	var look: Array = SURFACES.get(id, ["grit", 0.12, 1.5, 0.45])
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/cabin.gdshader")
	var bumps: Texture2D
	match look[0]:
		"floor": bumps = preload("res://models/cabin_floor_n.png")
		"folds": bumps = TextureKit.folds()
		"quilt": bumps = TextureKit.quilt()
		"weave": bumps = TextureKit.weave()
		"webbing": bumps = TextureKit.webbing()
		_: bumps = TextureKit.grit()
	var values := {paint = source.albedo_color, rough = source.roughness, metal = source.metallic, bumps = bumps, depth = look[1], repeat = look[2],
			dirt = look[3], mapped = mapped, planks = id == "Floor", grime = TextureKit.grunge(), floor_color = preload("res://models/cabin_floor.png"),
			lamp_map = lamp_map, day_map = day_map}
	for k in values: m.set_shader_parameter(k, values[k])
	_surfaces.append(m)
	return m


func _label(text: String, pos: Vector3, yaw: float, size: int) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = preload("res://fonts/otsikko.woff2")
	l.font_size = size
	l.outline_size = 0
	l.pixel_size = 0.0022
	l.modulate = Color(0.62, 0.60, 0.52)
	l.shaded = true
	l.double_sided = false
	l.position = pos
	l.rotation_degrees.y = yaw
	add_child(l)


func _build_ramp() -> void:
	var plate := MeshKit.worn_metal(Color(0.13, 0.128, 0.115), 0.55, 0.4, 1.7)
	var seam := MeshKit.mat(Color(0.035, 0.035, 0.033), 0.8)
	var ring_mat := MeshKit.mat(Color(0.42, 0.42, 0.40), 0.35, 0.8)
	var skin := MeshKit.hull(Color(0.36, 0.38, 0.36))
	_ramp = Node3D.new()
	_ramp.position = Vector3(0, 0, RAMP_Z)
	add_child(_ramp)
	if _ramp_model:
		_ramp_model.reparent(_ramp, false)
		_ramp_model.position = Vector3(0, -0.23, 0)
	MeshKit.box(_ramp, Vector3(2.5, 0.14, ramp_len), seam, Vector3(0, -0.085, ramp_len * 0.5))
	# Levyt, saumat ja kiinnitysrenkaat
	var cols := 6
	var rows := roundi(ramp_len / 0.6)
	for c in cols:
		for r in rows:
			var x := -1.18 + (c + 0.5) * 2.36 / cols
			var z := 0.04 + (r + 0.5) * (ramp_len - 0.08) / rows
			MeshKit.box(_ramp, Vector3(2.36 / cols - 0.035, 0.02, (ramp_len - 0.08) / rows - 0.035), plate, Vector3(x, -0.008, z))
			if (c + r) % 2 == 0:
				var t := TorusMesh.new()
				t.inner_radius = 0.035
				t.outer_radius = 0.058
				t.rings = 14
				t.ring_segments = 6
				MeshKit.add(_ramp, t, ring_mat, Vector3(x, 0.006, z))
	for s in [-1.0, 1.0]:
		MeshKit.box(_ramp, Vector3(0.10, 0.10, ramp_len), skin, Vector3(s * 1.25, 0.03, ramp_len * 0.5))
		_struts.append(MeshKit.cylinder(self, 0.035, 0.035, 1.0, ring_mat, Vector3.ZERO))
		_struts.append(MeshKit.cylinder(self, 0.022, 0.022, 1.0, ring_mat, Vector3.ZERO))
	_build_door(skin)


func _build_door(skin: Material) -> void:
	_door = Node3D.new()
	_door.position = Vector3(0, 2.62, 11.9)
	add_child(_door)
	MeshKit.box(_door, Vector3(2.0, 0.08, 3.1), skin, Vector3(0, 0, -1.55))


func _update_ramp() -> void:
	if _ramp == null:
		return
	var k := smoothstep(0.0, 1.0, ramp_open)
	_ramp.rotation_degrees.x = lerpf(ramp_closed, 0.0, k)
	if _door: _door.rotation_degrees.x = lerpf(-16.0, -1.0, k)
	_daylight.light_energy = _daylight_energy * k
	for m in _surfaces: m.set_shader_parameter("day_light", _daylight.light_color.lerp(Color.WHITE, 0.6).srgb_to_linear() * _daylight_energy * k * DAY_GAIN)
	var i := 0
	for s in [-1.0, 1.0]:
		var foot: Vector3 = _ramp.transform * Vector3(s * 1.22, 0.05, strut_foot)
		for k2 in 2: MeshKit.place_rod(_struts[i + k2], strut_top[k2] * Vector3(s, 1, 1), foot)
		i += 2
