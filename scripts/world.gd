extends Node3D
signal struck(distance: float)      ## salama iski, etäisyys kamerasta (m)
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
var _birches: MultiMeshInstance3D
var _birch_mat: ShaderMaterial
var _houses: MultiMeshInstance3D
var _house_mat: ShaderMaterial
var _grass: MultiMeshInstance3D
var _grass_mat: ShaderMaterial
var _clouds: MeshInstance3D
var _cloud_mat: ShaderMaterial
var _tree_range := 500.0
var _quality := 1
var _streaks: MeshInstance3D
var _streak_mat: ShaderMaterial
var _precip: MeshInstance3D
var _precip_mat: ShaderMaterial
var _precip_kind := ""
var _precip_top := 0.0
var _precip_move := Vector3.ZERO
var _storm := false
var _next_strike := 6.0
var _flash := 0.0
var _flash_age := 9.0
var _flash_pos := Vector3.ZERO
var _bolt: MeshInstance3D
var _bolt_light: DirectionalLight3D
var _site: Node3D
var _dishes: Array[Node3D] = []
var _strobes: Array[Node3D] = []
var _time := 0.0
var _boats: Array[Node3D] = []
var _wakes: Array[MeshInstance3D] = []
var _boat_speed := 0.0
var _boat_target := Vector3.INF   ## Hyppääjä, jota ensimmäinen vene hakee


func _ready() -> void:
	_build_environment()
	_build_terrain()
	_build_trees()
	_build_houses()
	_build_grass()
	_build_clouds()
	_build_streaks()
	_build_precip()


func setup(m: Dictionary, radars: Array) -> void:
	var l := Missions.look(m)
	TerrainMath.set_place(m)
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
	env.fog_light_color = l.get("haze", l.horizon)
	env.fog_density = l.fog
	env.tonemap_exposure = l.exposure
	env.adjustment_saturation = l.get("saturation", 0.86)
	base_exposure = l.exposure
	var ground: Array[ShaderMaterial] = [_tree_mat, _birch_mat, _house_mat, _grass_mat]
	for t in _terrain: ground.append(t.material_override)
	for g in ground:
		for k in [["seed_offset", m.seed], ["coast", TerrainMath.coast], ["dz", TerrainMath.dz], ["mountain", TerrainMath.mountain], ["snow", m.snow], ["night", l.night], ["sun_dir", sun_dir], ["cloud_alt", m.cloud_alt], ["cover", m.cover]]:
			g.set_shader_parameter(k[0], k[1])
	for k in [["bottom", m.cloud_alt - m.cloud_thick * 0.5], ["thickness", m.cloud_thick], ["cover", m.cover], ["sun_dir", sun_dir], ["sun_color", l.sun],
			["lit", l.cloud_lit], ["shade", l.cloud_shade], ["horizon", l.horizon], ["glow", l.glow], ["fog", l.fog], ["mist", l.mist]]:
		_cloud_mat.set_shader_parameter(k[0], k[1])
	_precip_kind = m.get("rain", "")
	_precip_top = m.cloud_alt
	var snowing := _precip_kind == "lumi"
	_precip_mat.set_shader_parameter("size", 0.017 if snowing else 0.0065)
	_precip_mat.set_shader_parameter("shutter", 0.006 if snowing else 0.022)
	_precip_mat.set_shader_parameter("tint", l.horizon.lerp(Color.WHITE, 0.55 if snowing else 0.25))
	_storm = m.get("storm", false)
	_flash_age = 9.0
	_next_strike = 5.0
	_show_flash(Vector3.ZERO)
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
		t.material_override.set_shader_parameter("center", Vector2(cam.x, cam.z))
		var h := cell * (GRID * 0.5 - 0.5)      # tasot menevät hieman päällekkäin, ettei saumaan jää rakoa
		hole = Vector4(c.x - h, c.y - h, c.x + h, c.y + h)
	var here := Vector2(cam.x, cam.z)
	for g in [[_trees, _tree_mat, 1600.0, 700.0], [_birches, _birch_mat, 1600.0, 700.0], [_houses, _house_mat, 4500.0, 2100.0], [_grass, _grass_mat, 45.0, 40.0]]:
		g[0].visible = agl < g[2]
		if g[0].visible:
			g[1].set_shader_parameter("center", here)
			g[0].custom_aabb = AABB(Vector3(cam.x - g[3], -10, cam.z - g[3]), Vector3(g[3] * 2.0, 3500, g[3] * 2.0))
	_grass.visible = _grass.visible and _quality > 0
	_clouds.position = cam
	if _storm: _step_storm(cam, dt)
	_step_boats(dt)
	for d in _dishes:
		d.rotate_y(dt * 1.4)
	for i in _strobes.size():
		_strobes[i].visible = fmod(_time + i * 0.08, 1.2) < 0.18


## Alue, jolla ei kasva ruohoa.
func keep_bare(r: Rect2) -> void:
	_grass_mat.set_shader_parameter("bare", Vector4(r.position.x, r.position.y, r.end.x, r.end.y))


func clock() -> float:
	return _time


# --- Meri -------------------------------------------------------------------

## Ensimmäinen vene lähtee hakemaan hyppääjää.
func send_boat(to: Vector3) -> void:
	if _boat_target != Vector3.INF or _boats.is_empty(): return
	_boat_target = Vector3(to.x, 0, to.z)
	var gap := _boats[0].position - _boat_target
	gap.y = 0.0
	# Kaukaa tuleva vene siirretään lähemmäs, jotta se ehtii perille
	if gap.length() > 62.0: _boats[0].position = _boat_target + gap.normalized() * 62.0


func _step_boats(dt: float) -> void:
	for i in _boats.size():
		var b := _boats[i]
		var swell := _time * 1.1 + i * 2.0
		b.position.y = -0.14 + 0.10 * sin(swell) + 0.05 * sin(swell * 2.3)
		b.rotation.x = 0.030 * sin(swell * 1.2 + 1.0) + (0.07 * _boat_speed / 10.0 if i == 0 else 0.0)
		b.rotation.z = 0.040 * sin(swell * 0.9)
		_wakes[i].visible = i == 0 and _boat_speed > 0.8
	if _boat_target == Vector3.INF or _boats.is_empty(): return
	var boat := _boats[0]
	var to := _boat_target - boat.position
	to.y = 0.0
	var want := clampf((to.length() - 3.6) * 0.9, 0.0, 10.0)
	_boat_speed = move_toward(_boat_speed, want, dt * 6.0)
	if to.length() > 0.5:
		boat.position += to.normalized() * _boat_speed * dt
		boat.rotation.y = lerp_angle(boat.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-dt * 2.5))
	_wakes[0].scale = Vector3(1.0, 1.0, _boat_speed / 10.0 + 0.05)


## Roiskahdus, kun hyppääjä osuu veteen.
func splash(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.position = Vector3(at.x, 0.05, at.z)
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = 130
	p.lifetime = 1.5
	p.direction = Vector3.UP
	p.spread = 38.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -9.8, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.55
	p.scale_amount_min = 0.15
	p.scale_amount_max = 0.55
	var fade := Gradient.new()
	fade.set_color(0, Color(0.92, 0.96, 1.0, 0.75))
	fade.set_color(1, Color(0.85, 0.92, 0.98, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	var white := _puff_material(false)
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = white
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_site.add_child(p)
	p.emitting = true


## Poijurengas, lautta, kaksi venettä miehistöineen ja partiolaiva.
func _build_sea_site(m: Dictionary, panel: Material) -> void:
	var into_wind: float = m.wind.to + 180.0
	var raft := _on_ground(_site, 0, 0, -into_wind)
	for s in [-1.0, 1.0]:
		MeshKit.box(raft, Vector3(1.4, 0.35, 9.0), panel, Vector3(0, 0.10, 0), Vector3(0, s * 45.0, 0))
	var orange := MeshKit.mat(Color(0.95, 0.26, 0.04), 0.5)
	for i in 8:
		var a := TAU * i / 8.0
		var b := _on_ground(_site, cos(a) * 42.0, sin(a) * 42.0)
		MeshKit.sphere(b, 0.65, orange, Vector3(0, 0.15, 0))
		MeshKit.cylinder(b, 0.05, 0.05, 1.1, MeshKit.mat(Color(0.1, 0.1, 0.1)), Vector3(0, 1.1, 0))
		_strobes.append(MeshKit.sphere(b, 0.24, MeshKit.glow_mat(Color(0.75, 0.9, 1.0), 9.0), Vector3(0, 1.75, 0)))
	var foam := StandardMaterial3D.new()
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.albedo_color = Color(0.86, 0.92, 0.95, 0.75)
	foam.albedo_texture = _puff_texture()
	foam.roughness = 0.9
	for k in [[Vector2(17, -13), 200.0], [Vector2(-24, 19), 70.0]]:
		var boat := _on_ground(_site, k[0].x, k[0].y, k[1])
		var hull: Node3D = preload("res://models/boat.glb").instantiate()
		boat.add_child(hull)
		Helicopter.paint(hull)
		var pilot := Soldier.new()
		boat.add_child(pilot)
		pilot.position = Vector3(0, 0.24 + Soldier.HIP, 1.0)
		pilot.pose("stand", 1.0)
		var wake := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(3.4, 16.0)
		plane.center_offset = Vector3(0, 0.06, 8.5)
		wake.mesh = plane
		wake.material_override = foam
		wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		boat.add_child(wake)
		_boats.append(boat)
		_wakes.append(wake)
	var ship := _on_ground(_site, -210.0, 150.0, 35.0)
	var body: Node3D = preload("res://models/ship.glb").instantiate()
	ship.add_child(body)
	Helicopter.paint(body)


## Ilmavirran viirut kameran ympärillä.
func set_streaks(cam: Vector3, velocity: Vector3, strength: float) -> void:
	_streaks.visible = strength > 0.01
	_streaks.position = cam
	_streak_mat.set_shader_parameter("cam_mod", Vector3(fposmod(cam.x, 26.0), fposmod(cam.y, 26.0), fposmod(cam.z, 26.0)))
	_streak_mat.set_shader_parameter("velocity", velocity)
	_streak_mat.set_shader_parameter("strength", strength)


## Sade tai lumisade kameran ympärillä. Pilvien yläpuolella ei sada.
func set_precip(cam: Vector3, velocity: Vector3, wind: Vector3, dt: float, on: bool) -> void:
	_precip.visible = on and _precip_kind != "" and _quality >= 0 and cam.y < _precip_top + 100.0
	if not _precip.visible: return
	var fall := wind + Vector3.DOWN * (1.6 if _precip_kind == "lumi" else 9.0)
	_precip_move += fall * dt
	var shift := cam - _precip_move
	_precip.position = cam
	_precip_mat.set_shader_parameter("shift", Vector3(fposmod(shift.x, 22.0), fposmod(shift.y, 22.0), fposmod(shift.z, 22.0)))
	_precip_mat.set_shader_parameter("relative", fall - velocity)
	_precip_mat.set_shader_parameter("strength", (0.75 if _precip_kind == "lumi" else 0.30) * (1.0 - smoothstep(_precip_top - 200.0, _precip_top + 100.0, cam.y)))


func precip_level(y: float) -> float:
	return 1.0 - smoothstep(_precip_top - 200.0, _precip_top + 100.0, y) if _precip_kind == "vesi" else 0.0


# --- Ukkonen ----------------------------------------------------------------

func _step_storm(cam: Vector3, dt: float) -> void:
	_flash_age += dt
	_next_strike -= dt
	if _next_strike <= 0.0:
		_next_strike = randf_range(7.0, 15.0)
		_flash_age = 0.0
		var far := randf_range(1400.0, 5200.0)
		var a := randf() * TAU
		_flash_pos = Vector3(cam.x + cos(a) * far, _precip_top - 150.0, cam.z + sin(a) * far)
		_build_bolt()
		struck.emit(cam.distance_to(_flash_pos))
	_show_flash(cam)


## Salama: yksi kirkas välähdys ja himmeämpi jälkihehku. Välähdyksiä ei toisteta nopeasti.
func _show_flash(cam: Vector3) -> void:
	var t := _flash_age
	_flash = exp(-t * 7.0) + 0.45 * smoothstep(0.24, 0.30, t) * exp(-maxf(t - 0.30, 0.0) * 6.0)
	if t > 2.0 or not _storm: _flash = 0.0
	_bolt.visible = _flash > 0.12
	_cloud_mat.set_shader_parameter("flash", Vector4(_flash_pos.x, _flash_pos.y, _flash_pos.z, _flash * 1.3))
	_sky_mat.set_shader_parameter("flash", _flash * 0.55)
	var d := _flash_pos - cam
	if d.length() > 1.0: _sky_mat.set_shader_parameter("flash_dir", d.normalized())
	_bolt_light.visible = _flash > 0.02
	if _bolt_light.visible and d.length() > 1.0:
		_bolt_light.light_energy = _flash * 0.9 * clampf(2600.0 / d.length(), 0.35, 1.3)
		_bolt_light.look_at_from_position(Vector3.ZERO, -d.normalized() + Vector3(0.01, 0, 0))


## Haarautuva murtoviiva pilvestä maahan.
func _build_bolt() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ground := TerrainMath.ground(_flash_pos.x, _flash_pos.z)
	_bolt_branch(st, _flash_pos, Vector3(_flash_pos.x + randf_range(-300, 300), ground, _flash_pos.z + randf_range(-300, 300)), 7.0, 2)
	_bolt.mesh = st.commit()


func _bolt_branch(st: SurfaceTool, from: Vector3, to: Vector3, width: float, depth: int) -> void:
	var n := 16
	var last := from
	var long := from.distance_to(to)
	for i in range(1, n + 1):
		var p := from.lerp(to, float(i) / n)
		if i < n: p += Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)) * long * 0.035
		for side in [Vector3.RIGHT, Vector3.BACK]:
			var w: Vector3 = side * width * 0.5
			for v in [last - w, last + w, p + w, last - w, p + w, p - w]: st.add_vertex(v)
		if depth > 0 and i > 2 and i < n - 3 and randf() < 0.24:
			_bolt_branch(st, p, p + (to - from).normalized() * long * randf_range(0.12, 0.3) + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * long * 0.16, width * 0.45, depth - 1)
		last = p


func _build_precip() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 5200:
		var p := Vector3(rng.randf(), rng.randf(), rng.randf())
		for uv in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(uv)
			st.add_vertex(p)
	_precip_mat = ShaderMaterial.new()
	_precip_mat.shader = preload("res://shaders/precip.gdshader")
	_precip = MeshKit.add(self, st.commit(), _precip_mat)
	_precip.custom_aabb = AABB(Vector3.ONE * -20, Vector3.ONE * 40)
	_precip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_precip.visible = false
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(3.0, 3.3, 4.2)
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.disable_fog = true
	_bolt = MeshKit.add(self, null, glow)
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.visible = false
	_bolt_light = DirectionalLight3D.new()
	_bolt_light.light_color = Color(0.72, 0.80, 1.0)
	_bolt_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_bolt_light.visible = false
	add_child(_bolt_light)


func _build_environment() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = preload("res://shaders/sky.gdshader")
	_sky_mat.set_shader_parameter("low_tex", TextureKit.clouds_low())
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
	# Murretut sävyt ja hieman jyrkempi kontrasti
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.86
	env.adjustment_contrast = 1.07
	env.ssao_radius = 0.6
	env.ssao_intensity = 2.2
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_length = 26.0
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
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
		m.set_shader_parameter("low_tex", TextureKit.clouds_low())
		m.set_shader_parameter("puff_tex", TextureKit.clouds_puff())
		m.set_shader_parameter("grunge", TextureKit.grunge())
		var mi := MeshKit.add(self, mesh, m)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1, 0, -1) * cell * GRID * 0.5 + Vector3.DOWN * 10.0, Vector3(cell * GRID, 3500, cell * GRID))
		_terrain.append(mi)


## Kuva-asetus: 0 = kevyt, 1 = normaali, 2 = hieno.
func set_quality(q: int) -> void:
	_quality = q
	_cloud_mat.set_shader_parameter("steps", [12, 26, 44][q])
	env.ssao_enabled = q > 0
	env.glow_enabled = q > 0
	var side: int = [90, 150, 210][q]
	_tree_range = side * 7.0 * 0.5 * 0.92
	for t in [[_trees, _tree_mat], [_birches, _birch_mat]]:
		t[0].multimesh.visible_instance_count = side * side
		t[1].set_shader_parameter("side", side)
		t[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for t in _terrain: t.material_override.set_shader_parameter("tree_range", _tree_range)
	_sun.directional_shadow_max_distance = [70.0, 130.0, 260.0][q]
	var vp := get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.scaling_3d_scale = [0.70, 1.0, 1.0][q]


## Valonsäteet lasketaan vain matkustamossa.
func set_light_shafts(on: bool) -> void:
	env.volumetric_fog_enabled = on and _quality > 0


func _build_trees() -> void:
	_tree_mat = ShaderMaterial.new()
	_tree_mat.shader = preload("res://shaders/trees.gdshader")
	_tree_mat.set_shader_parameter("height", 15.0)
	_trees = _multimesh(_spruce_mesh(), 210 * 210, _tree_mat)
	_birch_mat = ShaderMaterial.new()
	_birch_mat.shader = preload("res://shaders/trees.gdshader")
	_birch_mat.set_shader_parameter("birch", 1.0)
	_birch_mat.set_shader_parameter("height", 13.0)
	_birches = _multimesh(_birch_mesh(), 210 * 210, _birch_mat)


func _tree_tri(st: SurfaceTool, v: Array, n: Array, shade: Array, out: Vector3) -> void:
	var flip: bool = (v[1] - v[0]).cross(v[2] - v[0]).dot(out) > 0.0
	for i in ([0, 2, 1] if flip else [0, 1, 2]):
		st.set_normal(n[i])
		st.set_color(Color(shade[i], 0, 0))
		st.add_vertex(v[i])


func _trunk(st: SurfaceTool, height: float, radius: float) -> void:
	for i in 5:
		var a := Vector3(cos(TAU * i / 5.0), 0, sin(TAU * i / 5.0))
		var b := Vector3(cos(TAU * (i + 1) / 5.0), 0, sin(TAU * (i + 1) / 5.0))
		_tree_tri(st, [a * radius, b * radius, Vector3.UP * height], [a, b, a], [2.0, 2.0, 2.0], a + b)


## Kuusi: sahalaitaisia oksakerroksia, jotka roikkuvat reunoilta.
func _spruce_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 4.0, 0.22)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for layer in 6:
		var y := 1.6 + layer * 2.1
		var r := 2.7 * pow(1.0 - layer / 6.6, 0.85)
		var top := Vector3.UP * (y + 3.0 if layer < 5 else 15.0)
		var spin := rng.randf() * TAU
		var ring: Array[Vector3] = []
		for i in 12:
			var a := spin + TAU * i / 12.0
			var out := r * ((1.0 if i % 2 == 0 else 0.62) + rng.randf_range(-0.10, 0.10))
			ring.append(Vector3(cos(a) * out, y - (0.55 if i % 2 == 0 else 0.0), sin(a) * out))
		for i in 12:
			var p := ring[i]
			var q := ring[(i + 1) % 12]
			var np := Vector3(p.x, r * 0.55, p.z).normalized()
			var nq := Vector3(q.x, r * 0.55, q.z).normalized()
			_tree_tri(st, [p, q, top], [np, nq, (np + nq).normalized()], [1.0 if i % 2 == 0 else 0.55, 0.55 if i % 2 == 0 else 1.0, 0.15], np + nq)
	return st.commit()


## Lehtipuu: kolme epäsäännöllistä latvustoa.
func _birch_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 9.0, 0.17)
	for blob in [[Vector3(0, 6.2, 0), Vector3(2.1, 2.6, 2.1)], [Vector3(0.7, 8.6, 0.4), Vector3(1.8, 2.4, 1.7)], [Vector3(-0.3, 10.8, -0.3), Vector3(1.2, 2.2, 1.2)]]:
		var c: Vector3 = blob[0]
		var e: Vector3 = blob[1]
		var at := func(i: int, j: int) -> Vector3:
			var lat := PI * j / 5.0
			var lon := TAU * (i % 8) / 8.0
			var k := 0.62 + 0.66 * TerrainMath.hash2((i % 8) + j * 17 + int(c.y * 10.0), j)
			if j == 0 or j == 5: k = 1.0
			return Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon)) * k
		for j in 5:
			for i in 8:
				var q: Array = [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
				for t in [[0, 1, 2], [0, 2, 3]]:
					var v := []
					var n := []
					var s := []
					for k in t:
						var u: Vector3 = q[k]
						v.append(c + u * e)
						n.append(u.normalized())
						s.append(clampf(0.55 + 0.5 * u.y + (u.length() - 1.0) * 1.2, 0.15, 1.2))
					if (v[1] - v[0]).cross(v[2] - v[0]).length() > 0.0001:
						_tree_tri(st, v, n, s, n[0] + n[1] + n[2])
	return st.commit()


func _build_houses() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 4.2
	var l := 6.0
	var e := 3.6
	var top := 6.4
	var quad := func(p: Array, uv: Array, roof: float) -> void:
		var n: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
		var mid: Vector3 = (p[0] + p[2]) * 0.5
		if n.dot(mid - Vector3(0, 2.5, 0)) < 0.0: n = -n
		var flip: bool = (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0
		for i in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
			st.set_normal(n)
			st.set_uv(uv[i])
			st.set_color(Color(roof, 0, 0))
			st.add_vertex(p[i])
	for s in [-1.0, 1.0]:
		quad.call([Vector3(s * w, 0, -l), Vector3(s * w, 0, l), Vector3(s * w, e, l), Vector3(s * w, e, -l)], [Vector2(-l, 0), Vector2(l, 0), Vector2(l, e), Vector2(-l, e)], 0.0)
		quad.call([Vector3(-w, 0, s * l), Vector3(w, 0, s * l), Vector3(w, e, s * l), Vector3(-w, e, s * l)], [Vector2(-w, 0), Vector2(w, 0), Vector2(w, e), Vector2(-w, e)], 0.0)
		quad.call([Vector3(-w, e, s * l), Vector3(w, e, s * l), Vector3(0, top, s * l), Vector3(0, top, s * l)], [Vector2(-w, 5), Vector2(w, 5), Vector2(0, 7), Vector2(0, 7)], 0.0)
		quad.call([Vector3(s * (w + 0.5), e - 0.32, -l - 0.5), Vector3(s * (w + 0.5), e - 0.32, l + 0.5), Vector3(0, top + 0.08, l + 0.5), Vector3(0, top + 0.08, -l - 0.5)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 1.0)
		for f in [[Vector3(s * 0.4, 5.2, 1.6), Vector3(s * 0.4, 5.2, 2.4), Vector3(s * 0.4, 7.4, 2.4), Vector3(s * 0.4, 7.4, 1.6)], [Vector3(-0.4, 5.2, 2.0 + s * 0.4), Vector3(0.4, 5.2, 2.0 + s * 0.4), Vector3(0.4, 7.4, 2.0 + s * 0.4), Vector3(-0.4, 7.4, 2.0 + s * 0.4)]]:
			quad.call(f, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 1.0)
	_house_mat = ShaderMaterial.new()
	_house_mat.shader = preload("res://shaders/house.gdshader")
	_houses = _multimesh(st.commit(), 64 * 64, _house_mat)


func _build_grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var a := TAU * i / 7.0
		var c := Vector3(cos(a), 0, sin(a)) * 0.09
		var side := Vector3(-sin(a * 1.7), 0, cos(a * 1.7)) * 0.022
		for v in [c - side, c + side, c * 2.4 + Vector3.UP * (0.28 + 0.14 * float(i % 3) * 0.5)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = preload("res://shaders/grass.gdshader")
	_grass = _multimesh(st.commit(), 110 * 110, _grass_mat)


func _build_clouds() -> void:
	var quad := QuadMesh.new()
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = preload("res://shaders/clouds.gdshader")
	_cloud_mat.render_priority = -20
	_cloud_mat.set_shader_parameter("low_tex", TextureKit.clouds_low())
	_cloud_mat.set_shader_parameter("puff_tex", TextureKit.clouds_puff())
	_clouds = MeshKit.add(self, quad, _cloud_mat)
	_clouds.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
	_boats.clear()
	_wakes.clear()
	_boat_target = Vector3.INF
	_boat_speed = 0.0
	var y := TerrainMath.dz_height()
	var tight: bool = m.has("mountain")
	var into_wind: float = m.wind.to + 180.0
	# T-merkki: poikkipalkki on tuulen yläpuolella, joten varsi näyttää laskusuunnan.
	var panel := MeshKit.mat(Color(1.0, 0.30, 0.04), 0.9)
	panel.emission_enabled = true
	panel.emission = Color(1.0, 0.28, 0.03)
	panel.emission_energy_multiplier = 0.35 if l.night < 0.5 else 0.9
	if not m.get("task", false): _build_smoke(m, y)
	if m.get("sea", false):
		_build_sea_site(m, panel)
		return
	var t := _on_ground(_site, 0, 0, -into_wind)
	MeshKit.box(t, Vector3(2.2, 0.06, 14), panel, Vector3(0, 0.08, 0))
	MeshKit.box(t, Vector3(12, 0.06, 2.2), panel, Vector3(0, 0.08, -8))
	# Maalialueen merkkivalot
	for i in 8:
		var a := TAU * i / 8.0
		var s := _on_ground(_site, cos(a) * (36.0 if tight else 42.0), sin(a) * (36.0 if tight else 42.0))
		MeshKit.cylinder(s, 0.05, 0.05, 0.6, MeshKit.mat(Color(0.1, 0.1, 0.1)), Vector3(0, 0.3, 0))
		_strobes.append(MeshKit.sphere(s, 0.28, MeshKit.glow_mat(Color(0.75, 0.9, 1.0), 9.0), Vector3(0, 0.75, 0)))
	# Tukikohta aukean laidalla
	var green := MeshKit.mat(Color(0.14, 0.16, 0.09), 0.9)
	var canvas_mat := MeshKit.camo_mat(1.1)
	var black := MeshKit.mat(Color(0.03, 0.03, 0.03), 0.9)
	var glass := MeshKit.mat(Color(0.03, 0.04, 0.05), 0.1, 0.5)
	for i in (0 if tight or m.get("task", false) else 2):
		var tr := _on_ground(_site, 78.0 + i * 13.0, -52.0 + i * 5.0, 25.0)
		MeshKit.box(tr, Vector3(2.4, 0.35, 7.2), black, Vector3(0, 0.85, 0))
		MeshKit.box(tr, Vector3(2.4, 1.7, 1.9), green, Vector3(0, 1.85, -2.6))
		MeshKit.box(tr, Vector3(2.1, 0.65, 0.05), glass, Vector3(0, 2.25, -3.56))
		MeshKit.box(tr, Vector3(2.5, 1.9, 4.9), canvas_mat, Vector3(0, 2.05, 1.1))
		for w in [-2.5, 1.2, 2.6]:
			for s in [-1.0, 1.0]:
				MeshKit.cylinder(tr, 0.55, 0.55, 0.35, black, Vector3(s * 1.1, 0.55, w), Vector3(0, 0, 90))
	for i in (0 if m.get("task", false) else 3):
		var tent := _on_ground(_site, 70.0 + i * 11.0, -84.0 + i * 3.0, 12.0)
		if tight: tent.position = Vector3(16.0 + i * 10.0, y, -44.0 + i * 8.0)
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
	var q := QuadMesh.new()
	q.material = _puff_material(true)
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_site.add_child(p)


static func _puff_texture() -> GradientTexture2D:
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = Gradient.new()
	tex.gradient.set_color(0, Color.WHITE)
	tex.gradient.set_color(1, Color(1, 1, 1, 0))
	return tex


## Pehmeä hiukkanen. fade = häivytetään kameran lähellä.
static func _puff_material(fade: bool) -> StandardMaterial3D:
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if fade:
		sm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		sm.distance_fade_min_distance = 4.0
		sm.distance_fade_max_distance = 22.0
	sm.billboard_keep_scale = true
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = _puff_texture()
	sm.roughness = 1.0
	return sm
