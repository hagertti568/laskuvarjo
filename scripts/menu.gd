extends Control
## Päävalikko, tauko ja hypyn arvio.

signal mission_chosen(index: int)
signal mission_hovered(index: int)
signal resume
signal restart
signal to_menu

const SAND := Color(0.93, 0.90, 0.80)
const ORANGE := Color(1.0, 0.49, 0.12)

const KEYS := [
	["WASD / nuolet", "Kävely, asennon ja varjon ohjaus"],
	["Välilyönti", "Hyppy rampilta, varjon avaus, loppuveto"],
	["Hiiri", "Kameran kääntö"],
	["O", "Happinaamari"],
	["N", "Pimeänäkölaite"],
	["T", "Ajan nopeutus"],
	["Esc", "Tauko"],
]

var _font := preload("res://fonts/teksti.woff2")
var _bold := preload("res://fonts/teksti_lihava.woff2")
var _stencil := preload("res://fonts/otsikko.woff2")
var _page: Control


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = _font
	th.default_font_size = 22
	th.set_color("font_color", "Label", SAND)
	theme = th


func clear() -> void:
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


func show_main(best: Dictionary) -> void:
	var box := _new_page(0.80, 640.0)
	box.position = Vector2(56, 40)
	box.custom_minimum_size.x = 528
	_label(box, "LASKUVARJO", 82, SAND, _stencil).add_theme_constant_override("line_spacing", -10)
	_label(box, "HALO- ja HAHO-hyppyjä kuljetuskoneen perärampilta", 25, ORANGE, _bold)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	for i in Missions.LIST.size():
		var m := Missions.LIST[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(528, 134)
		b.add_theme_stylebox_override("normal", _style(Color(0.15, 0.17, 0.115, 0.95)))
		b.add_theme_stylebox_override("hover", _style(Color(0.21, 0.235, 0.155, 0.98), ORANGE))
		b.add_theme_stylebox_override("pressed", _style(Color(0.11, 0.12, 0.08, 1), ORANGE))
		b.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, ORANGE))
		b.pressed.connect(func() -> void: mission_chosen.emit(i))
		b.mouse_entered.connect(func() -> void: b.grab_focus())
		b.focus_entered.connect(func() -> void: mission_hovered.emit(i))
		box.add_child(b)
		var v := VBoxContainer.new()
		v.mouse_filter = MOUSE_FILTER_IGNORE
		v.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 14)
		v.add_theme_constant_override("separation", 3)
		b.add_child(v)
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		v.add_child(row)
		var title := _label(row, "%s: %s" % [m.type, m.name], 29, SAND, _bold)
		title.size_flags_horizontal = SIZE_EXPAND_FILL
		var record: int = best.get(m.id, 0)
		_label(row, "Paras %d" % record if record > 0 else "Ei vielä hypätty", 20, ORANGE if record > 0 else Color(SAND, 0.6))
		var brief := _label(v, m.brief, 21, Color(SAND, 0.82))
		brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if i == 0: b.grab_focus.call_deferred()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 0)
	box.add_child(grid)
	for k in KEYS:
		_label(grid, k[0], 19, ORANGE, _bold)
		_label(grid, k[1], 19, Color(SAND, 0.85))
	var quit := _button(_page, "Lopeta", func() -> void: get_tree().quit())
	quit.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, 28)


func _center(box: VBoxContainer, width: float) -> void:
	box.custom_minimum_size.x = width
	box.set_anchors_and_offsets_preset(PRESET_CENTER)
	box.grow_horizontal = GROW_DIRECTION_BOTH
	box.grow_vertical = GROW_DIRECTION_BOTH


func show_pause() -> void:
	var box := _new_page(0.72)
	_label(box, "TAUKO", 64, SAND, _stencil).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(box, "Jatka hyppyä", func() -> void: resume.emit(), true).grab_focus()
	_button(box, "Aloita tehtävä alusta", func() -> void: restart.emit())
	_button(box, "Päävalikko", func() -> void: to_menu.emit())
	_center(box, 380)


func show_debrief(title: String, detail: String, r: Dictionary, s: Dictionary, record: bool) -> void:
	var box := _new_page(0.66)
	_label(box, title, 60, SAND, _stencil).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var d := _label(box, detail, 24, Color(SAND, 0.85))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not r.is_empty():
		for k in [["Tarkkuus", "%d m maalista" % r.dist, s.accuracy, 500], ["Laskeutuminen", "vajoama %.1f m/s" % r.sink, s.landing, 200],
				["Näkymättömyys", "havaittu" if r.detected >= 1.0 else ("tutka näki hetken" if r.detected > 0.0 else "ei havaintoja"), s.stealth, 200],
				["Varjon avaus", "varavarjo" if r.reserve else "%d m maasta" % (roundi(r.open_agl / 10.0) * 10), s.opening, 100]]:
			var row := HBoxContainer.new()
			box.add_child(row)
			var a := _label(row, k[0], 26, SAND, _bold)
			a.custom_minimum_size.x = 200
			var b := _label(row, k[1], 23, Color(SAND, 0.75))
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			_label(row, "%d / %d" % [k[2], k[3]], 26, ORANGE if k[2] >= k[3] * 0.5 else Color(0.95, 0.4, 0.3), _bold)
			var bar := ProgressBar.new()
			bar.max_value = k[3]
			bar.value = k[2]
			bar.show_percentage = false
			bar.custom_minimum_size.y = 7
			bar.add_theme_stylebox_override("background", _style(Color(1, 1, 1, 0.13), Color.TRANSPARENT, 0))
			bar.add_theme_stylebox_override("fill", _style(ORANGE, Color.TRANSPARENT, 0))
			box.add_child(bar)
		var total := _label(box, "%d pistettä%s" % [s.total, ", uusi ennätys" if record else ""], 42, ORANGE, _bold)
		total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 14)
	box.add_child(row2)
	var again := _button(row2, "Hyppää uudestaan", func() -> void: restart.emit(), true)
	again.size_flags_horizontal = SIZE_EXPAND_FILL
	again.grab_focus()
	_button(row2, "Päävalikko", func() -> void: to_menu.emit()).size_flags_horizontal = SIZE_EXPAND_FILL
	_center(box, 660)
