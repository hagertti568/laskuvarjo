class_name Soldier
extends Node3D
## Varustettu hyppääjä. Origo on lantiossa, kasvot -Z, jalkapohjat 0,95 m origon alapuolella.

const HIP := 0.95

const POSES := {
	stand = {arm = Vector3(0.12, 0, 0.16), fore = Vector3(0.35, 0, 0), leg = Vector3(0, 0, 0.05), shin = Vector3(0, 0, 0), spine = -0.03},
	hold = {arm = Vector3(0.45, 0, 0.28), fore = Vector3(1.25, 0, -0.35), leg = Vector3(0.06, 0, 0.10), shin = Vector3(-0.10, 0, 0), spine = -0.12},
	fall = {arm = Vector3(-0.25, 0, 1.45), fore = Vector3(-0.25, 0, 1.25), leg = Vector3(-0.22, 0, 0.32), shin = Vector3(-0.95, 0, 0), spine = 0.20},
	track = {arm = Vector3(-0.30, 0, 0.55), fore = Vector3(-0.05, 0, 0.1), leg = Vector3(-0.05, 0, 0.13), shin = Vector3(-0.10, 0, 0), spine = -0.05},
	pull = {arm = Vector3(0.1, 0, 0.7), fore = Vector3(1.6, 0, 0), leg = Vector3(-0.2, 0, 0.3), shin = Vector3(-0.9, 0, 0), spine = 0.1},
	canopy = {arm = Vector3(0.10, 0, 2.60), fore = Vector3(0.25, 0, 0.35), leg = Vector3(0.22, 0, 0.08), shin = Vector3(-0.28, 0, 0), spine = 0.0},
	brake = {arm = Vector3(0.25, 0, 0.75), fore = Vector3(0.9, 0, 0.3), leg = Vector3(0.45, 0, 0.06), shin = Vector3(-0.5, 0, 0), spine = -0.05},
	land = {arm = Vector3(0.4, 0, 0.4), fore = Vector3(0.7, 0, 0), leg = Vector3(0.7, 0, 0.12), shin = Vector3(-1.1, 0, 0), spine = -0.35},
}

var walk_speed := 0.0
var _walk_phase := 0.0
var _spine: Node3D
var _head: Node3D
var _arms: Array[Node3D] = []
var _fores: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _mask: Node3D
var _chute_pack: MeshInstance3D
var has_mask := false:
	set(v):
		has_mask = v
		if _mask: _mask.visible = v


func _ready() -> void:
	var cloth := MeshKit.camo_mat()
	var gear := MeshKit.mat(Color(0.16, 0.165, 0.11), 0.95)
	var pack := MeshKit.mat(Color(0.125, 0.135, 0.085), 0.95)
	var black := MeshKit.mat(Color(0.025, 0.025, 0.025), 0.7)
	var strap := MeshKit.mat(Color(0.075, 0.08, 0.055), 0.9)
	var skin := MeshKit.mat(Color(0.55, 0.38, 0.28), 0.7)
	var lens := MeshKit.mat(Color(0.02, 0.025, 0.03), 0.08, 0.6)

	MeshKit.capsule(self, 0.165, 0.38, cloth, Vector3(0, 0.0, 0), Vector3(0, 0, 90))
	MeshKit.box(self, Vector3(0.36, 0.055, 0.27), strap, Vector3(0, 0.07, 0))
	_spine = Node3D.new()
	_spine.position = Vector3(0, 0.06, 0)
	add_child(_spine)
	var chest := MeshKit.capsule(_spine, 0.185, 0.56, cloth, Vector3(0, 0.24, 0))
	chest.scale = Vector3(1.10, 1, 0.82)
	MeshKit.box(_spine, Vector3(0.34, 0.36, 0.10), gear, Vector3(0, 0.26, -0.135))
	for x in [-0.11, 0.0, 0.11]:
		MeshKit.box(_spine, Vector3(0.085, 0.13, 0.05), pack, Vector3(x, 0.17, -0.205))
	MeshKit.box(_spine, Vector3(0.15, 0.09, 0.05), black, Vector3(0.0, 0.33, -0.20))   # rintamittari
	# Varjoreppu
	_chute_pack = MeshKit.box(_spine, Vector3(0.38, 0.54, 0.17), pack, Vector3(0, 0.25, 0.225))
	MeshKit.box(_spine, Vector3(0.33, 0.22, 0.05), gear, Vector3(0, 0.36, 0.325))
	MeshKit.box(_spine, Vector3(0.33, 0.20, 0.05), gear, Vector3(0, 0.12, 0.325))
	for x in [-0.13, 0.13]:
		MeshKit.box(_spine, Vector3(0.05, 0.50, 0.03), strap, Vector3(x, 0.30, -0.165))
		MeshKit.box(_spine, Vector3(0.05, 0.04, 0.34), strap, Vector3(x, 0.515, 0.02))
	MeshKit.cylinder(_spine, 0.045, 0.045, 0.30, MeshKit.mat(Color(0.20, 0.23, 0.17), 0.5, 0.3), Vector3(-0.21, 0.10, -0.06))  # happipullo
	# Valotikku, josta ryhmä erottuu yöllä
	MeshKit.capsule(_spine, 0.014, 0.12, MeshKit.glow_mat(Color(0.25, 1.0, 0.35), 2.0), Vector3(0.10, 0.50, 0.33), Vector3(0, 0, 90))

	_head = Node3D.new()
	_head.position = Vector3(0, 0.53, -0.01)
	_spine.add_child(_head)
	MeshKit.cylinder(_head, 0.065, 0.06, 0.12, cloth, Vector3(0, 0.02, 0))
	MeshKit.sphere(_head, 0.105, skin, Vector3(0, 0.15, -0.015), Vector3(0.92, 1.12, 1.0))
	var helmet := SphereMesh.new()
	helmet.radius = 0.142
	helmet.height = 0.20
	helmet.is_hemisphere = true
	helmet.radial_segments = 20
	var hm := MeshKit.add(_head, helmet, gear, Vector3(0, 0.155, 0.005))
	hm.scale = Vector3(0.95, 0.82, 1.08)
	MeshKit.box(_head, Vector3(0.05, 0.05, 0.03), black, Vector3(0, 0.27, -0.13))
	for s in [-1.0, 1.0]:
		MeshKit.capsule(_head, 0.045, 0.12, gear, Vector3(s * 0.115, 0.13, 0.01))
	MeshKit.box(_head, Vector3(0.18, 0.07, 0.05), black, Vector3(0, 0.17, -0.095))
	MeshKit.box(_head, Vector3(0.155, 0.05, 0.02), lens, Vector3(0, 0.17, -0.122))
	_mask = Node3D.new()
	_head.add_child(_mask)
	MeshKit.sphere(_mask, 0.06, black, Vector3(0, 0.09, -0.115), Vector3(1, 1, 0.9))
	MeshKit.rod(_mask, Vector3(0, 0.06, -0.14), Vector3(-0.06, -0.12, -0.20), 0.018, black)
	MeshKit.rod(_mask, Vector3(-0.06, -0.12, -0.20), Vector3(-0.18, -0.32, -0.12), 0.018, black)
	_mask.visible = has_mask

	for s in [-1.0, 1.0]:
		var arm := _joint(_spine, Vector3(s * 0.215, 0.44, 0))
		MeshKit.sphere(arm, 0.075, cloth, Vector3.ZERO)
		MeshKit.capsule(arm, 0.058, 0.34, cloth, Vector3(0, -0.14, 0))
		var fore := _joint(arm, Vector3(0, -0.28, 0))
		MeshKit.capsule(fore, 0.050, 0.30, cloth, Vector3(0, -0.12, 0))
		MeshKit.sphere(fore, 0.05, black, Vector3(0, -0.285, -0.01), Vector3(0.8, 1.25, 0.95))
		if s < 0:
			MeshKit.cylinder(fore, 0.042, 0.042, 0.03, black, Vector3(0, -0.20, -0.055), Vector3(90, 0, 0))
		_arms.append(arm)
		_fores.append(fore)
		var leg := _joint(self, Vector3(s * 0.10, -0.03, 0))
		MeshKit.capsule(leg, 0.085, 0.50, cloth, Vector3(0, -0.20, 0))
		MeshKit.box(leg, Vector3(0.05, 0.16, 0.13), gear, Vector3(s * 0.085, -0.20, 0))
		var shin := _joint(leg, Vector3(0, -0.42, 0))
		MeshKit.sphere(shin, 0.072, gear, Vector3(0, 0.0, -0.02))
		MeshKit.capsule(shin, 0.065, 0.42, cloth, Vector3(0, -0.18, 0))
		MeshKit.cylinder(shin, 0.062, 0.068, 0.16, black, Vector3(0, -0.36, 0))
		MeshKit.box(shin, Vector3(0.095, 0.085, 0.27), black, Vector3(0, -0.455, -0.045))
		_legs.append(leg)
		_shins.append(shin)
	# Kantolaite roikkuu reisien takana hypyn ajan
	MeshKit.box(self, Vector3(0.34, 0.42, 0.20), pack, Vector3(0, -0.23, 0.235))
	MeshKit.box(self, Vector3(0.26, 0.20, 0.06), gear, Vector3(0, -0.25, 0.36))
	pose("stand", 1.0)


func _joint(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


## Siirtää nivelet kohti asentoa. k = 1 vaihtaa heti.
func pose(id: String, k: float, blend_to := "", blend := 0.0) -> void:
	var p: Dictionary = POSES[id]
	var q: Dictionary = POSES[blend_to] if blend_to != "" else p
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		_aim(_arms[i], p.arm.lerp(q.arm, blend), s, k)
		_aim(_fores[i], p.fore.lerp(q.fore, blend), s, k)
		_aim(_legs[i], p.leg.lerp(q.leg, blend), s, k)
		_aim(_shins[i], p.shin.lerp(q.shin, blend), s, k)
	_spine.rotation.x = lerpf(_spine.rotation.x, lerpf(p.spine, q.spine, blend), k)


func _aim(n: Node3D, rot: Vector3, s: float, k: float) -> void:
	n.rotation = n.rotation.lerp(Vector3(rot.x, rot.y * s, rot.z * s), k)


## Kävely ja pieni elävyys seisoessa.
func animate_walk(dt: float) -> void:
	_walk_phase += dt * (walk_speed * 3.6)
	var a := clampf(walk_speed / 2.0, 0.0, 1.3)
	var w := sin(_walk_phase)
	var k := 1.0 - exp(-dt * 12.0)
	pose("stand", k)
	for i in 2:
		var s := w if i == 0 else -w
		_legs[i].rotation.x = lerpf(_legs[i].rotation.x, s * 0.55 * a, k)
		_shins[i].rotation.x = lerpf(_shins[i].rotation.x, -maxf(0.0, -s + 0.25) * 0.8 * a, k)
		_arms[i].rotation.x += -s * 0.10 * a


## Ilmavirran tärinä vapaapudotuksessa.
func flutter(t: float, amount: float) -> void:
	for i in 2:
		_fores[i].rotation.x += sin(t * 27.0 + i * 2.1) * 0.05 * amount
		_shins[i].rotation.x += sin(t * 21.0 + i * 1.7) * 0.05 * amount
	_head.rotation.x = 0.35 * amount + sin(t * 3.0) * 0.03


func look(yaw: float) -> void:
	_head.rotation = Vector3(0, yaw, 0)
