class_name Soldier
extends Node3D
## Varustettu hyppääjä. Origo on lantiossa, kasvot -Z, jalkapohjat 0,95 m origon alapuolella.
## Raajat ovat nivelten ketjuja: olkapää-kyynärpää-ranne ja lonkka-polvi-nilkka.

const MODEL := preload("res://models/soldier.glb")
const HIP := 0.95
const UPPER_ARM := 0.29
const FOREARM := 0.25
const THIGH := 0.42
const SHIN := 0.42
const SHOULDER := Vector3(0.205, 0.435, 0.0)
const EYE := Vector3(0, 0.70, -0.09)         ## Silmät selkärangan koordinaateissa
const RUCK_JOINT := Vector3(0.0, 0.02, 0.15)
const HIP_JOINT := Vector3(0.095, -0.03, 0.0)

## Ohjauskahvan paikka selkärangan koordinaateissa: ylhäällä ja pohjaan vedettynä.
const TOGGLE_UP := Vector3(0.265, 0.81, -0.24)
const TOGGLE_DOWN := Vector3(0.26, 0.38, -0.36)
const TOGGLE_RING := Vector3(0.225, 1.02, 0.02)

## Mallin pinnat, jotka kuuluvat laskuvarjoon ja varusterepun kiinnitykseen
const PARACHUTE := ["container", "ruck", "tape", "rope", "handle", "steel"]

const POSES := {
	stand = {arm = Vector3(-0.04, 0, 0.17), fore = Vector3(0.24, 0, -0.05), leg = Vector3(0.02, 0, 0.05), shin = Vector3(-0.05, 0, 0), foot = 0.03, spine = -0.03, hand = 1.35, grip = 0.35},
	fall = {arm = Vector3(-0.10, 0, 1.75), fore = Vector3(0.10, 0, 1.30), leg = Vector3(-0.20, 0, 0.30), shin = Vector3(-0.90, 0, 0), foot = -0.6, spine = 0.20, hand = 0.2, grip = 0.10},
	track = {arm = Vector3(-0.30, 0, 0.55), fore = Vector3(-0.05, 0, 0.1), leg = Vector3(-0.05, 0, 0.13), shin = Vector3(-0.10, 0, 0), foot = -0.9, spine = -0.05, hand = 0.6, grip = 0.05},
	canopy = {arm = Vector3(0.10, 0, 2.60), fore = Vector3(0.25, 0, 0.35), leg = Vector3(0.24, 0, 0.07), shin = Vector3(-0.34, 0, 0), foot = -0.25, spine = 0.0, hand = 0.0, grip = 1.0},
	brake = {arm = Vector3(0.25, 0, 0.75), fore = Vector3(0.9, 0, 0.3), leg = Vector3(0.42, 0, 0.05), shin = Vector3(-0.52, 0, 0), foot = 0.05, spine = -0.05, hand = 0.0, grip = 1.0},
	leap = {arm = Vector3(0.55, 0, 1.15), fore = Vector3(0.55, 0, 0.35), leg = Vector3(0.45, 0, 0.12), shin = Vector3(-0.95, 0, 0), foot = -0.35, spine = 0.05, hand = 0.5, grip = 0.4},
	tuck = {arm = Vector3(0.85, 0, 0.22), fore = Vector3(0.80, 0, -0.25), leg = Vector3(1.95, 0, 0.16), shin = Vector3(-2.05, 0, 0), foot = -0.3, spine = -0.45, hand = 1.0, grip = 0.7},
	twist = {arm = Vector3(0.75, 0, 0.12), fore = Vector3(1.75, 0, -0.55), leg = Vector3(0.0, 0, 0.03), shin = Vector3(-0.12, 0, 0), foot = -0.7, spine = 0.02, hand = 0.9, grip = 0.7},
	back = {arm = Vector3(0.45, 0, 1.35), fore = Vector3(0.30, 0, 0.35), leg = Vector3(0.70, 0, 0.26), shin = Vector3(-0.95, 0, 0), foot = -0.1, spine = -0.18, hand = 0.2, grip = 0.10},
	dive = {arm = Vector3(-0.15, 0, 1.15), fore = Vector3(0.20, 0, 0.25), leg = Vector3(0.10, 0, 0.42), shin = Vector3(-0.30, 0, 0), foot = -0.7, spine = 0.05, hand = 0.3, grip = 0.05},
	sit = {arm = Vector3(-0.10, 0, 1.60), fore = Vector3(0.20, 0, 0.90), leg = Vector3(1.40, 0, 0.24), shin = Vector3(-1.45, 0, 0), foot = 0.05, spine = 0.02, hand = 0.2, grip = 0.10},
	bench = {arm = Vector3(0.42, 0, 0.10), fore = Vector3(0.62, 0, -0.10), leg = Vector3(1.42, 0, 0.13), shin = Vector3(-1.42, 0, 0), foot = 0.0, spine = 0.0, hand = 0.2, grip = 0.25},
	rise = {arm = Vector3(-0.15, 0, 0.16), fore = Vector3(0.70, 0, 0.0), leg = Vector3(1.00, 0, 0.10), shin = Vector3(-1.28, 0, 0), foot = 0.28, spine = -0.62, hand = 0.8, grip = 0.35},
	land = {arm = Vector3(0.4, 0, 0.35), fore = Vector3(0.7, 0, 0), leg = Vector3(0.75, 0, 0.10), shin = Vector3(-1.25, 0, 0), foot = 0.5, spine = -0.40, hand = 0.8, grip = 0.5},
}

var walk_speed := 0.0
var crouch := 0.0               ## 0 = pystyssä, 1 = kyykyssä
var _phase := 0.0
var _stride := 0.0              # kävelyn voimakkuus 0..1, pehmennetty
var _time := 0.0
var _fall_clock := 0.0          # jokaisella hyppääjällä oma rytmi
var _sway := [Vector2.ZERO, Vector2.ZERO]   # reiden ja säären poikkeama asennosta
var _spine: Node3D
var _head: Node3D
var _ruck: Node3D                # varustereppu lantion alla
var _arms: Array[Node3D] = []
var _fores: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _fingers: Array = [[], []]
var _legs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _toggles: Array[Node3D] = []
var _toggle_lines: Array[Node3D] = []
var _mask: Node3D
var _stick: Node3D               # valotikku kypärässä, vain omalla ryhmällä
var _floor_ruck: Node3D
var _skeleton: Skeleton3D
var _head_mesh: MeshInstance3D
var _bones := {}               # luun numero -> nivel
var _parachute_parts: Array = []   # [verkko, pinta, materiaali]
var _look_parts: Array = []        # pinnat, joiden väri tulee varustevalikosta
var weapon: Node3D
var weapon_id := "ei"
static var _hidden: StandardMaterial3D
static var _meshes := {}
static var _materials := {}

var has_mask := false:
	set(v):
		has_mask = v
		if _mask: _mask.visible = v

## Istuessa varustereppu on lattialla jalkojen välissä, ei hyppääjän alla.
var sitting := false:
	set(v):
		sitting = v
		if _floor_ruck: _floor_ruck.visible = v

## Ensimmäisen persoonan kuvassa oma pää piilotetaan kameran edestä.
var head_visible := true:
	set(v):
		head_visible = v
		if _head: _head.visible = v
		if _head_mesh: _head_mesh.visible = v


func _ready() -> void:
	_time = randf() * 10.0
	_phase = randf() * TAU
	_fall_clock = randf() * 20.0
	process_priority = 100          # luut päivitetään, kun peli on ensin kääntänyt nivelet
	var black := MeshKit.mat(Color(0.03, 0.03, 0.03), 0.75)
	var strap := MeshKit.fabric(Color(0.09, 0.09, 0.07), 9.0)
	_build_model()
	_build_torso()
	_build_head(black, strap)
	for i in 2:
		_build_arm(i)
		_build_leg(i)
	_bind_bones()
	pose("stand", 1.0)
	show_toggles(false)


## Hahmon malli: vartalo ja varusteet samassa verkossa, jota pelin nivelet liikuttavat luiden kautta.
func _build_model() -> void:
	var root: Node3D = MODEL.instantiate()
	add_child(root)
	_skeleton = root.find_children("*", "Skeleton3D", true, false)[0]
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var id := mi.mesh.surface_get_material(k).resource_name
			mi.set_surface_override_material(k, _material(id))
			if id in PARACHUTE: _parachute_parts.append([mi, k, _material(id)])
			if id in ["uniform", "camogear", "tan"]: _look_parts.append([mi, k, id])
		mi.custom_aabb = AABB(Vector3(-1.2, -1.4, -1.2), Vector3(2.4, 2.8, 2.4))
		if mi.name == "HeadMesh": _head_mesh = mi


## Mallin pinnat. Väri kerrotaan verkkoon lasketulla varjostuksella, joka tummentaa kolot.
static func _material(id: String) -> Material:
	if _materials.has(id): return _materials[id]
	var m: StandardMaterial3D
	match id:
		"uniform":
			m = MeshKit.fabric(Color.WHITE, 1.25)
			m.albedo_color = Color.WHITE
			m.albedo_texture = preload("res://models/soldier_camo.png")
		"camogear": m = MeshKit.fabric(Color(0.215, 0.215, 0.145), 7.0)
		"strap": m = MeshKit.fabric(Color(0.200, 0.190, 0.130), 12.0)
		"container": m = MeshKit.fabric(Color(0.205, 0.205, 0.135), 9.0)
		"ruck": m = MeshKit.fabric(Color(0.265, 0.245, 0.165), 7.0)
		"tape": m = MeshKit.webbing(Color(0.300, 0.285, 0.190))
		"rope": m = MeshKit.fabric(Color(0.42, 0.39, 0.28), 14.0)
		"steel": m = MeshKit.mat(Color(0.50, 0.50, 0.46), 0.42, 0.35)
		"handle": m = MeshKit.fabric(Color(0.52, 0.045, 0.03), 12.0)
		"tan": m = MeshKit.worn_metal(Color(0.230, 0.215, 0.155), 0.65, 0.0, 6.0)
		"hood": m = MeshKit.fabric(Color(0.115, 0.115, 0.090), 9.0)
		"glove": m = MeshKit.fabric(Color(0.100, 0.100, 0.082), 14.0)
		"glovepad": m = MeshKit.mat(Color(0.075, 0.075, 0.060), 0.7)
		"rubber": m = MeshKit.fabric(Color(0.060, 0.056, 0.048), 10.0)
		"lens": m = MeshKit.mat(Color(0.030, 0.034, 0.038), 0.10, 0.55)
		"screen": m = MeshKit.glow_mat(Color(0.35, 0.50, 0.32), 0.25)
		_: m = MeshKit.worn_metal(Color(0.050, 0.050, 0.047), 0.6, 0.0, 8.0)
	m.uv1_triplanar = false
	m.vertex_color_use_as_albedo = true
	_materials[id] = m
	return m


func _build_torso() -> void:
	_spine = _joint(self, Vector3(0, 0.06, 0))
	_ruck = _joint(self, RUCK_JOINT)
	_floor_ruck = preload("res://models/ruck.glb").instantiate()
	add_child(_floor_ruck)
	_floor_ruck.visible = false
	for mi: MeshInstance3D in _floor_ruck.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			mi.set_surface_override_material(k, _material(mi.mesh.surface_get_material(k).resource_name))


func _build_head(black: Material, strap: Material) -> void:
	_head = _joint(_spine, Vector3(0, 0.53, 0))
	# Pieni valotikku kypärän takana, josta ryhmä erottuu yöllä
	_stick = MeshKit.capsule(_head, 0.005, 0.042, MeshKit.glow_mat(Color(0.25, 1.0, 0.35), 1.3), Vector3(0, 0.155, 0.135), Vector3(0, 0, 90))
	_mask = _joint(_head, Vector3(0, 0, -0.012))
	_shape(_mask, "mask", [[0.128, 0, -0.106, 0.014, 0.018], [0.110, 0, -0.106, 0.042, 0.036], [0.080, 0, -0.103, 0.052, 0.046], [0.046, 0, -0.090, 0.040, 0.036], [0.034, 0, -0.084, 0.01, 0.01]], black, 16)
	MeshKit.cylinder(_mask, 0.020, 0.022, 0.03, strap, Vector3(0, 0.080, -0.152), Vector3(90, 0, 0))
	var hose := [Vector3(0.0, 0.060, -0.140), Vector3(-0.02, 0.0, -0.185), Vector3(-0.06, -0.09, -0.215), Vector3(-0.13, -0.20, -0.215), Vector3(-0.185, -0.32, -0.13)]
	for i in hose.size() - 1:
		MeshKit.rod(_mask, hose[i], hose[i + 1], 0.014, black)
		MeshKit.sphere(_mask, 0.014, black, hose[i + 1])
	_mask.visible = has_mask


func _build_arm(i: int) -> void:
	var s := -1.0 if i == 0 else 1.0
	var tag := "_l" if i == 0 else "_r"
	var arm := _joint(_spine, SHOULDER * Vector3(s, 1, 1))
	var fore := _joint(arm, Vector3(0, -UPPER_ARM, 0))
	var hand := _joint(fore, Vector3(0, -FOREARM, 0))
	# Sormien nivelet otetaan mallista: jokaisella on lepoasento, jota koukistus kääntää.
	for f in 5:
		var rest_hand := _rest("hand" + tag)
		var rest_a := _rest("f%da%s" % [f, tag])
		var rest_b := _rest("f%db%s" % [f, tag])
		var a := _joint(_pivot(hand, rest_hand.affine_inverse() * rest_a), Vector3.ZERO)
		var b := _joint(_pivot(a, rest_a.affine_inverse() * rest_b), Vector3.ZERO)
		_fingers[i].append([a, b])
	# Ohjauskahva kämmenessä ja jarrupuna siitä kantohihnan renkaaseen
	var toggle := _joint(hand, Vector3(0, -0.070, -0.038))
	var webbing := MeshKit.mat(Color(0.85, 0.62, 0.08), 0.85)
	MeshKit.capsule(toggle, 0.011, 0.135, webbing, Vector3.ZERO, Vector3(0, 0, 90))
	for x in [-1.0, 1.0]:
		MeshKit.rod(toggle, Vector3(x * 0.058, 0, 0), Vector3(0, -0.085, 0.006), 0.0065, webbing)
	_toggles.append(toggle)
	_toggle_lines.append(MeshKit.cylinder(_spine, 0.0018, 0.0018, 1.0, MeshKit.mat(Color(0.80, 0.79, 0.70), 0.8), Vector3.ZERO, Vector3.ZERO, 6))
	_arms.append(arm)
	_fores.append(fore)
	_hands.append(hand)


func _build_leg(i: int) -> void:
	var leg := _joint(self, HIP_JOINT * Vector3(-1.0 if i == 0 else 1.0, 1, 1))
	var shin := _joint(leg, Vector3(0, -THIGH, 0))
	_legs.append(leg)
	_shins.append(shin)
	_feet.append(_joint(shin, Vector3(0, -SHIN, 0)))


func _rest(id: String) -> Transform3D:
	return _skeleton.get_bone_global_rest(_skeleton.find_bone(id))


func _pivot(parent: Node3D, t: Transform3D) -> Node3D:
	var n := Node3D.new()
	n.transform = t
	parent.add_child(n)
	return n


## Mikä nivel liikuttaa mitäkin luuta. Mallin luilla ei ole keskinäistä hierarkiaa.
func _bind_bones() -> void:
	var links := {hips = self, spine = _spine, head = _head, ruck = _ruck}
	for i in 2:
		var tag := "_l" if i == 0 else "_r"
		links.merge({"arm" + tag: _arms[i], "fore" + tag: _fores[i], "hand" + tag: _hands[i], "leg" + tag: _legs[i], "shin" + tag: _shins[i], "foot" + tag: _feet[i]})
		for f in 5:
			links["f%da%s" % [f, tag]] = _fingers[i][f][0]
			links["f%db%s" % [f, tag]] = _fingers[i][f][1]
	for id in links:
		_bones[_skeleton.find_bone(id)] = links[id]


func _process(dt: float) -> void:
	_fall_clock += dt
	if not is_visible_in_tree(): return
	# Taakse heilahtava reisi työntää varustereppua edellään, muuten se roikkuu suorassa
	var back := minf(0.0, minf(_legs[0].rotation.x, _legs[1].rotation.x))
	_ruck.rotation.x = lerpf(_ruck.rotation.x, back * 0.75, 1.0 - exp(-dt * 14.0))
	_ruck.scale = Vector3.ONE * (0.001 if sitting else 1.0)
	_floor_ruck.position = Vector3(0, -hip_height() + 0.005, -0.50)
	var inv := global_transform.affine_inverse()
	for b in _bones:
		_skeleton.set_bone_pose(b, inv * _bones[b].global_transform)


func _shape(parent: Node3D, id: String, sections: Array, material: Material, seg := 16, wrinkle := 0.0, power := 2.0) -> void:
	if not _meshes.has(id):
		_meshes[id] = MeshKit.organic(sections, seg, 5, power, wrinkle)
	MeshKit.add(parent, _meshes[id], material)


func _joint(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


# --- Asennot ---------------------------------------------------------------

## Kääntää nivelen kohti asentoa. k = 1 vaihtaa heti.
func _turn(n: Node3D, euler: Vector3, k: float) -> void:
	n.quaternion = n.quaternion.slerp(Quaternion.from_euler(euler), clampf(k, 0.0, 1.0))


func pose(id: String, k: float, blend_to := "", blend := 0.0) -> void:
	var p: Dictionary = POSES[id]
	var q: Dictionary = POSES[blend_to] if blend_to != "" else p
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var side := Vector3(1, s, s)
		_turn(_arms[i], p.arm.lerp(q.arm, blend) * side, k)
		_turn(_fores[i], p.fore.lerp(q.fore, blend) * side, k)
		_turn(_hands[i], Vector3(0, s * lerpf(p.hand, q.hand, blend), 0), k)
		_grip(i, lerpf(p.grip, q.grip, blend), k)
		_turn(_legs[i], (p.leg.lerp(q.leg, blend) + Vector3(_sway[i].x, 0, 0)) * side, k)
		_turn(_shins[i], (p.shin.lerp(q.shin, blend) + Vector3(_sway[i].y, 0, 0)) * side, k)
		_turn(_feet[i], Vector3(lerpf(p.foot, q.foot, blend), 0, 0), k)
	_turn(_spine, Vector3(lerpf(p.spine, q.spine, blend), 0, 0), k)


## Sormet: 0 = suorana, 1 = nyrkissä kahvan ympärillä.
func _grip(i: int, amount: float, k: float) -> void:
	for f in 4:
		_turn(_fingers[i][f][0], Vector3(0.12 + amount * (1.30 + f * 0.04), 0, 0), k)
		_turn(_fingers[i][f][1], Vector3(0.15 + amount * 1.45, 0, 0), k)
	_turn(_fingers[i][4][0], Vector3(amount * 0.55, 0, 0), k)
	_turn(_fingers[i][4][1], Vector3(amount * 0.70, 0, 0), k)


## Kävely, juoksu ja paikallaan seisominen. Askelpituus seuraa nopeutta, joten jalat eivät luista.
func animate_walk(dt: float) -> void:
	_time += dt
	_stride = lerpf(_stride, clampf(walk_speed / 0.8, 0.0, 1.0), 1.0 - exp(-dt * 8.0))
	var run := smoothstep(2.2, 4.0, walk_speed)
	var swing := lerpf(lerpf(0.20, 0.42, clampf(walk_speed / 1.9, 0.0, 1.0)), 0.62, run)
	_phase = fmod(_phase + dt * walk_speed * TAU / (4.0 * (THIGH + SHIN) * sin(swing)), TAU)
	var k := 1.0 - exp(-dt * 25.0)
	var idle := 1.0 - _stride
	var breath := sin(_time * 1.7)
	var stand: Dictionary = POSES.stand
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var ph := _phase + (0.0 if i == 0 else PI)
		# Jalka heilahtaa eteen, kun cos > 0. Polvi koukistuu heilahduksen alussa.
		var hip := sin(ph) * swing * _stride + 0.04 * _stride
		var lift := pow(maxf(0.0, cos(ph + 0.45)), 1.4)
		var knee := 0.06 + (0.10 + lift * lerpf(0.85, 1.35, run)) * _stride
		var push := maxf(0.0, sin(ph + PI * 0.92)) * maxf(0.0, -cos(ph)) * 0.55 * _stride
		hip = hip * (1.0 - 0.25 * crouch) + 0.80 * crouch
		knee += 1.25 * crouch
		_turn(_legs[i], Vector3(hip + 0.02, 0, s * (0.045 + 0.10 * crouch)), k)
		_turn(_shins[i], Vector3(-knee, 0, 0), k)
		_turn(_feet[i], Vector3(clampf(knee - hip, -0.35, 0.45 + 0.35 * crouch) * (1.0 - lift * 0.6) - push, -s * 0.08, 0), k)
		# Käsi heilahtaa rauhallisesti vastakkaisen jalan tahdissa, kyynärpää hieman koukussa.
		var arm_swing := -sin(ph) * lerpf(0.20, 0.42, run) * _stride
		_turn(_arms[i], Vector3(stand.arm.x + arm_swing, 0, s * (0.17 + 0.008 * breath)), k)
		_turn(_fores[i], Vector3(0.24 + _stride * lerpf(0.12, 0.95, run) + maxf(0.0, arm_swing) * 0.5, 0, -s * 0.05), k)
		_turn(_hands[i], Vector3(0, s * 1.35, 0), k)
		_grip(i, 0.35 + 0.3 * run, k)
	# Yläkroppa kiertyy kevyesti lantiota vastaan.
	var twist := sin(_phase) * 0.07 * _stride
	_turn(_spine, Vector3(-0.03 - 0.62 * crouch - 0.05 * _stride - 0.14 * run + 0.008 * breath, twist, cos(_phase) * 0.015 * _stride + sin(_time * 0.5) * 0.010 * idle), k)


## Molemmat kädet työssä edessä: varjon keräys tai laitteen kiinnitys.
func work(t: float, k: float) -> void:
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		_reach(i, Vector3(s * 0.14 + 0.05 * sin(t * 4.0 + i * 2.0), 0.24 + 0.07 * sin(t * 5.3 + i * 1.7), -0.42), Vector3(s, -1.0, 0.2), k)
		_grip(i, 0.55 + 0.4 * sin(t * 6.0 + i), k)


## Laskuvarjon reppu, varavarjo ja kantolaite pois. Vartijoilla niitä ei ole lainkaan.
func drop_parachute(off := true) -> void:
	crouch = 0.0
	if _hidden == null:
		_hidden = StandardMaterial3D.new()
		_hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_hidden.albedo_color = Color(0, 0, 0, 0)
	for k in _parachute_parts: k[0].set_surface_override_material(k[1], _hidden if off else k[2])


## Vartija: tummempi maastopuku ilman hyppyvarusteita.
func make_guard() -> void:
	drop_parachute()
	set_look(TextureKit.grime(), Color(0.11, 0.115, 0.12), Color(0.10, 0.105, 0.11), Color(0.17, 0.19, 0.22))
	arm("karbiini", true)
	_stick.visible = false


## Panttivanki: siviilivaatteet ja huppu päässä, ei varusteita.
func make_captive() -> void:
	drop_parachute()
	_stick.visible = false
	var shirt := MeshKit.fabric(Color(0.55, 0.53, 0.48), 3.0)
	var sack := MeshKit.fabric(Color(0.30, 0.25, 0.17), 7.0)
	var skin := MeshKit.mat(Color(0.52, 0.36, 0.27), 0.7)
	for m in [shirt, sack, skin]:
		m.uv1_triplanar = false
		m.vertex_color_use_as_albedo = true
	for mi: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			match mi.mesh.surface_get_material(k).resource_name:
				"uniform": mi.set_surface_override_material(k, shirt)
				"hood": mi.set_surface_override_material(k, sack)
				"glove", "glovepad": mi.set_surface_override_material(k, skin)
				"rubber": pass
				_: mi.set_surface_override_material(k, _hidden)


## Kädet sidottuina selän takana.
func tied() -> void:
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		_reach(i, Vector3(s * 0.05, 0.02, 0.20), Vector3(s, -0.4, 0.6), 1.0)


## Maastopuvun kuvio sekä liivin ja kypärän väri. tint kertoo puvun kuvion värin.
func set_look(cloth: Texture2D, gear: Color, helmet: Color, tint := Color.WHITE) -> void:
	for k in _look_parts:
		var m: StandardMaterial3D = _material(k[2]).duplicate()
		match k[2]:
			"uniform":
				m.albedo_texture = cloth
				m.albedo_color = tint
			"camogear": m.albedo_color = gear
			"tan": m.albedo_color = helmet
		k[0].set_surface_override_material(k[1], m)


# --- Ase -------------------------------------------------------------------

func arm(id: String, torch := false) -> void:
	if weapon: weapon.queue_free()
	weapon = null
	weapon_id = id
	if id == "ei": return
	weapon = WeaponKit.build(id, torch)
	_spine.add_child(weapon)
	sling()


## Hypyn ajaksi pitkä ase on kyljellä piippu alaspäin ja pistooli lonkalla.
func sling() -> void:
	if weapon == null: return
	weapon.top_level = false
	var down := Basis(Vector3.RIGHT, -PI * 0.5)
	if weapon_id == "pistooli": weapon.transform = Transform3D(down * Basis(Vector3.BACK, PI), Vector3(0.215, 0.0, 0.01))
	else: weapon.transform = Transform3D(Basis(Vector3.BACK, 0.06) * down, Vector3(-0.235, 0.42, 0.13))


## Ase käsissä. raise: 0 = piippu alhaalla, 1 = tähtäys. pitch = tähtäyksen korkeuskulma.
## eyes = ensimmäinen persoona: ase seuraa katsetta, ja tähtäin nousee silmän eteen. Kutsu animate_walk-kutsun jälkeen.
func hold_weapon(raise: float, pitch := 0.0, eyes := false) -> void:
	var k := 1.0
	if weapon == null: return
	weapon.top_level = false
	var short := weapon_id == "pistooli"
	var low := Vector3(0.05, 0.17, -0.34) if short else Vector3(0.12, 0.20, -0.20)
	var high := Vector3(0.05, 0.53, -0.47) if short else Vector3(0.095, 0.50, -0.27)
	var turn := Basis(Vector3.UP, lerpf(0.10 if short else 0.55, 0.0, raise)) * Basis(Vector3.RIGHT, lerpf(-0.70, pitch, raise))
	if eyes:
		var tilt := Basis(Vector3.RIGHT, pitch)
		turn = tilt * Basis(Vector3.UP, 0.05 * (1.0 - raise))
		low = Vector3(0.10, -0.17, -0.42) if short else Vector3(0.105, -0.205, -0.27)
		high = Vector3(0.0, -0.066, -0.50) if short else Vector3(0.0, -0.112, -0.30)
		weapon.transform = Transform3D(_spine.basis.inverse() * turn, EYE + _spine.basis.inverse() * tilt * low.lerp(high, raise))
	else: weapon.transform = Transform3D(_spine.basis.inverse() * turn, low.lerp(high, raise))
	var grip: Vector3 = weapon.get_node("Grip").position
	_reach(1, weapon.transform * Vector3(0.010, -0.035, 0.085), Vector3(0.40, -1.0, 0.25), k)
	_reach(0, weapon.transform * (grip + (Vector3(-0.03, -0.02, 0.075) if short else Vector3(-0.045, -0.065, 0.115))), Vector3(-0.35, -1.0, 0.1), k)
	_grip(1, 0.72, k)
	_grip(0, 0.62, k)


func muzzle() -> Vector3:
	return weapon.get_node("Muzzle").global_position


## Kaatunut vartija: ase putoaa viereen maahan.
func drop_weapon(at: Transform3D) -> void:
	if weapon == null: return
	weapon.top_level = true
	weapon.global_transform = at


## Lantion korkeus maasta niin, että alempi jalka koskettaa lattiaa.
func hip_height() -> float:
	var low := 0.0
	for i in 2:
		var a := _legs[i].rotation.x
		low = maxf(low, THIGH * cos(a) + SHIN * cos(a + _shins[i].rotation.x))
	return low - HIP_JOINT.y + (HIP - THIGH - SHIN + HIP_JOINT.y)


## Kädet ohjauskahvoilla: 0 = ylhäällä, 1 = vedetty pohjaan. Kädet liikkuvat toisistaan riippumatta.
func hold_toggles(left: float, right: float, k: float) -> void:
	show_toggles(true)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var pull := clampf(left if i == 0 else right, 0.0, 1.0)
		var target := TOGGLE_UP.lerp(TOGGLE_DOWN, pull)
		target.x += 0.05 * sin(pull * PI)
		_reach(i, target * Vector3(s, 1, 1), Vector3(s * 0.55, -1.0, 0.1), k)
		_grip(i, 1.0, k)
		var grip_point := _spine.global_transform.affine_inverse() * (_toggles[i].global_transform * Vector3(0, -0.085, 0.006))
		MeshKit.place_rod(_toggle_lines[i], grip_point, TOGGLE_RING * Vector3(s, 1, 1))


## Kiertyneiden punosten alla: kädet levittävät kantohihnoja ja jalat potkivat kierrettä auki.
func untwist(t: float, effort: float, k: float) -> void:
	for i in 2:
		var beat := sin(t * 5.5 + i * PI) * effort
		_sway[i] = Vector2(0.55 * beat + 0.15 * effort, -0.75 * maxf(0.0, -beat))
	pose("canopy", k)
	_sway = [Vector2.ZERO, Vector2.ZERO]
	show_toggles(false)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		_reach(i, Vector3(s * 0.17, 0.92, -0.05), Vector3(s, -0.6, -0.3), k)
		_grip(i, 1.0, k)


## Vapaapudotus: kädet pään sivuilla ilmavirtaa vasten, liu'ussa taakse lantiolle.
## Vapaapudotus vatsallaan: hyppääjä hakee tasapainoa, joten kädet ja jalat eivät ole symmetrisesti.
func free_fall(track: float, turn: float, k: float) -> void:
	var t := _fall_clock
	var loose := 1.0 - track
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		_sway[i] = Vector2(0.20 * sin(t * 0.37 + i * 2.2) + 0.10 * s, -0.42 * (0.5 + 0.5 * sin(t * 0.51 + i * 1.9)) - 0.12 * s) * loose
	pose("fall", k, "track", track)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		# Toinen käsi ojentuu pitkälle, toinen pysyy koukussa. Käännöksessä sisäkäsi painuu alas.
		var w := smoothstep(0.15, 0.85, 0.5 + 0.5 * sin(t * 0.42 + i * 2.4 + 1.2))
		var box := Vector3(0.37, 0.78, -0.15).lerp(Vector3(0.63, 0.60, -0.17), w)
		box.z -= maxf(0.0, turn * s) * 0.22
		_reach(i, box.lerp(Vector3(0.40, -0.04, 0.02), track) * Vector3(s, 1, 1), Vector3(s, -0.15, 0.1), k)
	_sway = [Vector2.ZERO, Vector2.ZERO]


## Kahden luun käänteiskinematiikka: ranne pisteeseen target (selkärangan koordinaateissa).
func _reach(i: int, target: Vector3, elbow_hint: Vector3, k: float) -> void:
	var from := _arms[i].position
	var d := target - from
	var dist := clampf(d.length(), 0.08, (UPPER_ARM + FOREARM) * 0.995)
	var dir := d.normalized()
	var along := (UPPER_ARM * UPPER_ARM - FOREARM * FOREARM + dist * dist) / (2.0 * dist)
	var out := sqrt(maxf(0.0, UPPER_ARM * UPPER_ARM - along * along))
	var bend := (elbow_hint - dir * elbow_hint.dot(dir)).normalized()
	var elbow := dir * along + bend * out
	var upper := _bone(elbow.normalized())
	var lower := _bone((dir * dist - elbow).normalized())
	_arms[i].quaternion = _arms[i].quaternion.slerp(upper.get_rotation_quaternion(), k)
	_fores[i].quaternion = _fores[i].quaternion.slerp((upper.inverse() * lower).get_rotation_quaternion(), k)
	_turn(_hands[i], Vector3.ZERO, k)


## Käsimerkki asennon päälle. amount = 0..1, phase = liikkeen vaihe.
func gesture(id: String, amount: float, phase := 0.0) -> void:
	if amount <= 0.001: return
	match id:
		"one":          # yksi sormi pystyssä
			_reach(1, Vector3(0.33, 0.80, -0.24), Vector3(0.8, -1.0, -0.1), amount)
			_fingers_to(1, [0.0, 1.0, 1.0, 1.0, 1.8], amount)
		"thumb":        # peukalo ylös
			_reach(1, Vector3(0.20, 0.30, -0.42), Vector3(0.8, -1.0, 0.1), amount)
			_turn(_hands[1], Vector3(0, -1.45, 0), amount)
			_fingers_to(1, [1.0, 1.0, 1.0, 1.0, -0.35], amount)
		"rise":         # kämmenet ylöspäin, kädet nousevat: nouskaa
			for i in 2:
				var s := -1.0 if i == 0 else 1.0
				_reach(i, Vector3(s * 0.33, lerpf(0.16, 0.62, phase), -0.40), Vector3(s, -0.8, 0.2), amount)
				_turn(_hands[i], Vector3(0.0, s * 2.9, 0), amount)
				_fingers_to(i, [0.05, 0.05, 0.05, 0.05, 0.0], amount)
		"point":        # vasen käsi osoittaa rampille
			_reach(0, Vector3(-0.70, 0.46, -0.10), Vector3(-0.2, -1.0, 0.2), amount)
			_fingers_to(0, [0.0, 1.0, 1.0, 1.0, 0.9], amount)


## Sormet yksitellen etusormesta peukaloon: 0 = suorana, 1 = koukussa.
func _fingers_to(i: int, curl: Array, k: float) -> void:
	for f in 4:
		_turn(_fingers[i][f][0], Vector3(0.05 + curl[f] * 1.40, 0, 0), k)
		_turn(_fingers[i][f][1], Vector3(0.05 + curl[f] * 1.60, 0, 0), k)
	_turn(_fingers[i][4][0], Vector3(curl[4] * 0.55, 0, 0), k)
	_turn(_fingers[i][4][1], Vector3(curl[4] * 0.70, 0, 0), k)


## Luun kanta: -Y osoittaa luun suuntaan ja kämmen (-Z) eteen tai alas.
func _bone(dir: Vector3) -> Basis:
	var y := -dir
	var x := y.cross(Vector3(0, 0.5, 1)).normalized()
	return Basis(x, y, x.cross(y))


func show_toggles(on: bool) -> void:
	for i in 2:
		_toggles[i].visible = on
		_toggle_lines[i].visible = on


## Ilmavirran tärinä vapaapudotuksessa. Kutsu pose-kutsun jälkeen.
func flutter(t: float, amount: float) -> void:
	for i in 2:
		_fores[i].rotate_object_local(Vector3.RIGHT, sin(t * 27.0 + i * 2.1) * 0.006 * amount)
		_shins[i].rotate_object_local(Vector3.RIGHT, sin(t * 21.0 + i * 1.7) * 0.006 * amount)
	_head.rotation = Vector3(0.45 * amount + sin(t * 3.0) * 0.03, 0, 0)


func look(yaw: float, pitch := 0.0) -> void:
	_head.rotation = Vector3(pitch, yaw, 0)


## Silmien paikka maailmassa. back siirtää kameraa taaksepäin, jotta kädet mahtuvat kuvaan.
func eye_position(back := 0.0) -> Vector3:
	return _spine.global_transform * (EYE + Vector3(0, back * 0.45, back))
