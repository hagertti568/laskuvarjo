class_name Helicopter
extends Aircraft
## Kuljetushelikopteri, jossa on kaksi roottoria ja peräramppi. Mallit: tools/build_vehicles.py.

const ROTORS := [Vector3(0, 3.95, -8.0), Vector3(0, 5.62, 6.9)]   ## Roottorien navat

var _hubs: Array[Node3D] = []


func _init() -> void:
	ramp_len = 3.0
	ramp_closed = -33.0
	floor_front = -5.1
	cargo_end = -4.05
	cargo_aisle = 0.42
	speed = 55.0
	head_room = 2.12
	lamp_z = [-3.0, 0.1, 3.2]
	signal_at = Vector3(1.40, 1.88, 5.15)
	strut_top = [Vector3(1.42, 1.72, 6.7), Vector3(1.50, 1.20, 6.0)]
	strut_foot = 2.1


func _process(dt: float) -> void:
	for i in _hubs.size(): _hubs[i].rotate_y(dt * (23.0 if i == 0 else -23.0))


func _build_model() -> void:
	var root: Node3D = preload("res://models/heli.glb").instantiate()
	add_child(root)
	paint(root)
	var rotor: MeshInstance3D = root.find_child("Rotor", true, false)
	rotor.get_parent().remove_child(rotor)
	var blur := StandardMaterial3D.new()
	blur.albedo_color = Color(0.10, 0.10, 0.10, 0.10)
	blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blur.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 2:
		var hub := Node3D.new()
		hub.position = ROTORS[i]
		hub.rotation.y = i * PI / 3.0
		add_child(hub)
		hub.add_child(rotor if i == 0 else rotor.duplicate())
		MeshKit.cylinder(hub, 7.9, 7.9, 0.01, blur, Vector3(0, 0.08, 0), Vector3.ZERO, 48)
		_hubs.append(hub)


## Pelin omat materiaalit mallin värinimien tilalle (helikopteri, vene ja laiva).
static func paint(root: Node3D) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var source: StandardMaterial3D = mi.mesh.surface_get_material(k)
			var m: Material
			match source.resource_name:
				"Hull", "HullDark", "Grey": m = MeshKit.hull(source.albedo_color)
				"GlowRed": m = MeshKit.glow_mat(Color(1.0, 0.06, 0.03), 4.0)
				"Lamp": m = MeshKit.glow_mat(Color(1.0, 0.95, 0.8), 3.0)
				"Glass": m = MeshKit.mat(Color(0.02, 0.028, 0.032), 0.06, 0.5)
				_: m = MeshKit.mat(source.albedo_color, source.roughness, source.metallic)
			mi.set_surface_override_material(k, m)


func _build_cabin() -> void:
	_fit_cabin(preload("res://models/heli_cabin.glb"), preload("res://models/heli_cabin_lamp.webp"), preload("res://models/heli_cabin_day.webp"))
	_label("OHJAAMO", Vector3(0, 2.12, -5.02), 0.0, 40)
	_label("ENSIAPU", Vector3(1.418, 0.95, 4.45), -90.0, 26)
	_build_lights()


## Helikopterissa ei ole yläluukkua. Ramppi saa pohjaansa rungon pellin.
func _build_door(_skin: Material) -> void:
	MeshKit.box(_ramp, Vector3(2.9, 0.10, ramp_len + 0.05), MeshKit.hull(Color(0.29, 0.31, 0.24)), Vector3(0, -0.20, ramp_len * 0.5))
