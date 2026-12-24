extends Node3D
## Pelin kulku: valikko, matkustamo, hyppy, laskeutuminen ja arvio.

enum State { MENU, CABIN, AIR, LANDED, DEBRIEF }

const PLANE_SPEED := 90.0
const RAMP_TIME := 6.0         ## Ramppi alkaa aueta
const GREEN_TIME := 24.0       ## Vihreä valo syttyy
const GREEN_LENGTH := 25.0
const WALK_SPEED := 1.9
const RUN_SPEED := 4.8
const FLIP_FLOOR := 550.0       ## Tätä matalammalla voltteja ei enää aloiteta
const WARPS := [1, 2, 4, 8]
const O2_LIMIT := 4200.0       ## Tämän yläpuolella tarvitaan happea
const O2_SECONDS := 1000.0

var state := State.MENU
var mission: Dictionary = Missions.LIST[0]
var mission_index := 0
var jumper: JumpPhysics.Jumper
var agl := 0.0
var reach := Vector3.ZERO
var radars: Array = []
var signal_state := 1
var mask_on := false
var oxygen := 1.0
var hypoxia := 0.0
var detected := 0.0
var seen := false
var warp := 1
var message := ""
var message_time := 0.0
var message_color := Color.WHITE
var last_result := {}
var last_score := {}
var best := {}
var save_path := "user://tulokset.cfg"

var aircraft: Aircraft
var player: Soldier
var chute: Parachute
var sound: Node
var _team: Array[Dictionary] = []
var _fx: ColorRect
var _plane_pos := Vector3.ZERO
var _cabin_time := 0.0
var _local := Vector3.ZERO      # pelaajan paikka koneen koordinaateissa
var _face := 0.0                # kulkusuunta matkustamossa, 0 = kohti perää
var _auto_run := false
var _run_speed := WALK_SPEED
var _exit_flip := JumpPhysics.Flip.NONE   # voltti, joka alkaa rampin reunalta
var _open_after_flip := false
var _leap := 0.0                # ponnistuksen voima 0..1
var _look := Vector2.ZERO       # hiirikameran poikkeama: yaw, pitch (astetta)
var _look_idle := 0.0
var _air_time := 0.0
var _exit_view := 0.0
var _space_free := false
var _nvg := false
var first_person := false
var quality := 1                # 0 = kevyt, 1 = normaali, 2 = hieno
var _auto_quality := true       # kevennetään itsestään, kunnes pelaaja valitsee laadun
var _slow_time := 0.0
var _landed_time := 0.0
var _landing_text := ["", ""]
var _call_done := false
var _hover := 0.0
var _cam_heading := 0.0

@onready var cam: Camera3D = $Camera
@onready var world: Node3D = $World
@onready var hud: Control = $UI/HUD
@onready var menu: Control = $UI/Menu


func _ready() -> void:
	_setup_input()
	hud.game = self
	sound = preload("res://scripts/sound.gd").new()
	add_child(sound)
	aircraft = Aircraft.new()
	add_child(aircraft)
	player = Soldier.new()
	add_child(player)
	chute = Parachute.new()
	add_child(chute)
	for i in 3:
		var s := Soldier.new()
		add_child(s)
		var c := Parachute.new()
		add_child(c)
		_team.append({body = s, chute = c})
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	_fx = ColorRect.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/screen_fx.gdshader")
	_fx.material = sm
	layer.add_child(_fx)
	menu.mission_chosen.connect(start)
	menu.mission_hovered.connect(_preview)
	menu.resume.connect(_unpause)
	menu.restart.connect(func() -> void: start(mission_index))
	menu.to_menu.connect(open_menu)
	menu.settings_opened.connect(_open_settings)
	menu.settings_closed.connect(_close_settings)
	menu.volume_changed.connect(func(id: String, v: float) -> void:
		sound.muted = false
		sound.set_volume(id, v))
	menu.quality_changed.connect(func(q: int) -> void:
		quality = q
		_auto_quality = false
		world.set_quality(q))
	menu.volume_released.connect(func(id: String) -> void:
		if id != "ambient": sound.play("beep"))
	_load_best()
	_load_quality()
	open_menu()


func _setup_input() -> void:
	var keys := {
		fwd = [KEY_W, KEY_UP], back = [KEY_S, KEY_DOWN], left = [KEY_A, KEY_LEFT], right = [KEY_D, KEY_RIGHT],
		action = [KEY_SPACE], oxygen = [KEY_O], nvg = [KEY_N], time_warp = [KEY_T], pause = [KEY_ESCAPE, KEY_P],
		run = [KEY_SHIFT], flip = [KEY_F], view = [KEY_V], mute = [KEY_M], fullscreen = [KEY_F11],
	}
	var pads := {action = JOY_BUTTON_A, run = JOY_BUTTON_LEFT_STICK, flip = JOY_BUTTON_LEFT_SHOULDER, oxygen = JOY_BUTTON_X, nvg = JOY_BUTTON_Y, time_warp = JOY_BUTTON_RIGHT_SHOULDER, view = JOY_BUTTON_RIGHT_STICK, pause = JOY_BUTTON_START}
	var axes := {fwd = [JOY_AXIS_LEFT_Y, -1.0], back = [JOY_AXIS_LEFT_Y, 1.0], left = [JOY_AXIS_LEFT_X, -1.0], right = [JOY_AXIS_LEFT_X, 1.0]}
	for a in keys:
		if InputMap.has_action(a): continue
		InputMap.add_action(a, 0.25)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
		if pads.has(a):
			var b := InputEventJoypadButton.new()
			b.button_index = pads[a]
			InputMap.action_add_event(a, b)
		if axes.has(a):
			var m := InputEventJoypadMotion.new()
			m.axis = axes[a][0]
			m.axis_value = axes[a][1]
			InputMap.action_add_event(a, m)


# --- Tilat -----------------------------------------------------------------

func playing() -> bool:
	return state in [State.CABIN, State.AIR, State.LANDED]


func open_menu() -> void:
	get_tree().paused = false
	state = State.MENU
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_nvg = false
	hypoxia = 0.0
	player.visible = false
	chute.visible = false
	for t in _team:
		t.body.visible = false
		t.chute.visible = false
	aircraft.visible = true
	aircraft.ramp_open = 1.0
	_prepare(mission_index)
	menu.show_main(best)


func _preview(i: int) -> void:
	if state == State.MENU and i != mission_index:
		_prepare(i)


func _prepare(i: int) -> void:
	mission_index = i
	mission = Missions.LIST[i]
	radars.clear()
	var d := JumpPhysics.heading_vec(mission.heading)
	for r in mission.radars:
		radars.append({pos = -d * r.along + Vector3(-d.z, 0, d.x) * r.side, r = r.r})
	world.setup(mission, radars)
	var l: Dictionary = Missions.LIGHTS[mission.light]
	aircraft.set_lamps(l.lamp, l.lamp_energy, l.horizon, maxf(0.6, l.ambient_energy * 2.2))
	_plane_pos = exit_point() - d * PLANE_SPEED * (GREEN_TIME + 4.0)
	_place_plane()


## Laskettu irrotuspiste: tästä vapaapudotus vie lähelle maalia.
func exit_point() -> Vector3:
	var alt: float = mission.alt + TerrainMath.DZ_HEIGHT
	if mission.distance > 0.0:
		return -JumpPhysics.heading_vec(mission.heading) * mission.distance + Vector3.UP * alt
	var drift := JumpPhysics.fall_drift(alt, mission.open_call, mission.heading, PLANE_SPEED, mission.wind)
	var side := JumpPhysics.wind_at(mission.wind, 500.0).normalized() * 420.0
	return Vector3(-drift.x, alt, -drift.z) - side


func start(i: int) -> void:
	get_tree().paused = false
	_prepare(i)
	menu.clear()
	hud.build_map(exit_point(), mission.snow)
	state = State.CABIN
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_cabin_time = 0.0
	_local = Vector3(0.0, 0, -1.2)
	_face = 0.0
	_auto_run = false
	_run_speed = WALK_SPEED
	_exit_flip = JumpPhysics.Flip.NONE
	_open_after_flip = false
	_look = Vector2.ZERO
	warp = 1
	mask_on = false
	player.has_mask = false
	oxygen = 1.0
	hypoxia = 0.0
	detected = 0.0
	seen = false
	_nvg = false
	_call_done = false
	jumper = null
	last_result = {}
	signal_state = 1
	aircraft.visible = true
	aircraft.ramp_open = 0.0
	aircraft.set_signal(1)
	player.visible = true
	player.scale = Vector3.ONE
	chute.visible = false
	var spots := [Vector3(-0.55, 0, 3.6), Vector3(0.50, 0, 2.7), Vector3(0.55, 0, -4.9)]
	for k in 3:
		_team[k].merge({local = spots[k], jumper = null, exit_at = 0.0, slot = k, landed = false}, true)
		_team[k].body.visible = true
		_team[k].body.has_mask = mission.alt > O2_LIMIT
		_team[k].body.pose("stand", 1.0)
		_team[k].chute.visible = false
	say("Hyppymestari: valmistautukaa", Color(0.93, 0.9, 0.8), 3.5)


func say(text: String, col := Color(0.93, 0.9, 0.8), sec := 3.0) -> void:
	message = text
	message_color = col
	message_time = sec


func green_in() -> float:
	return maxf(0.0, GREEN_TIME - _cabin_time)


func needs_oxygen() -> bool:
	return mission.alt > O2_LIMIT


func view_heading() -> float:
	return fposmod(_cam_heading, 360.0)


## Yksi neuvo kerrallaan, tilanteen mukaan.
func hint() -> String:
	if needs_oxygen() and not mask_on and _altitude() > O2_LIMIT:
		return "O: pue happinaamari ennen rampin avautumista"
	if state == State.CABIN:
		if signal_state == 2:
			return "Välilyönti: juokse ja hyppää   F: hyppää voltilla (S + F taaksepäin)"
		return "WASD: kävele   Shift: juokse   Hyppää, kun valo vaihtuu vihreäksi."
	if state != State.AIR:
		return ""
	var j := jumper
	if j.mode == JumpPhysics.Mode.FALL:
		if _exit_view > 0.0:
			return ""
		if j.pos.y - TerrainMath.DZ_HEIGHT < mission.open_window[1] or (mission.distance > 0.0 and _air_time > 3.0):
			return "Välilyönti: avaa varjo"
		return "W: liu’u eteenpäin   A ja D: käänny   S: jarruta   F: voltti   T: nopeuta aikaa"
	if j.inflate < 1.0:
		return "Varjo avautuu"
	if j.stall > 1.8:
		return "Varjo sakkaa! Päästä jarrut."
	if agl < 90.0:
		return "Käänny vastatuuleen. Paina välilyönti pohjaan 4 metrissä." if agl > 14.0 else "Loppuveto: välilyönti!"
	return "A ja D: ohjaa   S: jarruta   W: vajoa nopeammin   T: nopeuta aikaa   V: kuvakulma"


func _altitude() -> float:
	return jumper.pos.y if jumper else _plane_pos.y


# --- Syötteet --------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("mute"):
		sound.muted = not sound.muted
	if e.is_action_pressed("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if not playing():
		return
	if e is InputEventMouseMotion:
		_look.x += e.relative.x * 0.16
		_look.y = clampf(_look.y - e.relative.y * 0.13, -55.0, 50.0)
		_look_idle = 0.0
	elif e.is_action_pressed("pause"):
		pause()
	elif e.is_action_pressed("oxygen"):
		mask_on = not mask_on
		player.has_mask = mask_on
		sound.play("tick")
	elif e.is_action_pressed("nvg"):
		_nvg = not _nvg
		sound.play("tick")
	elif e.is_action_pressed("view"):
		first_person = not first_person
		_look = Vector2(rad_to_deg(_face) if state == State.CABIN and first_person else _look.x, 0.0)
	elif e.is_action_pressed("time_warp"):
		warp = WARPS[(WARPS.find(warp) + 1) % WARPS.size()]
	elif e.is_action_pressed("action"):
		press_action()
	elif e.is_action_pressed("flip"):
		press_flip(Input.get_axis("back", "fwd"), Input.get_axis("left", "right"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and playing() and is_inside_tree() and not get_tree().paused:
		pause()


func _open_settings() -> void:
	sound.preview(true)
	menu.show_settings(sound.volumes, quality)


func _close_settings() -> void:
	sound.preview(false)
	sound.save_volumes()
	var f := ConfigFile.new()
	f.load(sound.SETTINGS_PATH)
	if not _auto_quality: f.set_value("kuva", "laatu", quality)
	f.save(sound.SETTINGS_PATH)
	if state == State.MENU: menu.show_main(best)
	else: menu.show_pause()


func pause() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.show_pause()


func _unpause() -> void:
	menu.clear()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func press_action() -> void:
	if state == State.CABIN:
		if signal_state == 2:
			_auto_run = true
		else:
			say("Odota vihreää valoa", Color(1, 0.35, 0.25), 1.5)
	elif state == State.AIR and jumper.mode == JumpPhysics.Mode.FALL and _air_time > 1.6:
		if jumper.flip == JumpPhysics.Flip.NONE: _open(false)
		else: _open_after_flip = true      # voltti pyöritetään ensin loppuun


## Voltin suunta tulee ohjauksesta: W tai ei mitään = eteen, S = taakse, A ja D = sivulle.
func press_flip(fwd: float, side: float) -> void:
	var kind := JumpPhysics.Flip.FRONT
	if fwd < -0.4: kind = JumpPhysics.Flip.BACK
	elif absf(side) > 0.4: kind = JumpPhysics.Flip.LEFT if side < 0.0 else JumpPhysics.Flip.RIGHT
	if state == State.CABIN:
		if signal_state == 2: _exit_flip = kind
		press_action()
	elif state == State.AIR and jumper.mode == JumpPhysics.Mode.FALL:
		if agl < FLIP_FLOOR: say("Liian matalalla volttiin. Avaa varjo!", Color(1, 0.4, 0.25), 2.0)
		else: JumpPhysics.start_flip(jumper, kind)


func read_controls() -> JumpPhysics.Controls:
	var f := Input.get_axis("back", "fwd")
	var c := JumpPhysics.Controls.new(f, Input.get_axis("left", "right"), maxf(0.0, -f))
	if not Input.is_action_pressed("action"): _space_free = true
	elif _space_free: c.brake = 1.0
	c.run = Input.is_action_pressed("run")
	c.flip = Input.is_action_pressed("flip")
	return c


# --- Silmukka --------------------------------------------------------------

## Jos kuva nykii useita sekunteja, vaihdetaan kevyempään laatuun.
func _watch_speed(dt: float) -> void:
	if not _auto_quality or quality == 0 or not playing(): return
	_slow_time = _slow_time + dt if dt > 1.0 / 32.0 else maxf(0.0, _slow_time - dt * 2.0)
	if _slow_time > 4.0:
		_slow_time = 0.0
		quality -= 1
		world.set_quality(quality)
		say("Grafiikka kevennetty", Color(0.93, 0.9, 0.8), 2.5)


func _process(dt: float) -> void:
	_watch_speed(dt)
	dt = minf(dt, 0.1)
	if state != State.MENU and state != State.DEBRIEF:
		var c := read_controls()
		advance(dt, c)
	elif state == State.MENU:
		_hover += dt
		_plane_pos += JumpPhysics.heading_vec(mission.heading) * PLANE_SPEED * dt
		_place_plane()
	_update_view(dt)


## Etenee pelissä dt sekuntia (reaaliaikaa). Testit kutsuvat tätä suoraan.
func advance(dt: float, c: JumpPhysics.Controls) -> void:
	message_time = maxf(0.0, message_time - dt)
	var w := effective_warp()
	# Nopeutettu aika ei saa tehdä ohjauksesta liian herkkää.
	c.turn /= pow(w, 0.6)
	var left := dt * w
	while left > 0.0001 and playing():
		var h := minf(left, 1.0 / 30.0)
		left -= h
		_step(h, c)


func effective_warp() -> int:
	if state == State.CABIN:
		return mini(warp, 4) if _cabin_time < GREEN_TIME - 3.0 else 1
	if state != State.AIR or _exit_view > 0.0:
		return 1
	if jumper.mode == JumpPhysics.Mode.FALL:
		if jumper.flip != JumpPhysics.Flip.NONE: return 1
		var margin: float = jumper.pos.y - TerrainMath.DZ_HEIGHT - mission.open_call
		if warp > 1 and margin < 500.0 and margin > 0.0: warp = 1
		return mini(warp, 4)
	if warp > 1 and agl < 350.0: warp = 1
	return warp if jumper.inflate >= 1.0 else 1


func _step(dt: float, c: JumpPhysics.Controls) -> void:
	_plane_pos += JumpPhysics.heading_vec(mission.heading) * PLANE_SPEED * dt
	_place_plane()
	match state:
		State.CABIN: _step_cabin(dt, c)
		State.AIR: _step_air(dt, c)
		State.LANDED:
			_landed_time += dt
			if _landed_time > 3.5: _debrief()
	_step_team(dt)
	_step_oxygen(dt)


func _place_plane() -> void:
	aircraft.position = _plane_pos
	aircraft.rotation_degrees = Vector3(0, -mission.heading, 0)


func _step_cabin(dt: float, c: JumpPhysics.Controls) -> void:
	var before := _cabin_time
	_cabin_time += dt
	aircraft.ramp_open = clampf((_cabin_time - RAMP_TIME) / 6.0, 0.0, 1.0)
	var passed := func(t: float) -> bool: return before < t and _cabin_time >= t
	if passed.call(RAMP_TIME - 0.5):
		say("Ramppi aukeaa")
		sound.play("horn")
	if passed.call(GREEN_TIME - 10.0): say("10 sekuntia")
	if passed.call(GREEN_TIME):
		signal_state = 2
		aircraft.set_signal(2)
		sound.play("go")
		say("Hyppää!", Color(0.5, 1.0, 0.45), 2.0)
	if passed.call(GREEN_TIME + GREEN_LENGTH):
		signal_state = 1
		aircraft.set_signal(1)
		_finish_without_landing("HYPPY PERUTTIIN", "Vihreä valo ehti sammua. Kone palaa tukikohtaan.")
		return
	# Liike katselusuunnan mukaan; 0 astetta = kohti perää.
	var a := deg_to_rad(_look.x)
	var ahead := Vector3(-sin(a), 0, cos(a))
	var side := Vector3(-cos(a), 0, -sin(a))
	var move := ahead * c.fwd + side * c.turn
	if _auto_run: move = Vector3(-_local.x * 0.4, 0, 1.0)
	if move.length() > 1.0: move = move.normalized()
	var running := _auto_run or (c.run and move.length() > 0.1)
	_run_speed = move_toward(_run_speed, RUN_SPEED if running else WALK_SPEED, dt * 7.0)
	var speed := _run_speed
	_local += move * speed * dt
	player.walk_speed = move.length() * speed
	if move.length() > 0.1:
		_face = lerp_angle(_face, atan2(-move.x, move.z), 1.0 - exp(-dt * 9.0))
	if first_person and not _auto_run: _face = a
	var limit_x := 0.78 if _local.z < Aircraft.RAMP_Z else 1.05
	if _local.z < CabinProps.CARGO_END:
		# Kuorman väliin mahtuu vain keskeltä: leveämmältä kävellessä kuorma pysäyttää.
		if absf(_local.x) > CabinProps.CARGO_AISLE + 0.12: _local.z = CabinProps.CARGO_END
		else: limit_x = CabinProps.CARGO_AISLE
	_local.x = clampf(_local.x, -limit_x, limit_x)
	var end := Aircraft.EXIT_Z + 0.4
	if aircraft.ramp_open < 1.0: end = Aircraft.RAMP_Z - 0.6
	elif signal_state != 2: end = Aircraft.EXIT_Z - 0.7
	_local.z = clampf(_local.z, Aircraft.FLOOR_FRONT + 0.8, end)
	if _local.z > Aircraft.EXIT_Z + 0.2:
		_exit_plane()


func _exit_plane() -> void:
	state = State.AIR
	var p := aircraft.transform * (_local + Vector3.UP * Soldier.HIP)
	# Juoksuvauhti vie taaksepäin koneeseen nähden, ja ponnistus nostaa hyppääjän kaareen.
	var pace := inverse_lerp(WALK_SPEED, RUN_SPEED, _run_speed)
	var v := JumpPhysics.heading_vec(mission.heading) * (PLANE_SPEED - _run_speed) + Vector3.UP * lerpf(0.6, 2.8, pace)
	jumper = JumpPhysics.Jumper.new(p, v, mission.heading)
	_leap = pace
	_air_time = 0.0
	_exit_view = 2.4
	if _exit_flip != JumpPhysics.Flip.NONE:
		JumpPhysics.start_flip(jumper, _exit_flip)
		_exit_view = 3.0
	_space_free = false
	_look = Vector2.ZERO
	_landed_time = 0.0


func _open(reserve: bool) -> void:
	if JumpPhysics.deploy(jumper, reserve):
		_space_free = false
		warp = 1
		sound.play("open")
		if reserve: say("Varalaukaisin avasi varavarjon", Color(1, 0.4, 0.25))


func _step_air(dt: float, c: JumpPhysics.Controls) -> void:
	_air_time += dt
	_exit_view = maxf(0.0, _exit_view - dt)
	if agl < FLIP_FLOOR and _air_time > 1.0 or _open_after_flip: c.flip = false
	var flips := jumper.flips
	JumpPhysics.step(jumper, c, mission.wind, dt)
	if jumper.flips > flips:
		say("Voltti!" if jumper.flips == 1 else "%d volttia!" % jumper.flips, Color(1, 0.62, 0.2), 1.6)
	if _open_after_flip and jumper.flip == JumpPhysics.Flip.NONE:
		_open_after_flip = false
		_open(false)
	var p := jumper.pos
	var ground := TerrainMath.ground(p.x, p.z)
	agl = p.y - Soldier.HIP - ground
	var dz_alt := p.y - TerrainMath.DZ_HEIGHT
	if jumper.mode == JumpPhysics.Mode.FALL:
		if not _call_done and dz_alt < mission.open_call and mission.distance == 0.0 or (mission.distance > 0.0 and not _call_done and _air_time > 3.5):
			_call_done = true
			sound.play("beep")
			say("Avaa varjo!", Color(1, 0.55, 0.2), 2.5)
		if agl < JumpPhysics.AAD_HEIGHT and jumper.vel.y < -35.0:
			_open(true)
	_step_radar(dt, dz_alt)
	if agl < 9.0 and jumper.mode == JumpPhysics.Mode.CANOPY and TerrainMath.forest(p.x, p.z) > 0.6:
		_land("puu")
	elif agl <= 0.0:
		_land("vesi" if TerrainMath.raw_height(p.x, p.z) < 0.0 and mission.snow < 0.5 else "maa")


func _step_radar(dt: float, dz_alt: float) -> void:
	seen = false
	if jumper.mode == JumpPhysics.Mode.CANOPY:
		if mission.radar_floor > 0.0 and dz_alt > mission.radar_floor:
			seen = true
		for r in radars:
			if Vector2(jumper.pos.x - r.pos.x, jumper.pos.z - r.pos.z).length() < r.r:
				seen = true
	if seen:
		var before := detected
		detected = minf(1.0, detected + dt / 25.0)
		if before < 1.0 and detected >= 1.0:
			say("Tutka havaitsi sinut", Color(1, 0.3, 0.2))


func _step_oxygen(dt: float) -> void:
	var high := _altitude() > O2_LIMIT
	if mask_on and high: oxygen = maxf(0.0, oxygen - dt / O2_SECONDS)
	var starving := high and needs_oxygen() and (not mask_on or oxygen <= 0.0)
	if state == State.CABIN and _cabin_time < RAMP_TIME: starving = false
	hypoxia = clampf(hypoxia + (dt / 35.0 if starving else -dt / 8.0), 0.0, 1.0)
	if hypoxia >= 1.0 and playing() and state != State.LANDED:
		_finish_without_landing("TAJUNNAN MENETYS", "Happi loppui kesken. Pue naamari O-näppäimellä ennen kuin ramppi aukeaa.")


func _land(surface: String) -> void:
	state = State.LANDED
	_landed_time = 0.0
	warp = 1
	var j := jumper
	var sink := -j.vel.y
	var dead := sink > (16.0 if surface == "maa" else 22.0)
	last_result = {
		dist = Vector2(j.pos.x, j.pos.z).length(), sink = sink, hspeed = Vector2(j.vel.x, j.vel.z).length(),
		surface = surface, reserve = j.reserve, detected = detected, dead = dead,
		open_agl = maxf(0.0, j.open_alt - TerrainMath.DZ_HEIGHT), window = mission.open_window, flips = j.flips,
	}
	last_score = JumpPhysics.score(last_result)
	if surface != "puu": j.pos.y = TerrainMath.ground(j.pos.x, j.pos.z) + Soldier.HIP
	j.mode = JumpPhysics.Mode.DOWN
	sound.play("thud")
	if dead: _landing_text = ["TEHTÄVÄ EPÄONNISTUI", "Osuit maahan liian kovaa."]
	elif surface == "puu": _landing_text = ["PUUHUN", "Jäit roikkumaan metsään. Etsi laskeutumiseen aukea."]
	elif surface == "vesi": _landing_text = ["JÄRVEEN", "Laskeuduit veteen. Pelastusliivi kantoi rantaan."]
	elif sink > 6.5: _landing_text = ["KOVA LASKU", "Aloita loppuveto noin neljä metriä ennen maata."]
	elif last_result.dist < 25.0: _landing_text = ["SUORAAN MAALIIN", "Ryhmä kokoontuu maalimerkille."]
	elif last_result.dist < 250.0: _landing_text = ["MAALIALUEELLA", "Hyvä hyppy. Ryhmä on koossa."]
	else: _landing_text = ["OHI MAALISTA", "Edessä on vielä marssi maalialueelle."]
	say("Maassa" if not dead else "", Color(0.93, 0.9, 0.8), 2.0)


func _debrief() -> void:
	state = State.DEBRIEF
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var old: int = best.get(mission.id, 0)
	var record: bool = last_score.total > old
	if record:
		best[mission.id] = last_score.total
		_save_best()
	menu.show_debrief(_landing_text[0], _landing_text[1], last_result, last_score, record)


func _finish_without_landing(title: String, text: String) -> void:
	state = State.DEBRIEF
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.show_debrief(title, text, {}, {}, false)


func _load_quality() -> void:
	var f := ConfigFile.new()
	if f.load(sound.SETTINGS_PATH) == OK and f.has_section_key("kuva", "laatu"):
		quality = clampi(int(f.get_value("kuva", "laatu")), 0, 2)
		_auto_quality = false
	world.set_quality(quality)


func _load_best() -> void:
	var f := ConfigFile.new()
	if f.load(save_path) == OK:
		for m in Missions.LIST:
			best[m.id] = int(f.get_value("pisteet", m.id, 0))


func _save_best() -> void:
	var f := ConfigFile.new()
	for k in best: f.set_value("pisteet", k, best[k])
	f.save(save_path)


# --- Ryhmä -----------------------------------------------------------------

func _step_team(dt: float) -> void:
	for t in _team:
		if t.landed: continue
		if t.jumper == null:
			_step_team_cabin(t, dt)
		else:
			_step_team_air(t, dt)


func _step_team_cabin(t: Dictionary, dt: float) -> void:
	var body: Soldier = t.body
	var speed := 0.0
	var ready_z: float = [7.6, 6.3, 0.0][t.slot]
	if t.slot < 2:
		# Kaksi ensimmäistä kävelee rampille ja hyppää vihreällä.
		if signal_state == 2 and (state == State.AIR or _cabin_time > GREEN_TIME + 0.4 + t.slot * 0.9): speed = 3.2
		elif aircraft.ramp_open >= 1.0 and t.local.z < ready_z: speed = 1.1
	elif state == State.AIR and _air_time > 2.0:
		speed = 5.0
	t.local.z += speed * dt
	body.walk_speed = speed
	if t.local.z > Aircraft.EXIT_Z + 0.2 and aircraft.ramp_open >= 1.0:
		t.jumper = JumpPhysics.Jumper.new(aircraft.transform * (t.local + Vector3.UP * Soldier.HIP), JumpPhysics.heading_vec(mission.heading) * PLANE_SPEED, mission.heading)


func _slot_pos(i: int, canopy: bool) -> Vector3:
	var o: Vector3 = [Vector3(-7, 1.5, -9), Vector3(8, -1.0, -12), Vector3(-6, 3.0, 6)][i]
	if canopy: o = [Vector3(-34, 6, -46), Vector3(38, -9, -62), Vector3(-26, 20, 40)][i]
	return jumper.pos + Basis(Vector3.UP, -deg_to_rad(jumper.heading)) * o


func _step_team_air(t: Dictionary, dt: float) -> void:
	var j: JumpPhysics.Jumper = t.jumper
	var c := JumpPhysics.Controls.new()
	var g := j.pos.y - Soldier.HIP - TerrainMath.ground(j.pos.x, j.pos.z)
	if j.mode == JumpPhysics.Mode.FALL:
		if jumper and jumper.mode == JumpPhysics.Mode.FALL and j.time > 2.5:
			# Muodostelma: hakeudutaan pelaajan lähelle.
			var gap := _slot_pos(t.slot, false) - j.pos
			if gap.length() < 600.0:
				j.pos += gap * (1.0 - exp(-dt * 0.45))
			c.turn = clampf(JumpPhysics.angle_diff(jumper.heading, j.heading) / 40.0, -1.0, 1.0)
		var follow_open: bool = jumper != null and jumper.mode != JumpPhysics.Mode.FALL and _open_age() > 0.8 + t.slot * 0.7
		if follow_open or g < 700.0: JumpPhysics.deploy(j)
	elif j.mode == JumpPhysics.Mode.CANOPY:
		var target: Vector3 = Vector3([-16, 18, -4][t.slot], 0, [14, 9, -20][t.slot])
		c = JumpPhysics.canopy_pilot(j, target, mission.wind, g)
		if jumper and jumper.mode == JumpPhysics.Mode.CANOPY and Vector2(jumper.pos.x, jumper.pos.z).length() > 1500.0:
			var gap := _slot_pos(t.slot, true) - j.pos
			c = JumpPhysics.Controls.new(clampf(-gap.y / 30.0, 0.0, 0.8), clampf(JumpPhysics.angle_diff(jumper.heading, j.heading) / 40.0, -1.0, 1.0), 0.0)
			if gap.length() < 900.0: j.pos += gap * (1.0 - exp(-dt * 0.25))
	JumpPhysics.step(j, c, mission.wind, dt)
	if g <= 0.0 and j.mode != JumpPhysics.Mode.DOWN:
		j.pos.y = TerrainMath.ground(j.pos.x, j.pos.z) + Soldier.HIP
		j.mode = JumpPhysics.Mode.DOWN
		t.landed = true


func _open_age() -> float:
	return (jumper.open_alt - jumper.pos.y) / 12.0


# --- Kuva ------------------------------------------------------------------

func _update_view(dt: float) -> void:
	player.head_visible = not (first_person and state != State.MENU)
	match state:
		State.MENU: _view_menu()
		State.CABIN: _view_cabin(dt)
		_:
			if jumper: _view_air(dt)
			else: _view_cabin(dt)
	if state != State.MENU:
		for t in _team: _view_team(t, dt)
	world.follow(cam.position, dt)
	var fall := jumper != null and jumper.mode == JumpPhysics.Mode.FALL
	var air := (jumper.vel - JumpPhysics.wind_at(mission.wind, jumper.pos.y)).length() if jumper else 0.0
	var flying := playing() and jumper != null and jumper.mode != JumpPhysics.Mode.DOWN
	world.set_streaks(cam.position, jumper.vel if jumper else Vector3.ZERO, clampf((air - 25.0) / 60.0, 0.0, 0.5) if flying and _exit_view <= 1.0 else 0.0)
	world.env.tonemap_exposure = world.base_exposure * ((9.0 if mission.light == "night" else 1.5) if _nvg else 1.0)
	aircraft.fill.visible = state == State.CABIN
	world.set_light_shafts(state == State.CABIN or (jumper != null and _exit_view > 0.0))
	_fx.visible = quality > 0 or _nvg or hypoxia > 0.01
	_fx.material.set_shader_parameter("nvg", 1.0 if _nvg else 0.0)
	_fx.material.set_shader_parameter("blackout", hypoxia)
	var near_plane := clampf(1.0 - cam.position.distance_to(_plane_pos) / 700.0, 0.0, 1.0)
	var engine := near_plane * (0.35 if state == State.MENU else 0.75)
	if get_tree().paused: engine = 0.0
	sound.set_levels(engine, clampf(air / 95.0, 0.0, 1.0) ** 1.4 if flying else (0.35 * aircraft.ramp_open if state == State.CABIN else 0.0),
			0.22 if flying and not fall else 0.0, 0.6 + air / 90.0)
	if hud.game and jumper:
		reach = JumpPhysics.glide_reach(jumper.pos, mission.wind, TerrainMath.DZ_HEIGHT)


func _view_menu() -> void:
	var a := deg_to_rad(-mission.heading) + 2.55 + sin(_hover * 0.10) * 0.35
	var dist := 31.0
	cam.position = _plane_pos + Vector3(sin(a) * dist, 4.0 + sin(_hover * 0.13) * 3.0, cos(a) * dist)
	cam.look_at(_plane_pos + Vector3(0, 1.0, 0))
	# Kone oikealle valikon viereen
	cam.position -= cam.basis.x * 8.5
	cam.fov = 62.0


func _soldier_in_cabin(body: Soldier, local: Vector3, face: float) -> void:
	var b := aircraft.basis * Basis(Vector3.UP, PI - face)
	body.transform = Transform3D(b, aircraft.transform * (local + Vector3.UP * body.hip_height()))


func _view_cabin(dt: float) -> void:
	player.animate_walk(dt)
	player.show_toggles(false)
	_soldier_in_cabin(player, _local, _face)
	player.look(clampf(wrapf(_face - deg_to_rad(_look.x), -PI, PI), -0.9, 0.9), deg_to_rad(clampf(_look.y, -30.0, 30.0)))
	var a := deg_to_rad(_look.x)
	var p := deg_to_rad(_look.y - 9.0)
	var ahead := Vector3(-sin(a) * cos(p), sin(p), cos(a) * cos(p))
	var side := Vector3(-cos(a), 0, -sin(a))
	var c := _local + Vector3(0, 1.72, 0) - ahead * 2.7 + side * 0.55
	c.x = clampf(c.x, -1.15, 1.15)
	c.y = clampf(c.y, 0.4, 2.45)
	c.z = clampf(c.z, Aircraft.FLOOR_FRONT + 0.4, 9.0)
	if first_person: c = aircraft.transform.affine_inverse() * player.eye_position()
	# Koneen tärinä
	var t := _cabin_time
	c += Vector3(sin(t * 31.0), sin(t * 37.0 + 1.0), 0) * 0.004 + Vector3(0, sin(t * 1.3), 0) * 0.02
	cam.fov = 74.0 if first_person else 68.0
	cam.position = aircraft.transform * c
	aircraft.fill.position = c + side * 0.5 + Vector3(0, 0.35, 0)
	cam.look_at(aircraft.transform * (c + ahead), Vector3.UP)
	_cam_heading = mission.heading + 180.0 + _look.x


func _view_air(dt: float) -> void:
	var j := jumper
	var spin := smoothstep(0.0, 1.0, j.turned)          # hyppy kasvot perään päin, sitten kääntö ilmavirtaan
	_pose_jumper(player, chute, j, dt, spin)
	_look_idle += dt
	if _look_idle > 2.5 and j.mode != JumpPhysics.Mode.DOWN:
		_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-dt * 1.2))
	_look.x = wrapf(_look.x, -180.0, 180.0)
	if first_person:
		_view_first_person(dt, spin)
		return
	var canopy := j.mode != JumpPhysics.Mode.FALL
	var open := smoothstep(0.0, 1.0, j.inflate) if canopy else 0.0
	var target_heading := j.heading + _look.x
	_cam_heading += JumpPhysics.angle_diff(target_heading, _cam_heading) * (1.0 - exp(-dt * (5.0 if _look_idle > 0.4 else 14.0)))
	var pitch := deg_to_rad(clampf(lerpf(-24.0, -13.0, open) + _look.y + 26.0 * (1.0 - smoothstep(2.6, 7.0, _air_time)) * (1.0 - open), -85.0, 40.0))
	var h := deg_to_rad(_cam_heading)
	var dir := Vector3(sin(h) * cos(pitch), sin(pitch), -cos(h) * cos(pitch))
	var dist := lerpf(4.6, 15.5, open)
	if state == State.LANDED or state == State.DEBRIEF: dist = lerpf(15.5, 6.5, smoothstep(0.0, 2.5, _landed_time))
	var focus := j.pos + Vector3.UP * lerpf(0.55, 3.0, open if state == State.AIR else 0.2)
	var pos := focus - dir * dist
	if not canopy:
		var shake := clampf(j.vel.length() / 90.0, 0.0, 1.0) * 0.018
		pos += Vector3(sin(_air_time * 47.0), sin(_air_time * 53.0), sin(_air_time * 41.0)) * shake
	pos.y = maxf(pos.y, TerrainMath.ground(pos.x, pos.z) + 1.2)
	if _exit_view > 0.0:
		# Ensin kuva rampilta hyppääjän perään, sitten kamera siirtyy hyppääjän taakse.
		var from := aircraft.transform * Vector3(0.75, 1.75, 5.4)
		var k := smoothstep(1.3, 0.0, _exit_view)
		pos = from.lerp(pos, k)
		focus = j.pos.lerp(focus, k)
	cam.position = pos
	cam.fov = lerpf(cam.fov, 74.0 if not canopy else 68.0, 1.0 - exp(-dt * 2.0))
	cam.look_at(focus, Vector3.UP)


## Hyppääjän silmin. Varjon alla kädet ja ohjauskahvat näkyvät kuvan reunoilla.
func _view_first_person(dt: float, spin: float) -> void:
	var j := jumper
	var fall := j.mode == JumpPhysics.Mode.FALL
	var up := j.mode == JumpPhysics.Mode.CANOPY
	var open := smoothstep(0.0, 1.0, j.inflate) if up else 0.0
	var target := j.heading + 180.0 * (1.0 - spin) + _look.x
	_cam_heading += JumpPhysics.angle_diff(target, _cam_heading) * (1.0 - exp(-dt * 14.0))
	var base := -24.0 * spin if fall else lerpf(-34.0 if up else -4.0, -5.0, open)
	var pitch := clampf(base + _look.y * 1.5, -85.0, 80.0)
	var shake := Vector3(sin(j.time * 47.0), sin(j.time * 53.0), 0.0) * (0.006 if fall else 0.0)
	cam.position = player.eye_position(0.10 * spin if fall else 0.17 * open) + shake
	cam.basis = Basis(Vector3.UP, -deg_to_rad(_cam_heading)) * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.BACK, -j.bank * 0.55)
	cam.basis *= JumpPhysics.flip_basis(j, true)
	cam.fov = lerpf(cam.fov, 80.0, 1.0 - exp(-dt * 4.0))


func _pose_jumper(body: Soldier, wing: Parachute, j: JumpPhysics.Jumper, dt: float, spin := 1.0) -> void:
	var yaw := -deg_to_rad(j.heading) + PI * (1.0 - spin)
	var k := 1.0 - exp(-dt * 7.0)
	if j.mode == JumpPhysics.Mode.FALL:
		var tilt := lerpf(-0.15, -PI * 0.5 - 0.45 * maxf(0.0, j.track) + 0.3 * maxf(0.0, -j.track), spin)
		body.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt + sin(j.time * 1.7) * 0.05) * Basis(Vector3.UP, sin(j.time * 1.1) * 0.05) * Basis(Vector3.BACK, 0.0)
		body.basis = Basis(JumpPhysics.heading_vec(j.heading), j.bank) * body.basis
		body.basis *= JumpPhysics.flip_basis(j)
		if j.flip != JumpPhysics.Flip.NONE and j.flip_angle < TAU * 0.80:
			body.pose("tuck", 1.0 - exp(-dt * 11.0))
		elif body == player and _leap > 0.3 and j.time < 0.45:
			body.pose("leap", 1.0 - exp(-dt * 12.0))
		else:
			body.pose("fall", k, "track", clampf(j.track, 0.0, 1.0))
			body.fall_arms(clampf(j.track, 0.0, 1.0), k)
		body.show_toggles(false)
		body.flutter(j.time, 1.0)
		wing.visible = false
	elif j.mode == JumpPhysics.Mode.CANOPY:
		var o := smoothstep(0.0, 0.6, j.inflate)
		var tilt := lerpf(-PI * 0.5, 0.0, o)
		var b := Basis(Vector3.UP, yaw)
		var roll := Basis(JumpPhysics.heading_vec(j.heading), j.bank)
		var swing := sin(j.time * 1.6) * 0.03 + (1.0 - j.inflate) * 0.35 * sin(j.time * 5.0)
		body.basis = roll * b * Basis(Vector3.RIGHT, tilt + swing)
		body.pose("canopy", k, "brake", j.brake)
		body.hold_toggles(j.brake_l, j.brake_r, 1.0)
		body.look(-j.turn * 0.35, -0.15)
		wing.visible = true
		wing.transform = Transform3D(roll * b * Basis(Vector3.RIGHT, (1.0 - o) * 0.9 + j.brake * 0.10), j.pos + body.basis * Vector3(0, 0.52, 0.04))
		wing.set_shape(j.inflate, j.brake_l, j.brake_r)
	else:
		# Maassa: varjo laskeutuu hyppääjän taakse.
		var t := j.inflate
		j.inflate = maxf(0.0, j.inflate - dt * 0.55)
		body.basis = Basis(Vector3.UP, yaw)
		var in_tree: bool = body == player and last_result.get("surface", "") == "puu"
		body.show_toggles(false)
		if in_tree:
			body.pose("canopy", k)
		elif t > 0.5:
			body.pose("land", k)
		else:
			body.walk_speed = 0.0
			body.animate_walk(dt)
			body.look(0.0)
		wing.visible = in_tree or t > 0.02
		if not in_tree:
			wing.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, (1.0 - t) * 1.45), j.pos + Vector3(0, 0.45 * t, 0))
			wing.set_shape(t, 1.0, 1.0)
	body.position = j.pos
	if j.mode == JumpPhysics.Mode.DOWN and j.inflate < 0.95 and last_result.get("surface", "") != "puu":
		body.position.y += body.hip_height() - Soldier.HIP


func _view_team(t: Dictionary, dt: float) -> void:
	if t.jumper == null:
		t.body.animate_walk(dt)
		t.body.show_toggles(false)
		_soldier_in_cabin(t.body, t.local, 0.0)
		t.body.look(sin(_cabin_time * 0.7 + t.slot * 2.0) * 0.35)
		return
	_pose_jumper(t.body, t.chute, t.jumper, dt, smoothstep(0.0, 1.0, t.jumper.turned))
