extends Node3D
## Maasto, taivas, pilvet, maalialue ja tutka-asemat.

const LEVELS := 5
const GRID := 128
const BASE_CELL := 12.0

var sun_dir := Vector3.UP
var env: Environment
var base_exposure := 1.0
var _sun: DirectionalLight3D
var _sky_mat: ShaderMaterial
var _terrain: Array[MeshInstance3D] = []
var _trees: MultiMeshInstance3D
var _tree_mat: ShaderMaterial
var _clouds: MultiMeshInstance3D
var _cloud_mat: ShaderMaterial
var _deck: MeshInstance3D
var _deck_mat: ShaderMaterial
var _streaks: MeshInstance3D
var _streak_mat: ShaderMaterial
var _cloud_alt := 2500.0
var _site: Node3D
var _dishes: Array[Node3D] = []
var _strobes: Array[Node3D] = []
var _time := 0.0


func _ready() -> void:
	_build_environment()
	_build_terrain()
	_build_trees()
	_build_clouds()
	_build_streaks()


func setup(m: Dictionary, radars: Array) -> void:
	var l: Dictionary = Missions.LIGHTS[m.light]
	TerrainMath.seed_offset = m.seed
	var az := JumpPhysics.heading_vec(m.heading + 180.0 + l.sun_side)
	var el := deg_to_rad(l.sun_height)
	sun_dir = (az * cos(el) + Vector3.UP * sin(el)).normalized()
	_sun.look_at_from_position(Vector3.ZERO, -sun_dir)
	_sun.light_color = l.sun
	_sun.light_energy = l.sun_energy
	for k in [["sun_dir", sun_dir], ["sun_color", l.sun], ["zenith", l.zenith], ["horizon", l.horizon],
			["glow", l.glow], ["disc", l.disc], ["stars", l.stars]]:
		_sky_mat.set_shader_parameter(k[0], k[1])
	env.ambient_light_color = l.ambient
	env.ambient_light_energy = l.ambient_energy
	env.fog_light_color = l.horizon
	env.fog_density = l.fog
	env.tonemap_exposure = l.exposure
	base_exposure = l.exposure
	for t in _terrain:
		for k in [["seed_offset", m.seed], ["snow", m.snow], ["night", l.night]]:
			t.material_override.set_shader_parameter(k[0], k[1])
	_tree_mat.set_shader_parameter("seed_offset", m.seed)
	_tree_mat.set_shader_parameter("snow", m.snow)
	_cloud_alt = m.cloud_alt
	for c in [_cloud_mat, _deck_mat]:
		c.set_shader_parameter("lit", l.cloud_lit)
		c.set_shader_parameter("shade", l.cloud_shade)
	_cloud_mat.set_shader_parameter("altitude", m.cloud_alt)
	_deck_mat.set_shader_parameter("cover", m.cover)
	_deck_mat.set_shader_parameter("sun_dir", sun_dir)
	_clouds.multimesh.visible_instance_count = int(700 * m.cover)
	_build_site(m, l, radars)


## Siirtää maaston ja pilvet kameran mukana.
func follow(cam: Vector3, dt: float) -> void:
	_time += dt
	var agl := cam.y - TerrainMath.ground(cam.x, cam.z)
	# Lähimmät tasot tarvitaan vain matalalla.
	var first := 0 if agl < 1800.0 else (1 if agl < 7000.0 else 2)
	var hole := Vector4.ZERO
	for i in LEVELS:
		var t := _terrain[i]
		t.visible = i >= first
		if not t.visible:
			continue
		var cell := BASE_CELL * pow(4.0, i)
		var snap := cell * 4.0
		var c := Vector2(roundf(cam.x / snap), roundf(cam.z / snap)) * snap
		t.position = Vector3(c.x, 0, c.y)
		t.material_override.set_shader_parameter("hole", hole)
		var h := cell * GRID * 0.5
		hole = Vector4(c.x - h, c.y - h, c.x + h, c.y + h)
	_trees.visible = agl < 1500.0
	_trees.position = Vector3.ZERO
	_tree_mat.set_shader_parameter("center", Vector2(cam.x, cam.z))
	_trees.custom_aabb = AABB(Vector3(cam.x - 600, -10, cam.z - 600), Vector3(1200, 500, 1200))
	_cloud_mat.set_shader_parameter("center", Vector2(cam.x, cam.z))
	_clouds.custom_aabb = AABB(Vector3(cam.x - 14000, _cloud_alt - 1500, cam.z - 14000), Vector3(28000, 3000, 28000))
	_deck.position = Vector3(cam.x, _cloud_alt - 60.0, cam.z)
	_deck_mat.set_shader_parameter("fade", smoothstep(40.0, 700.0, absf(cam.y - _cloud_alt)))
	for d in _dishes:
		d.rotate_y(dt * 1.4)
	for i in _strobes.size():
		_strobes[i].visible = fmod(_time + i * 0.08, 1.2) < 0.18


## Ilmavirran viirut kameran ympärillä.
func set_streaks(cam: Vector3, velocity: Vector3, strength: float) -> void:
	_streaks.visible = strength > 0.01
	_streaks.position = cam
	_streak_mat.set_shader_parameter("cam_mod", Vector3(fposmod(cam.x, 26.0), fposmod(cam.y, 26.0), fposmod(cam.z, 26.0)))
	_streak_mat.set_shader_parameter("velocity", velocity)
	_streak_mat.set_shader_parameter("strength", strength)


func _build_environment() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = preload("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.12
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 130.0
	_sun.shadow_bias = 0.04
	add_child(_sun)


func _build_terrain() -> void:
	for i in LEVELS:
		var cell := BASE_CELL * pow(4.0, i)
		var mesh := PlaneMesh.new()
		mesh.size = Vector2.ONE * cell * GRID
		mesh.subdivide_width = GRID - 1
		mesh.subdivide_depth = GRID - 1
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/terrain.gdshader")
		m.set_shader_parameter("cell", cell)
		m.set_shader_parameter("half_size", cell * GRID * 0.5)
		var mi := MeshKit.add(self, mesh, m)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1, 0, -1) * cell * GRID * 0.5 + Vector3.DOWN * 10.0, Vector3(cell * GRID, 500, cell * GRID))
		_terrain.append(mi)


func _build_trees() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in [[0.0, 2.6, 0.22, 0.16], [1.5, 6.8, 2.5, 0.4], [4.6, 10.0, 1.9, 0.25], [7.8, 13.0, 1.25, 0.0]]:
		for i in 7:
			var a := TAU * i / 7.0
			var b := TAU * (i + 1) / 7.0
			var pa := Vector3(cos(a), 0, sin(a))
			var pb := Vector3(cos(b), 0, sin(b))
			var y0: Vector3 = Vector3.UP * c[0]
			var y1: Vector3 = Vector3.UP * c[1]
			var na := (pa + Vector3.UP * 0.35).normalized()
			var nb := (pb + Vector3.UP * 0.35).normalized()
			MeshKit.tri(st, [y0 + pa * c[2], y0 + pb * c[2], y1 + pb * c[3]], [na, nb, nb], pa + pb)
			if c[3] > 0.0:
				MeshKit.tri(st, [y0 + pa * c[2], y1 + pb * c[3], y1 + pa * c[3]], [na, nb, na], pa + pb)
	_tree_mat = ShaderMaterial.new()
	_tree_mat.shader = preload("res://shaders/trees.gdshader")
	_trees = _multimesh(st.commit(), 128 * 128, _tree_mat)


func _build_clouds() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = preload("res://shaders/clouds.gdshader")
	_cloud_mat.render_priority = 1
	_clouds = _multimesh(quad, 700, _cloud_mat)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 360000.0
	plane.subdivide_width = 40
	plane.subdivide_depth = 40
	_deck_mat = ShaderMaterial.new()
	_deck_mat.shader = preload("res://shaders/cloud_deck.gdshader")
	_deck = MeshKit.add(self, plane, _deck_mat)
	_deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _multimesh(mesh: Mesh, count: int, material: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build_streaks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 260:
		var p := Vector3(rng.randf(), rng.randf(), rng.randf())
		for e in 2:
			st.set_uv(Vector2(e, 0))
			st.add_vertex(p)
	_streak_mat = ShaderMaterial.new()
	_streak_mat.shader = preload("res://shaders/streaks.gdshader")
	_streaks = MeshKit.add(self, st.commit(), _streak_mat)
	_streaks.custom_aabb = AABB(Vector3.ONE * -20, Vector3.ONE * 40)
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _on_ground(parent: Node3D, x: float, z: float, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(x, TerrainMath.ground(x, z), z)
	n.rotation_degrees.y = yaw
	parent.add_child(n)
	return n


func _build_site(m: Dictionary, l: Dictionary, radars: Array) -> void:
	if _site:
		_site.queue_free()
	_site = Node3D.new()
	add_child(_site)
	_dishes.clear()
	_strobes.clear()
	var y := TerrainMath.DZ_HEIGHT
	var into_wind: float = m.wind.to + 180.0
	# T-merkki: poikkipalkki on tuulen yläpuolella, joten varsi näyttää laskusuunnan.
	var panel := MeshKit.mat(Color(1.0, 0.30, 0.04), 0.9)
	panel.emission_enabled = true
	panel.emission = Color(1.0, 0.28, 0.03)
	panel.emission_energy_multiplier = 0.35 if l.night < 0.5 else 0.9
	var t := _on_ground(_site, 0, 0, -into_wind)
	MeshKit.box(t, Vector3(2.2, 0.06, 14), panel, Vector3(0, 0.08, 0))
	MeshKit.box(t, Vector3(12, 0.06, 2.2), panel, Vector3(0, 0.08, -8))
	# Maalialueen merkkivalot
	for i in 8:
		var a := TAU * i / 8.0
		var s := _on_ground(_site, cos(a) * 42.0, sin(a) * 42.0)
		MeshKit.cylinder(s, 0.05, 0.05, 0.6, MeshKit.mat(Color(0.1, 0.1, 0.1)), Vector3(0, 0.3, 0))
		_strobes.append(MeshKit.sphere(s, 0.28, MeshKit.glow_mat(Color(0.75, 0.9, 1.0), 9.0), Vector3(0, 0.75, 0)))
	_build_smoke(m, y)
	# Tukikohta aukean laidalla
	var green := MeshKit.mat(Color(0.14, 0.16, 0.09), 0.9)
	var canvas_mat := MeshKit.camo_mat(1.1)
	var black := MeshKit.mat(Color(0.03, 0.03, 0.03), 0.9)
	var glass := MeshKit.mat(Color(0.03, 0.04, 0.05), 0.1, 0.5)
	for i in 2:
		var tr := _on_ground(_site, 78.0 + i * 13.0, -52.0 + i * 5.0, 25.0)
		MeshKit.box(tr, Vector3(2.4, 0.35, 7.2), black, Vector3(0, 0.85, 0))
		MeshKit.box(tr, Vector3(2.4, 1.7, 1.9), green, Vector3(0, 1.85, -2.6))
		MeshKit.box(tr, Vector3(2.1, 0.65, 0.05), glass, Vector3(0, 2.25, -3.56))
		MeshKit.box(tr, Vector3(2.5, 1.9, 4.9), canvas_mat, Vector3(0, 2.05, 1.1))
		for w in [-2.5, 1.2, 2.6]:
			for s in [-1.0, 1.0]:
				MeshKit.cylinder(tr, 0.55, 0.55, 0.35, black, Vector3(s * 1.1, 0.55, w), Vector3(0, 0, 90))
	for i in 3:
		var tent := _on_ground(_site, 70.0 + i * 11.0, -84.0 + i * 3.0, 12.0)
		var prism := PrismMesh.new()
		prism.size = Vector3(6.0, 3.0, 8.5)
		MeshKit.add(tent, prism, canvas_mat, Vector3(0, 1.5, 0))
		var lamp := MeshKit.sphere(tent, 0.12, MeshKit.glow_mat(Color(1.0, 0.65, 0.3), 4.0), Vector3(0, 1.9, 4.35))
		lamp.visible = l.night > 0.1
	for r in radars:
		var n := _on_ground(_site, r.pos.x, r.pos.z)
		MeshKit.box(n, Vector3(5, 3, 5), green, Vector3(0, 1.5, 0))
		MeshKit.cylinder(n, 0.9, 0.6, 16, green, Vector3(0, 10, 0))
		var dish := Node3D.new()
		dish.position.y = 19.5
		n.add_child(dish)
		MeshKit.box(dish, Vector3(9, 3.2, 0.5), MeshKit.mat(Color(0.35, 0.36, 0.32), 0.6, 0.3), Vector3(0, 0, -0.6), Vector3(12, 0, 0))
		_dishes.append(dish)
		MeshKit.sphere(n, 0.5, MeshKit.glow_mat(Color(1, 0.08, 0.04), 8.0), Vector3(0, 21.8, 0))


func _build_smoke(m: Dictionary, y: float) -> void:
	# Savu kertoo tuulen suunnan maassa.
	var p := CPUParticles3D.new()
	p.position = Vector3(-14, y + 0.4, 10)
	p.amount = 70
	p.lifetime = 11.0
	p.preprocess = 11.0
	p.direction = (JumpPhysics.wind_at(m.wind, 30.0) + Vector3.UP * 1.4).normalized()
	p.spread = 7.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = m.wind.low * 0.85
	p.initial_velocity_max = m.wind.low * 1.2
	p.scale_amount_min = 7.0
	p.scale_amount_max = 11.0
	p.scale_amount_curve = Curve.new()
	p.scale_amount_curve.add_point(Vector2(0, 0.10))
	p.scale_amount_curve.add_point(Vector2(1, 1.0))
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.36, 0.08, 0.75))
	g.set_color(1, Color(0.95, 0.55, 0.35, 0.0))
	p.color_ramp = g
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = Gradient.new()
	tex.gradient.set_color(0, Color.WHITE)
	tex.gradient.set_color(1, Color(1, 1, 1, 0))
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.billboard_keep_scale = true
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = tex
	sm.roughness = 1.0
	var q := QuadMesh.new()
	q.material = sm
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_site.add_child(p)
