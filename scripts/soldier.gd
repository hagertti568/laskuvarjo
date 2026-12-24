class_name Soldier
extends Node3D
## Varustettu hyppääjä. Origo on lantiossa, kasvot -Z, jalkapohjat 0,95 m origon alapuolella.
## Raajat ovat nivelten ketjuja: olkapää-kyynärpää-ranne ja lonkka-polvi-nilkka.

const HIP := 0.95
const UPPER_ARM := 0.29
const FOREARM := 0.25
const THIGH := 0.42
const SHIN := 0.42
const SHOULDER := Vector3(0.205, 0.435, 0.0)
const HIP_JOINT := Vector3(0.095, -0.03, 0.0)

## Ohjauskahvan paikka selkärangan koordinaateissa: ylhäällä ja pohjaan vedettynä.
const TOGGLE_UP := Vector3(0.215, 0.80, -0.26)
const TOGGLE_DOWN := Vector3(0.26, 0.38, -0.36)
const TOGGLE_RING := Vector3(0.205, 1.00, 0.02)

const POSES := {
	stand = {arm = Vector3(-0.04, 0, 0.17), fore = Vector3(0.24, 0, -0.05), leg = Vector3(0.02, 0, 0.05), shin = Vector3(-0.05, 0, 0), foot = 0.03, spine = -0.03, hand = 1.35, grip = 0.35},
	fall = {arm = Vector3(-0.10, 0, 1.75), fore = Vector3(0.10, 0, 1.30), leg = Vector3(-0.20, 0, 0.30), shin = Vector3(-0.90, 0, 0), foot = -0.6, spine = 0.20, hand = 0.2, grip = 0.10},
	track = {arm = Vector3(-0.30, 0, 0.55), fore = Vector3(-0.05, 0, 0.1), leg = Vector3(-0.05, 0, 0.13), shin = Vector3(-0.10, 0, 0), foot = -0.9, spine = -0.05, hand = 0.6, grip = 0.05},
	canopy = {arm = Vector3(0.10, 0, 2.60), fore = Vector3(0.25, 0, 0.35), leg = Vector3(0.24, 0, 0.07), shin = Vector3(-0.34, 0, 0), foot = -0.25, spine = 0.0, hand = 0.0, grip = 1.0},
	brake = {arm = Vector3(0.25, 0, 0.75), fore = Vector3(0.9, 0, 0.3), leg = Vector3(0.42, 0, 0.05), shin = Vector3(-0.52, 0, 0), foot = 0.05, spine = -0.05, hand = 0.0, grip = 1.0},
	land = {arm = Vector3(0.4, 0, 0.35), fore = Vector3(0.7, 0, 0), leg = Vector3(0.75, 0, 0.10), shin = Vector3(-1.25, 0, 0), foot = 0.5, spine = -0.40, hand = 0.8, grip = 0.5},
}

var walk_speed := 0.0
var _phase := 0.0
var _stride := 0.0              # kävelyn voimakkuus 0..1, pehmennetty
var _time := 0.0
var _spine: Node3D
var _head: Node3D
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
static var _meshes := {}

var has_mask := false:
	set(v):
		has_mask = v
		if _mask: _mask.visible = v

## Ensimmäisen persoonan kuvassa oma pää piilotetaan kameran edestä.
var head_visible := true:
	set(v):
		head_visible = v
		if _head: _head.visible = v


func _ready() -> void:
	_time = randf() * 10.0
	_phase = randf() * TAU
	var cloth := MeshKit.camo_mat()
	var gear := MeshKit.webbing(Color(0.185, 0.18, 0.13))
	var pack := MeshKit.webbing(Color(0.145, 0.145, 0.105))
	var black := MeshKit.mat(Color(0.03, 0.03, 0.03), 0.75)
	var strap := MeshKit.fabric(Color(0.09, 0.09, 0.07), 9.0)
	_build_torso(cloth, gear, pack, black, strap)
	_build_head(gear, black, strap)
	for i in 2:
		_build_arm(i, cloth, black)
		_build_leg(i, cloth, gear, black, strap)
	pose("stand", 1.0)
	show_toggles(false)


func _build_torso(cloth: Material, gear: Material, pack: Material, black: Material, strap: Material) -> void:
	_shape(self, "hips", [[0.15, 0, 0, 0.150, 0.108], [0.06, 0, 0, 0.160, 0.115], [-0.04, 0, 0.006, 0.172, 0.126], [-0.12, 0, 0.006, 0.145, 0.112], [-0.17, 0, 0, 0.05, 0.05]], cloth, 20, 0.004)
	_shape(self, "belt", [[0.105, 0, 0, 0.163, 0.122], [0.10, 0, 0, 0.168, 0.127], [0.055, 0, 0, 0.172, 0.130], [0.05, 0, 0, 0.166, 0.124]], strap, 20)
	_spine = _joint(self, Vector3(0, 0.06, 0))
	_shape(_spine, "torso", [[-0.03, 0, 0, 0.150, 0.108], [0.08, 0, 0, 0.152, 0.108], [0.20, 0, -0.004, 0.168, 0.118], [0.33, 0, -0.004, 0.184, 0.122], [0.42, 0, 0.002, 0.170, 0.105], [0.485, 0, 0.006, 0.110, 0.080], [0.53, 0, 0.004, 0.066, 0.064]], cloth, 22, 0.004)
	# Suojaliivi ja taskut
	_shape(_spine, "vest", [[0.07, 0, 0, 0.120, 0.105], [0.08, 0, 0, 0.170, 0.128], [0.20, 0, -0.004, 0.186, 0.142], [0.34, 0, -0.004, 0.186, 0.144], [0.415, 0, 0.0, 0.140, 0.122], [0.425, 0, 0.0, 0.10, 0.10]], gear, 24, 0.0, 2.8)
	for x in [-0.095, 0.0, 0.095]:
		_pouch(_spine, Vector3(0.082, 0.135, 0.048), pack, Vector3(x, 0.165, -0.155))
	_pouch(_spine, Vector3(0.15, 0.095, 0.05), black, Vector3(0, 0.305, -0.160))
	# Varjoreppu, varavarjo ylhäällä
	_pouch(_spine, Vector3(0.37, 0.52, 0.17), pack, Vector3(0, 0.245, 0.215))
	_pouch(_spine, Vector3(0.31, 0.20, 0.06), gear, Vector3(0, 0.355, 0.305))
	_pouch(_spine, Vector3(0.31, 0.19, 0.06), gear, Vector3(0, 0.125, 0.305))
	# Valjaat
	for s in [-1.0, 1.0]:
		MeshKit.rod(_spine, Vector3(s * 0.115, 0.05, -0.135), Vector3(s * 0.135, 0.43, -0.130), 0.017, strap)
		MeshKit.rod(_spine, Vector3(s * 0.135, 0.43, -0.130), Vector3(s * 0.135, 0.505, -0.02), 0.019, strap)
		MeshKit.rod(_spine, Vector3(s * 0.135, 0.505, -0.02), Vector3(s * 0.130, 0.47, 0.14), 0.019, strap)
	MeshKit.rod(_spine, Vector3(-0.13, 0.385, -0.150), Vector3(0.13, 0.385, -0.150), 0.013, strap)
	MeshKit.capsule(_spine, 0.045, 0.27, MeshKit.mat(Color(0.20, 0.23, 0.17), 0.5, 0.3), Vector3(-0.195, 0.10, -0.03))   # happipullo
	# Valotikku, josta ryhmä erottuu yöllä
	MeshKit.capsule(_spine, 0.012, 0.11, MeshKit.glow_mat(Color(0.25, 1.0, 0.35), 2.0), Vector3(0.10, 0.50, 0.30), Vector3(0, 0, 90))
	# Kantolaite roikkuu reisien takana hypyn ajan
	_pouch(self, Vector3(0.33, 0.40, 0.19), pack, Vector3(0, -0.24, 0.240))
	_pouch(self, Vector3(0.25, 0.20, 0.07), gear, Vector3(0, -0.26, 0.345))
	for s in [-1.0, 1.0]:
		MeshKit.rod(self, Vector3(s * 0.12, 0.10, 0.12), Vector3(s * 0.12, -0.05, 0.20), 0.013, strap)


func _build_head(gear: Material, black: Material, strap: Material) -> void:
	var skin := MeshKit.mat(Color(0.62, 0.44, 0.34), 0.65)
	var lens := MeshKit.mat(Color(0.035, 0.04, 0.045), 0.08, 0.6)
	var hood := MeshKit.fabric(Color(0.12, 0.125, 0.095), 7.0)
	var shell := MeshKit.worn_metal(Color(0.165, 0.165, 0.125), 0.7, 0.0, 3.0)
	_head = _joint(_spine, Vector3(0, 0.53, 0))
	_shape(_head, "face", [[0.03, 0, -0.03, 0.03, 0.03], [0.055, 0, -0.036, 0.046, 0.052], [0.10, 0, -0.020, 0.064, 0.080], [0.16, 0, -0.008, 0.073, 0.094], [0.21, 0, 0.0, 0.071, 0.092], [0.255, 0, 0.004, 0.048, 0.062], [0.27, 0, 0.004, 0.01, 0.01]], skin, 20)
	_shape(_head, "nose", [[0.150, 0, -0.098, 0.006, 0.006], [0.125, 0, -0.106, 0.012, 0.013], [0.110, 0, -0.104, 0.013, 0.012], [0.102, 0, -0.098, 0.004, 0.004]], skin, 10)
	# Kaulus peittää kaulan ja leuan
	_shape(_head, "hood", [[-0.05, 0, 0.004, 0.085, 0.080], [0.0, 0, 0.002, 0.063, 0.066], [0.04, 0, -0.020, 0.058, 0.070], [0.075, 0, -0.026, 0.062, 0.079], [0.105, 0, -0.018, 0.069, 0.087], [0.112, 0, -0.016, 0.066, 0.083]], hood, 20, 0.002)
	_shape(_head, "nape", [[0.06, 0, 0.012, 0.060, 0.070], [0.10, 0, 0.020, 0.074, 0.084], [0.165, 0, 0.020, 0.079, 0.088], [0.20, 0, 0.018, 0.076, 0.086]], hood, 20)
	_shape(_head, "helmet", [[0.150, 0, 0.012, 0.094, 0.112], [0.152, 0, 0.012, 0.101, 0.122], [0.185, 0, 0.010, 0.105, 0.128], [0.225, 0, 0.008, 0.100, 0.122], [0.265, 0, 0.008, 0.080, 0.099], [0.290, 0, 0.008, 0.048, 0.060], [0.300, 0, 0.008, 0.006, 0.006]], shell, 24, 0.0, 2.15)
	_pouch(_head, Vector3(0.045, 0.05, 0.022), black, Vector3(0, 0.235, -0.112))
	for s in [-1.0, 1.0]:
		_pouch(_head, Vector3(0.035, 0.085, 0.065), black, Vector3(s * 0.088, 0.128, 0.004))
		MeshKit.box(_head, Vector3(0.008, 0.018, 0.10), black, Vector3(s * 0.106, 0.195, 0.005))
		MeshKit.rod(_head, Vector3(s * 0.082, 0.15, -0.04), Vector3(s * 0.025, 0.042, -0.092), 0.005, strap)
		MeshKit.rod(_head, Vector3(s * 0.070, 0.168, -0.078), Vector3(s * 0.105, 0.180, 0.03), 0.008, black)
	_pouch(_head, Vector3(0.158, 0.064, 0.040), black, Vector3(0, 0.163, -0.090))
	_pouch(_head, Vector3(0.140, 0.046, 0.030), lens, Vector3(0, 0.163, -0.101))
	_mask = _joint(_head, Vector3.ZERO)
	_shape(_mask, "mask", [[0.138, 0, -0.098, 0.014, 0.018], [0.115, 0, -0.106, 0.038, 0.032], [0.080, 0, -0.105, 0.046, 0.040], [0.050, 0, -0.092, 0.034, 0.030], [0.040, 0, -0.088, 0.01, 0.01]], black, 16)
	MeshKit.cylinder(_mask, 0.020, 0.022, 0.03, strap, Vector3(0, 0.082, -0.150), Vector3(90, 0, 0))
	var hose := [Vector3(0.0, 0.060, -0.135), Vector3(-0.02, 0.0, -0.165), Vector3(-0.07, -0.09, -0.185), Vector3(-0.13, -0.20, -0.175), Vector3(-0.175, -0.32, -0.10)]
	for i in hose.size() - 1:
		MeshKit.rod(_mask, hose[i], hose[i + 1], 0.014, black)
		MeshKit.sphere(_mask, 0.014, black, hose[i + 1])
	_mask.visible = has_mask
	_head.visible = head_visible


func _build_arm(i: int, cloth: Material, black: Material) -> void:
	var s := -1.0 if i == 0 else 1.0
	var arm := _joint(_spine, SHOULDER * Vector3(s, 1, 1))
	_shape(arm, "arm", [[0.058, 0, 0, 0.022, 0.022], [0.035, 0, 0, 0.060, 0.062], [-0.03, 0, 0, 0.068, 0.070], [-0.13, 0, 0, 0.056, 0.060], [-0.24, 0, 0, 0.049, 0.052], [-0.31, 0, 0, 0.040, 0.044]], cloth, 16, 0.005)
	var fore := _joint(arm, Vector3(0, -UPPER_ARM, 0))
	_shape(fore, "fore", [[0.035, 0, 0, 0.034, 0.036], [0.0, 0, 0.002, 0.048, 0.050], [-0.07, 0, 0, 0.050, 0.051], [-0.16, 0, 0, 0.042, 0.041], [-0.215, 0, 0, 0.037, 0.034], [-0.235, 0, 0, 0.034, 0.031]], cloth, 16, 0.004)
	_shape(fore, "cuff", [[-0.198, 0, 0, 0.036, 0.034], [-0.200, 0, 0, 0.043, 0.039], [-0.240, 0, 0, 0.037, 0.032], [-0.255, 0, 0, 0.028, 0.022]], black, 14)
	if i == 0:
		MeshKit.cylinder(fore, 0.026, 0.028, 0.012, black, Vector3(0, -0.165, 0.045), Vector3(90, 0, 0))
		MeshKit.cylinder(fore, 0.021, 0.021, 0.013, MeshKit.glow_mat(Color(0.55, 0.75, 0.50), 0.25), Vector3(0, -0.165, 0.0455), Vector3(90, 0, 0))
	var hand := _joint(fore, Vector3(0, -FOREARM, 0))
	var glove := MeshKit.fabric(Color(0.125, 0.12, 0.10), 9.0)
	_shape(hand, "palm", [[0.012, 0, 0, 0.022, 0.018], [-0.02, 0, 0, 0.034, 0.018], [-0.060, 0, 0, 0.041, 0.017], [-0.085, 0, 0, 0.038, 0.014], [-0.094, 0, 0, 0.03, 0.008]], glove, 14)
	_pouch(hand, Vector3(0.066, 0.022, 0.014), black, Vector3(0, -0.078, 0.015))
	for f in 4:
		var length: float = [0.034, 0.039, 0.036, 0.029][f]
		var a := _joint(hand, Vector3(s * (0.029 - f * 0.0195), -0.086, 0))
		MeshKit.capsule(a, 0.0098, length + 0.018, glove, Vector3(0, -length * 0.5, 0))
		var b := _joint(a, Vector3(0, -length, 0))
		MeshKit.capsule(b, 0.0090, length + 0.012, glove, Vector3(0, -length * 0.45, 0))
		_fingers[i].append([a, b])
	var thumb := _joint(hand, Vector3(s * 0.034, -0.028, -0.006))
	thumb.rotation = Vector3(0.5, 0, s * 0.65)
	MeshKit.capsule(thumb, 0.0115, 0.055, glove, Vector3(0, -0.020, 0))
	var tip := _joint(thumb, Vector3(0, -0.042, 0))
	tip.rotation = Vector3(0.45, 0, -s * 0.35)
	MeshKit.capsule(tip, 0.0098, 0.042, glove, Vector3(0, -0.012, 0))
	# Ohjauskahva kämmenessä ja jarrupuna siitä kantohihnan renkaaseen
	var toggle := _joint(hand, Vector3(0, -0.095, -0.026))
	var webbing := MeshKit.mat(Color(0.85, 0.62, 0.08), 0.85)
	MeshKit.capsule(toggle, 0.011, 0.135, webbing, Vector3.ZERO, Vector3(0, 0, 90))
	for x in [-1.0, 1.0]:
		MeshKit.rod(toggle, Vector3(x * 0.058, 0, 0), Vector3(0, -0.085, 0.006), 0.0065, webbing)
	_toggles.append(toggle)
	_toggle_lines.append(MeshKit.cylinder(_spine, 0.0018, 0.0018, 1.0, MeshKit.mat(Color(0.80, 0.79, 0.70), 0.8), Vector3.ZERO, Vector3.ZERO, 6))
	_arms.append(arm)
	_fores.append(fore)
	_hands.append(hand)


func _build_leg(i: int, cloth: Material, gear: Material, black: Material, strap: Material) -> void:
	var s := -1.0 if i == 0 else 1.0
	var leg := _joint(self, HIP_JOINT * Vector3(s, 1, 1))
	_shape(leg, "thigh", [[0.05, 0, 0, 0.05, 0.06], [0.0, 0, 0.002, 0.086, 0.100], [-0.11, 0, -0.004, 0.084, 0.096], [-0.27, 0, -0.004, 0.068, 0.077], [-0.40, 0, -0.002, 0.058, 0.064], [-0.455, 0, 0, 0.042, 0.048]], cloth, 18, 0.006)
	_shape(leg, "legstrap", [[-0.050, 0, 0, 0.086, 0.099], [-0.055, 0, 0, 0.092, 0.105], [-0.090, 0, 0, 0.091, 0.104], [-0.095, 0, 0, 0.085, 0.098]], strap, 18)
	_pouch(leg, Vector3(0.036, 0.15, 0.12), gear, Vector3(s * 0.085, -0.20, 0))
	var shin := _joint(leg, Vector3(0, -THIGH, 0))
	_shape(shin, "shin", [[0.045, 0, 0, 0.036, 0.040], [0.0, 0, -0.002, 0.058, 0.063], [-0.10, 0, 0.012, 0.058, 0.067], [-0.21, 0, 0.010, 0.053, 0.059], [-0.285, 0, 0.004, 0.056, 0.060], [-0.31, 0, 0.002, 0.044, 0.048]], cloth, 18, 0.006)
	_pouch(shin, Vector3(0.090, 0.115, 0.030), gear, Vector3(0, -0.01, -0.064))
	_shape(shin, "boot", [[-0.27, 0, 0.003, 0.044, 0.048], [-0.30, 0, 0.003, 0.048, 0.053], [-0.38, 0, 0.004, 0.043, 0.050], [-0.43, 0, 0.004, 0.042, 0.052]], black, 16)
	var foot := _joint(shin, Vector3(0, -SHIN, 0))
	if not _meshes.has("foot"):
		_meshes.foot = MeshKit.loft([[0.092, -0.035, 0.008, 0.008], [0.084, -0.030, 0.032, 0.040], [0.055, -0.020, 0.040, 0.054], [0.0, -0.014, 0.041, 0.058], [-0.05, -0.030, 0.043, 0.043], [-0.11, -0.042, 0.047, 0.031], [-0.155, -0.047, 0.042, 0.026], [-0.180, -0.052, 0.026, 0.017], [-0.190, -0.055, 0.004, 0.004]], 16)
		_meshes.sole = MeshKit.loft([[0.096, -0.068, 0.012, 0.008], [0.085, -0.068, 0.038, 0.012], [0.0, -0.068, 0.041, 0.012], [-0.11, -0.068, 0.050, 0.012], [-0.165, -0.066, 0.042, 0.012], [-0.196, -0.062, 0.012, 0.007]], 12)
	MeshKit.add(foot, _meshes.foot, black)
	MeshKit.add(foot, _meshes.sole, strap)
	_legs.append(leg)
	_shins.append(shin)
	_feet.append(foot)


func _shape(parent: Node3D, id: String, sections: Array, material: Material, seg := 16, wrinkle := 0.0, power := 2.0) -> void:
	if not _meshes.has(id):
		_meshes[id] = MeshKit.organic(sections, seg, 5, power, wrinkle)
	MeshKit.add(parent, _meshes[id], material)


## Pehmeäreunainen tasku tai reppu.
func _pouch(parent: Node3D, size: Vector3, material: Material, pos: Vector3) -> void:
	var id := "pouch%s" % size
	if not _meshes.has(id):
		var h := size * 0.5
		var r := minf(h.x, minf(h.y, h.z)) * 0.45
		_meshes[id] = MeshKit.organic([[h.y, 0, 0, h.x - r, h.z - r], [h.y - r * 0.3, 0, 0, h.x - r * 0.3, h.z - r * 0.3], [h.y - r, 0, 0, h.x, h.z],
				[-h.y + r, 0, 0, h.x, h.z], [-h.y + r * 0.3, 0, 0, h.x - r * 0.3, h.z - r * 0.3], [-h.y, 0, 0, h.x - r, h.z - r]], 20, 2, 5.0)
	MeshKit.add(parent, _meshes[id], material, pos)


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
		_turn(_legs[i], p.leg.lerp(q.leg, blend) * side, k)
		_turn(_shins[i], p.shin.lerp(q.shin, blend) * side, k)
		_turn(_feet[i], Vector3(lerpf(p.foot, q.foot, blend), 0, 0), k)
	_turn(_spine, Vector3(lerpf(p.spine, q.spine, blend), 0, 0), k)


## Sormet: 0 = suorana, 1 = nyrkissä kahvan ympärillä.
func _grip(i: int, amount: float, k: float) -> void:
	for f in 4:
		_turn(_fingers[i][f][0], Vector3(0.12 + amount * (1.30 + f * 0.04), 0, 0), k)
		_turn(_fingers[i][f][1], Vector3(0.15 + amount * 1.45, 0, 0), k)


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
		_turn(_legs[i], Vector3(hip + 0.02, 0, s * 0.045), k)
		_turn(_shins[i], Vector3(-knee, 0, 0), k)
		_turn(_feet[i], Vector3(clampf(knee - hip, -0.35, 0.45) * (1.0 - lift * 0.6) - push, -s * 0.08, 0), k)
		# Käsi heilahtaa rauhallisesti vastakkaisen jalan tahdissa, kyynärpää hieman koukussa.
		var arm_swing := -sin(ph) * lerpf(0.20, 0.42, run) * _stride
		_turn(_arms[i], Vector3(stand.arm.x + arm_swing, 0, s * (0.17 + 0.008 * breath)), k)
		_turn(_fores[i], Vector3(0.24 + _stride * lerpf(0.12, 0.95, run) + maxf(0.0, arm_swing) * 0.5, 0, -s * 0.05), k)
		_turn(_hands[i], Vector3(0, s * 1.35, 0), k)
		_grip(i, 0.35 + 0.3 * run, k)
	# Yläkroppa kiertyy kevyesti lantiota vastaan.
	var twist := sin(_phase) * 0.07 * _stride
	_turn(_spine, Vector3(-0.03 - 0.05 * _stride - 0.14 * run + 0.008 * breath, twist, cos(_phase) * 0.015 * _stride + sin(_time * 0.5) * 0.010 * idle), k)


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


## Vapaapudotus: kädet pään sivuilla ilmavirtaa vasten, liu'ussa taakse lantiolle.
func fall_arms(track: float, k: float) -> void:
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		_reach(i, Vector3(0.37, 0.80, -0.15).lerp(Vector3(0.40, -0.04, 0.02), track) * Vector3(s, 1, 1), Vector3(s, -0.15, 0.1), k)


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
	return _spine.global_transform * Vector3(0, 0.70, -0.09 + back)
