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
	_play_all.call_deferred()


func _play_all() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://testi.cfg"
	root.add_child(game)
	await process_frame
	game.set_process(false)
	for i in MissionData.LIST.size():
		_play(game, i)
	# Avaamatta jättäminen: varalaukaisin pelastaa.
	game.start(0)
	_fly(game, false)
	check(game.last_result.get("reserve", false) and not game.last_result.dead, "varalaukaisin avaa varavarjon")
	# Ilman happinaamaria tajunta katoaa.
	game.start(1)
	for k in 3000: if game.playing(): game.advance(1.0 / 30.0, Physics.Controls.new())
	check(game.last_result.is_empty() and game.hypoxia >= 1.0, "hapen puute keskeyttää hypyn")
	print("%d virhettä" % failures)
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)


func _play(game: Node3D, i: int) -> void:
	game.start(i)
	game.mask_on = true
	_fly(game, true)
	var r: Dictionary = game.last_result
	var s: Dictionary = game.last_score
	print("  %s: %s" % [game.mission.name, r])
	check(game.state == game.State.DEBRIEF and not r.is_empty() and not r.dead, "%s päättyy arvioon" % game.mission.name)
	check(s.total > 700, "%s: hyvä hyppy antaa %d pistettä" % [game.mission.name, s.total])


func _fly(game: Node3D, open: bool) -> void:
	for k in 90000:
		if not game.playing(): return
		var c := Physics.Controls.new()
		if game.state == game.State.CABIN and game.signal_state == 2: game.press_action()
		elif game.state == game.State.AIR:
			var j: RefCounted = game.jumper
			if j.mode == Physics.Mode.CANOPY:
				var aim := Vector3.ZERO
				if game.radars.size() > 0 and Vector2(j.pos.x, j.pos.z).length() > 4500.0: aim = _around(game, j.pos)
				c = Physics.canopy_pilot(j, aim, game.mission.wind, game.agl)
			elif open and j.pos.y - 14.0 < game.mission.open_call: game.press_action()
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
