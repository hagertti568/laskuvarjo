class_name MeshKit
## Apufunktiot mallien rakentamiseen koodilla.

static var _camo: ImageTexture


static func mat(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = 0.3
	return m


static func glow_mat(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := mat(Color.BLACK)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func camo_mat(dark := 1.0) -> StandardMaterial3D:
	if _camo == null:
		var tones := [Color(0.23, 0.25, 0.15), Color(0.33, 0.32, 0.20), Color(0.17, 0.14, 0.09), Color(0.10, 0.12, 0.08)]
		var img := Image.create(128, 128, true, Image.FORMAT_RGB8)
		for y in 128:
			for x in 128:
				var p := Vector2(x, y) / 13.0
				var a := TerrainMath.vnoise(p) * 0.65 + TerrainMath.vnoise(p * 2.7 + Vector2(9, 4)) * 0.35
				var b := TerrainMath.vnoise(p * 1.4 + Vector2(40, 12))
				var i := 0 if a < 0.47 else 1
				if b > 0.62: i = 2
				if b < 0.27: i = 3
				img.set_pixel(x, y, tones[i])
		img.generate_mipmaps()
		_camo = ImageTexture.create_from_image(img)
	var m := mat(Color(dark, dark, dark), 0.92)
	m.albedo_texture = _camo
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 1.5
	return m


static func add(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, material: Material, pos: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return add(parent, b, material, pos, rot_deg)


static func capsule(parent: Node3D, r: float, h: float, material: Material, pos: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 14
	c.rings = 4
	return add(parent, c, material, pos, rot_deg)


static func sphere(parent: Node3D, r: float, material: Material, pos: Vector3, squash := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 18
	s.rings = 10
	var mi := add(parent, s, material, pos)
	mi.scale = squash
	return mi


static func cylinder(parent: Node3D, r0: float, r1: float, h: float, material: Material, pos: Vector3, rot_deg := Vector3.ZERO, seg := 14) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = h
	c.radial_segments = seg
	c.rings = 0
	return add(parent, c, material, pos, rot_deg)


## Tanko kahden pisteen välille.
static func rod(parent: Node3D, a: Vector3, b: Vector3, r: float, material: Material) -> MeshInstance3D:
	var mi := cylinder(parent, r, r, a.distance_to(b), material, (a + b) * 0.5, Vector3.ZERO, 8)
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
	mi.basis = Basis(side, up, side.cross(up))
	return mi


## Kolmio, jonka etupuoli osoittaa suuntaan "out" (Godotissa etupuoli kiertää myötäpäivään).
static func tri(st: SurfaceTool, v: Array, n: Array, out: Vector3) -> void:
	var flip: bool = (v[1] - v[0]).cross(v[2] - v[0]).dot(out) > 0.0
	for i in ([0, 2, 1] if flip else [0, 1, 2]):
		st.set_normal(n[i])
		st.add_vertex(v[i])


static func flat_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	var n := (c - a).cross(d - b).normalized()
	if n.dot(out) < 0.0: n = -n
	tri(st, [a, b, c], [n, n, n], n)
	tri(st, [a, c, d], [n, n, n], n)


## Putkimainen pinta poikkileikkauksista [z, y, rx, ry, alkukulma, loppukulma].
static func loft(sections: Array, seg := 28, inward := false, x := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = []
	for s in sections:
		var row: Array = []
		var a0: float = deg_to_rad(s[4]) if s.size() > 4 else 0.0
		var a1: float = deg_to_rad(s[5]) if s.size() > 4 else TAU
		for i in seg + 1:
			var a := lerpf(a0, a1, float(i) / seg)
			var n := Vector3(cos(a) / maxf(s[2], 0.01), sin(a) / maxf(s[3], 0.01), 0).normalized()
			row.append([Vector3(x + s[2] * cos(a), s[1] + s[3] * sin(a), s[0]), -n if inward else n])
		pts.append(row)
	for k in pts.size() - 1:
		for i in seg:
			var a: Array = pts[k][i]
			var b: Array = pts[k][i + 1]
			var c: Array = pts[k + 1][i + 1]
			var d: Array = pts[k + 1][i]
			tri(st, [a[0], b[0], c[0]], [a[1], b[1], c[1]], a[1] + c[1])
			tri(st, [a[0], c[0], d[0]], [a[1], c[1], d[1]], a[1] + c[1])
	return st.commit()


## Siipi- tai peräsinpinta: jänne +Z-suuntaan, paksuus "up"-suuntaan.
static func foil(root: Vector3, root_chord: float, tip: Vector3, tip_chord: float, thick: float, up: Vector3) -> ArrayMesh:
	var prof := [Vector2(0, 0), Vector2(0.08, 0.6), Vector2(0.3, 1.0), Vector2(0.65, 0.6), Vector2(1, 0), Vector2(0.6, -0.35), Vector2(0.25, -0.6), Vector2(0.06, -0.4)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a: Array[Vector3] = []
	var b: Array[Vector3] = []
	for p in prof:
		a.append(root + Vector3(0, 0, p.x * root_chord) + up * p.y * thick * root_chord)
		b.append(tip + Vector3(0, 0, p.x * tip_chord) + up * p.y * thick * tip_chord)
	var mid := root + Vector3(0, 0, root_chord * 0.4)
	for i in prof.size():
		var j := (i + 1) % prof.size()
		flat_quad(st, a[i], a[j], b[j], b[i], (a[i] + a[j]) * 0.5 - mid)
	var out := (tip - root).normalized()
	for i in range(1, prof.size() - 1):
		tri(st, [b[0], b[i], b[i + 1]], [out, out, out], out)
	return st.commit()
