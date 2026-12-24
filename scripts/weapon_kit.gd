class_name WeaponKit
## Aseiden mallit koodilla. Piippu osoittaa -Z, origo on kahvassa.
## Palauttaa solmun, jolla on lapset Muzzle (piipun suu) ja Grip (etukäden paikka).

static var _black: Material
static var _steel: Material
static var _tan: Material


static func build(id: String, torch := false) -> Node3D:
	if _black == null:
		_black = MeshKit.mat(Color(0.085, 0.087, 0.09), 0.5, 0.2)
		_steel = MeshKit.mat(Color(0.17, 0.17, 0.175), 0.38, 0.6)
		_tan = MeshKit.mat(Color(0.25, 0.22, 0.15), 0.75)
	var n := Node3D.new()
	var muzzle := -0.5
	var fore := Vector3(-0.01, 0.03, -0.30)
	match id:
		"pistooli":
			_part(n, Vector3(0.028, 0.115, 0.045), _black, Vector3(0, -0.045, 0.012), -14)
			_part(n, Vector3(0.026, 0.032, 0.185), _steel, Vector3(0, 0.032, -0.065))
			_part(n, Vector3(0.024, 0.022, 0.13), _black, Vector3(0, 0.007, -0.05))
			_tube(n, 0.016, 0.15, _black, Vector3(0, 0.034, -0.23))
			muzzle = -0.31
			fore = Vector3(-0.022, -0.035, -0.012)
		"konepistooli":
			_body(n, 0.20, 0.17)
			_tube(n, 0.019, 0.17, _black, Vector3(0, 0.045, -0.36))
			_part(n, Vector3(0.024, 0.20, 0.042), _black, Vector3(0, -0.07, -0.135), 8)
			_sight(n, false)
			muzzle = -0.45
			fore = Vector3(-0.01, 0.0, -0.225)
		"tarkkuus":
			_body(n, 0.26, 0.28)
			_tube(n, 0.012, 0.42, _steel, Vector3(0, 0.045, -0.60))
			_tube(n, 0.022, 0.20, _black, Vector3(0, 0.045, -0.88))
			_part(n, Vector3(0.026, 0.10, 0.075), _black, Vector3(0, -0.04, -0.13))
			_sight(n, true)
			for s in [-1.0, 1.0]: MeshKit.rod(n, Vector3(s * 0.012, 0.015, -0.50), Vector3(s * 0.035, 0.0, -0.30), 0.005, _steel)
			muzzle = -0.98
			fore = Vector3(-0.01, 0.0, -0.36)
		_:
			_body(n, 0.24, 0.24)
			_tube(n, 0.010, 0.17, _steel, Vector3(0, 0.045, -0.51))
			_tube(n, 0.015, 0.055, _black, Vector3(0, 0.045, -0.61))
			# Lipas kaartuu eteenpäin
			_part(n, Vector3(0.024, 0.10, 0.060), _black, Vector3(0, -0.035, -0.135), 6)
			_part(n, Vector3(0.024, 0.10, 0.058), _black, Vector3(0, -0.115, -0.150), 15)
			_sight(n, false)
			muzzle = -0.64
	if torch:
		_tube(n, 0.016, 0.11, _black, Vector3(0.035, 0.045, -0.36))
		MeshKit.sphere(n, 0.018, MeshKit.glow_mat(Color(1.0, 0.95, 0.8), 8.0), Vector3(0.035, 0.045, -0.42))
	for k in [["Muzzle", Vector3(0, 0.045, muzzle)], ["Grip", fore]]:
		var m := Node3D.new()
		m.name = k[0]
		m.position = k[1]
		n.add_child(m)
	return n


## Runko, kahva, perä ja etutukki. rail = rungon pituus, front = etutukin pituus.
static func _body(n: Node3D, rail: float, front: float) -> void:
	_part(n, Vector3(0.036, 0.062, rail), _black, Vector3(0, 0.040, -rail * 0.5 + 0.06))
	_part(n, Vector3(0.028, 0.100, 0.040), _black, Vector3(0, -0.035, 0.015), -20)
	_part(n, Vector3(0.042, 0.046, front), _tan, Vector3(0, 0.045, -rail + 0.06 - front * 0.5))
	_part(n, Vector3(0.018, 0.012, rail + front - 0.02), _steel, Vector3(0, 0.077, -(rail + front) * 0.5 + 0.06))
	_tube(n, 0.014, 0.16, _steel, Vector3(0, 0.045, 0.13))
	_part(n, Vector3(0.030, 0.105, 0.095), _black, Vector3(0, 0.018, 0.225))
	_part(n, Vector3(0.036, 0.120, 0.014), _black, Vector3(0, 0.015, 0.278))


static func _sight(n: Node3D, long: bool) -> void:
	if long:
		_tube(n, 0.017, 0.24, _black, Vector3(0, 0.122, -0.05))
		_tube(n, 0.026, 0.07, _black, Vector3(0, 0.122, -0.19))
		_tube(n, 0.022, 0.05, _black, Vector3(0, 0.122, 0.09))
		for z in [-0.12, 0.02]: _part(n, Vector3(0.016, 0.035, 0.022), _steel, Vector3(0, 0.095, z))
		return
	_part(n, Vector3(0.034, 0.012, 0.050), _black, Vector3(0, 0.088, -0.03))
	for x in [-0.016, 0.016]: _part(n, Vector3(0.004, 0.036, 0.045), _black, Vector3(x, 0.112, -0.03))
	_part(n, Vector3(0.036, 0.004, 0.045), _black, Vector3(0, 0.131, -0.03))


static func _part(n: Node3D, size: Vector3, m: Material, at: Vector3, tilt := 0.0) -> void:
	MeshKit.box(n, size, m, at, Vector3(tilt, 0, 0))


static func _tube(n: Node3D, r: float, length: float, m: Material, at: Vector3) -> void:
	MeshKit.cylinder(n, r, r, length, m, at, Vector3(90, 0, 0), 12)
