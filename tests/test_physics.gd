extends SceneTree
## Aja: godot --headless --path . -s tests/test_physics.gd
## Tarkistaa fysiikan ja pelaa jokaisen tehtävän läpi automaattiohjauksella.

const Physics := preload("res://scripts/jump_physics.gd")
const MissionData := preload("res://scripts/missions.gd")
const CALM := {low = 0.0, high = 0.0, to = 0.0, veer = 0.0}
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("OK    " if ok else "VIRHE ") + what)
	if not ok: failures += 1


func run(j: RefCounted, c: RefCounted, sec: float) -> void:
	for i in int(sec * 60.0): Physics.step(j, c, CALM, 1.0 / 60.0)


func _initialize() -> void:
	var none := Physics.Controls.new()
	var j := Physics.Jumper.new(Vector3(0, 1500, 0), Vector3(0, -50, 0), 0.0)
	run(j, none, 15.0)
	check(absf(-j.vel.y - 56.0) < 4.0, "rajanopeus matalalla %.0f m/s" % -j.vel.y)
	j = Physics.Jumper.new(Vector3(0, 1200, 0), Vector3(0, -55, 0), 0.0)
	Physics.deploy(j)
	run(j, none, 20.0)
	check(j.sink > 3.5 and j.sink < 5.5, "vajoama varjolla %.1f m/s" % j.sink)
	check(j.vel.z < -12.0, "varjo liitää pohjoiseen")
	var full := Physics.Controls.new(0, 0, 1)
	run(j, full, 1.0)
	check(j.sink < 1.8, "loppuveto pehmentää laskun %.1f m/s" % j.sink)
	run(j, full, 6.0)
	check(j.sink > 7.0, "liian pitkä jarrutus sakkaa")
	# Temput: napautus on yksi kierros, pohjassa pitäminen jatkaa, akselit voi yhdistää.
	for t in [[Vector2(1, 0), "Etuvoltti"], [Vector2(-1, 0), "Takavoltti"], [Vector2(0, 1), "Rollaus"], [Vector2(0, -1), "Rollaus"]]:
		j = Physics.Jumper.new(Vector3(0, 3000, 0), Vector3(0, -50, 0), 0.0)
		run(j, none, 2.0)
		Physics.start_spin(j, t[0])
		run(j, none, 0.5)
		var mid: bool = j.spin.length() > 1.5
		run(j, none, 1.5)
		check(mid and j.turns == [t[1]] and Physics.steady(j), "%s pyörähtää kerran" % t[1])
	var hold := Physics.Controls.new(-1.0, 0.0)
	hold.trick = true
	run(j, hold, 3.0)
	run(j, none, 1.5)
	check(j.turns.count("Takavoltti") >= 3 and Physics.steady(j), "pohjassa pyörii vapaasti: %d" % j.turns.count("Takavoltti"))
	hold.turn = 1.0
	run(j, hold, 1.5)
	hold.fwd = 1.0
	run(j, hold, 0.3)
	run(j, none, 2.0)
	check("Kierrevoltti" in j.turns and Physics.steady(j), "voltti ja rollaus yhtä aikaa, suunnan vaihto kesken")
	for id in [Physics.Pose.BACK, Physics.Pose.HEAD_DOWN, Physics.Pose.SIT, Physics.Pose.BELLY]:
		j = Physics.Jumper.new(Vector3(0, 3000, 0), Vector3(0, -50, 0), 0.0) if id == Physics.Pose.BACK else j
		j.pose = id
		j.pos.y = 2000.0
		run(j, none, 9.0)
		print("  %s %.0f m/s" % [Physics.POSES[id].name, -j.vel.y])
		check(Physics.steady(j) == (id == Physics.Pose.BELLY), "asento %s" % Physics.POSES[id].name)
	Physics.start_spin(j, Vector2(-1, 0))
	Physics.deploy(j)
	check(Physics.trick_basis(j).is_equal_approx(Basis.IDENTITY) and not Physics.start_spin(j, Vector2(1, 0)), "varjon alla ei trikkailla")
	_play_all.call_deferred()


func _play_all() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://testi.cfg"
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.hazards = false
	for i in MissionData.LIST.size() - 1:
		_play(game, i)
	_jump_with_flip(game)
	_play_free(game)
	_play_faults(game)
	_landings()
	_play_task(game)
	# Avaamatta jättäminen: varalaukaisin pelastaa.
	game.start(0)
	_fly(game, false)
	check(game.last_result.get("reserve", false) and not game.last_result.dead, "varalaukaisin avaa varavarjon")
	# Ilman happinaamaria tajunta katoaa.
	game.start(1)
	game.skip_intro()
	game.press_action()
	for k in 3000: if game.playing(): game.advance(1.0 / 30.0, Physics.Controls.new())
	check(game.last_result.is_empty() and game.hypoxia >= 1.0, "hapen puute keskeyttää hypyn")
	print("%d virhettä" % failures)
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)


## Voltti rampin reunalta ja varjon avaus kesken tempun pää alaspäin.
func _jump_with_flip(game: Node3D) -> void:
	game.start(0)
	var none := Physics.Controls.new()
	check(game.in_intro(), "tehtävä alkaa alkukohtauksella")
	while game.in_intro(): game.advance(1.0 / 30.0, none)
	check(game.signal_state == 2 and absf(game._local.x) < 0.01, "ohjaus alkaa käytävältä vihreällä valolla")
	game.press_trick(0.0, 0.0)
	while game.state == game.State.CABIN: game.advance(1.0 / 30.0, none)
	check(game.jumper.spin_rate.x > 0.0 and game._leap > 0.9, "juoksu ja voltti rampin reunalta")
	for k in 90: game.advance(1.0 / 30.0, none)
	check(game.jumper.turns == ["Etuvoltti"] and game.jumper.turned > 0.5, "rampin voltti pyörii loppuun")
	game.set_pose(Physics.Pose.HEAD_DOWN)
	for k in 60: game.advance(1.0 / 30.0, none)
	game.press_trick(0.0, 1.0)
	game.advance(0.1, none)
	game.press_action()
	check(game.jumper.mode == Physics.Mode.FALL, "varjo odottaa tempun loppua")
	for k in 60: game.advance(1.0 / 30.0, none)
	check(game.jumper.mode == Physics.Mode.CANOPY and game.jumper.turns.size() == 2, "varjo avautuu, kun hyppääjä on vatsallaan")


## Vapaa hyppy onnistuu joka säässä ilman pisteitä, eikä kone lennä pilven sisällä.
func _play_free(game: Node3D) -> void:
	var before: Dictionary = game.best.duplicate()
	for k in Weather.LIST.size():
		game.free_options = {alt = FreeJump.HEIGHTS[k % 4].id, craft = FreeJump.CRAFTS[k % 2].id, place = FreeJump.PLACES[k].id, weather = Weather.LIST[k].id, time = Weather.TIMES[k % 3].id, gear = "varma"}
		game.start(FreeJump.INDEX)
		game.mask_on = true
		_fly(game, true)
		check(game.state == game.State.DEBRIEF and not game.last_result.dead and game.last_score.is_empty(),
				"vapaa hyppy %s: %d m maalista" % [Weather.LIST[k].name, game.last_result.get("dist", -1)])
	check(game.best == before, "vapaa hyppy ei muuta ennätyksiä")
	check(FreeJump.load_options(game.save_path) == game.free_options, "vapaan hypyn valinnat muistetaan")
	var clear := true
	for h in FreeJump.HEIGHTS:
		for w in Weather.LIST:
			for place in ["metsa", "vuoristo"]:
				var m := FreeJump.mission({alt = h.id, place = place, weather = w.id, time = "yo"})
				clear = clear and absf(m.alt + m.get("ground", 0.0) - m.cloud_alt) > m.cloud_thick * 0.5 + 200.0
	check(clear, "kone ei ole pilven sisällä")
	game.mission_weather = "ukkonen"
	_play(game, 0)
	game.mission_weather = ""


## Vaaratilanteet: kierre aukeaa potkimalla, avautumaton varjo katkaistaan, ja varalaukaisin auttaa, jos pelaaja ei tee mitään.
func _play_faults(game: Node3D) -> void:
	for k in [["kierre", "potku"], ["kierre", "katkaisu"], ["suikale", "katkaisu"], ["suikale", ""]]:
		game.free_options.gear = k[0]
		game.start(FreeJump.INDEX)
		game.skip_intro()
		game.mask_on = true
		var untwisted := 0.0
		for n in 60000:
			if not game.playing(): break
			var c := Physics.Controls.new()
			var j: RefCounted = game.jumper
			if game.state == game.State.CABIN: game.press_action()
			elif game.state == game.State.AIR:
				if j.mode == Physics.Mode.FALL:
					if j.cut_at < 0.0 and j.pos.y - TerrainMath.dz_height() < game.mission.open_call: game.press_action()
					elif j.cut_at >= 0.0 and j.time - j.cut_at > 0.8: game.press_action()
				elif j.fault != "" and game.in_trouble():
					if k[1] == "katkaisu": game.press_cut()
					elif k[1] == "potku":
						c.turn = j.twist_dir
						untwisted += 1.0 / 30.0
				elif j.fault == "": c = Physics.canopy_pilot(j, Vector3.ZERO, game.mission.wind, game.agl)
			game.advance(1.0 / 30.0, c)
		var r: Dictionary = game.last_result
		check(not r.is_empty() and not r.dead and r.trouble != "" and r.reserve == (k[1] != "potku") and r.handled == (k[1] != ""),
				"vaaratilanne %s, %s: %.1f s, vajoama %.1f, %s" % [k[0], k[1] if k[1] != "" else "ei tehdä mitään", untwisted, r.sink, r.style])
	game.free_options.gear = "varma"
	var j := Physics.Jumper.new(Vector3(0, 900, 0), Vector3.ZERO, 0.0)
	Physics.deploy(j)
	check(not Physics.cut_away(j), "ehjää varjoa ei voi katkaista")


## Maatehtävä alusta loppuun: varjo piiloon, aukosta sisään suojan taakse, laite kiinni ja noutoon. Sitten kiinnijääminen.
func _play_task(game: Node3D) -> void:
	var i := MissionData.LIST.size() - 1
	game.start(i)
	_fly(game, true, true)
	var task: Node3D = game.ground
	check(game.state == game.State.GROUND and task.phase == GroundTask.Phase.HIDE, "maatehtävä alkaa laskeutumisen jälkeen")
	_walk_to(game, task.goal(), 1.0)
	_hold(game, 4.0)
	check(task.phase == GroundTask.Phase.SNEAK and not game.chute.visible, "varjo piilossa")
	task.crouched = true
	_walk_to(game, Vector3(131, 0, -89), 0.8)
	# Odotetaan suojassa, kunnes lähin vartija on kääntänyt selkänsä
	for k in 3000:
		if task.base.guards[0].next == 0 and task.base.guards[0].timer <= 0.0: break
		game.advance(1.0 / 30.0, Physics.Controls.new())
	_walk_to(game, Vector3(131, 0, -92.2), 0.6)
	_walk_to(game, Vector3(134, 0, -95), 0.6)
	_walk_to(game, task.goal(), 0.8)
	_hold(game, 4.5)
	check(task.phase == GroundTask.Phase.LEAVE, "laite kiinni, epäily %.2f, hälytyksiä %d" % [task.danger, task.alarms])
	for p in [Vector3(134, 0, -95), Vector3(131, 0, -92.2), Vector3(135, 0, -75), Vector3(195, 0, 15)]: _walk_to(game, p, 1.0)
	for k in 1500:
		if task._landed(): break
		game.advance(1.0 / 30.0, Physics.Controls.new())
	task.view(0.0)
	for z in [13.0, 8.5]: _walk_to(game, task._heli.transform * Vector3(0, 0, z), 0.8, true)
	for k in 600: if game.playing(): game.advance(1.0 / 30.0, Physics.Controls.new())
	var s: Dictionary = game.last_result.get("task", {})
	check(game.state == game.State.DEBRIEF and s.get("done", false), "nouto helikopterilla: %s" % s)
	game.start(i)
	_fly(game, true, true)
	task = game.ground
	_hold(game, 4.0)
	for k in 6000:
		if not game.playing(): break
		game._look.x = Physics.heading_of(task.base.guards[1].pos - game.jumper.pos)
		game._cam_heading = game._look.x
		game.advance(1.0 / 30.0, Physics.Controls.new(1.0))
	check(game.state == game.State.DEBRIEF and not game.last_result.task.done and task.alarms > 0, "vartija ottaa kiinni")
	game.retry_ground()
	check(game.state == game.State.GROUND and task.phase == GroundTask.Phase.SNEAK and task.danger == 0.0, "maatehtävän voi yrittää uudestaan")
	_play_weapons(game)
	game.open_menu()
	check(game.ground == null, "maatehtävä siivotaan pois")


## Ase ja varusteet: laukaus kaataa vartijan, lipas vaihtuu, harhautin houkuttelee ja savu peittää.
func _play_weapons(game: Node3D) -> void:
	game.gear = {camo = "musta", helmet = "musta", canopy = "sininen", weapon = "karbiini", gear = ["harhautin", "savu"]}
	game._wear_gear()
	Loadout.save_to(game.save_path, game.gear)
	check(Loadout.load_from(game.save_path) == game.gear, "varusteet muistetaan")
	check(Loadout.limited({weapon = "tarkkuus", gear = ["savu", "kiikari"]}, 0) == {weapon = "pistooli", gear = ["kiikari"]}, "lukitut varusteet jäävät pois")
	game.start(MissionData.LIST.size() - 1)
	_fly(game, true, true)
	var task: GroundTask = game.ground
	_hold(game, 4.0)
	var kit := task.kit
	var none := Physics.Controls.new()
	for k in 60: game.advance(1.0 / 30.0, none)
	var target: Dictionary = task.base.guards[2]
	var spot := Vector3(60, 0, -60)
	game.jumper.pos = Vector3(spot.x, TerrainMath.ground(spot.x, spot.z) + Soldier.HIP, spot.z)
	target.pos = spot + Vector3(0, 0, -14)
	target.yaw = 0.0
	target.timer = 99.0
	kit.throw("harhautin")
	check(kit.lures == 2, "harhautin heitetään")
	for k in 60: game.advance(1.0 / 30.0, none)
	check(target.state == "etsii" and target.seen_at.distance_to(spot) > 5.0, "harhautin houkuttelee vartijan")
	var aim := Physics.Controls.new()
	aim.aim = true
	aim.fire = true
	for k in 90:
		if target.state == "maassa": break
		var d: Vector3 = target.pos + Vector3.UP * (TerrainMath.ground(target.pos.x, target.pos.z) + 1.0 - target.pos.y) - game.aim_ray()[0]
		game._look = Vector2(Physics.heading_of(d), rad_to_deg(asin(d.normalized().y)) + 8.0)
		game.advance(1.0 / 30.0, aim)
	check(target.state == "maassa" and kit.downed == 1 and task.alarms > 0, "karbiini kaataa vartijan ja herättää aseman, patruunoita %d" % kit.mag)
	check(kit.reload(), "lataus alkaa")
	for k in 90: game.advance(1.0 / 30.0, none)
	check(kit.mag == 30 and kit.spare < 120, "lipas vaihtui: %d ja %d" % [kit.mag, kit.spare])
	kit.throw("savu")
	for k in 75: game.advance(1.0 / 30.0, none)
	var ray: Array = game.aim_ray()
	check(kit.smoke_between(game.jumper.pos, game.jumper.pos + Vector3(ray[1].x, 0, ray[1].z).normalized() * 40.0), "savu peittää näkyvyyden")
	task.health = 0.1
	task._wound(0.5)
	check(game.state == game.State.DEBRIEF, "haavoittuminen päättää yrityksen")
	game.retry_ground()
	check(task.health == 1.0 and target.state == "kierto" and kit.mag == 30, "uusi yritys alkaa täysillä varusteilla")
	game.gear = Loadout.DEFAULT.duplicate(true)


func _walk_to(game: Node3D, p: Vector3, near: float, run := false) -> void:
	for k in 9000:
		var d: Vector3 = p - game.jumper.pos
		if Vector2(d.x, d.z).length() < near or game.state != game.State.GROUND: return
		game._look.x = Physics.heading_of(d)
		game._cam_heading = game._look.x
		var c := Physics.Controls.new(1.0)
		c.run = run
		game.advance(1.0 / 30.0, c)


func _hold(game: Node3D, seconds: float) -> void:
	var c := Physics.Controls.new()
	c.use = true
	for k in int(seconds * 30.0): if game.state == game.State.GROUND: game.advance(1.0 / 30.0, c)


## Laskeutumistavat vauhdin ja vajoaman mukaan.
func _landings() -> void:
	for k in [[1.0, 6.0, false, "juoksu"], [1.0, 0.5, false, "seis"], [4.2, 14.0, false, "kaatuu"], [7.5, 6.0, true, "kierahdys"], [20.0, 3.0, true, "kuollut"]]:
		var j := Physics.Jumper.new(Vector3.ZERO, Vector3(0, -k[0], -k[1]), 0.0)
		j.mode = Physics.Mode.CANOPY
		Physics.touch_down(j, "maa", k[2])
		var time := 0.0
		while j.vel.length() > 0.0 and time < 20.0:
			Physics.step(j, Physics.Controls.new(), {low = 0.0, high = 0.0, to = 0.0, veer = 0.0}, 1.0 / 30.0)
			time += 1.0 / 30.0
		check(j.style == k[3] and time < 5.0 and j.pos.z <= 0.0, "laskeutuminen %s: %.1f m, %.1f s" % [j.style, -j.pos.z, time])


func _play(game: Node3D, i: int) -> void:
	game.start(i)
	game.mask_on = true
	_fly(game, true)
	var r: Dictionary = game.last_result
	var s: Dictionary = game.last_score
	print("  %s: %s" % [game.mission.name, r])
	check(game.state == game.State.DEBRIEF and not r.is_empty() and not r.dead, "%s päättyy arvioon" % game.mission.name)
	check(s.total > 700, "%s: hyvä hyppy antaa %d pistettä" % [game.mission.name, s.total])


func _fly(game: Node3D, open: bool, to_ground := false) -> void:
	for k in 90000:
		if not game.playing() or (to_ground and game.state == game.State.GROUND): return
		var c := Physics.Controls.new()
		if game.state == game.State.CABIN and game.signal_state == 2: game.press_action()
		elif game.state == game.State.AIR:
			var j: RefCounted = game.jumper
			if j.mode == Physics.Mode.CANOPY:
				var aim := Vector3.ZERO
				if game.radars.size() > 0 and Vector2(j.pos.x, j.pos.z).length() > 4500.0: aim = _around(game, j.pos)
				c = Physics.canopy_pilot(j, aim, game.mission.wind, game.agl)
			elif open and j.pos.y - TerrainMath.dz_height() < game.mission.open_call: game.press_action()
		game.advance(1.0 / 30.0, c)


## Kiertää tutkat: etsii suunnan, jonka seuraavat 6 km eivät osu tutkan alueelle.
func _around(game: Node3D, p: Vector3) -> Vector3:
	var home := Physics.heading_of(-p)
	for off in [0, 10, -10, 20, -20, 30, -30, 40, -40, 55, -55, 70, -70]:
		var d := Physics.heading_vec(home + off)
		var clear := true
		for r in game.radars:
			var rel: Vector3 = r.pos - p
			rel.y = 0.0
			var along := clampf(rel.dot(d), 0.0, 6000.0)
			if (rel - d * along).length() < r.r + 250.0: clear = false
		if clear: return p * Vector3(1, 0, 1) + d * 6000.0
	return Vector3.ZERO
