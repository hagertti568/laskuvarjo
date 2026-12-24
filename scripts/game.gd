extends Node3D
## Pelin kulku: valikko, matkustamo, hyppy, laskeutuminen ja arvio.

enum State { MENU, CABIN, AIR, LANDED, GROUND, DEBRIEF }

const RAMP_TIME := Intro.RAMP_TIME
const GREEN_TIME := Intro.GREEN_TIME
const GREEN_LENGTH := 25.0
const WALK_SPEED := 1.9
const RUN_SPEED := 4.8
const TRICK_GRACE := 0.12
const TRICK_FLOOR := 550.0      ## Tätä matalammalla ei enää trikkailla, jotta varjo ehtii auki
const WARPS := [1, 2, 4, 8]
const FAULT_CHANCE := 0.25     ## Vaaratilanteen todennäköisyys tehtävissä koulutushypyn jälkeen
const O2_LIMIT := 4200.0       ## Tämän yläpuolella tarvitaan happea
const O2_SECONDS := 1000.0

var state := State.MENU
var mission: Dictionary = Missions.LIST[0]
var gear := Loadout.DEFAULT.duplicate(true)       # hahmon ulkonäkö, ase ja varusteet
var campaign := Campaign.new()
var chapter := -1               # kampanjan luku, jota pelataan; -1 = yksittäinen tehtävä
var _dressing := false          # valikossa on auki varustesivu
var free_options := FreeJump.DEFAULT.duplicate()   # vapaan hypyn valinnat
var mission_weather := ""       # tehtäviin valittu sää, tyhjä = tehtävän oma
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

var aircraft: Aircraft          # käytössä oleva kone
var _planes: Array[Aircraft] = []  # kuljetuskone ja helikopteri
var player: Soldier
var chute: Parachute
var _reserve: Parachute
var _lost_vel := Vector3.ZERO   # katkaistu päävarjo ajelehtii pois
var hazards := true             # varjon vaaratilanteet tehtävissä
var _luck := RandomNumberGenerator.new()
var _fault_told := false
var _aad := false               # varalaukaisin avasi varavarjon
var ground: GroundTask          # maatehtävä, jos tehtävässä on sellainen
var _roll_ready := false        # F pohjassa: laskeudutaan kierähtäen
var sound: Node
var _team: Array[Dictionary] = []
var _master: Soldier             # hyppymestari jää koneeseen
var _skipping := false
var _fx: ColorRect
var _plane_pos := Vector3.ZERO
var _cabin_time := 0.0
var _local := Vector3.ZERO      # pelaajan paikka koneen koordinaateissa
var _face := 0.0                # kulkusuunta matkustamossa, 0 = kohti perää
var _auto_run := false
var _run_speed := WALK_SPEED
var _exit_spin := Vector2.ZERO  # voltti, joka alkaa rampin reunalta
var _open_when_steady := false  # varjo odottaa, että hyppääjä on taas vatsallaan
var trick := ""                 # viimeisin temppu ja montako kertaa peräkkäin
var trick_count := 0
var _trick_wait := 0.0          # F painettiin, suuntaa odotetaan vielä hetki
var trick_time := 0.0
var _leap := 0.0                # ponnistuksen voima 0..1
var _look := Vector2.ZERO       # hiirikameran poikkeama: yaw, pitch (astetta)
var _look_idle := 0.0
var _air_time := 0.0
var _exit_view := 0.0
var _space_free := false
var _nvg := false
var _illuminator: SpotLight3D    # kypärän infrapunavalo, joka näkyy vain pimeänäkölaitteella
var first_person := false
var quality := 1                # 0 = kevyt, 1 = normaali, 2 = hieno
var _auto_quality := true       # kevennetään itsestään, kunnes pelaaja valitsee laadun
var _slow_time := 0.0
var _landed_time := 0.0
var _landing_text := ["", ""]
var _call_done := false
var _goal_called := false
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
	_planes = [Aircraft.new(), Helicopter.new()]
	for p in _planes: add_child(p)
	aircraft = _planes[0]
	player = Soldier.new()
	add_child(player)
	chute = Parachute.new()
	add_child(chute)
	_reserve = Parachute.new()
	add_child(_reserve)
	_reserve.set_cloth(Color(0.66, 0.64, 0.56), Color(0.95, 0.92, 0.78))
	for i in 3:
		var s := Soldier.new()
		add_child(s)
		var c := Parachute.new()
		add_child(c)
		_team.append({body = s, chute = c})
	_illuminator = SpotLight3D.new()
	_illuminator.spot_range = 32.0
	_illuminator.spot_angle = 34.0
	_illuminator.spot_angle_attenuation = 0.7
	_illuminator.light_energy = 0.30
	_illuminator.spot_attenuation = 0.35
	_illuminator.shadow_enabled = true
	_illuminator.visible = false
	add_child(_illuminator)
	_master = Soldier.new()
	add_child(_master)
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
	menu.mission_chosen.connect(func(i: int) -> void:
		chapter = -1
		start(i))
	menu.mission_hovered.connect(_preview)
	menu.quit_pressed.connect(_quit)
	get_tree().auto_accept_quit = false
	menu.free_opened.connect(func() -> void:
		_prepare(FreeJump.INDEX)
		menu.show_free(free_options))
	menu.free_changed.connect(func(k: String, id: String) -> void:
		free_options[k] = id
		_prepare(FreeJump.INDEX))
	menu.gear_opened.connect(_open_gear)
	menu.campaign_opened.connect(_open_campaign)
	menu.chapter_opened.connect(_open_chapter)
	menu.chapter_started.connect(func(i: int) -> void:
		chapter = i
		start(Campaign.chapter_mission(i)))
	menu.missions_opened.connect(func() -> void: menu.show_missions(best, mission_weather))
	menu.gear_changed.connect(func() -> void:
		Loadout.save_to(save_path, gear)
		_wear_gear())
	menu.weather_changed.connect(func(id: String) -> void:
		mission_weather = id
		_prepare(maxi(mission_index, 0)))
	world.struck.connect(func(distance: float) -> void:
		if playing(): sound.thunder(distance))
	menu.resume.connect(_unpause)
	menu.restart.connect(func() -> void: start(mission_index, false))
	menu.ground_retry.connect(retry_ground)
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
	menu.hazards_changed.connect(func(on: bool) -> void: hazards = on)
	menu.volume_released.connect(func(id: String) -> void:
		if id == "radio": sound.radio("koossa")
		elif id in ["all", "effects"]: sound.play("beep"))
	_load_best()
	free_options = FreeJump.load_options(save_path)
	gear = Loadout.load_from(save_path)
	campaign.load_from(save_path)
	_wear_gear()
	_load_quality()
	open_menu()


func _setup_input() -> void:
	var keys := {
		fwd = [KEY_W, KEY_UP], back = [KEY_S, KEY_DOWN], left = [KEY_A, KEY_LEFT], right = [KEY_D, KEY_RIGHT],
		action = [KEY_SPACE], oxygen = [KEY_O], nvg = [KEY_N], cut = [KEY_C], use = [KEY_E], reload = [KEY_R], wait = [KEY_Q], lure = [KEY_G], smoke = [KEY_H], glasses = [KEY_Z], aim = [], fire = [], time_warp = [KEY_T], pause = [KEY_ESCAPE, KEY_P],
		run = [KEY_SHIFT], trick = [KEY_F], pose1 = [KEY_1, KEY_KP_1], pose2 = [KEY_2, KEY_KP_2], pose3 = [KEY_3, KEY_KP_3], pose4 = [KEY_4, KEY_KP_4],
		view = [KEY_V], mute = [KEY_M], fullscreen = [KEY_F11],
	}
	var pads := {action = JOY_BUTTON_A, cut = JOY_BUTTON_B, use = JOY_BUTTON_X, run = JOY_BUTTON_LEFT_STICK, trick = JOY_BUTTON_LEFT_SHOULDER,
		pose1 = JOY_BUTTON_DPAD_DOWN, pose2 = JOY_BUTTON_DPAD_UP, pose3 = JOY_BUTTON_DPAD_LEFT, pose4 = JOY_BUTTON_DPAD_RIGHT, oxygen = JOY_BUTTON_X, nvg = JOY_BUTTON_Y, time_warp = JOY_BUTTON_RIGHT_SHOULDER, view = JOY_BUTTON_RIGHT_STICK, pause = JOY_BUTTON_START}
	var mouse := {aim = MOUSE_BUTTON_RIGHT, fire = MOUSE_BUTTON_LEFT}
	var axes := {aim = [JOY_AXIS_TRIGGER_LEFT, 1.0], fire = [JOY_AXIS_TRIGGER_RIGHT, 1.0],
		fwd = [JOY_AXIS_LEFT_Y, -1.0], back = [JOY_AXIS_LEFT_Y, 1.0], left = [JOY_AXIS_LEFT_X, -1.0], right = [JOY_AXIS_LEFT_X, 1.0]}
	for a in keys:
		if InputMap.has_action(a): continue
		InputMap.add_action(a, 0.25)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
		if mouse.has(a):
			var click := InputEventMouseButton.new()
			click.button_index = mouse[a]
			InputMap.action_add_event(a, click)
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
	return state in [State.CABIN, State.AIR, State.LANDED, State.GROUND]


func open_menu() -> void:
	chapter = -1
	get_tree().paused = false
	state = State.MENU
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_nvg = false
	_dressing = false
	hypoxia = 0.0
	_clear_ground()
	player.visible = false
	chute.visible = false
	_reserve.visible = false
	_master.visible = false
	for t in _team:
		t.body.visible = false
		t.chute.visible = false
	aircraft.visible = true
	aircraft.ramp_open = 1.0
	_prepare(mission_index)
	aircraft.ramp_open = 1.0
	sound.clear_radio()
	menu.show_main()


func _preview(i: int) -> void:
	if state == State.MENU and i != mission_index:
		_prepare(i)


func _prepare(i: int) -> void:
	mission_index = i
	mission = FreeJump.mission(free_options) if i == FreeJump.INDEX else Weather.apply(Missions.LIST[i], mission_weather if chapter < 0 else str(Campaign.CHAPTERS[chapter].weather))
	aircraft = _planes[1 if mission.get("craft", "") == "helikopteri" else 0]
	for p in _planes: p.visible = p == aircraft
	if state == State.MENU: aircraft.ramp_open = 1.0
	sound.rotor = aircraft is Helicopter
	radars.clear()
	var d := JumpPhysics.heading_vec(mission.heading)
	for r in mission.radars:
		radars.append({pos = -d * r.along + Vector3(-d.z, 0, d.x) * r.side, r = r.r})
	world.setup(mission, radars)
	var l := Missions.look(mission)
	aircraft.set_lamps(l.lamp, l.lamp_energy, l.horizon, maxf(0.6, l.ambient_energy * 2.2))
	_plane_pos = exit_point() - d * aircraft.speed * (GREEN_TIME + 4.0)
	_place_plane()


## Laskettu irrotuspiste: tästä vapaapudotus vie lähelle maalia.
func exit_point() -> Vector3:
	var alt: float = mission.alt + TerrainMath.dz_height()
	if mission.distance > 0.0:
		return -JumpPhysics.heading_vec(mission.heading) * mission.distance + Vector3.UP * alt
	var drift := JumpPhysics.fall_drift(alt, mission.open_call, mission.heading, aircraft.speed, mission.wind)
	var side := JumpPhysics.wind_at(mission.wind, 500.0).normalized() * 420.0
	return Vector3(-drift.x, alt, -drift.z) - side


## intro = false aloittaa suoraan penkiltä nousemisesta.
func start(i: int, intro := true) -> void:
	get_tree().paused = false
	_clear_ground()
	_prepare(i)
	_wear_gear()
	world.keep_bare(Rect2())
	if mission.get("task", false):
		ground = Rescue.new(self) if mission.task is String else GroundTask.new(self)
		add_child(ground)
	sound.clear_radio()
	if i == FreeJump.INDEX: FreeJump.save_options(save_path, free_options)
	menu.clear()
	hud.build_map(exit_point(), mission.snow)
	state = State.CABIN
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_cabin_time = 0.0
	_local = Vector3(Intro.PLAYER_SEAT.x, 0, Intro.PLAYER_SEAT.z)
	_face = -PI * 0.5
	_master.visible = true
	_master.has_mask = mission.alt > O2_LIMIT
	_auto_run = false
	_run_speed = WALK_SPEED
	_exit_spin = Vector2.ZERO
	_open_when_steady = false
	_trick_wait = 0.0
	trick_time = 0.0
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
	_goal_called = false
	jumper = null
	last_result = {}
	signal_state = 1
	aircraft.visible = true
	aircraft.ramp_open = 0.0
	aircraft.set_signal(1)
	_dressing = false
	player.visible = true
	player.scale = Vector3.ONE
	player.crouch = 0.0
	player.sling()
	chute.visible = false
	_reserve.visible = false
	_fault_told = false
	_aad = false
	_roll_ready = false
	for k in 3:
		_team[k].merge({local = Vector3(Intro.TEAM_SEATS[k].x, 0, Intro.TEAM_SEATS[k].z), jumper = null, exit_at = 0.0, slot = k, landed = false}, true)
		_team[k].body.visible = true
		_team[k].body.has_mask = mission.alt > O2_LIMIT
		_team[k].chute.visible = false
	if not intro: skip_intro()


func in_intro() -> bool:
	return state == State.CABIN and _cabin_time < Intro.CONTROL_TIME


## Siirtyy hetkeen, jolloin ryhmä nousee penkeiltä ja valo on vihreä.
func skip_intro() -> void:
	_skipping = true
	var c := JumpPhysics.Controls.new()
	while in_intro(): _step(1.0 / 30.0, c)
	_skipping = false
	say("Hyppää!", Color(0.5, 1.0, 0.45), 2.0)


func _sound(id: String) -> void:
	if not _skipping: sound.play(id)


## Sulkee pelin heti. Godotin tavallinen lopetus jäi testeissä joskus odottamaan näytönohjainta hypyn jälkeen.
## Asetukset ja ennätykset tallennetaan jo silloin, kun ne muuttuvat.
func _quit() -> void:
	if DisplayServer.get_name() != "headless": OS.kill(OS.get_process_id())
	get_tree().quit()


func _radio(id: String) -> void:
	if not _skipping: sound.radio(id)


func say(text: String, col := Color(0.93, 0.9, 0.8), sec := 3.0) -> void:
	if _skipping: return
	message = text
	message_color = col
	message_time = sec


func needs_oxygen() -> bool:
	return mission.alt > O2_LIMIT


func view_heading() -> float:
	return fposmod(_cam_heading, 360.0)


## Yksi neuvo kerrallaan, tilanteen mukaan.
func hint() -> String:
	if in_intro():
		return "Välilyönti: ohita alkukohtaus" + ("   O: happinaamari" if needs_oxygen() and not mask_on else "")
	if needs_oxygen() and not mask_on and _altitude() > O2_LIMIT:
		return "O: pue happinaamari heti"
	if state == State.CABIN:
		return "Välilyönti: juokse ja hyppää   F: hyppää voltilla   WASD ja Shift: juokse itse"
	if state == State.GROUND: return ground.hint()
	if state == State.LANDED and jumper.style == "juoksu" and jumper.vel.length() > 1.5:
		return "W: juokse pidempään   S: pysähdy"
	if state != State.AIR:
		return ""
	var j := jumper
	if j.mode == JumpPhysics.Mode.FALL:
		if j.cut_at >= 0.0:
			return "Välilyönti: avaa varavarjo!"
		if _exit_view > 0.0:
			return ""
		if j.pos.y - TerrainMath.dz_height() < mission.open_window[1] or (mission.distance > 0.0 and _air_time > 3.0):
			return "Välilyönti: avaa varjo"
		return "F + W tai S: voltti   F + A tai D: rollaus   1–4: asento   WASD: ohjaa   T: nopeuta aikaa"
	if j.fault == "suikale" and _fault_told:
		return "Päävarjo ei aukea!   C: katkaise päävarjo"
	if j.fault == "kierre" and _fault_told:
		return "Punokset kiertyivät!   Pidä %s pohjassa ja potki kierre auki   C: katkaise päävarjo" % ("D" if j.twist_dir > 0.0 else "A")
	if j.inflate < 1.0:
		return "Varjo avautuu"
	if j.stall > 1.8:
		return "Varjo sakkaa! Päästä jarrut."
	if agl < 90.0:
		return "Käänny vastatuuleen. Paina välilyönti pohjaan 4 metrissä." if agl > 14.0 else "Loppuveto: välilyönti!   F: kierähdä"
	return "A ja D: ohjaa   S: jarruta   W: vajoa nopeammin   T: nopeuta aikaa   V: kuvakulma"


## Varjossa on vika, jonka pelaaja voi vielä hoitaa.
func in_trouble() -> bool:
	return state == State.AIR and ((jumper.fault != "" and _fault_told) or (jumper.mode == JumpPhysics.Mode.FALL and jumper.cut_at >= 0.0))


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
		var slow := clampf(cam.fov / 64.0, 0.12, 1.0) if state == State.GROUND else 1.0
		_look.x += e.relative.x * 0.16 * slow
		_look.y = clampf(_look.y - e.relative.y * 0.13 * slow, -55.0, 50.0)
		_look_idle = 0.0
	elif e.is_action_pressed("pause"):
		pause()
	elif e.is_action_pressed("oxygen") and state != State.GROUND:
		mask_on = not mask_on
		player.has_mask = mask_on
		sound.play("tick")
	elif e.is_action_pressed("nvg"):
		_nvg = not _nvg
		sound.play("tick")
	elif e.is_action_pressed("view"):
		first_person = not first_person
		_look = Vector2(rad_to_deg(_face) if state == State.CABIN and first_person else _look.x, 0.0)
	elif state == State.GROUND and e.is_action_pressed("reload"): ground.kit.reload()
	elif state == State.GROUND and ground is Rescue and e.is_action_pressed("wait"): ground.toggle_wait()
	elif state == State.GROUND and e.is_action_pressed("lure"): ground.kit.throw("harhautin")
	elif state == State.GROUND and e.is_action_pressed("smoke"): ground.kit.throw("savu")
	elif state == State.GROUND and e.is_action_pressed("glasses"):
		if "kiikari" in ground.kit.gear: ground.kit.glasses = not ground.kit.glasses
	elif e.is_action_pressed("time_warp"):
		warp = WARPS[(WARPS.find(warp) + 1) % WARPS.size()]
	elif e.is_action_pressed("action"):
		press_action()
	elif e.is_action_pressed("cut"):
		if state == State.GROUND: ground.crouched = not ground.crouched
		else: press_cut()
	elif e.is_action_pressed("trick"):
		_trick_wait = TRICK_GRACE
	else:
		for i in 4:
			if e.is_action_pressed("pose%d" % (i + 1)): set_pose(i)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST: _quit()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and playing() and is_inside_tree() and not get_tree().paused:
		pause()


func _open_settings() -> void:
	sound.preview(true)
	menu.show_settings(sound.volumes, quality, hazards)


func _close_settings() -> void:
	sound.preview(false)
	sound.save_volumes()
	var f := ConfigFile.new()
	f.load(sound.SETTINGS_PATH)
	if not _auto_quality: f.set_value("kuva", "laatu", quality)
	f.set_value("peli", "vaaratilanteet", hazards)
	f.save(sound.SETTINGS_PATH)
	if state == State.MENU: menu.show_main()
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
	if in_intro():
		skip_intro()
	elif state == State.CABIN:
		_auto_run = true
	elif state == State.LANDED and _landed_time > 2.5 and not _at_sea():
		_after_landing()
	elif state == State.AIR and jumper.mode == JumpPhysics.Mode.FALL and _air_time > 1.6:
		if JumpPhysics.steady(jumper): _open(false)
		else:
			_open_when_steady = true
			jumper.pose = JumpPhysics.Pose.BELLY


## Viallisen päävarjon katkaisu. Ehjää varjoa ei voi katkaista vahingossa.
func press_cut() -> void:
	if state != State.AIR or not JumpPhysics.cut_away(jumper): return
	_lost_vel = JumpPhysics.wind_at(mission.wind, jumper.pos.y) + Vector3.DOWN * 9.0
	sound.play("cut")
	say("Päävarjo irti. Avaa varavarjo!", Color(1, 0.55, 0.2), 2.5)


## Voltti tai rollaus ohjauksen suuntaan. Ilman suuntaa etuvoltti.
func press_trick(fwd: float, side: float) -> void:
	var dir := Vector2(fwd if absf(fwd) > 0.4 else 0.0, side if absf(side) > 0.4 else 0.0).sign()
	if dir == Vector2.ZERO: dir.x = 1.0
	if state == State.CABIN:
		if in_intro(): return
		_exit_spin = dir
		press_action()
	elif _can_trick():
		JumpPhysics.start_spin(jumper, dir)


## Vapaapudotuksen asento. Sama näppäin uudestaan palauttaa vatsalleen.
func set_pose(id: int) -> void:
	if state != State.AIR or _air_time < 1.6 or not _can_trick(): return
	jumper.pose = JumpPhysics.Pose.BELLY if jumper.pose == id else id as JumpPhysics.Pose
	_show_trick(JumpPhysics.POSES[jumper.pose].name)


## F ilman suuntaa on etuvoltti, mutta suunnan voi painaa hetken F:n jälkeenkin.
func _step_trick_wait(dt: float, c: JumpPhysics.Controls) -> void:
	if _trick_wait <= 0.0: return
	_trick_wait -= dt
	if absf(c.fwd) > 0.4 or absf(c.turn) > 0.4: _trick_wait = 0.0
	if _trick_wait <= 0.0: press_trick(c.fwd, c.turn)


func _can_trick() -> bool:
	if state != State.AIR or jumper.mode != JumpPhysics.Mode.FALL or _open_when_steady: return false
	if agl < TRICK_FLOOR and _air_time > 1.0:
		say("Liian matalalla temppuihin. Avaa varjo!", Color(1, 0.4, 0.25), 2.0)
		return false
	return true


func _show_trick(id: String) -> void:
	trick_count = trick_count + 1 if id == trick and trick_time > 0.0 else 1
	trick = id
	trick_time = 2.2


func read_controls() -> JumpPhysics.Controls:
	var f := Input.get_axis("back", "fwd")
	var c := JumpPhysics.Controls.new(f, Input.get_axis("left", "right"), maxf(0.0, -f))
	if not Input.is_action_pressed("action"): _space_free = true
	elif _space_free: c.brake = 1.0
	c.run = Input.is_action_pressed("run")
	c.trick = Input.is_action_pressed("trick")
	c.use = Input.is_action_pressed("use")
	c.aim = Input.is_action_pressed("aim")
	c.fire = Input.is_action_pressed("fire")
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
		_step_trick_wait(dt, c)
		advance(dt, c)
	elif state == State.MENU:
		_hover += dt
		_plane_pos += JumpPhysics.heading_vec(mission.heading) * aircraft.speed * dt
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
		return 1
	if state != State.AIR or _exit_view > 0.0:
		return 1
	if jumper.mode == JumpPhysics.Mode.FALL:
		if JumpPhysics.spinning(jumper): return 1
		var margin: float = jumper.pos.y - TerrainMath.dz_height() - mission.open_call
		if warp > 1 and margin < 500.0 and margin > 0.0: warp = 1
		return mini(warp, 4)
	if warp > 1 and agl < 350.0: warp = 1
	return warp if jumper.inflate >= 1.0 and jumper.fault == "" else 1


func _step(dt: float, c: JumpPhysics.Controls) -> void:
	_plane_pos += JumpPhysics.heading_vec(mission.heading) * aircraft.speed * dt
	_place_plane()
	match state:
		State.CABIN: _step_cabin(dt, c)
		State.AIR: _step_air(dt, c)
		State.LANDED:
			_landed_time += dt
			JumpPhysics.step(jumper, c, mission.wind, dt)
			_keep_on_ground(jumper)
			var floating: bool = _at_sea() and last_result.surface == "vesi" and not last_result.dead
			if floating: world.send_boat(jumper.pos)
			if _landed_time > (9.0 if floating else 6.0): _after_landing()
		State.GROUND: ground.step(dt, c)
	if ground and state == State.AIR and agl < 900.0: ground.idle(dt)
	if state != State.GROUND: _step_team(dt)
	_step_oxygen(dt)


func _place_plane() -> void:
	aircraft.position = _plane_pos
	aircraft.rotation_degrees = Vector3(0, -mission.heading, 0)


func _step_cabin(dt: float, c: JumpPhysics.Controls) -> void:
	var before := _cabin_time
	_cabin_time += dt
	aircraft.ramp_open = clampf((_cabin_time - RAMP_TIME) / 6.0, 0.0, 1.0)
	var passed := func(t: float) -> bool: return before < t and _cabin_time >= t
	if passed.call(4.6):
		say("Minuutti hyppyyn", Color(0.93, 0.9, 0.8), 2.6)
		_radio("minuutti")
		if needs_oxygen(): _radio("naamarit")
		elif TerrainMath.mountain > 0.5: _radio("vuori")
		elif mission.get("weather", "") in ["ukkonen", "lumisade"]: _radio(mission.weather)
	if passed.call(RAMP_TIME - 0.3):
		say("Ramppi aukeaa. Kaikki valmiina?", Color(0.93, 0.9, 0.8), 2.6)
		_sound("horn")
		_radio("ramppi")
	if passed.call(11.3):
		say("Valmiina!", Color(0.93, 0.9, 0.8), 1.9)
		_radio("valmis_2")
		if mission.get("rain", "") == "" and mission.wind.low < 7.0: _radio("valmis_3")
	if passed.call(13.8):
		say("Nouskaa ylös!", Color(0.93, 0.9, 0.8), 2.0)
		_radio("ylos")
	if passed.call(GREEN_TIME):
		signal_state = 2
		aircraft.set_signal(2)
		_sound("go")
		_radio("hyppaa")
		say("Hyppää!", Color(0.5, 1.0, 0.45), 2.0)
	if passed.call(GREEN_TIME + GREEN_LENGTH) and not mission.get("free", false):
		signal_state = 1
		aircraft.set_signal(1)
		_finish_without_landing("HYPPY PERUTTIIN", "Vihreä valo ehti sammua. Kone palaa tukikohtaan.")
		return
	if in_intro():
		player.walk_speed = 0.0
		return
	if before < Intro.CONTROL_TIME:
		_local = Vector3(Intro.PLAYER_SEAT.aisle, 0, Intro.PLAYER_SEAT.z)
		_face = 0.0
		_look = Vector2.ZERO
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
	if _local.z < aircraft.cargo_end:
		# Kuorman väliin mahtuu vain keskeltä: leveämmältä kävellessä kuorma pysäyttää.
		if absf(_local.x) > aircraft.cargo_aisle + 0.12: _local.z = aircraft.cargo_end
		else: limit_x = aircraft.cargo_aisle
	_local.x = clampf(_local.x, -limit_x, limit_x)
	var end := aircraft.exit_z() + 0.4
	if aircraft.ramp_open < 1.0: end = Aircraft.RAMP_Z - 0.6
	elif signal_state != 2: end = aircraft.exit_z() - 0.7
	_local.z = clampf(_local.z, aircraft.floor_front + 0.8, end)
	if _local.z > aircraft.exit_z() + 0.2:
		_exit_plane()


func _exit_plane() -> void:
	state = State.AIR
	var p := aircraft.transform * (_local + Vector3.UP * Soldier.HIP)
	# Juoksuvauhti vie taaksepäin koneeseen nähden, ja ponnistus nostaa hyppääjän kaareen.
	var pace := inverse_lerp(WALK_SPEED, RUN_SPEED, _run_speed)
	var v := JumpPhysics.heading_vec(mission.heading) * (aircraft.speed - _run_speed) + Vector3.UP * lerpf(0.6, 2.8, pace)
	jumper = JumpPhysics.Jumper.new(p, v, mission.heading)
	_leap = pace
	_air_time = 0.0
	_exit_view = 2.4
	if _exit_spin != Vector2.ZERO:
		JumpPhysics.start_spin(jumper, _exit_spin)
		_exit_view = 3.0
	_space_free = false
	_look = Vector2.ZERO
	_landed_time = 0.0


func _open(reserve: bool) -> void:
	if JumpPhysics.deploy(jumper, reserve, _pick_fault()):
		_space_free = false
		warp = 1
		sound.play("open")
		message_time = 0.0
		if reserve:
			_aad = true
			say("Varalaukaisin avasi varavarjon", Color(1, 0.4, 0.25))
		elif jumper.reserve:
			say("Varavarjo aukeaa", Color(0.5, 1.0, 0.45))
			_radio("vara")


## Avautuuko varjo kunnolla: vapaassa hypyssä pelaaja valitsee, tehtävissä vika sattuu joskus.
func _pick_fault() -> String:
	var gear: String = mission.get("gear", "")
	if gear in ["kierre", "suikale"]: return gear
	var chance := 0.0
	if gear == "yllatys": chance = 0.6
	elif gear == "" and hazards and mission_index > 0: chance = FAULT_CHANCE
	if _luck.randf() >= chance: return ""
	return "kierre" if _luck.randf() < 0.6 else "suikale"


## Kertoo viasta, kun sen näkee, ja varalaukaisin hoitaa avautumattoman varjon viime hetkellä.
func _step_fault() -> void:
	var j := jumper
	if j.trouble == "" or j.mode != JumpPhysics.Mode.CANOPY or j.reserve: return
	if not _fault_told and j.inflate > (0.7 if j.fault == "kierre" else 0.2):
		_fault_told = true
		sound.urgent(j.trouble)
		sound.play("beep")
		if j.trouble == "suikale": sound.play("flap")
		say("Punokset kiertyivät!" if j.trouble == "kierre" else "Päävarjo ei aukea!", Color(1, 0.35, 0.22), 2.5)
	if j.trouble == "kierre" and _fault_told and j.fault == "":
		j.trouble = "kierre auki"
		say("Kierre aukesi", Color(0.5, 1.0, 0.45), 2.0)
	if j.fault == "suikale" and agl < JumpPhysics.AAD_HEIGHT:
		press_cut()
		_open(true)


func _keep_on_ground(j: JumpPhysics.Jumper) -> void:
	if j.style != "puu": j.pos.y = TerrainMath.ground(j.pos.x, j.pos.z) + Soldier.HIP


func _step_air(dt: float, c: JumpPhysics.Controls) -> void:
	_air_time += dt
	_exit_view = maxf(0.0, _exit_view - dt)
	trick_time = maxf(0.0, trick_time - dt)
	if jumper.mode == JumpPhysics.Mode.FALL and agl < TRICK_FLOOR and _air_time > 1.0: jumper.pose = JumpPhysics.Pose.BELLY
	_roll_ready = c.trick and jumper.mode == JumpPhysics.Mode.CANOPY
	if (agl < TRICK_FLOOR and _air_time > 1.0) or _open_when_steady: c.trick = false
	var turns := jumper.turns.size()
	JumpPhysics.step(jumper, c, mission.wind, dt)
	for i in range(turns, jumper.turns.size()): _show_trick(jumper.turns[i])
	if _open_when_steady and JumpPhysics.steady(jumper):
		_open_when_steady = false
		_open(false)
	var p := jumper.pos
	var ground := TerrainMath.ground(p.x, p.z)
	agl = p.y - Soldier.HIP - ground
	var dz_alt := p.y - TerrainMath.dz_height()
	if jumper.mode == JumpPhysics.Mode.FALL:
		if not _call_done and dz_alt < mission.open_call and mission.distance == 0.0 or (mission.distance > 0.0 and not _call_done and _air_time > 3.5):
			_call_done = true
			sound.play("beep")
			_radio("avaa")
			say("Avaa varjo!", Color(1, 0.55, 0.2), 2.5)
		if agl < JumpPhysics.AAD_HEIGHT and jumper.vel.y < -35.0:
			_open(true)
	elif jumper.mode == JumpPhysics.Mode.CANOPY and not _goal_called and agl < 450.0:
		_goal_called = true
		_radio("sivutuuli" if mission.wind.low > 7.0 else ("veneet" if _at_sea() else "maali"))
	_step_fault()
	_step_radar(dt, dz_alt)
	if agl < 9.0 and jumper.mode == JumpPhysics.Mode.CANOPY and TerrainMath.forest(p.x, p.z) > 0.6:
		_land("puu")
	elif agl <= 0.0:
		_land(_surface_at(p))


func _is_water(p: Vector3) -> bool:
	return TerrainMath.raw_height(p.x, p.z) < 0.0 and (mission.snow < 0.5 or mission.has("coast"))


func _surface_at(p: Vector3) -> String:
	if _is_water(p): return "vesi"
	return "rinne" if TerrainMath.mountain > 0.5 and TerrainMath.slope(p.x, p.z) > 0.62 else "maa"


## Merihypyssä maali on vedessä ja vene hakee hyppääjän.
func _at_sea() -> bool:
	return mission.get("sea", false)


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
			_radio("tutka")
			say("Tutka havaitsi sinut", Color(1, 0.3, 0.2))


func _step_oxygen(dt: float) -> void:
	var high := _altitude() > O2_LIMIT
	if mask_on and high: oxygen = maxf(0.0, oxygen - dt / O2_SECONDS)
	var starving := high and needs_oxygen() and (not mask_on or oxygen <= 0.0)
	if state == State.CABIN and _cabin_time < Intro.CONTROL_TIME: starving = false
	hypoxia = clampf(hypoxia + (dt / 35.0 if starving else -dt / 8.0), 0.0, 1.0)
	if hypoxia >= 1.0 and playing() and state != State.LANDED:
		_finish_without_landing("TAJUNNAN MENETYS", "Happi loppui kesken. Pue naamari O-näppäimellä ennen kuin ramppi aukeaa.")


func _land(surface: String) -> void:
	state = State.LANDED
	_landed_time = 0.0
	warp = 1
	var j := jumper
	var sink := -j.vel.y
	var hspeed := Vector2(j.vel.x, j.vel.z).length()
	JumpPhysics.touch_down(j, surface, _roll_ready)
	var dead := j.style == "kuollut"
	last_result = {
		dist = Vector2(j.pos.x, j.pos.z).length(), sink = sink, hspeed = hspeed, style = j.style, trouble = j.trouble, handled = j.trouble != "" and not _aad,
		surface = surface, goal = "vesi" if _at_sea() else "maa", reserve = j.reserve, detected = detected, dead = dead,
		open_agl = maxf(0.0, j.open_alt - TerrainMath.dz_height()), window = mission.open_window,
	}
	last_score = {} if mission.get("free", false) else JumpPhysics.score(last_result)
	_keep_on_ground(j)
	sound.play("splash" if surface == "vesi" else "thud")
	if surface != "puu": sound.play("collapse")
	if surface == "vesi":
		world.splash(j.pos)
		if _at_sea() and not dead: _radio("vene")
	if not dead and surface == "maa" and ground == null: _radio("koossa")
	if dead: _landing_text = ["HYPPY EPÄONNISTUI" if mission.get("free", false) else "TEHTÄVÄ EPÄONNISTUI", "Osuit veteen liian kovaa." if surface == "vesi" else "Osuit maahan liian kovaa."]
	elif surface == "puu": _landing_text = ["PUUHUN", "Jäit roikkumaan metsään. Etsi laskeutumiseen aukea."]
	elif surface == "rinne": _landing_text = ["JYRKÄNTEELLE", "Osuit rinteeseen. Tähtää vuoren tasanteelle."]
	elif surface == "vesi" and _at_sea():
		if last_result.dist < 40.0: _landing_text = ["VENEIDEN VIEREEN", "Pelastusvene poimii sinut heti."]
		elif last_result.dist < 300.0: _landing_text = ["LÄHELLE VENEITÄ", "Pelastusvene hakee sinut nopeasti."]
		else: _landing_text = ["KAUAS VENEISTÄ", "Pelastusveneellä kestää hetki löytää sinut."]
	elif surface == "vesi": _landing_text = ["MEREEN" if mission.has("coast") else "JÄRVEEN", "Laskeuduit veteen. Pelastusliivi kantoi rantaan."]
	elif j.style == "kaatuu": _landing_text = ["KOVA LASKU", "Aloita loppuveto noin neljä metriä ennen maata, tai pidä F pohjassa ja kierähdä."]
	elif last_result.dist < 25.0: _landing_text = ["SUORAAN MAALIIN", "Ryhmä kokoontuu maalimerkille."]
	elif last_result.dist < 250.0: _landing_text = ["MAALIALUEELLA", "Hyvä hyppy. Ryhmä on koossa."]
	else: _landing_text = ["OHI MAALISTA", "Edessä on vielä marssi maalialueelle."]
	if j.trouble != "" and not dead:
		_landing_text[1] += " Varalaukaisin pelasti sinut, kun päävarjo ei auennut." if _aad else (" Hoidit punosten kierteen." if not j.reserve else " Hoidit vaaratilanteen varavarjolla.")
	say(("Vedessä" if surface == "vesi" else "Maassa") if not dead else "", Color(0.93, 0.9, 0.8), 2.0)


# --- Maatehtävä ------------------------------------------------------------

func _after_landing() -> void:
	if ground == null or not GroundTask.possible(mission, last_result):
		if ground and not last_result.dead: _landing_text[1] += " Kohteelle oli liian pitkä matka, joten maatehtävä jäi tekemättä."
		_debrief()
		return
	state = State.GROUND
	_look = Vector2(_cam_heading, 0.0)
	message_time = 0.0
	aircraft.visible = false
	ground.begin()


func _clear_ground() -> void:
	if ground == null: return
	ground.queue_free()
	ground = null
	for b in [player, _team[0].body, _team[1].body, _team[2].body]: b.drop_parachute(false)
	sound.rotor = false


func pickup_helicopter() -> Helicopter:
	return _planes[1]


## Pelaajan katseen lähtöpiste ja suunta maatehtävässä: tähän suuntaan ammutaan ja heitetään.
func aim_ray() -> Array:
	var h := deg_to_rad(_look.x)
	var p := deg_to_rad(view_pitch())
	var dir := Vector3(sin(h) * cos(p), sin(p), -cos(h) * cos(p))
	var from := player.eye_position() if first_person or ground.kit.scoped() else _shoulder()
	return [from, dir]


func view_pitch() -> float:
	return clampf(_look.y - (0.0 if first_person else 8.0), -80.0, 60.0)


## Kohta oikean olan vieressä, jonka ympäri kamera kiertää.
func _shoulder() -> Vector3:
	var h := deg_to_rad(_look.x)
	return jumper.pos + Vector3.UP * lerpf(0.72, 0.20, player.crouch) + Vector3(cos(h), 0, sin(h)) * lerpf(0.72, 0.50, ground.kit.aim)


## Rekyyli nostaa katsetta (astetta).
func kick(up: float, side: float) -> void:
	_look += Vector2(side, up)


# --- Varusteet -------------------------------------------------------------

## Pelaaja ja ryhmä pukeutuvat samaan kuvioon. Ryhmällä on aina karbiinit.
func _wear_gear() -> void:
	var o := worn()
	Loadout.dress(player, gear)
	if player.weapon_id != o.weapon: player.arm(o.weapon)
	Loadout.paint_canopy(chute, gear)
	for t in _team:
		Loadout.dress(t.body, gear)
		if t.body.weapon == null: t.body.arm("karbiini")


## Varusteet, jotka pelaajalla on mukana. Kampanjassa sotilasarvo rajaa niitä.
func worn() -> Dictionary:
	return gear if chapter < 0 else Loadout.limited(gear, campaign.rank())


func _open_campaign() -> void:
	_dressing = false
	player.visible = false
	chapter = -1
	menu.show_campaign(campaign)


func _open_chapter(i: int) -> void:
	_dressing = false
	player.visible = false
	chapter = i
	_prepare(Campaign.chapter_mission(i))
	menu.show_briefing(i, mission)


func _open_gear() -> void:
	if chapter < 0: _prepare(0)
	_dressing = true
	player.visible = true
	player.sitting = false
	player.has_mask = false
	player.crouch = 0.0
	player.drop_parachute(false)
	menu.show_gear(gear, campaign.rank() if chapter >= 0 else 99, chapter)


## Hahmo seisoo avoimen rampin edessä ja kääntyilee hitaasti.
func _view_gear(dt: float) -> void:
	player.walk_speed = 0.0
	player.animate_walk(dt)
	player.show_toggles(false)
	player.look(0.0)
	player.hold_weapon(0.0)
	var at := Vector3(-0.15, 0, Aircraft.RAMP_Z - 1.2)
	_soldier_in_cabin(player, at, PI + sin(_hover * 0.35) * 1.1)
	cam.fov = 40.0
	cam.position = aircraft.transform * (at + Vector3(0.0, 1.25, -3.3))
	cam.look_at(aircraft.transform * (at + Vector3(0, 1.0, 0)), Vector3.UP)
	# Hahmo kuvan oikealle puolelle valikon viereen
	cam.basis = cam.basis.rotated(cam.basis.y.normalized(), deg_to_rad(16.0))
	aircraft.fill.position = at + Vector3(0.4, 0.8, -2.0)


func hide_chutes() -> void:
	chute.visible = false
	_reserve.visible = false
	for t in _team: t.chute.visible = false


## Vartija sai hyppääjän kiinni: maatehtävää voi yrittää uudestaan ilman uutta hyppyä.
func fail_ground(shot := false) -> void:
	if shot: _landing_text = ["HAAVOITUIT", "Ammu suojan takaa ja vaihda paikkaa. Kunto palautuu, kun pysyt hetken näkymättömissä."]
	else: _landing_text = ["JÄIT KIINNI", "Liiku kyykyssä kivien ja laatikoiden suojassa. Juoksu kuuluu kauas, joten säästä se pakenemiseen."]
	_finish_task(true)


func finish_ground() -> void:
	var s := ground.score()
	if ground is Rescue: _landing_text = ["PANTTIVANKI PELASTETTU", "Kaikki pääsivät kotiin." + (" Kukaan ei ehtinyt hälyttää." if s.alarms == 0 else "")]
	else: _landing_text = ["TEHTÄVÄ SUORITETTU", "Laite lähettää, ja koko ryhmä on kyydissä." + (" Kukaan ei huomannut teitä." if s.alarms == 0 else "")]
	_finish_task(false)


func _finish_task(failed: bool) -> void:
	var s := ground.score()
	last_result.task = s
	var jump: int = last_score.accuracy + last_score.landing + last_score.stealth + last_score.opening
	last_score.task = s.total
	last_score.total = jump + s.total
	sound.clear_radio()
	_debrief(failed)


func retry_ground() -> void:
	menu.clear()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	state = State.GROUND
	ground.retry()


## Kamera maassa: olan takaa tai silmistä. Seinät ja kivet eivät jää väliin.
func _view_ground(dt: float) -> void:
	ground.view(dt)
	_cam_heading = _look.x
	var ray := aim_ray()
	var dir: Vector3 = ray[1]
	var zoom := ground.kit.zoom()
	if zoom > 0.0 and not first_person and not ground.kit.scoped(): zoom = maxf(zoom, 46.0)
	var eyes := first_person or ground.kit.scoped()
	cam.fov = lerpf(cam.fov, zoom if zoom > 0.0 else (74.0 if first_person else 64.0), 1.0 - exp(-dt * (14.0 if zoom > 0.0 else 8.0)))
	player.visible = not ground.kit.scoped() and not ground.leaving()
	if eyes:
		cam.position = ray[0]
		cam.look_at(cam.position + dir, Vector3.UP)
		return
	if ground.leaving():
		# Lähtö kuvataan ulkoa: kone nousee ja katoaa metsän yli
		cam.position = Vector3(ground.base.pickup.x - 24.0, TerrainMath.ground(ground.base.pickup.x - 24.0, ground.base.pickup.z - 6.0) + 1.7, ground.base.pickup.z - 6.0)
		cam.look_at(ground.helicopter_position() + Vector3.UP * 2.0, Vector3.UP)
		return
	var focus: Vector3 = ray[0]
	var back := -dir * lerpf(3.4, 2.1, ground.kit.aim)
	back *= maxf(0.12, ground.base.reach(focus, focus + back, 1.0) - 0.06)
	var pos := focus + back
	pos.y = maxf(pos.y, TerrainMath.ground(pos.x, pos.z) + 0.35)
	cam.position = pos
	cam.look_at(pos + dir, Vector3.UP)


func _debrief(failed := false) -> void:
	state = State.DEBRIEF
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var story := _record_chapter()
	if last_score.is_empty():
		menu.show_debrief(_landing_text[0], _landing_text[1], last_result, {}, false, false, story)
		return
	var old: int = best.get(mission.id, 0)
	var record: bool = last_score.total > old
	if record:
		best[mission.id] = last_score.total
		_save_best()
	menu.show_debrief(_landing_text[0], _landing_text[1], last_result, last_score, record, failed, story)


## Kampanjan luvun tulos. Tyhjä, kun pelataan yksittäistä tehtävää.
func _record_chapter() -> Dictionary:
	if chapter < 0: return {}
	var story := campaign.record(chapter, last_result, last_score)
	story.chapter = chapter
	story.finished = campaign.finished()
	campaign.save_to(save_path)
	return story


func _finish_without_landing(title: String, text: String) -> void:
	state = State.DEBRIEF
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	last_result = {}
	last_score = {}
	menu.show_debrief(title, text, {}, {}, false, false, _record_chapter())


func _load_quality() -> void:
	var f := ConfigFile.new()
	if f.load(sound.SETTINGS_PATH) == OK: hazards = bool(f.get_value("peli", "vaaratilanteet", true))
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
	f.load(save_path)
	for k in best: f.set_value("pisteet", k, best[k])
	f.save(save_path)


# --- Ryhmä -----------------------------------------------------------------

func _step_team(dt: float) -> void:
	for t in _team:
		if t.landed and t.jumper == null: continue    # kulkee jo pelaajan mukana maassa
		if t.landed:
			JumpPhysics.step(t.jumper, JumpPhysics.Controls.new(), mission.wind, dt)
			_keep_on_ground(t.jumper)
			continue
		if t.jumper == null:
			_step_team_cabin(t, dt)
		else:
			_step_team_air(t, dt)


func _step_team_cabin(t: Dictionary, dt: float) -> void:
	var body: Soldier = t.body
	var speed := 0.0
	if in_intro(): return
	if t.slot < 2:
		# Kaksi ensimmäistä lähtee heti vihreällä, kolmas seuraa pelaajaa.
		if _cabin_time > GREEN_TIME + 1.0 + t.slot * 0.9: speed = 3.6
	elif state == State.AIR and _air_time > 2.0:
		speed = 5.0
	t.local.x = Intro.TEAM_SEATS[t.slot].aisle
	t.local.z += speed * dt
	body.walk_speed = speed
	if t.local.z > aircraft.exit_z() + 0.2 and aircraft.ramp_open >= 1.0:
		if t.slot < 2: _radio("ulkona_%d" % (t.slot + 2))
		t.jumper = JumpPhysics.Jumper.new(aircraft.transform * (t.local + Vector3.UP * Soldier.HIP), JumpPhysics.heading_vec(mission.heading) * aircraft.speed, mission.heading)


func _slot_pos(i: int, canopy: bool) -> Vector3:
	var o: Vector3 = [Vector3(-5.5, -7.5, -8), Vector3(-9, -14.0, -11), Vector3(6.5, -9.0, -12)][i]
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
		if (follow_open or g < 700.0) and JumpPhysics.deploy(j) and t.slot < 2: _radio("auki_%d" % (t.slot + 2))
	elif j.mode == JumpPhysics.Mode.CANOPY:
		var target: Vector3 = Vector3([-16, 18, -4][t.slot], 0, [14, 9, -20][t.slot])
		c = JumpPhysics.canopy_pilot(j, target, mission.wind, g)
		if jumper and jumper.mode == JumpPhysics.Mode.CANOPY and Vector2(jumper.pos.x, jumper.pos.z).length() > 1500.0:
			var gap := _slot_pos(t.slot, true) - j.pos
			c = JumpPhysics.Controls.new(clampf(-gap.y / 30.0, 0.0, 0.8), clampf(JumpPhysics.angle_diff(jumper.heading, j.heading) / 40.0, -1.0, 1.0), 0.0)
			if gap.length() < 900.0: j.pos += gap * (1.0 - exp(-dt * 0.25))
	JumpPhysics.step(j, c, mission.wind, dt)
	if g <= 0.0 and j.mode != JumpPhysics.Mode.DOWN:
		JumpPhysics.touch_down(j, _surface_at(j.pos), t.slot == 1)
		_keep_on_ground(j)
		t.landed = true
		if t.slot < 2 and state == State.AIR: _radio(("vedessa_%d" if _at_sea() else "maassa_%d") % (t.slot + 2))


func _open_age() -> float:
	return (jumper.open_alt - jumper.pos.y) / 12.0


# --- Kuva ------------------------------------------------------------------

func _update_view(dt: float) -> void:
	player.head_visible = not (first_person and state != State.MENU) or in_intro()
	if _master.visible: _view_master(dt)
	match state:
		State.MENU:
			if _dressing: _view_gear(dt)
			else: _view_menu()
		State.CABIN: _view_cabin(dt)
		State.GROUND: _view_ground(dt)
		_:
			if ground and state == State.DEBRIEF and last_result.has("task"): pass   # kuva jää maatehtävän loppuun
			elif jumper: _view_air(dt)
			else: _view_cabin(dt)
	if state != State.MENU and state != State.GROUND and not (ground and state == State.DEBRIEF and last_result.has("task")):
		for t in _team: _view_team(t, dt)
	world.follow(cam.position, dt)
	var fall := jumper != null and jumper.mode == JumpPhysics.Mode.FALL
	var air := (jumper.vel - JumpPhysics.wind_at(mission.wind, jumper.pos.y)).length() if jumper else 0.0
	var flying := playing() and jumper != null and jumper.mode != JumpPhysics.Mode.DOWN
	world.set_streaks(cam.position, jumper.vel if jumper else Vector3.ZERO, clampf((air - 25.0) / 60.0, 0.0, 0.5) if flying and _exit_view <= 1.0 else 0.0)
	world.env.tonemap_exposure = world.base_exposure * ((9.0 if mission.light in ["night", "dark"] else 1.5) if _nvg else 1.0)
	aircraft.fill.visible = state == State.CABIN or _dressing
	world.set_light_shafts((state == State.CABIN and not (in_intro() and Intro.shot_index(_cabin_time) == 0)) or (jumper != null and _exit_view > 0.0))
	_fx.visible = quality > 0 or _nvg or hypoxia > 0.01 or (ground != null and state == State.GROUND)
	_fx.material.set_shader_parameter("nvg", 1.0 if _nvg else 0.0)
	_fx.material.set_shader_parameter("tubes", 1.0 if _nvg and first_person and state == State.GROUND else 0.0)
	_illuminator.visible = _nvg and state == State.GROUND
	_illuminator.transform = Transform3D(cam.basis, cam.position + cam.basis.y * 0.10)
	_fx.material.set_shader_parameter("blackout", maxf(hypoxia, ground.fade() if ground and state == State.GROUND else 0.0))
	var near_plane := clampf(1.0 - cam.position.distance_to(_plane_pos) / 700.0, 0.0, 1.0)
	var engine := near_plane * (0.35 if state == State.MENU else 0.75)
	if ground and state == State.GROUND: engine = ground.engine()
	if get_tree().paused: engine = 0.0
	sound.set_levels(engine, clampf(air / 95.0, 0.0, 1.0) ** 1.4 if flying else (0.35 * aircraft.ramp_open if state == State.CABIN else 0.0),
			0.22 if flying and not fall else 0.0, 0.6 + air / 90.0)
	var out := state in [State.AIR, State.LANDED, State.GROUND]
	var wind := JumpPhysics.wind_at(mission.wind, cam.position.y)
	world.set_precip(cam.position, jumper.vel if jumper and state == State.AIR else Vector3.ZERO, wind, dt, out and _exit_view <= 1.2)
	var breathing := mask_on and playing() and not get_tree().paused
	sound.set_mood(0.75 if state == State.MENU else (0.35 if state == State.DEBRIEF else 0.0),
			(0.75 if first_person else 0.45) if breathing else 0.0,
			world.precip_level(cam.position.y) * (0.6 if out else 0.0), 1.0 + hypoxia * 0.35 + (0.12 if fall else 0.0))
	if hud.game and jumper:
		reach = JumpPhysics.glide_reach(jumper.pos, mission.wind, TerrainMath.dz_height())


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


## Hyppymestari näyttää merkit ja seuraa sitten hyppääjiä rampin vieressä.
func _view_master(dt: float) -> void:
	var t := _cabin_time
	var face := lerp_angle(PI, PI * 0.5, smoothstep(GREEN_TIME - 0.6, GREEN_TIME + 0.2, t))
	_master.walk_speed = 0.0
	_master.pose("stand", 1.0)
	_master.sitting = false
	Intro.master_signs(_master, t)
	_soldier_in_cabin(_master, Intro.MASTER, face)
	_master.look(0.25 * sin(t * 0.9) * (1.0 - smoothstep(GREEN_TIME - 1.0, GREEN_TIME, t)), -0.08)


## Pään kääntö istuvalta kohti hyppymestaria, vihreän jälkeen kohti ramppia.
func _watch_master(body: Soldier, local: Vector3, face: float) -> void:
	var d := Intro.MASTER - local
	body.look(clampf(wrapf(face - atan2(-d.x, d.z), -PI, PI), -0.95, 0.95), 0.0)


func _view_intro(dt: float) -> void:
	var t := _cabin_time
	var p := Intro.seat_pose(player, t, Intro.PLAYER_SEAT)
	Intro.reply(player, t, 0)
	_soldier_in_cabin(player, p.local, p.face)
	_watch_master(player, p.local, p.face)
	var v := Intro.camera(t)
	# Viimeinen kuva liukuu pelaajan taakse ohjauksen alkaessa
	var k := smoothstep(Intro.CONTROL_TIME - 1.1, Intro.CONTROL_TIME, t)
	var home := Vector3(-0.55, 1.72 - 2.7 * sin(deg_to_rad(-9.0)), Intro.PLAYER_SEAT.z - 2.7 * cos(deg_to_rad(9.0)))
	var pos: Vector3 = v.pos.lerp(home, k)
	var at: Vector3 = v.at.lerp(home + Vector3(0, sin(deg_to_rad(-9.0)), cos(deg_to_rad(9.0))) * 5.0, k)
	if Intro.shot_index(t) > 0: pos += Vector3(sin(t * 31.0), sin(t * 37.0 + 1.0), 0) * 0.003
	cam.fov = lerpf(v.fov, 68.0, k)
	cam.position = aircraft.transform * pos
	cam.look_at(aircraft.transform * at, Vector3.UP)
	aircraft.fill.position = pos + Vector3(0.3, 0.3, 0)
	_cam_heading = mission.heading + 180.0


func _view_cabin(dt: float) -> void:
	if in_intro():
		_view_intro(dt)
		return
	player.sitting = false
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
	c.y = clampf(c.y, 0.4, aircraft.head_room)
	c.z = clampf(c.z, aircraft.floor_front + 0.4, aircraft.exit_z() - 0.2)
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
	_pose_jumper(player, _reserve if j.cut_at >= 0.0 else chute, j, dt, spin)
	if j.cut_at >= 0.0: _view_lost_chute(dt)
	_look_idle += dt
	if _look_idle > 2.5 and j.mode != JumpPhysics.Mode.DOWN:
		_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-dt * 1.2))
	_look.x = wrapf(_look.x, -180.0, 180.0)
	if first_person:
		_view_first_person(dt, spin)
		return
	var canopy := j.mode != JumpPhysics.Mode.FALL
	var open := smoothstep(0.0, 1.0, j.inflate) if canopy else 0.0
	if j.fault == "suikale": open = j.inflate / JumpPhysics.STREAMER_FILL
	var target_heading := j.heading + _look.x
	# Hyppääjä pyörii avautumattoman varjon alla, mutta kuva pysyy paikallaan. Maassa kuva kiertää katsomaan lysähtävää varjoa.
	if j.fault == "suikale": target_heading = _cam_heading + _look.x * dt
	elif j.mode == JumpPhysics.Mode.DOWN and not j.style in ["puu", "vesi"]: target_heading += 85.0 * smoothstep(0.0, 1.1, j.ground_time) + 40.0 * smoothstep(1.0, 4.5, j.ground_time)
	_cam_heading += JumpPhysics.angle_diff(target_heading, _cam_heading) * (1.0 - exp(-dt * (5.0 if _look_idle > 0.4 else 14.0)))
	var pitch := deg_to_rad(clampf(lerpf(-33.0, -13.0, open) + _look.y + 26.0 * (1.0 - smoothstep(2.6, 7.0, _air_time)) * (1.0 - open), -85.0, 40.0))
	var h := deg_to_rad(_cam_heading)
	var dir := Vector3(sin(h) * cos(pitch), sin(pitch), -cos(h) * cos(pitch))
	var dist := lerpf(3.3, 15.5, open)
	if state == State.LANDED or state == State.DEBRIEF: dist = lerpf(15.5, 8.5, smoothstep(0.0, 1.0, _landed_time))
	var focus := j.pos + Vector3.UP * lerpf(0.30, 3.0, open if state == State.AIR else 0.2)
	# Maassa kuvaan mahtuu myös hyppääjän taakse laskeutuva varjo
	if j.mode == JumpPhysics.Mode.DOWN and not j.style in ["puu", "vesi"]:
		focus -= JumpPhysics.heading_vec(j.heading) * 2.2 * smoothstep(0.3, 1.6, j.ground_time)
	var pos := focus - dir * dist
	# Vapaapudotuksessa kamera on lähellä olan yläpuolella, jotta hyppääjä ei peitä maata
	var beside := Vector3(cos(h), 0, sin(h)) * 0.75 * (1.0 - open)
	pos += beside
	focus += beside * 0.55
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
	var target := j.heading - rad_to_deg(j.twist) + 180.0 * (1.0 - spin) + _look.x
	_cam_heading += JumpPhysics.angle_diff(target, _cam_heading) * (1.0 - exp(-dt * (14.0 if j.fault == "" else 60.0)))
	# Selällään katse nousee taivaalle, muissa asennoissa horisontti pysyy näkyvissä
	var base := lerpf(-24.0, 30.0, j.pose_roll / PI * (1.0 - absf(j.pose_pitch) / (PI * 0.5))) * spin if fall else lerpf(-34.0 if up else -4.0, -5.0, open)
	var pitch := clampf(base + _look.y * 1.5, -85.0, 80.0)
	var shake := Vector3(sin(j.time * 47.0), sin(j.time * 53.0), 0.0) * (0.006 if fall else 0.0)
	cam.position = player.eye_position(0.10 * spin if fall else 0.17 * open) + shake
	cam.basis = Basis(Vector3.UP, -deg_to_rad(_cam_heading)) * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.BACK, -j.bank * 0.55)
	cam.basis *= JumpPhysics.eye_basis(j)
	var roll := JumpPhysics.roll_phase(j)
	if roll > 0.0 and roll < 1.0: cam.basis *= Basis(Vector3.RIGHT, -TAU * smoothstep(0.0, 1.0, roll))
	cam.fov = lerpf(cam.fov, 80.0, 1.0 - exp(-dt * 4.0))


func _pose_jumper(body: Soldier, wing: Parachute, j: JumpPhysics.Jumper, dt: float, spin := 1.0) -> void:
	var yaw := -deg_to_rad(j.heading) + PI * (1.0 - spin)
	var k := 1.0 - exp(-dt * 7.0)
	if j.mode == JumpPhysics.Mode.FALL:
		var tilt := lerpf(-0.15, -PI * 0.5 - 0.45 * maxf(0.0, j.track) + 0.3 * maxf(0.0, -j.track), spin)
		body.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt + sin(j.time * 1.7) * 0.05) * Basis(Vector3.UP, sin(j.time * 1.1) * 0.05) * Basis(Vector3.BACK, 0.0)
		body.basis = Basis(JumpPhysics.heading_vec(j.heading), j.bank) * body.basis
		body.basis *= JumpPhysics.trick_basis(j)
		if j.cut_at >= 0.0: body.basis = body.basis * Basis(Vector3.RIGHT, PI * 0.5 * smoothstep(0.9, 0.0, j.time - j.cut_at))
		if absf(j.spin_rate.x) > 0.0 and absf(j.spin.x) < TAU * 0.80:
			body.pose("tuck", 1.0 - exp(-dt * 11.0))
		elif absf(j.spin_rate.y) > 0.0 and absf(j.spin.y) < TAU * 0.80:
			body.pose("tuck" if j.upright else "twist", 1.0 - exp(-dt * 11.0))
		elif j.pose != JumpPhysics.Pose.BELLY:
			body.pose(["fall", "back", "dive", "sit"][j.pose], k)
		elif body == player and _leap > 0.3 and j.time < 0.45:
			body.pose("leap", 1.0 - exp(-dt * 12.0))
		else:
			body.free_fall(clampf(j.track, 0.0, 1.0), j.turn, k)
		body.show_toggles(false)
		body.flutter(j.time, 1.0)
		wing.visible = false
	elif j.mode == JumpPhysics.Mode.CANOPY:
		var streamer := smoothstep(0.0, 1.0, j.inflate / JumpPhysics.STREAMER_FILL) if j.fault == "suikale" else 0.0
		var o := maxf(smoothstep(0.0, 0.6, j.inflate), streamer)
		var tilt := lerpf(-PI * 0.5, 0.0, o)
		var b := Basis(Vector3.UP, yaw)
		var roll := Basis(JumpPhysics.heading_vec(j.heading), j.bank)
		var swing := sin(j.time * 1.6) * 0.03 + (1.0 - j.inflate) * 0.35 * sin(j.time * 5.0)
		body.basis = roll * Basis(Vector3.UP, yaw + j.twist) * Basis(Vector3.RIGHT, tilt + swing)
		if j.fault != "":
			body.untwist(j.time, 1.0 if streamer > 0.0 else smoothstep(0.6, 1.0, j.inflate), k)
		else:
			body.pose("canopy", k, "brake", j.brake)
			body.hold_toggles(j.brake_l, j.brake_r, 1.0)
		body.look(-j.turn * 0.35, -0.15)
		wing.visible = true
		wing.transform = Transform3D(roll * b * Basis(Vector3.RIGHT, (1.0 - o) * 0.9 + j.brake * 0.10), j.pos + body.basis * Vector3(0, 0.52, 0.04))
		wing.set_shape(j.inflate, j.brake_l, j.brake_r, j.twist, streamer)
	else:
		_pose_landed(body, wing, j, dt, yaw, k)
		return
	body.position = j.pos


## Maassa: hyppääjä juoksee, kierähtää tai kaatuu, ja varjo lysähtää hänen taakseen.
func _pose_landed(body: Soldier, wing: Parachute, j: JumpPhysics.Jumper, dt: float, yaw: float, k: float) -> void:
	var facing := Basis(Vector3.UP, yaw)
	var fast := 1.0 - exp(-dt * 14.0)
	j.inflate = maxf(0.0, j.inflate - dt * 0.40)
	body.basis = facing
	body.position = j.pos
	body.show_toggles(false)
	if j.style == "puu":
		body.pose("canopy", k)
		return
	var shoulders := 0.45
	match j.style:
		"vesi":
			# Kelluu pystyssä kädet levällään: vain hartiat ja pää näkyvät
			var low := smoothstep(1.0, 0.7, j.inflate)
			body.pose("fall", k)
			body.basis = facing * Basis(Vector3.RIGHT, -0.12 + 0.06 * sin(world.clock() * 1.4))
			body.position += Vector3.UP * (-Soldier.HIP - 0.38 * low + 0.05 * sin(world.clock() * 1.9 + j.pos.x))
			shoulders = lerpf(0.45, 0.15 - Soldier.HIP, low)
		"kuollut":
			body.pose("fall", k)
			body.basis = facing * Basis(Vector3.RIGHT, -PI * 0.5 * smoothstep(0.0, 0.35, j.ground_time))
			body.position.y -= (Soldier.HIP - 0.24) * smoothstep(0.0, 0.3, j.ground_time)
			shoulders = -0.55
		"kierahdys", "kaatuu":
			var p := JumpPhysics.roll_phase(j)
			var tumble := j.style == "kaatuu"
			var up_time := j.ground_time - JumpPhysics.ROLL_TIME * (1.25 if tumble else 1.0)
			if p < 1.0:
				# Kierähdys menee olan yli, joten akseli on hieman vinossa.
				var turn := TAU * lerpf(p, smoothstep(0.0, 1.0, p), 0.5)
				var axis := Vector3(1.0, 0.0, 0.45 * sin(p * PI)).normalized()
				body.pose("tuck", fast)
				body.basis = facing * Basis(axis, -turn)
				var down := smoothstep(0.0, 0.22, p) * (1.0 - 0.25 * smoothstep(0.75, 1.0, p))
				body.position.y += lerpf(0.0, 0.50 - 0.20 * smoothstep(0.42, 0.62, p) * smoothstep(1.0, 0.85, p) - Soldier.HIP, down)
				shoulders = lerpf(0.45, -0.25, down)
			else:
				var crouch := smoothstep(1.6 if tumble else 0.45, 0.5 if tumble else 0.0, up_time)
				if crouch > 0.5: body.pose("rise", fast)
				else:
					body.walk_speed = j.vel.length()
					body.animate_walk(dt)
				body.position.y += body.hip_height() - Soldier.HIP
				shoulders = body.position.y - j.pos.y + 0.45
			body.look(0.0)
		_:
			if j.ground_time < 0.18 or (j.style == "seis" and j.ground_time < 0.55):
				body.pose("land", fast)
			else:
				body.walk_speed = j.vel.length()
				body.animate_walk(dt)
				body.look(0.0)
			body.position.y += body.hip_height() - Soldier.HIP
			shoulders = body.position.y - j.pos.y + 0.45
	wing.visible = true
	wing.transform = Transform3D(facing, j.pos + Vector3.UP * shoulders)
	wing.set_shape(1.0, j.inflate, j.inflate)
	wing.collapse(clampf((1.0 - j.inflate) * 1.15 - 0.15, 0.0, 1.0))


## Katkaistu päävarjo jää ilmaan hyppääjän yläpuolelle ja ajelehtii tuulessa.
func _view_lost_chute(dt: float) -> void:
	var age := jumper.time - jumper.cut_at
	chute.visible = age < 14.0
	if not chute.visible: return
	chute.position += _lost_vel * dt
	chute.basis = chute.basis.orthonormalized() * Basis(Vector3(0.3, 1.0, 0.2).normalized(), dt * 1.3)
	chute.set_shape(0.35, 0.0, 0.0, 0.0, 1.0 if jumper.trouble == "suikale" else 0.0)


func _view_team(t: Dictionary, dt: float) -> void:
	if t.jumper == null and in_intro():
		var p := Intro.seat_pose(t.body, _cabin_time, Intro.TEAM_SEATS[t.slot])
		Intro.reply(t.body, _cabin_time, t.slot + 1)
		_soldier_in_cabin(t.body, p.local, p.face)
		_watch_master(t.body, p.local, p.face)
		return
	t.body.sitting = false
	if t.jumper == null:
		t.body.animate_walk(dt)
		t.body.show_toggles(false)
		_soldier_in_cabin(t.body, t.local, 0.0)
		t.body.look(sin(_cabin_time * 0.7 + t.slot * 2.0) * 0.35)
		return
	_pose_jumper(t.body, t.chute, t.jumper, dt, smoothstep(0.0, 1.0, t.jumper.turned))
