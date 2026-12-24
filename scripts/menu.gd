extends Control
## Päävalikko, tauko ja hypyn arvio.

signal mission_chosen(index: int)
signal mission_hovered(index: int)
signal resume
signal restart
signal to_menu
signal settings_opened
signal settings_closed
signal volume_changed(id: String, value: float)
signal quality_changed(level: int)
signal ground_retry
signal hazards_changed(on: bool)
signal volume_released(id: String)
signal free_opened
signal gear_opened
signal campaign_opened
signal chapter_opened(index: int)
signal chapter_started(index: int)
signal gear_changed
signal missions_opened
signal quit_pressed
signal free_changed(key: String, id: String)
signal weather_changed(id: String)

const SAND := Color(0.93, 0.90, 0.80)
const ORANGE := Color(1.0, 0.49, 0.12)

const CREDITS := "3D-mallit, muokattu peliä varten:
C-130 Transport, hjmediastudios (CC BY)
military_character_kit, Britdawgmasterfunk (CC0)
Human box model, Galleon (CC0)"

const LANDINGS := {seis = "pystyssä, ", juoksu = "juosten, ", kierahdys = "kierähdys, ", kaatuu = "kaatuen, "}
const KEYS := [
	["WASD / nuolet", "Kävely, asennon ja varjon ohjaus"],
	["Välilyönti", "Hyppy rampilta, varjon avaus, loppuveto"],
	["Shift", "Juoksu"],
	["F + WASD", "Voltit ja rollaus, maassa kierähdys"],
	["C", "Viallisen varjon katkaisu, maassa kyykky"],
	["E", "Maatehtävän teot: pidä pohjassa"],
	["Hiiren napit, R", "Tähtäys, laukaus ja lataus"],
	["G, H, Z, Q", "Harhautin, savu, kiikari, ryhmän komento"],
	["1, 2, 3, 4", "Vatsa, selkä, pää alas, istuma"],
	["Hiiri, V", "Kameran kääntö, ensimmäinen persoona"],
	["O, N", "Happinaamari, pimeänäkölaite"],
	["T, Esc", "Ajan nopeutus, tauko"],
]

var _font := preload("res://fonts/teksti.woff2")
var _bold := preload("res://fonts/teksti_lihava.woff2")
var _stencil := preload("res://fonts/otsikko.woff2")
var _page: Control
var _back := Callable()     # mitä Esc tekee avoimella sivulla


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = _font
	th.default_font_size = 22
	th.set_color("font_color", "Label", SAND)
	theme = th


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause") and _page and _back.is_valid():
		get_viewport().set_input_as_handled()
		_back.call()


func clear() -> void:
	_back = Callable()
	if _page:
		_page.queue_free()
		_page = null


func _new_page(shade: float, wide := 0.0) -> VBoxContainer:
	clear()
	_page = Control.new()
	_page.set_anchors_preset(PRESET_FULL_RECT)
	_page.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_page)
	var bg := ColorRect.new()
	bg.color = Color(0.045, 0.055, 0.04, shade)
	bg.set_anchors_preset(PRESET_FULL_RECT)
	if wide > 0.0:
		bg.set_anchors_preset(PRESET_LEFT_WIDE)
		bg.offset_right = wide
	_page.add_child(bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_page.add_child(box)
	return box


func _label(parent: Control, text: String, size := 22, col := SAND, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if f: l.add_theme_font_override("font", f)
	parent.add_child(l)
	return l


func _style(bg: Color, border := Color.TRANSPARENT, pad := 16.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2 if border.a > 0.0 else 0)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(pad)
	return s


func _button(parent: Control, text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", _bold)
	b.add_theme_font_size_override("font_size", 25)
	var base := ORANGE if primary else Color(0.17, 0.19, 0.13, 0.95)
	b.add_theme_stylebox_override("normal", _style(base, Color.TRANSPARENT, 13))
	b.add_theme_stylebox_override("hover", _style(base.lightened(0.14), Color.TRANSPARENT, 13))
	b.add_theme_stylebox_override("pressed", _style(base.darkened(0.15), Color.TRANSPARENT, 13))
	b.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, SAND, 13))
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color(0.08, 0.05, 0.02) if primary else SAND)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


## Päävalikko. Jokainen kohta avaa oman sivunsa.
func show_main() -> void:
	var box := _new_page(0.80, 640.0)
	box.position = Vector2(56, 20)
	box.custom_minimum_size.x = 528
	box.add_theme_constant_override("separation", 7)
	_label(box, "LASKUVARJO", 78, SAND, _stencil)
	_label(box, "HALO- ja HAHO-hyppyjä perärampilta", 25, ORANGE, _bold)
	_gap(box, 6)
	for k in [["Kampanja", campaign_opened, "campaign"], ["Yksittäiset tehtävät", missions_opened, "missions"], ["Vapaa hyppy", free_opened, "free"], ["Varusteet", gear_opened, "gear"], ["Asetukset", settings_opened, "settings"], ["Lopeta", quit_pressed, "quit"]]:
		var out: Signal = k[1]
		var b := _button(box, k[0], func() -> void: out.emit(), k[2] == "campaign")
		b.name = k[2]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if k[2] == "campaign": b.grab_focus.call_deferred()
	_gap(box, 6)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 0)
	box.add_child(grid)
	for k in KEYS:
		_label(grid, k[0], 18, ORANGE, _bold)
		_label(grid, k[1], 18, Color(SAND, 0.85))


func _gap(box: Control, height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	box.add_child(gap)


## Kampanjan luvut. Läpäistyn luvun voi pelata uudestaan paremmilla pisteillä.
func show_campaign(c: Campaign) -> void:
	var box := _new_page(0.84, 700.0)
	box.position = Vector2(56, 36)
	box.custom_minimum_size.x = 588
	box.add_theme_constant_override("separation", 7)
	_label(box, "KAMPANJA", 66, SAND, _stencil)
	_label(box, Campaign.NAME, 27, ORANGE, _bold)
	var r := c.rank()
	var line := "%s, %d pistettä" % [Campaign.RANKS[r][0], c.total()]
	if r + 1 < Campaign.RANKS.size(): line += ". Seuraava arvo %s: %d" % [Campaign.RANKS[r + 1][0].to_lower(), Campaign.RANKS[r + 1][1]]
	_label(box, line, 21, Color(SAND, 0.85))
	_gap(box, 4)
	for i in Campaign.CHAPTERS.size():
		var open := i <= c.points.size()
		var b := _button(box, "%d.  %s" % [i + 1, Campaign.CHAPTERS[i].name if open else "Lukittu"], func() -> void: chapter_opened.emit(i), i == c.points.size())
		b.name = "chapter%d" % i
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not open
		b.add_theme_color_override("font_disabled_color", Color(SAND, 0.35))
		b.add_theme_stylebox_override("disabled", _style(Color(0.10, 0.11, 0.08, 0.8), Color.TRANSPARENT, 13))
		if i < c.points.size():
			var p := _label(b, "%d pistettä" % c.points[i], 20, ORANGE)
			p.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT, PRESET_MODE_MINSIZE, 14)
			p.grow_horizontal = GROW_DIRECTION_BEGIN
		if i == c.next(): b.grab_focus.call_deferred()
	_gap(box, 4)
	_button(box, "Takaisin", func() -> void: to_menu.emit())
	_back = func() -> void: to_menu.emit()


## Tehtävänanto ennen lentoa.
func show_briefing(i: int, m: Dictionary) -> void:
	var c: Dictionary = Campaign.CHAPTERS[i]
	var box := _new_page(0.86, 760.0)
	box.position = Vector2(56, 60)
	box.custom_minimum_size.x = 650
	_label(box, "Luku %d" % (i + 1), 27, ORANGE, _bold)
	_label(box, c.name.to_upper(), 62, SAND, _stencil)
	var t := _label(box, c.text, 25, SAND)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 650
	_gap(box, 6)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	box.add_child(grid)
	var rows := [["Hyppy", "%s, %s metriä" % [m.type, _thousands(m.alt)]], ["Tuuli", "maassa %d m/s, ylhäällä %d m/s" % [roundi(m.wind.low), roundi(m.wind.high)]],
			["Varjon avaus", "noin %s metrissä" % _thousands(m.open_call)], ["Pisteraja", "%d%s" % [c.need, ", ja maatehtävä loppuun" if c.get("task", false) else ""]]]
	for r in rows:
		_label(grid, r[0], 22, ORANGE, _bold)
		_label(grid, r[1], 22, Color(SAND, 0.88))
	_gap(box, 8)
	var go := _button(box, "Lähde", func() -> void: chapter_started.emit(i), true)
	go.name = "go"
	go.grab_focus()
	_button(box, "Varusteet", func() -> void: gear_opened.emit())
	_button(box, "Takaisin", func() -> void: campaign_opened.emit())
	_back = func() -> void: campaign_opened.emit()


func _thousands(v: float) -> String:
	return "%d %03d" % [int(v) / 1000, int(v) % 1000] if v >= 1000.0 else str(int(v))


func show_missions(best: Dictionary, weather := "") -> void:
	var box := _new_page(0.80, 640.0)
	box.position = Vector2(56, 26)
	box.add_theme_constant_override("separation", 5)
	box.custom_minimum_size.x = 528
	_label(box, "TEHTÄVÄT", 66, SAND, _stencil)
	_label(box, "Valitse hyppy", 25, ORANGE, _bold)
	var brief := Label.new()
	for i in Missions.LIST.size():
		var m := Missions.LIST[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(528, 40)
		b.add_theme_stylebox_override("normal", _style(Color(0.15, 0.17, 0.115, 0.95)))
		b.add_theme_stylebox_override("hover", _style(Color(0.21, 0.235, 0.155, 0.98), ORANGE))
		b.add_theme_stylebox_override("pressed", _style(Color(0.11, 0.12, 0.08, 1), ORANGE))
		b.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, ORANGE))
		b.pressed.connect(func() -> void: mission_chosen.emit(i))
		b.mouse_entered.connect(func() -> void: b.grab_focus())
		b.focus_entered.connect(func() -> void:
			brief.text = m.brief
			mission_hovered.emit(i))
		box.add_child(b)
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 0)
		row.offset_left = 14
		row.offset_right = -14
		b.add_child(row)
		_label(row, "%s: %s" % [m.type, m.name], 26, SAND, _bold).size_flags_horizontal = SIZE_EXPAND_FILL
		var points: int = best.get(m.id, 0)
		_label(row, "Paras %d" % points if points > 0 else "Ei vielä hypätty", 19, ORANGE if points > 0 else Color(SAND, 0.6))
		if i == 0: b.grab_focus.call_deferred()
	brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brief.custom_minimum_size = Vector2(528, 46)
	brief.add_theme_font_size_override("font_size", 20)
	brief.add_theme_color_override("font_color", SAND)
	brief.text = Missions.LIST[0].brief
	box.add_child(brief)
	_button(box, "Takaisin", func() -> void: to_menu.emit())
	_back = func() -> void: to_menu.emit()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_page.add_child(row)
	# Tehtäviin voi vaihtaa sään napista, joka kiertää vaihtoehdot läpi
	var ids := [""]
	for w in Weather.LIST: ids.append(w.id)
	var sky := _button(row, "", func() -> void: pass)
	sky.name = "weather"
	var show_sky := func(id: String) -> void: sky.text = "Tehtävien sää: %s" % (Weather.find(Weather.LIST, id).get("name", "oma"))
	show_sky.call(weather)
	var now := [weather]
	sky.pressed.connect(func() -> void:
		now[0] = ids[(ids.find(now[0]) + 1) % ids.size()]
		show_sky.call(now[0])
		weather_changed.emit(now[0]))
	row.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, 28)
	row.grow_horizontal = GROW_DIRECTION_BEGIN
	row.grow_vertical = GROW_DIRECTION_BEGIN


## Valittu nappi on oranssi.
func _mark(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", _style(ORANGE if on else Color(0.17, 0.19, 0.13, 0.95), Color.TRANSPARENT, 13))
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color(0.08, 0.05, 0.02) if on and c != "font_hover_color" else SAND)


## Rivi rinnakkaisia nappeja, joista yksi on valittuna. picked saa valitun numeron.
func _choices(parent: Control, names: Array, selected: int, picked: Callable) -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14 if names.size() < 4 else 6)
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(row)
	var buttons: Array[Button] = []
	var mark := func(level: int) -> void:
		for i in buttons.size(): _mark(buttons[i], i == level)
	for i in names.size():
		var b := _button(row, names[i], func() -> void:
			mark.call(i)
			if picked.is_valid(): picked.call(i))
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		buttons.append(b)
	mark.call(selected)
	return buttons


## Ulkonäkö, ase ja varusteet. Muokkaa valintoja suoraan sanakirjaan o; hahmo näkyy valikon vieressä.
## rank = sotilasarvo, joka rajaa aseita kampanjassa. chapter = luku, jonka tehtävänantoon palataan.
func show_gear(o: Dictionary, rank := 99, chapter := -1) -> void:
	var leave := func() -> void:
		if chapter >= 0: chapter_opened.emit(chapter)
		else: to_menu.emit()
	if rank < 99: o.merge(Loadout.limited(o, rank), true)
	var box := _new_page(0.86, 850.0)
	box.position = Vector2(56, 36)
	box.custom_minimum_size.x = 750
	box.add_theme_constant_override("separation", 9)
	_label(box, "VARUSTEET", 66, SAND, _stencil)
	for r in [["Maastopuku", "camo", Loadout.CAMO], ["Kypärä", "helmet", Loadout.HELMET], ["Varjo", "canopy", Loadout.CANOPY]]:
		_label(box, r[0], 24, SAND, _bold)
		var key: String = r[1]
		var list: Array = r[2]
		var buttons := _choices(box, list.map(func(e: Dictionary) -> String: return e.name), _index(list, o[key]), func(i: int) -> void:
			o[key] = list[i].id
			gear_changed.emit())
		for i in buttons.size():
			buttons[i].name = "%s%d" % [key, i]
			buttons[i].icon = _swatch(key, list[i])
			buttons[i].add_theme_font_size_override("font_size", 21)
	_label(box, "Ase" if rank >= Campaign.RANKS.size() - 2 else "Ase (himmeät saat nimetyllä sotilasarvolla)", 24, SAND, _bold)
	var weapons := _choices(box, Loadout.WEAPON.map(func(e: Dictionary) -> String: return e.name), _index(Loadout.WEAPON, o.weapon), Callable())
	var note := _note(box, Loadout.find(Loadout.WEAPON, o.weapon).note)
	for i in weapons.size():
		weapons[i].name = "weapon%d" % i
		weapons[i].add_theme_font_size_override("font_size", 19)
		weapons[i].pressed.connect(func() -> void:
			o.weapon = Loadout.WEAPON[i].id
			note.text = Loadout.WEAPON[i].note
			gear_changed.emit())
		_lock(weapons[i], Loadout.WEAPON[i], rank)
	_label(box, "Varusteet, enintään %d" % Loadout.MAX_GEAR, 24, SAND, _bold)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var note2 := _note(box, Loadout.GEAR.filter(func(g: Dictionary) -> bool: return g.id in o.gear).map(func(g: Dictionary) -> String: return g.note).front() if not o.gear.is_empty() else "")
	var items: Array[Button] = []
	var mark := func() -> void:
		for i in items.size(): _mark(items[i], Loadout.GEAR[i].id in o.gear)
	for i in Loadout.GEAR.size():
		var g: Dictionary = Loadout.GEAR[i]
		var b := _button(row, g.name, func() -> void:
			# Kolmas valinta korvaa vanhimman
			if g.id in o.gear: o.gear.erase(g.id)
			else: o.gear = (o.gear + [g.id]).slice(-Loadout.MAX_GEAR)
			note2.text = g.note
			mark.call()
			gear_changed.emit())
		b.name = "item%d" % i
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 21)
		items.append(b)
		_lock(b, g, rank)
	mark.call()
	_button(box, "Valmis", leave, true).grab_focus()
	_back = leave


## Lukittu esine kertoo, millä sotilasarvolla sen saa.
func _lock(b: Button, e: Dictionary, rank: int) -> void:
	if Loadout.allowed(e, rank): return
	b.disabled = true
	b.text = Campaign.RANKS[e.rank][0]
	b.tooltip_text = "%s avautuu tällä sotilasarvolla" % e.name
	b.add_theme_color_override("font_disabled_color", Color(SAND, 0.35))
	b.add_theme_stylebox_override("disabled", _style(Color(0.10, 0.11, 0.08, 0.8), Color.TRANSPARENT, 13))


func _index(list: Array, id: String) -> int:
	return list.find(Loadout.find(list, id))


func _note(box: Control, text: String) -> Label:
	var l := _label(box, text, 20, Color(SAND, 0.8))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(750, 26)
	return l


## Väripala napin reunaan: maastokuviosta leikattu pala tai tasainen väri.
func _swatch(key: String, e: Dictionary) -> Texture2D:
	var img: Image
	if key == "camo":
		img = Loadout.camo_texture(e.id).get_image()
		if img.is_compressed(): img.decompress()
		img.clear_mipmaps()
		img = img.get_region(Rect2i(0, 0, 200, 200))
		img.resize(28, 28, Image.INTERPOLATE_BILINEAR)
	else:
		img = Image.create_empty(28, 28, false, Image.FORMAT_RGB8)
		# Materiaalien värit ovat lineaarisia, kuvan sRGB-värejä
		img.fill((e.color if key == "helmet" else e.cloth).lightened(0.12))
	return ImageTexture.create_from_image(img)


## Vapaan hypyn valinnat. Tausta näyttää valitun paikan ja sään heti.
func show_free(options: Dictionary) -> void:
	var box := _new_page(0.80, 830.0)
	box.position = Vector2(56, 48)
	box.custom_minimum_size.x = 718
	_label(box, "VAPAA HYPPY", 66, SAND, _stencil)
	_label(box, "Ei tehtävää eikä pisteitä. Trikkaile rauhassa.", 25, ORANGE, _bold)
	for r in FreeJump.ROWS:
		var names := []
		var at := 0
		for k in r[2].size():
			names.append(r[2][k].name)
			if r[2][k].id == options[r[0]]: at = k
		var line := HBoxContainer.new()
		box.add_child(line)
		_label(line, r[1], 26, SAND, _bold).custom_minimum_size.x = 118
		var list: Array = r[2]
		var key: String = r[0]
		var buttons := _choices(line, names, at, func(i: int) -> void: free_changed.emit(key, list[i].id))
		for i in buttons.size(): buttons[i].name = "%s%d" % [key, i]
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	box.add_child(gap)
	_button(box, "Hyppää", func() -> void: mission_chosen.emit(FreeJump.INDEX), true).grab_focus()
	_button(box, "Takaisin", func() -> void:
		mission_hovered.emit(0)
		to_menu.emit())
	_back = func() -> void:
		mission_hovered.emit(0)
		to_menu.emit()


func _center(box: VBoxContainer, width: float) -> void:
	box.custom_minimum_size.x = width
	box.set_anchors_and_offsets_preset(PRESET_CENTER)
	box.grow_horizontal = GROW_DIRECTION_BOTH
	box.grow_vertical = GROW_DIRECTION_BOTH


func show_pause() -> void:
	var box := _new_page(0.72)
	_label(box, "TAUKO", 64, SAND, _stencil).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(box, "Jatka", func() -> void: resume.emit(), true).grab_focus()
	_button(box, "Asetukset", func() -> void: settings_opened.emit())
	_button(box, "Aloita tehtävä alusta", func() -> void: restart.emit())
	_button(box, "Päävalikko", func() -> void: to_menu.emit())
	_center(box, 380)
	_back = func() -> void: resume.emit()


## Äänenvoimakkuudet. volumes: {all, ambient, effects, radio, music} välillä 0..1.
func show_settings(volumes: Dictionary, quality := 1, hazards := true) -> void:
	var box := _new_page(0.80)
	_label(box, "ASETUKSET", 64, SAND, _stencil).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for k in [["all", "Kaikki äänet"], ["ambient", "Kone ja tuuli"], ["effects", "Merkkiäänet ja tehosteet"], ["radio", "Radio"], ["music", "Musiikki"]]:
		var id: String = k[0]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		box.add_child(line)
		_label(line, k[1], 26, SAND, _bold).custom_minimum_size.x = 300
		var slider := HSlider.new()
		slider.name = id
		slider.max_value = 100
		slider.step = 5
		slider.value = volumes[id] * 100.0
		slider.custom_minimum_size.y = 46
		slider.size_flags_horizontal = SIZE_EXPAND_FILL
		var track := _style(Color(1, 1, 1, 0.16), Color.TRANSPARENT, 0)
		track.content_margin_top = 5
		track.content_margin_bottom = 5
		var fill := _style(ORANGE, Color.TRANSPARENT, 0)
		fill.content_margin_top = 5
		fill.content_margin_bottom = 5
		slider.add_theme_stylebox_override("slider", track)
		slider.add_theme_stylebox_override("grabber_area", fill)
		slider.add_theme_stylebox_override("grabber_area_highlight", fill)
		var value := Label.new()
		value.text = "%d %%" % roundi(volumes[id] * 100.0)
		value.custom_minimum_size.x = 76
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_theme_font_override("font", _bold)
		value.add_theme_font_size_override("font_size", 26)
		value.add_theme_color_override("font_color", ORANGE)
		slider.value_changed.connect(func(v: float) -> void:
			value.text = "%d %%" % roundi(v)
			volume_changed.emit(id, v / 100.0))
		slider.drag_ended.connect(func(_c: bool) -> void: volume_released.emit(id))
		var less := _button(line, "Hiljemmalle", func() -> void:
			slider.value -= 10
			volume_released.emit(id))
		line.add_child(slider)
		_button(line, "Kovemmalle", func() -> void:
			slider.value += 10
			volume_released.emit(id))
		line.add_child(value)
		if id == "all": less.grab_focus.call_deferred()
	_label(box, "Grafiikka", 26, SAND, _bold)
	var levels := _choices(box, ["Kevyt", "Normaali", "Hieno"], quality, func(i: int) -> void: quality_changed.emit(i))
	for i in levels.size(): levels[i].name = "quality%d" % i
	_label(box, "Varjon vaaratilanteet tehtävissä", 26, SAND, _bold)
	var on := _choices(box, ["Ei koskaan", "Joskus"], int(hazards), func(i: int) -> void: hazards_changed.emit(i == 1))
	for i in on.size(): on[i].name = "hazard%d" % i
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	box.add_child(gap)
	_button(box, "Takaisin", func() -> void: settings_closed.emit(), true)
	# CC BY -lisenssi edellyttää tekijän mainintaa
	var credits := _label(box, CREDITS, 17, Color(SAND, 0.65))
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center(box, 1060)
	_back = func() -> void: settings_closed.emit()


func show_debrief(title: String, detail: String, r: Dictionary, s: Dictionary, record: bool, retry := false, story := {}) -> void:
	var box := _new_page(0.66)
	_label(box, title, 60, SAND, _stencil).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var d := _label(box, detail, 24, Color(SAND, 0.85))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not r.is_empty():
		var rows := [["Tarkkuus", "%d m maalista" % r.dist, s.get("accuracy", 0), 500], ["Laskeutuminen", LANDINGS.get(r.get("style", ""), "") + "vajoama %.1f m/s" % r.sink, s.get("landing", 0), 200],
				["Näkymättömyys", "havaittu" if r.detected >= 1.0 else ("tutka näki hetken" if r.detected > 0.0 else "ei havaintoja"), s.get("stealth", 0), 200],
				["Varjon avaus", ("varavarjo, hyvin hoidettu" if r.get("handled", false) else "varavarjo") if r.reserve else "%d m maasta" % (roundi(r.open_agl / 10.0) * 10), s.get("opening", 0), 100]]
		if r.has("task"):
			var t: Dictionary = r.task
			rows.append(["Maatehtävä", ("%d min %02d s, " % [int(t.time) / 60, int(t.time) % 60] if t.done else (t.goal + ", " if t.device > 0 else "")) + ("ei hälytyksiä" if t.alarms == 0 else "hälytyksiä %d" % t.alarms) + (", kaadettu %d" % t.downed if t.downed > 0 else ""), t.total, 500])
		for k in rows:
			if s.is_empty() and k[0] == "Näkymättömyys": continue
			var row := HBoxContainer.new()
			box.add_child(row)
			var a := _label(row, k[0], 26, SAND, _bold)
			a.custom_minimum_size.x = 200
			var b := _label(row, k[1], 23, Color(SAND, 0.75))
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			if s.is_empty(): continue
			_label(row, "%d / %d" % [k[2], k[3]], 26, ORANGE if k[2] >= k[3] * 0.5 else Color(0.95, 0.4, 0.3), _bold)
			var bar := ProgressBar.new()
			bar.max_value = k[3]
			bar.value = k[2]
			bar.show_percentage = false
			bar.custom_minimum_size.y = 7
			bar.add_theme_stylebox_override("background", _style(Color(1, 1, 1, 0.13), Color.TRANSPARENT, 0))
			bar.add_theme_stylebox_override("fill", _style(ORANGE, Color.TRANSPARENT, 0))
			box.add_child(bar)
		if not s.is_empty(): _total(box, s.total, record)
	if not story.is_empty(): _story(box, story)
	if retry: _button(box, "Yritä maatehtävää uudestaan", func() -> void: ground_retry.emit(), true).grab_focus.call_deferred()
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 14)
	box.add_child(row2)
	var passed: bool = story.get("passed", false)
	if passed:
		var on := _button(row2, "Kampanjaan" if story.finished else "Jatka kampanjaa", func() -> void:
			to_menu.emit()
			if story.finished: campaign_opened.emit()
			else: chapter_opened.emit(story.chapter + 1), true)
		on.name = "onward"
		on.size_flags_horizontal = SIZE_EXPAND_FILL
		on.grab_focus()
	var again := _button(row2, "Hyppää uudestaan", func() -> void: restart.emit(), not passed)
	again.size_flags_horizontal = SIZE_EXPAND_FILL
	if not passed: again.grab_focus()
	_button(row2, "Päävalikko", func() -> void: to_menu.emit()).size_flags_horizontal = SIZE_EXPAND_FILL
	_center(box, 660)


## Kampanjan osuus arviosta: jatkuuko tarina, uusi arvo ja avautuneet varusteet.
func _story(box: Control, story: Dictionary) -> void:
	var lines := [["Luku läpäisty. " + story.why if story.passed else "Lukua ei läpäisty. " + story.why, SAND if story.passed else Color(0.95, 0.5, 0.35)]]
	if story.get("promoted", "") != "": lines.append(["Uusi sotilasarvo: %s%s" % [story.promoted.to_lower(), ". Avautui: " + ", ".join(story.unlocked) if not story.unlocked.is_empty() else ""], ORANGE])
	for k in lines:
		var l := _label(box, k[0], 23, k[1], _bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _total(box: Control, points: int, record: bool) -> void:
	_label(box, "%d pistettä%s" % [points, ", uusi ennätys" if record else ""], 42, ORANGE, _bold).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
