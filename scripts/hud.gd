extends Control
## Mittaristo: kompassi, korkeusmittari, kartta, happi, havaitseminen ja kehotteet.

const SAND := Color(0.93, 0.90, 0.80)
const DIM := Color(0.93, 0.90, 0.80, 0.62)
const PANEL := Color(0.055, 0.065, 0.045, 0.74)
const ORANGE := Color(1.0, 0.49, 0.12)
const RED := Color(0.95, 0.27, 0.18)
const GREEN := Color(0.50, 0.90, 0.48)

const MAP_RES := 112

var game: Node3D
var font := preload("res://fonts/teksti.woff2")
var bold := preload("res://fonts/teksti_lihava.woff2")
var stencil := preload("res://fonts/otsikko.woff2")
var _maps: Array = []      # [ImageTexture, Rect2 maailmassa]


func _process(_dt: float) -> void:
	queue_redraw()


## Piirtää kartan maaston muodosta: yksi laaja ja yksi tarkka maalialueelta.
func build_map(from: Vector3, snow: float) -> void:
	_maps.clear()
	var wide := maxf(12000.0, Vector2(from.x, from.z).length() * 1.75)
	for size in [wide, 3600.0]:
		var c := Vector2(from.x, from.z) * 0.5 if size > 13000.0 else Vector2.ZERO
		var n := MAP_RES
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		for y in n:
			for x in n:
				var p: Vector2 = c + (Vector2(x + 0.5, y + 0.5) / n - Vector2(0.5, 0.5)) * size
				var h := TerrainMath.raw_height(p.x, p.y)
				var col := Color(0.36, 0.39, 0.25).lerp(Color(0.19, 0.25, 0.15), TerrainMath.forest(p.x, p.y))
				if snow > 0.5: col = col.lerp(Color(0.72, 0.75, 0.76), 0.45)
				col = col.lightened(clampf(h / 900.0, 0.0, 0.25))
				if TerrainMath.coast.w > 0.5: col = Color(0.62, 0.54, 0.42).lerp(Color(0.38, 0.36, 0.25), clampf(h / 60.0, 0.0, 1.0))
				if TerrainMath.mountain > 0.5:
					var lit := clampf((h - TerrainMath.raw_height(p.x + size / n * 2.0, p.y + size / n * 2.0)) / (size / n * 3.0), -1.0, 1.0)
					col = Color(0.27, 0.32, 0.20).lerp(Color(0.52, 0.49, 0.44), smoothstep(700.0, 1700.0, h)).lerp(Color(0.86, 0.88, 0.92), smoothstep(1800.0, 2250.0, h))
					col = col.lightened(lit * 0.35) if lit > 0.0 else col.darkened(-lit * 0.45)
				if h < 0.0: col = Color(0.16, 0.30, 0.38)
				img.set_pixel(x, y, col)
		_maps.append([ImageTexture.create_from_image(img), Rect2(c - Vector2.ONE * size * 0.5, Vector2.ONE * size)])


func _text(pos: Vector2, s: String, size: int, col := SAND, f: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	f = f if f else font
	if align == HORIZONTAL_ALIGNMENT_CENTER and width < 0.0:
		width = 900.0
		pos.x -= 450.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT and width < 0.0:
		width = 600.0
		pos.x -= 600.0
	draw_string_outline(f, pos, s, align, width, size, 3 if size < 30 else 6, Color(0, 0, 0, 0.35))
	draw_string(f, pos, s, align, width, size, col)


func _draw() -> void:
	if game == null or not game.playing():
		return
	if game.in_intro():
		_draw_intro()
		_draw_message()
		return
	if game.state == game.State.GROUND:
		_draw_ground()
		_draw_message()
		return
	if game.state == game.State.CABIN:
		_draw_cabin()
	else:
		_draw_compass()
		_draw_altimeter(Vector2(150, size.y - 166))
		_draw_numbers(Vector2(290, size.y - 236))
		_draw_map(Rect2(size.x - 310, size.y - 330, 280, 280))
	_draw_status()
	_draw_message()


## Alkukohtauksen elokuvapalkit ja tehtävän nimi ulkokuvan päällä.
func _draw_intro() -> void:
	var bar := size.y * 0.105
	draw_rect(Rect2(0, 0, size.x, bar), Color.BLACK)
	draw_rect(Rect2(0, size.y - bar, size.x, bar), Color.BLACK)
	var t: float = game._cabin_time
	var a := smoothstep(0.4, 1.1, t) * (1.0 - smoothstep(3.0, 3.5, t))
	if a > 0.0:
		var m: Dictionary = game.mission
		_text(Vector2(70, size.y - bar - 74), m.name, 58, Color(SAND, a), stencil)
		_text(Vector2(72, size.y - bar - 34), "%s, %s metriä" % [m.type, _num(m.alt)], 27, Color(ORANGE, a), bold)


func _draw_cabin() -> void:
	var x := size.x * 0.5
	if game.signal_state == 2:
		draw_rect(Rect2(x - 150, 30, 300, 62), Color(0.05, 0.42, 0.12, 0.88))
		_text(Vector2(x, 74), "VIHREÄ VALO", 38, Color.WHITE, stencil, HORIZONTAL_ALIGNMENT_CENTER)
	var m: Dictionary = game.mission
	var y := size.y - 150
	draw_rect(Rect2(28, y - 34, 330, 154), PANEL)
	_text(Vector2(46, y), "%s: %s" % [m.type, m.name], 24, SAND, bold)
	var w := JumpPhysics.wind_at(m.wind, m.alt)
	_text(Vector2(46, y + 32), "Korkeus %s m" % _num(m.alt), 21, DIM)
	_text(Vector2(46, y + 60), "Tuuli ylhäällä %d m/s, maassa %d m/s" % [w.length(), m.wind.low], 21, DIM)
	_text(Vector2(46, y + 88), "Avaa varjo noin %s metrissä" % _num(m.open_call), 21, ORANGE)


func _num(v: float) -> String:
	var n := int(roundf(v))
	return "%d %03d" % [n / 1000, n % 1000] if n >= 1000 else str(n)


func _draw_compass() -> void:
	var w := 520.0
	var x0 := size.x * 0.5 - w * 0.5
	draw_rect(Rect2(x0, 22, w, 46), PANEL)
	var h: float = game.view_heading()
	var names := {0: "P", 45: "KO", 90: "I", 135: "KA", 180: "E", 225: "LO", 270: "L", 315: "LU"}
	for a in range(0, 360, 15):
		var d := JumpPhysics.angle_diff(a, h)
		if absf(d) > 58.0: continue
		var x := size.x * 0.5 + d / 60.0 * w * 0.5
		if names.has(a):
			_text(Vector2(x, 54), names[a], 24, SAND, bold, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			draw_line(Vector2(x, 30), Vector2(x, 42), DIM, 2.0)
	var on_task: bool = game.state == game.State.GROUND
	var to_dz: Vector3 = (game.ground.goal() if on_task else Vector3.ZERO) - game.jumper.pos
	to_dz.y = 0.0
	var d2 := clampf(JumpPhysics.angle_diff(JumpPhysics.heading_of(to_dz), h), -59, 59)
	var mx := size.x * 0.5 + d2 / 60.0 * w * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(mx - 11, 82), Vector2(mx + 11, 82), Vector2(mx, 64)]), ORANGE)
	var dist := to_dz.length()
	draw_rect(Rect2(mx - 66, 86, 132, 30), Color(PANEL, 0.5))
	_text(Vector2(mx, 108), ("Kohde " if on_task else "Maali ") + ("%.1f km" % (dist / 1000.0) if dist > 1500 else "%d m" % dist), 23, ORANGE, bold, HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(Vector2(size.x * 0.5, 22), Vector2(size.x * 0.5, 68), SAND, 2.0)


func _draw_altimeter(c: Vector2) -> void:
	var agl: float = maxf(0.0, game.agl)
	var r := 112.0
	draw_circle(c, r + 8, Color(0.10, 0.115, 0.08, 0.95))
	draw_circle(c, r, Color(0.03, 0.032, 0.028, 0.95))
	var full := 10000.0
	var ang := func(m: float) -> float: return -PI * 0.5 + m / full * TAU
	# Avausalueen kaari
	var win: Array = game.mission.open_window
	draw_arc(c, r - 9, ang.call(win[0]), ang.call(win[1]), 40, ORANGE, 9.0)
	draw_arc(c, r - 9, ang.call(0.0), ang.call(JumpPhysics.AAD_HEIGHT * 2.0), 12, RED, 9.0)
	for i in 50:
		var d := Vector2.from_angle(ang.call(i * 200.0))
		draw_line(c + d * (r - (18 if i % 5 == 0 else 10)), c + d * (r - 4), SAND if i % 5 == 0 else DIM, 2.0)
	for i in 10:
		var d := Vector2.from_angle(ang.call(i * 1000.0))
		_text(c + d * (r - 34) + Vector2(0, 9), str(i), 26, SAND, bold, HORIZONTAL_ALIGNMENT_CENTER)
	var n := Vector2.from_angle(ang.call(agl))
	draw_line(c - n * 18, c + n * (r - 20), ORANGE, 5.0, true)
	draw_circle(c, 9, SAND)
	draw_rect(Rect2(c + Vector2(-46, 26), Vector2(92, 32)), Color(0.10, 0.11, 0.08))
	_text(c + Vector2(0, 51), _num(agl), 27, SAND, bold, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c + Vector2(0, 142), "metriä maasta", 19, DIM, null, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_numbers(p: Vector2) -> void:
	var j: JumpPhysics.Jumper = game.jumper
	var ground_speed := Vector2(j.vel.x, j.vel.z).length()
	var w := JumpPhysics.wind_at(game.mission.wind, j.pos.y)
	var fast: bool = j.mode == JumpPhysics.Mode.CANOPY and game.agl < 60.0 and j.sink > 5.5
	var rows := [["Vajoaa", "%d m/s" % -j.vel.y if -j.vel.y > 10 else "%.1f m/s" % absf(maxf(0.0, -j.vel.y)), RED if fast else SAND],
			["Eteenpäin", "%d m/s" % ground_speed, SAND], ["Tuuli", "%d m/s" % w.length(), SAND]]
	draw_rect(Rect2(p, Vector2(196, 122)), PANEL)
	for i in 3:
		_text(p + Vector2(14, 34 + i * 36), rows[i][0], 21, DIM)
		_text(p + Vector2(152 if i == 2 else 182, 34 + i * 36), rows[i][1], 25, rows[i][2], bold, HORIZONTAL_ALIGNMENT_RIGHT)
	# Tuulinuoli suhteessa katselusuuntaan
	var a: float = deg_to_rad(JumpPhysics.angle_diff(JumpPhysics.heading_of(w), game.view_heading())) - PI * 0.5
	var c := p + Vector2(172, 98)
	var d := Vector2.from_angle(a)
	draw_line(c - d * 13, c + d * 6, ORANGE, 3.0, true)
	draw_colored_polygon(PackedVector2Array([c + d * 15, c + d * 3 + d.orthogonal() * 7, c + d * 3 - d.orthogonal() * 7]), ORANGE)


## Maatehtävän näkymä: tavoite, vartijoiden huomio ja lähialueen kartta.
func _draw_ground() -> void:
	var t: GroundTask = game.ground
	if t.phase == GroundTask.Phase.DONE: return
	_draw_compass()
	var w := bold.get_string_size(t.title(), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 36
	draw_rect(Rect2(24, 24, w, 46), PANEL)
	_text(Vector2(42, 56), t.title(), 26, ORANGE, bold)
	_bar(Vector2(24, 80), "Vartijoiden epäily", t.danger, RED if t.danger > 0.6 else ORANGE, "Hälytys" if t.chased() else ("Epäilee" if t.danger > 0.45 else ("Kyykyssä" if t.crouched else "Rauhallista")))
	if t.kit.armed() or t.health < 1.0:
		_bar(Vector2(24, 144), "Kunto", t.health, RED if t.health < 0.4 else GREEN, "Heikko" if t.health < 0.4 else "")
	_draw_kit(t)
	if t.busy != "":
		var c := size * Vector2(0.5, 0.64)
		draw_rect(Rect2(c + Vector2(-170, -34), Vector2(340, 62)), PANEL)
		_text(c + Vector2(0, -8), t.busy, 24, SAND, bold, HORIZONTAL_ALIGNMENT_CENTER)
		draw_rect(Rect2(c + Vector2(-150, 6), Vector2(300, 10)), Color(1, 1, 1, 0.14))
		draw_rect(Rect2(c + Vector2(-150, 6), Vector2(300 * t.progress, 10)), GREEN)
	_draw_task_map(Rect2(size.x - 310, size.y - 330, 280, 280), t)


## Tähtäin, kiikarin aukko, patruunat ja heitettävät.
func _draw_kit(t: GroundTask) -> void:
	var k: Arsenal = t.kit
	var c := size * 0.5
	if t.hurt > 0.0:
		for i in 10: draw_rect(Rect2(i * 9.0, i * 9.0, size.x - i * 18.0, size.y - i * 18.0), Color(0.75, 0.04, 0.02, 0.32 * t.hurt * (1.0 - i / 10.0)), false, 9.0)
	if k.scoped(): _draw_scope(c, k.glasses)
	elif game.first_person and k.armed() and k.aim > 0.9: draw_circle(c, 2.6, RED)
	elif k.armed() and k.aim > 0.4:
		var gap := 5.0 + k.spread() * 700.0
		var ray: Array = game.aim_ray()
		var on: bool = not t.base.hit_guard(ray[0], ray[1], t.base.ray(ray[0], ray[1], k.item.range)).is_empty()
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + d * gap, c + d * (gap + 13.0), Color(0, 0, 0, 0.6), 5.0)
			draw_line(c + d * gap, c + d * (gap + 13.0), RED if on else SAND, 2.5)
	if k.hit_time > 0.0:
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: draw_line(c + d * 9.0, c + d * 19.0, Color.WHITE, 3.0)
	var rows := []
	if k.armed(): rows.append([k.item.name, "Lataa" if k.reloading > 0.0 else "%d / %d" % [k.mag, k.spare]])
	if "harhautin" in k.gear: rows.append(["G  Harhautin", str(k.lures)])
	if "savu" in k.gear: rows.append(["H  Savu", str(k.smokes)])
	if rows.is_empty(): return
	var h := 14.0 + rows.size() * 34.0
	var p := Vector2(24, size.y - 30.0 - h)
	draw_rect(Rect2(p, Vector2(270, h)), PANEL)
	for i in rows.size():
		_text(p + Vector2(16, 33 + i * 34), rows[i][0], 22, SAND)
		_text(p + Vector2(254, 33 + i * 34), rows[i][1], 25, ORANGE if rows[i][1] != "0" else DIM, bold, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_scope(c: Vector2, glasses: bool) -> void:
	var r := size.y * 0.46
	var holes := [c + Vector2(-r * 0.55, 0), c + Vector2(r * 0.55, 0)] if glasses else [c]
	# Musta reunus piirretään pystykaistoina aukkojen ympärille
	var step := 4.0
	var x := 0.0
	while x < size.x:
		var open := 0.0
		for h in holes: open = maxf(open, sqrt(maxf(0.0, r * r - pow(x + step * 0.5 - h.x, 2))))
		draw_rect(Rect2(x, 0, step, c.y - open), Color.BLACK)
		draw_rect(Rect2(x, c.y + open, step, size.y - c.y - open), Color.BLACK)
		x += step
	if glasses: return
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * 7.0, c + d * r, Color(0, 0, 0, 0.9), 1.6)
		draw_line(c + d * r * 0.45, c + d * r, Color(0, 0, 0, 0.95), 5.0)
	draw_circle(c, 2.0, RED)


func _draw_task_map(r: Rect2, t: GroundTask) -> void:
	var me: Vector3 = game.jumper.pos
	var span := clampf(Vector2(me.x - t.goal().x, me.z - t.goal().z).length() * 1.9, 90.0, 900.0)
	var mid := (me + t.goal()) * 0.5
	var px := func(p: Vector3) -> Vector2: return r.position + (Vector2(p.x - mid.x, p.z - mid.z) / span + Vector2(0.5, 0.5)) * r.size
	draw_rect(r.grow(6), Color(0.055, 0.065, 0.045, 0.9))
	draw_rect(r, Color(0.13, 0.16, 0.11))
	for b in t.base.blocks:
		var q: Rect2 = b[0]
		var a: Vector2 = px.call(Vector3(q.position.x, 0, q.position.y))
		var e: Vector2 = px.call(Vector3(q.end.x, 0, q.end.y))
		var box := Rect2(a, (e - a).max(Vector2(2, 2))).intersection(r)
		if box.has_area(): draw_rect(box, Color(0.46, 0.47, 0.38) if b[1] > 0.1 else Color(0.32, 0.33, 0.27))
	for g in t.base.guards:
		if g.state == "maassa" or g.away or not g.spotted: continue
		var c: Vector2 = px.call(g.pos)
		if not r.grow(-6).has_point(c): continue
		var f := Vector2.from_angle(deg_to_rad(g.yaw) - PI * 0.5)
		var far: float = minf(t.base.sight_of(g) * (GroundTask.LOW_VIEW if t.crouched else 1.0) / span * r.size.x, 60.0)
		draw_colored_polygon(PackedVector2Array([c, c + f.rotated(-0.7) * far, c + f * far * 1.1, c + f.rotated(0.7) * far]), Color(1.0, 0.45, 0.25, 0.22))
		draw_circle(c, 5.0, RED if g.state == "jahti" else ORANGE)
	var goal: Vector2 = px.call(t.goal())
	draw_line(goal + Vector2(-8, -8), goal + Vector2(8, 8), GREEN, 4.0, true)
	draw_line(goal + Vector2(8, -8), goal + Vector2(-8, 8), GREEN, 4.0, true)
	var c2: Vector2 = px.call(me)
	var f2 := Vector2.from_angle(deg_to_rad(game.view_heading()) - PI * 0.5)
	draw_colored_polygon(PackedVector2Array([c2 + f2 * 13, c2 - f2 * 8 + f2.orthogonal() * 8, c2 - f2 * 8 - f2.orthogonal() * 8]), Color.WHITE)


func _draw_map(r: Rect2) -> void:
	var j: JumpPhysics.Jumper = game.jumper
	var me := Vector2(j.pos.x, j.pos.z)
	var mid := me * 0.5
	var span := maxf(me.length() * 1.5, 700.0 + maxf(game.agl, 0.0) * 1.1)      # ylhäältä näkyy laajempi alue
	draw_rect(r.grow(6), Color(0.055, 0.065, 0.045, 0.9))
	draw_rect(r, Color(0.2, 0.24, 0.17))
	var view := Rect2(mid - Vector2.ONE * span * 0.5, Vector2.ONE * span)
	for m in _maps:
		var world: Rect2 = m[1]
		var part := view.intersection(world)
		if part.size.x <= 0.0 or (m == _maps[1] and span > 9000.0): continue
		var dst := Rect2(r.position + (part.position - view.position) / span * r.size, part.size / span * r.size)
		var src := Rect2((part.position - world.position) / world.size * MAP_RES, part.size / world.size * MAP_RES)
		draw_texture_rect_region(m[0], dst, src)
	var px := func(p: Vector2) -> Vector2: return r.position + (p - view.position) / span * r.size
	var scale_px := r.size.x / span
	for k in game.radars:
		var c: Vector2 = px.call(Vector2(k.pos.x, k.pos.z))
		_clipped_circle(r, c, k.r * scale_px, Color(0.95, 0.2, 0.12, 0.28), RED)
	# Liitoalue: tänne varjo kantaa nykyisestä korkeudesta
	var reach: Vector3 = game.reach
	if reach.y > 1.0:
		_clipped_circle(r, px.call(Vector2(reach.x, reach.z)), reach.y * scale_px, Color(0.5, 0.95, 0.5, 0.10), GREEN)
	var dz: Vector2 = px.call(Vector2.ZERO)
	draw_line(dz + Vector2(-9, -9), dz + Vector2(9, 9), ORANGE, 4.0, true)
	draw_line(dz + Vector2(9, -9), dz + Vector2(-9, 9), ORANGE, 4.0, true)
	var c2: Vector2 = px.call(me)
	var f := Vector2.from_angle(deg_to_rad(j.heading) - PI * 0.5)
	draw_colored_polygon(PackedVector2Array([c2 + f * 15, c2 - f * 9 + f.orthogonal() * 9, c2 - f * 9 - f.orthogonal() * 9]), Color.WHITE)
	if game.agl < 120.0: return
	var in_reach: bool = Vector2(reach.x, reach.z).length() < reach.y
	_text(r.position + Vector2(r.size.x * 0.5, r.size.y + 31), "Maali on liitoalueella" if in_reach else "Maali ei ole liitoalueella", 20,
			GREEN if in_reach else RED, bold, HORIZONTAL_ALIGNMENT_CENTER)


## Ympyrä, joka leikataan kartan reunoihin.
func _clipped_circle(r: Rect2, c: Vector2, rad: float, fill: Color, edge: Color) -> void:
	if rad < 4.0: return
	var circle := PackedVector2Array()
	for i in 64: circle.append(c + Vector2.from_angle(TAU * i / 64.0) * rad)
	var box := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	for poly in Geometry2D.intersect_polygons(circle, box):
		if poly.size() > 2:
			draw_colored_polygon(poly, fill)
	circle.append(circle[0])
	for line in Geometry2D.intersect_polyline_with_polygon(circle, box):
		if line.size() > 1: draw_polyline(line, edge, 2.0, true)


func _bar(p: Vector2, label: String, v: float, col: Color, note := "") -> void:
	draw_rect(Rect2(p, Vector2(240, 54)), PANEL)
	_text(p + Vector2(12, 24), label, 20, SAND)
	_text(p + Vector2(228, 24), note, 20, col, bold, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(p + Vector2(12, 34), Vector2(216, 9)), Color(1, 1, 1, 0.14))
	draw_rect(Rect2(p + Vector2(12, 34), Vector2(216 * clampf(v, 0, 1), 9)), col)


func _draw_status() -> void:
	var y := 24.0
	if game.needs_oxygen():
		var on: bool = game.mask_on
		_bar(Vector2(24, y), "Happi", game.oxygen, (SAND if game.oxygen > 0.2 else RED) if on else RED, "Naamari päällä" if on else "Naamari pois")
		y += 64
	if game.mission.radar_floor > 0.0 or not game.radars.is_empty():
		var d: float = game.detected
		_bar(Vector2(24, y), "Havaitseminen", d, RED if d > 0.5 or game.seen else ORANGE, "Havaittu" if d >= 1.0 else ("Tutka näkee" if game.seen else "Piilossa"))
		y += 64
	if game.state == game.State.AIR and game.jumper.fault == "kierre":
		_bar(Vector2(24, y), "Punosten kierre", clampf(absf(game.jumper.twist) / JumpPhysics.TWIST, 0.0, 1.0), RED, "%.1f kierrosta" % (absf(game.jumper.twist) / TAU))
	if game.warp > 1:
		_text(Vector2(size.x - 32, 54), "Aika %d×" % game.warp, 28, ORANGE, bold, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_message() -> void:
	var x := size.x * 0.5
	if game.message_time > 0.0:
		var a := clampf(game.message_time * 2.0, 0.0, 1.0)
		_text(Vector2(x, size.y * 0.24), game.message, 40, Color(game.message_color, a), stencil, HORIZONTAL_ALIGNMENT_CENTER)
	if game.trick_time > 0.0:
		var label: String = game.trick + (" × %d" % game.trick_count if game.trick_count > 1 else "")
		_text(Vector2(x, size.y * 0.33), label, 32, Color(SAND, clampf(game.trick_time * 1.5, 0.0, 1.0)), bold, HORIZONTAL_ALIGNMENT_CENTER)
	if game.sound.subtitle != "":
		var long := font.get_string_size(game.sound.subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 32
		draw_rect(Rect2(x - long * 0.5, size.y - 128, long, 36), Color(PANEL, 0.55))
		_text(Vector2(x, size.y - 102), game.sound.subtitle, 24, Color(0.72, 0.90, 0.66), null, HORIZONTAL_ALIGNMENT_CENTER)
	var hint: String = game.hint()
	if hint != "":
		var w := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 44
		draw_rect(Rect2(x - w * 0.5, size.y - 82, w, 44), Color(0.50, 0.08, 0.05, 0.92) if game.in_trouble() else PANEL)
		_text(Vector2(x, size.y - 52), hint, 24, SAND, null, HORIZONTAL_ALIGNMENT_CENTER)
