extends Control
## Экран игры: сцена, HUD, нижняя навигация, письма, мастерская, дом.
## Весь текст и состояния кнопок берутся из Cfg и Game.

const FONT_REG := preload("res://fonts/Inter-Regular.otf")
const FONT_SEMI := preload("res://fonts/Inter-SemiBold.otf")
const FONT_BOLD := preload("res://fonts/Inter-Bold.otf")
const FONT_HAND := preload("res://fonts/Inter-MediumItalic.otf")

const MINT := Color("#7ee8c0")
const MINT_DARK := Color("#0d2a24")
const INK := Color("#2a1f3a")
const TXT := Color("#eef4ff")
const MUTED := Color("#9fb0d8")
const PANEL := Color(0.09, 0.13, 0.28, 0.93)
const PANEL_LINE := Color("#43538f")
const GOLD := Color("#ffd266")

const NAV_H := 112.0

var game: Node
var audio: Node
var scene: SceneView
var view := SceneView.Mode.FORGE

var safe: Control
var hud_coin_lbl: Label
var hud_rhythm: PanelContainer
var hud_order: PanelContainer
var hud_order_lbl: Label
var title_lbl: Label
var nav: Control
var nav_btns := {}
var nav_line: ColorRect
var mailbox_btn: Button
var fade: TextureRect
var toast_panel: PanelContainer
var toast_lbl: Label
var toast_tween: Tween

var mail_box: VBoxContainer
var mail_scroll: ScrollContainer
var letter_back: Button
var letter_text: Label
var letter_sign: Label
var letter_reward: PanelContainer
var letter_reward_lbl: Label
var letter_btn: Button
var shop_root: Control
var shop_tabs := {}
var shop_card_title: Label
var shop_card_value: HBoxContainer
var shop_card_note: Label
var shop_btn: Button
var home_root: Control
var home_chips := {}
var home_name: Label
var home_hint: Label
var home_icon: TextureRect
var home_btn: Button
var screens := {}
var letter_box: VBoxContainer
var letter_cond: Label
var letter_prog: Label
var shop_scroll: ScrollContainer
var shop_legend: VBoxContainer
var shop_lbl_now: Label
var shop_lbl_next: Label
var home_effect: Label
var home_lvl: Label
var feed_layer: Control
var feed_panel: PanelContainer
var feed_info: Label
var feed_title: Label
var feed_btn: Button
var feed_close: Button
var dog_bubble: PanelContainer
var dog_bubble_lbl: Label
var gear_btn: Button
var settings_layer: Control
var settings_sound_btn: Button
var settings_sound_state: Label
var _settings_opened_ms := 0
var _bg := false
var _cool_msg_ms := 0
var _feed_opened_ms := 0

var _inset_top := 0.0


func _ready() -> void:
	game = load("res://scripts/game.gd").new()
	game.name = "Game"
	if OS.has_environment("KUZNYA_SAVE"):      # для автотестов: отдельный файл сохранения
		game.save_path = OS.get_environment("KUZNYA_SAVE")
	add_child(game)
	game.load_game()
	audio = load("res://scripts/audio_fx.gd").new()
	audio.name = "Audio"
	add_child(audio)

	scene = SceneView.new()
	scene.name = "Scene"
	add_child(scene)
	scene.setup(game)
	scene.contact.connect(func(info): audio.play_hit(info))

	safe = Control.new()
	safe.name = "Safe"
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe)

	_build_fade()
	_build_hud()
	_build_mail()
	_build_letter()
	_build_shop()
	_build_home()
	_build_nav()
	_build_toast()
	_build_feed()
	_build_settings()

	game.rhythm_changed.connect(func(_a): _refresh_hud())
	game.dog_event.connect(_on_dog_event)
	audio.muted = game.muted
	_style_sound()
	game.letter_unlocked.connect(func(_id): _toast("Пришло новое письмо"))
	game.order_done.connect(_on_order_done)
	get_viewport().size_changed.connect(_layout)
	_layout()
	set_view(SceneView.Mode.FORGE)


# ================================================================== раскладка
func _layout() -> void:
	var vs := get_viewport_rect().size
	var win := get_window().size
	var u := float(win.x) / vs.x
	scene.layout(vs, u)
	var cw := minf(vs.x, vs.y * 0.62)
	safe.position = Vector2((vs.x - cw) * 0.5, 0)
	safe.size = Vector2(cw, vs.y)
	_inset_top = 0.0
	if OS.has_feature("mobile"):
		var sa := DisplayServer.get_display_safe_area()
		_inset_top = maxf(0.0, float(sa.position.y) / u)
	_place_hud()
	_place_hotspots()


func _toggle_sound() -> void:
	game.muted = not game.muted
	audio.muted = game.muted             # выключение гасит и звучащие эффекты, и музыку
	if game.muted:
		scene.player_on = false
		audio.stop_melody()
	game.save_game()
	_style_sound()
	if not game.muted:
		audio.play_tick()


func _style_sound() -> void:
	if settings_sound_btn == null:
		return
	var on: bool = not game.muted
	settings_sound_state.text = "Вкл" if on else "Выкл"
	var st := _sb(MINT if on else Color("#262f5e"), Color("#b8ffe6") if on else Color("#4a5a9a"), 2, 26, Vector2(18, 8))
	for n in ["normal", "hover", "pressed", "focus", "disabled"]:
		settings_sound_btn.add_theme_stylebox_override(n, st)
	settings_sound_state.add_theme_color_override("font_color", MINT_DARK if on else MUTED)


## Пиксельная иконка из строк-шаблона (надёжно масштабируется без размытия).
func _pix_tex(rows: Array, col := Color.WHITE) -> ImageTexture:
	var h := rows.size()
	var w: int = rows[0].length()
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			if rows[y][x] == "#":
				im.set_pixel(x, y, col)
	return ImageTexture.create_from_image(im)


const GEAR_ROWS := ["....###....", ".##.###.##.", ".#########.", "..###.###..", "####...####", "####...####", "####...####",
		"..###.###..", ".#########.", ".##.###.##.", "....###...."]
const HOUSE_ROWS := ["......#......", ".....###.....", "....#####....", "...#######...", "..#########..", ".###########.",
		"..#########..", "..#########..", "..###...###..", "..###...###..", "..###...###.."]


func _tex_icon(tex: Texture2D, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _place_hud() -> void:
	var y := 22.0 + _inset_top
	hud_coin_lbl.get_parent().position = Vector2(26, y)
	hud_rhythm.position = Vector2(safe.size.x - 26.0 - hud_rhythm.size.x, y + 96)
	hud_order.position = Vector2(26, y + 62)
	gear_btn.position = Vector2(safe.size.x - 22.0 - gear_btn.size.x, y - 4)


func _place_hotspots() -> void:
	if mailbox_btn == null:
		return
	var r := scene.units_rect(SceneView.MAILBOX_RECT)
	mailbox_btn.global_position = r.position
	mailbox_btn.size = r.size


# ================================================================== построение интерфейса
func _sb(bg: Color, border := Color(0, 0, 0, 0), bw := 0, radius := 22, pad := Vector2(0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s


func _lbl(text: String, size := 32, col := TXT, font: Font = FONT_SEMI) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _icon(name: String, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://art/%s.png" % name)
	t.custom_minimum_size = size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _style_btn(b: Button, kind: String) -> void:
	var normal: StyleBoxFlat
	var col := MINT_DARK
	match kind:
		"primary":
			normal = _sb(MINT, Color("#b8ffe6"), 2, 26, Vector2(24, 16))
		"locked":
			normal = _sb(Color("#262f5e"), Color("#4a5a9a"), 2, 26, Vector2(24, 16))
			col = Color("#b4c0e8")
		"done":
			normal = _sb(Color("#1d2a4a"), Color("#3a4a7a"), 2, 26, Vector2(24, 16))
			col = Color("#8ea0cc")
		_:
			normal = _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 18, Vector2(8, 8))
			col = TXT
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = normal.bg_color.darkened(0.18)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", normal)
	b.add_theme_stylebox_override("disabled", normal)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_focus_color"]:
		b.add_theme_color_override(c, col)
	b.add_theme_font_override("font", FONT_BOLD)
	b.add_theme_font_size_override("font_size", int(b.get_meta("fs", 40)))


func _mk_btn(text: String, kind := "primary") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 104)
	_style_btn(b, kind)
	return b


## Кнопка вида «Улучшить · 🪙 60» или просто текст.
func _set_btn(b: Button, label: String, price := -1, kind := "primary") -> void:
	_style_btn(b, kind)
	for c in b.get_children():
		c.queue_free()
	if price < 0:
		b.text = label
		return
	b.text = ""
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 12)
	var col := MINT_DARK if kind == "primary" else Color("#b4c0e8")
	var fs := int(b.get_meta("fs", 40 if b.custom_minimum_size.x == 0 else 28))
	var l1 := _lbl(label + " ·", fs, col, FONT_BOLD)
	var coin := _icon("coin", Vector2(40, 40))
	var l2 := _lbl(str(price), fs, col, FONT_BOLD)
	h.add_child(l1)
	h.add_child(coin)
	h.add_child(l2)
	b.add_child(h)


func _build_fade() -> void:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.04, 0.06, 0.18, 0.0), Color(0.04, 0.06, 0.18, 0.96), Color(0.04, 0.06, 0.18, 1.0)])
	g.offsets = PackedFloat32Array([0.0, 0.22, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	fade = TextureRect.new()
	fade.texture = gt
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.anchor_left = 0.0
	fade.anchor_right = 1.0
	fade.anchor_top = 0.5
	fade.anchor_bottom = 1.0
	safe.add_child(fade)


func _build_hud() -> void:
	var coin_box := HBoxContainer.new()
	coin_box.name = "CoinBox"
	coin_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_box.add_theme_constant_override("separation", 14)
	coin_box.add_child(_icon("coin", Vector2(48, 48)))
	hud_coin_lbl = _lbl("0", 50, TXT, FONT_SEMI)
	hud_coin_lbl.add_theme_constant_override("outline_size", 8)
	hud_coin_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.15, 0.9))
	coin_box.add_child(hud_coin_lbl)
	safe.add_child(coin_box)

	hud_rhythm = PanelContainer.new()
	hud_rhythm.name = "RhythmBadge"
	hud_rhythm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_rhythm.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.22, 0.22, 0.88), MINT, 3, 40, Vector2(30, 10)))
	hud_rhythm.add_child(_lbl("Ритм ×2", 38, MINT, FONT_SEMI))
	safe.add_child(hud_rhythm)

	hud_order = PanelContainer.new()
	hud_order.name = "OrderChip"
	hud_order.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_order.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.08, 0.22, 0.82), PANEL_LINE, 2, 20, Vector2(18, 8)))
	hud_order_lbl = _lbl("", 28, TXT, FONT_SEMI)
	hud_order.add_child(hud_order_lbl)
	safe.add_child(hud_order)

	gear_btn = Button.new()
	gear_btn.name = "SettingsButton"
	gear_btn.focus_mode = Control.FOCUS_NONE
	gear_btn.custom_minimum_size = Vector2(84, 84)
	gear_btn.size = Vector2(84, 84)
	var gst := _sb(Color(0.05, 0.08, 0.22, 0.82), PANEL_LINE, 2, 24)
	for n in ["normal", "hover", "pressed", "focus", "disabled"]:
		gear_btn.add_theme_stylebox_override(n, gst)
	var gp := _sb(Color(0.13, 0.18, 0.36, 0.95), MINT, 2, 24)
	gear_btn.add_theme_stylebox_override("pressed", gp)
	var gi := _tex_icon(_pix_tex(GEAR_ROWS), Vector2(44, 44))
	gi.modulate = TXT
	gi.set_anchors_preset(Control.PRESET_FULL_RECT)
	gi.offset_left = 20
	gi.offset_right = -20
	gi.offset_top = 20
	gi.offset_bottom = -20
	gear_btn.add_child(gi)
	gear_btn.pressed.connect(open_settings)
	safe.add_child(gear_btn)
	title_lbl = _lbl("", 64, MINT, FONT_BOLD)
	title_lbl.name = "Title"
	title_lbl.add_theme_constant_override("outline_size", 12)
	title_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.15, 0.95))
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.anchor_right = 1.0
	title_lbl.offset_top = 110
	title_lbl.offset_bottom = 200
	safe.add_child(title_lbl)


func _build_nav() -> void:
	nav = Control.new()
	nav.name = "Nav"
	nav.anchor_top = 1.0
	nav.anchor_bottom = 1.0
	nav.anchor_right = 1.0
	nav.offset_top = -NAV_H
	nav.mouse_filter = Control.MOUSE_FILTER_STOP     # пустое место меню тоже не куёт
	safe.add_child(nav)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.05, 0.16, 0.9)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_child(bg)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 10)
	row.offset_left = 14
	row.offset_right = -14
	row.offset_top = 8
	row.offset_bottom = -8
	nav.add_child(row)
	for entry in [["forge", "Кузня"], ["shop", "Мастерская"], ["home", "Дом"]]:
		var b := Button.new()
		b.name = "Nav_" + entry[0]
		b.text = ""
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_nav.bind(entry[0]))
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 0)
		var ic: TextureRect
		match entry[0]:
			"forge":
				ic = _icon("anvil_t1", Vector2(70, 42))
			"shop":
				ic = _icon("hammer_t1", Vector2(70, 42))
			_:
				ic = _tex_icon(_pix_tex(HOUSE_ROWS), Vector2(70, 42))
		ic.name = "Icon"
		vb.add_child(ic)
		var lb := _lbl(entry[1], 24, MUTED, FONT_SEMI)
		lb.name = "Text"
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(lb)
		b.add_child(vb)
		row.add_child(b)
		nav_btns[entry[0]] = b
	nav_line = ColorRect.new()
	nav_line.color = Color(0, 0, 0, 0)
	nav_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_child(nav_line)

	mailbox_btn = Button.new()
	mailbox_btn.name = "Mailbox"
	mailbox_btn.flat = true
	mailbox_btn.focus_mode = Control.FOCUS_NONE
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		mailbox_btn.add_theme_stylebox_override(st, empty)
	mailbox_btn.pressed.connect(func(): set_view(SceneView.Mode.MAIL))
	add_child(mailbox_btn)


func _build_toast() -> void:
	toast_panel = PanelContainer.new()
	toast_panel.name = "Toast"
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.add_theme_stylebox_override("panel", _sb(Color(0.06, 0.1, 0.26, 0.96), MINT, 2, 28, Vector2(28, 14)))
	toast_lbl = _lbl("", 34, TXT, FONT_SEMI)
	toast_panel.add_child(toast_lbl)
	toast_panel.modulate.a = 0.0
	toast_panel.z_index = 50
	safe.add_child(toast_panel)


func _bottom_box(h_offset := 0.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.anchor_left = 0.0
	v.anchor_right = 1.0
	v.anchor_top = 1.0
	v.anchor_bottom = 1.0
	v.offset_left = 28
	v.offset_right = -28
	v.offset_bottom = -(NAV_H + 22 + h_offset)
	v.offset_top = v.offset_bottom
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.add_theme_constant_override("separation", 16)
	return v


# ---- письма
func _build_mail() -> void:
	# список писем прокручивается по вертикали; выполненные уходят вниз
	mail_scroll = ScrollContainer.new()
	mail_scroll.name = "MailScroll"
	mail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mail_scroll.anchor_left = 0.0
	mail_scroll.anchor_right = 1.0
	mail_scroll.anchor_top = 0.0
	mail_scroll.anchor_bottom = 1.0
	mail_scroll.offset_left = 28
	mail_scroll.offset_right = -28
	mail_scroll.offset_top = 330
	mail_scroll.offset_bottom = -(NAV_H + 22)
	mail_box = VBoxContainer.new()
	mail_box.name = "MailList"
	mail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mail_box.add_theme_constant_override("separation", 16)
	mail_scroll.add_child(mail_box)
	safe.add_child(mail_scroll)
	screens["mail"] = [mail_scroll]


func refresh_mail() -> void:
	for c in mail_box.get_children():
		c.queue_free()
		mail_box.remove_child(c)
	var rank := {"active": 0, "new": 1, "locked": 2, "done": 3}
	var list: Array = []
	for i in Cfg.LETTERS.size():
		var l: Dictionary = Cfg.LETTERS[i]
		list.append([int(rank.get(game.letter_status(l["id"]), 1)), i, l])
	list.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for e in list:
		mail_box.add_child(_letter_card(e[2]))
	mail_scroll.scroll_vertical = 0


func _letter_card(l: Dictionary) -> Button:
	var st: String = game.letter_status(l["id"])
	var b := Button.new()
	b.name = "Letter_" + l["id"]
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 150)
	var dim := (st == "locked" or st == "done")
	var normal := _sb(Color(0.09, 0.13, 0.28, 0.93 if not dim else 0.8), PANEL_LINE if st != "active" else MINT, 3 if st == "active" else 2, 28)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.13, 0.18, 0.36, 0.95)
	for s in ["normal", "hover", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, normal)
	b.add_theme_stylebox_override("pressed", pressed)
	if st == "locked":
		b.disabled = false
	b.pressed.connect(_on_letter_card.bind(l["id"]))
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 24
	h.offset_right = -24
	h.add_theme_constant_override("separation", 22)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := _icon("envelope_ui", Vector2(84, 58))
	if dim:
		ic.modulate = Color(1, 1, 1, 0.5)
	h.add_child(ic)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	var title := _lbl(l["title"] if st != "locked" else "Закрытое письмо", 30, TXT if not dim else MUTED, FONT_BOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(60, 0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(title)
	var sub := l["author"] as String
	if st == "locked":
		sub = _lock_reason(l)
	else:
		sub += " · %d мон." % int(l["reward"])
	var sub_l := _lbl(sub, 24, MUTED, FONT_REG)
	sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_l.custom_minimum_size = Vector2(60, 0)
	sub_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(sub_l)
	vb.custom_minimum_size = Vector2(0, 0)
	h.add_child(vb)
	# статус
	match st:
		"new":
			if not game.seen.has(l["id"]):
				var dot := ColorRect.new()
				dot.color = MINT
				dot.custom_minimum_size = Vector2(22, 22)
				dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var dp := PanelContainer.new()
				dp.add_theme_stylebox_override("panel", _sb(MINT, Color(0, 0, 0, 0), 0, 12))
				dp.custom_minimum_size = Vector2(22, 22)
				dp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				dp.mouse_filter = Control.MOUSE_FILTER_IGNORE
				dp.name = "NewDot"
				h.add_child(dp)
		"active":
			var tag := PanelContainer.new()
			tag.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.22, 0.22), MINT, 2, 20, Vector2(12, 1)))
			tag.add_child(_lbl("В работе", 22, MINT, FONT_SEMI))
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tag.name = "ActiveTag"
			tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			vb.add_child(tag)
		"done":
			var tag := PanelContainer.new()
			tag.add_theme_stylebox_override("panel", _sb(Color(0.12, 0.17, 0.32), Color("#4a5a9a"), 2, 20, Vector2(12, 1)))
			tag.add_child(_lbl("Выполнено", 22, MUTED, FONT_SEMI))
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tag.name = "DoneTag"
			tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			vb.add_child(tag)
		"locked":
			h.add_child(_lbl("🔒", 34, MUTED))
	if st != "locked":
		h.add_child(_lbl("›", 56, MUTED, FONT_REG))
	b.add_child(h)
	return b


func _lock_reason(l: Dictionary) -> String:
	var after := str(l.get("after", ""))
	if after != "" and not game.story_done(after):
		return "Сначала: «%s»" % Cfg.letter(after)["title"]
	return "Нужен кузнец ур. %d" % int(l["need_mastery"])


func _on_letter_card(id: String) -> void:
	if game.letter_status(id) == "locked":
		audio.play_deny()
		_toast(_lock_reason(Cfg.letter(id)))
		return
	game.mark_seen(id)
	scene.letter_id = id
	set_view(SceneView.Mode.LETTER)


# ---- письмо
func _build_letter() -> void:
	letter_back = Button.new()
	letter_back.name = "Back"
	letter_back.text = "‹"
	letter_back.focus_mode = Control.FOCUS_NONE
	_style_btn(letter_back, "ghost")
	letter_back.add_theme_font_size_override("font_size", 86)
	letter_back.add_theme_color_override("font_color", MINT)
	letter_back.add_theme_color_override("font_hover_color", MINT)
	letter_back.add_theme_color_override("font_pressed_color", MINT)
	letter_back.position = Vector2(6, 104)
	letter_back.size = Vector2(110, 110)
	letter_back.pressed.connect(func(): set_view(SceneView.Mode.MAIL))
	safe.add_child(letter_back)

	letter_box = VBoxContainer.new()
	letter_box.name = "LetterBox"
	letter_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letter_box.add_theme_constant_override("separation", 4)
	letter_text = _lbl("", 24, INK, FONT_HAND)
	letter_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	letter_text.name = "LetterText"
	letter_box.add_child(letter_text)
	letter_cond = _lbl("", 21, Color("#3a2a5a"), FONT_SEMI)
	letter_cond.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	letter_cond.name = "LetterCond"
	letter_box.add_child(letter_cond)
	letter_prog = _lbl("", 21, Color("#14604a"), FONT_BOLD)
	letter_prog.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	letter_prog.name = "LetterProgress"
	letter_box.add_child(letter_prog)
	letter_sign = _lbl("", 24, INK, FONT_HAND)
	letter_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	letter_sign.name = "LetterSign"
	letter_box.add_child(letter_sign)
	safe.add_child(letter_box)

	letter_reward = PanelContainer.new()
	letter_reward.name = "Reward"
	letter_reward.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letter_reward.add_theme_stylebox_override("panel", _sb(Color(0.08, 0.11, 0.24, 0.95), PANEL_LINE, 2, 28, Vector2(34, 12)))
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 14)
	rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rh.add_child(_icon("coin", Vector2(44, 44)))
	letter_reward_lbl = _lbl("40 монет", 40, TXT, FONT_BOLD)
	rh.add_child(letter_reward_lbl)
	letter_reward.add_child(rh)
	safe.add_child(letter_reward)

	letter_btn = _mk_btn("Взять заказ")
	letter_btn.name = "TakeOrder"
	letter_btn.anchor_left = 0.0
	letter_btn.anchor_right = 1.0
	letter_btn.anchor_top = 1.0
	letter_btn.anchor_bottom = 1.0
	letter_btn.offset_left = 28
	letter_btn.offset_right = -28
	letter_btn.offset_bottom = -(NAV_H + 22)
	letter_btn.offset_top = -(NAV_H + 22 + 104)
	letter_btn.pressed.connect(_on_take_order)
	safe.add_child(letter_btn)
	screens["letter"] = [letter_back, letter_box, letter_reward, letter_btn]


## Условия заказа для письма: «4 петли × 8 ударов = 32; из них 2 в ритме ×2».
func order_conditions(id: String) -> String:
	var l := Cfg.letter(id)
	var legacy: bool = game.orders.has(id) and bool(game.orders[id].get("legacy", false))
	var sp := Cfg.order_spec(id, legacy)
	var t := "Нужно: %d × %d = %d уд." % [sp["count"], sp["hits_each"], sp["total"]]
	if int(sp["rhythm_need"]) > 0:
		t += ", %d из них в ритме ×2" % int(sp["rhythm_need"])
	if sp["flash"]:
		t += ". Удар во время вспышки даёт ×%d прогресса" % Cfg.FLASH_BOOST
	if int(sp["clean_bonus"]) > 0:
		t += ". Премия +%d, если выкуешь без пауз" % int(sp["clean_bonus"])
	return t


func refresh_letter() -> void:
	var id := scene.letter_id
	if id == "":
		return
	var l := Cfg.letter(id)
	var st: String = game.letter_status(id)
	title_lbl.text = "Письмо"
	letter_text.text = l["text"]
	letter_sign.text = l["sign"]
	var legacy: bool = game.orders.has(id) and bool(game.orders[id].get("legacy", false))
	letter_reward_lbl.text = "Награда: %d" % int(Cfg.order_spec(id, legacy)["reward"])
	letter_cond.text = order_conditions(id)
	letter_prog.text = ""
	var pr: Dictionary = game.order_progress()
	if st == "active" and not pr.is_empty() and pr["id"] == id:
		var t := "Готово: %d/%d · ударов %d/%d" % [pr["done"], pr["count"], pr["hits"], pr["total"]]
		if int(pr["rhythm_need"]) > 0:
			t += " · в ритме %d/%d" % [pr["rhythm"], pr["rhythm_need"]]
		letter_prog.text = t
	elif st == "done":
		letter_prog.text = "Заказ выполнен, награда получена"
	var pru := scene.units_rect(scene.letter_paper_rect())
	var k: float = scene.k
	var sk := scene.T(SceneView.SKETCH[l["part"]])
	var top := (44.0 + sk.get_height() + 8.0) * k
	letter_box.position = Vector2(pru.position.x + 36 * k - safe.position.x, pru.position.y + top)
	letter_box.size = Vector2(pru.size.x - 72 * k, 0)
	letter_reward.reset_size()
	var rw := letter_reward.get_combined_minimum_size().x
	letter_reward.size = letter_reward.get_combined_minimum_size()
	letter_reward.position = Vector2((safe.size.x - rw) * 0.5, safe.size.y - NAV_H - 22 - 104 - 24 - letter_reward.size.y)
	match st:
		"new":
			var busy: bool = game.active_order_id() != ""
			if busy:
				_set_btn(letter_btn, "Сначала закончи заказ", -1, "locked")
			else:
				_set_btn(letter_btn, "Взять заказ", -1, "primary")
		"active":
			_set_btn(letter_btn, "В работе — вернуться в кузню", -1, "locked")
			letter_btn.add_theme_font_size_override("font_size", 34)
		"done":
			_set_btn(letter_btn, "Заказ выполнен", -1, "done")
		_:
			_set_btn(letter_btn, "Закрыто", -1, "locked")


func _on_take_order() -> void:
	var id := scene.letter_id
	var st: String = game.letter_status(id)
	if st == "active":
		set_view(SceneView.Mode.FORGE)
		return
	if st == "done":
		audio.play_deny()
		_toast("Этот заказ уже выполнен")
		return
	var r: Dictionary = game.take_order(id)
	if r["ok"]:
		audio.play_buy()
		set_view(SceneView.Mode.FORGE)
		_toast("Заказ принят — бей молотом!")
	else:
		audio.play_deny()
		_toast("Сначала закончи текущий заказ" if r["reason"] == "busy" else "Письмо пока закрыто")
		refresh_letter()


# ---- мастерская
func _build_shop() -> void:
	shop_root = Control.new()
	shop_root.name = "Shop"
	shop_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(shop_root)

	var tabs := PanelContainer.new()
	tabs.name = "Tabs"
	tabs.anchor_right = 1.0
	tabs.offset_left = 28
	tabs.offset_right = -28
	tabs.offset_top = 196
	tabs.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.08, 0.22, 0.9), PANEL_LINE, 2, 30, Vector2(6, 6)))
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 6)
	tabs.add_child(th)
	for kind in Cfg.UPGRADE_ORDER:
		var b := Button.new()
		b.name = "Tab_" + kind
		b.text = Cfg.UPGRADES[kind]["tab"]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 72)
		b.pressed.connect(_on_shop_tab.bind(kind))
		th.add_child(b)
		shop_tabs[kind] = b
	shop_root.add_child(tabs)

	# подписи «Сейчас» / «Станет» над предметами в сцене
	shop_lbl_now = _lbl("Сейчас", 26, MUTED, FONT_SEMI)
	shop_lbl_now.name = "LblNow"
	shop_lbl_now.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_root.add_child(shop_lbl_now)
	shop_lbl_next = _lbl("Станет", 26, MINT, FONT_BOLD)
	shop_lbl_next.name = "LblNext"
	shop_lbl_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_root.add_child(shop_lbl_next)

	# нижняя часть: прокручиваемая легенда и закреплённая кнопка покупки
	var bx := Control.new()
	bx.name = "ShopBottom"
	bx.set_anchors_preset(Control.PRESET_FULL_RECT)
	bx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shop_root.add_child(bx)
	shop_btn = _mk_btn("Улучшить")
	shop_btn.name = "Upgrade"
	shop_btn.anchor_left = 0.0
	shop_btn.anchor_right = 1.0
	shop_btn.anchor_top = 1.0
	shop_btn.anchor_bottom = 1.0
	shop_btn.offset_left = 28
	shop_btn.offset_right = -28
	shop_btn.offset_bottom = -(NAV_H + 16)
	shop_btn.offset_top = -(NAV_H + 16 + 96)
	shop_btn.custom_minimum_size = Vector2(0, 96)
	shop_btn.pressed.connect(_on_buy_upgrade)
	bx.add_child(shop_btn)
	var card := PanelContainer.new()
	card.name = "LegendCard"
	card.anchor_left = 0.0
	card.anchor_right = 1.0
	card.anchor_top = 0.0
	card.anchor_bottom = 1.0
	card.offset_left = 28
	card.offset_right = -28
	card.offset_top = 566
	card.offset_bottom = -(NAV_H + 16 + 96 + 12)
	card.add_theme_stylebox_override("panel", _sb(PANEL, PANEL_LINE, 2, 28, Vector2(18, 14)))
	shop_scroll = ScrollContainer.new()
	shop_scroll.name = "LegendScroll"
	shop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shop_legend = VBoxContainer.new()
	shop_legend.name = "Legend"
	shop_legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_legend.add_theme_constant_override("separation", 8)
	shop_scroll.add_child(shop_legend)
	card.add_child(shop_scroll)
	bx.add_child(card)
	screens["shop"] = [shop_root]


func _on_shop_tab(kind: String) -> void:
	scene.shop_tab = kind
	audio.play_tick()
	refresh_shop()


func _wrap_lbl(text: String, size: int, col: Color, font: Font = FONT_REG) -> Label:
	var l := _lbl(text, size, col, font)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(120, 0)
	return l


func _stat_text(kind: String, v: int) -> String:
	return "%d %s" % [v, Cfg.UPGRADES[kind]["unit"]]


func refresh_shop() -> void:
	var kind := scene.shop_tab
	for k in shop_tabs:
		var b: Button = shop_tabs[k]
		var sel: bool = (k == kind)
		var sbn := _sb(MINT if sel else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 24)
		for s in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(s, sbn)
		var col := MINT_DARK if sel else TXT
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, col)
		b.add_theme_font_override("font", FONT_BOLD if sel else FONT_SEMI)
		b.add_theme_font_size_override("font_size", 28)
	var info := Cfg.UPGRADES[kind] as Dictionary
	var pv: Dictionary = game.upgrade_preview(kind)
	var lvl: int = pv["level"]
	var maxl: int = pv["levels"]
	var maxed: bool = pv["maxed"]
	var cur_tier := Cfg.tier(kind, lvl)
	# подписи над предметами сцены
	var cs: Array = scene.shop_slot_centers()
	var lblw := 260.0
	if maxed:
		shop_lbl_now.text = "Предел: %s" % info["tier_names"][cur_tier - 1]
		shop_lbl_next.visible = false
		var p := scene.art_to_units(Vector2(360, 714)) - safe.position
		shop_lbl_now.position = Vector2(p.x - lblw * 0.5, p.y)
	else:
		shop_lbl_now.text = "Сейчас · ур. %d" % lvl
		shop_lbl_next.text = "Станет · ур. %d" % (lvl + 1)
		shop_lbl_next.visible = true
		var p0 := scene.art_to_units(Vector2(cs[0].x, 714)) - safe.position
		var p1 := scene.art_to_units(Vector2(cs[1].x, 714)) - safe.position
		shop_lbl_now.position = Vector2(p0.x - lblw * 0.5, p0.y)
		shop_lbl_next.position = Vector2(p1.x - lblw * 0.5, p1.y)
	shop_lbl_now.size = Vector2(lblw, 34)
	shop_lbl_next.size = Vector2(lblw, 34)
	# легенда
	for c in shop_legend.get_children():
		shop_legend.remove_child(c)
		c.queue_free()
	var head := "Ступень %d из %d" % [mini(lvl + 1, maxl), maxl] if not maxed else "Максимальный уровень %d из %d" % [lvl, maxl]
	shop_legend.add_child(_wrap_lbl("%s · %s" % [info["title"], head], 28, TXT, FONT_BOLD))
	var eff := HBoxContainer.new()
	eff.add_theme_constant_override("separation", 12)
	eff.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cur := _lbl(str(pv["current"]), 44, TXT, FONT_BOLD)
	cur.name = "Current"
	eff.add_child(cur)
	if not maxed:
		eff.add_child(_lbl("→", 44, MUTED, FONT_REG))
		var nx := _lbl(str(pv["next"]), 44, MINT, FONT_BOLD)
		nx.name = "Next"
		eff.add_child(nx)
	eff.add_child(_lbl(str(info["unit"]), 30, MINT if not maxed else TXT, FONT_SEMI))
	shop_legend.add_child(eff)
	shop_legend.add_child(_wrap_lbl(info["stat"] + (" (итог)" if maxed else ""), 24, MUTED, FONT_REG))
	var look := Cfg.look_text(kind, lvl + 1) if not maxed else "Итоговая отделка: " + str(info["finish"])
	var look_l := _wrap_lbl(look, 28, TXT, FONT_SEMI)
	look_l.name = "Look"
	shop_legend.add_child(look_l)
	if not maxed and not look.begins_with("Новый облик"):
		var tn: String = info["tier_names"][Cfg.tier(kind, lvl + 1) - 1]
		shop_legend.add_child(_wrap_lbl("Облик: %s" % tn, 26, MUTED, FONT_REG))
	if kind == "mastery" and not maxed:
		for l in Cfg.LETTERS:
			if int(l["need_mastery"]) == lvl + 1:
				shop_legend.add_child(_wrap_lbl("Откроется письмо: «%s», награда %d" % [l["title"], l["reward"]], 26, GOLD, FONT_SEMI))
	if kind == "anvil":
		shop_legend.add_child(_wrap_lbl("Больше запас — реже перегрев.", 24, MUTED, FONT_REG))
	elif kind == "hammer":
		shop_legend.add_child(_wrap_lbl("Каждый удар приносит больше монет.", 24, MUTED, FONT_REG))
	else:
		shop_legend.add_child(_wrap_lbl("Мастерство даёт доход за удар и открывает письма.", 24, MUTED, FONT_REG))
	shop_legend.add_child(_wrap_lbl("У тебя %d монет." % game.coins, 24, MUTED, FONT_REG))
	shop_scroll.scroll_vertical = 0
	if maxed:
		_set_btn(shop_btn, "Максимальный уровень", -1, "done")
	elif game.coins >= int(pv["cost"]):
		_set_btn(shop_btn, "Улучшить", int(pv["cost"]), "primary")
	else:
		_set_btn(shop_btn, "Не хватает %d" % (int(pv["cost"]) - game.coins), -1, "locked")


func _mastery_unlocks_letter(level: int) -> bool:
	for l in Cfg.LETTERS:
		if int(l["need_mastery"]) == level:
			return true
	return false


func _on_buy_upgrade() -> void:
	var kind := scene.shop_tab
	var r: Dictionary = game.buy_upgrade(kind)
	if r["ok"]:
		audio.play_buy()
		var lv: int = game.lv[kind]
		_toast("%s · ур. %d" % [Cfg.UPGRADES[kind]["title"], lv])
	elif r["reason"] == "funds":
		audio.play_deny()
		_toast("Не хватает %d монет" % int(r["missing"]))
	refresh_shop()


# ---- дом
const HOME_ICON := {"armchair": "armchair", "tv": "television", "light": "lamp_t1", "rug": "rug_home", "player": "record_player", "plant": "plant_t1", "dog": "bowl_full"}


func _build_home() -> void:
	home_root = Control.new()
	home_root.name = "Home"
	home_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	home_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(home_root)
	var bx := _bottom_box()
	bx.name = "HomeBottom"
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _sb(PANEL, PANEL_LINE, 2, 30, Vector2(20, 16)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	for id in Cfg.HOME_ORDER:
		var cb := Button.new()
		cb.name = "Chip_" + id
		cb.focus_mode = Control.FOCUS_NONE
		cb.custom_minimum_size = Vector2(60, 76)
		cb.pressed.connect(_on_home_select.bind(id))
		var ic := _icon(HOME_ICON[id], Vector2(44, 56))
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 5
		ic.offset_right = -5
		ic.offset_top = 6
		ic.offset_bottom = -6
		cb.add_child(ic)
		chips.add_child(cb)
		home_chips[id] = cb
	v.add_child(chips)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 2)
	home_name = _lbl("", 30, TXT, FONT_BOLD)
	home_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	home_name.custom_minimum_size = Vector2(120, 0)
	col.add_child(home_name)
	home_lvl = _lbl("", 22, MUTED, FONT_SEMI)
	col.add_child(home_lvl)
	home_effect = _lbl("", 22, TXT, FONT_REG)
	home_effect.custom_minimum_size = Vector2(120, 0)
	home_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(home_effect)
	row.add_child(col)
	home_btn = _mk_btn("Купить")
	home_btn.name = "Buy"
	home_btn.custom_minimum_size = Vector2(230, 88)
	home_btn.set_meta("fs", 26)
	home_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	home_btn.pressed.connect(_on_buy_home)
	row.add_child(home_btn)
	v.add_child(row)
	panel.add_child(v)
	bx.add_child(panel)
	home_root.add_child(bx)
	screens["home"] = [home_root]


func _on_home_select(id: String) -> void:
	scene.home_selected = id
	audio.play_tick()
	refresh_home()


func refresh_home() -> void:
	var id := scene.home_selected
	var br := Cfg.HOME_BRANCHES[id] as Dictionary
	var pv: Dictionary = game.home_preview(id)
	home_name.text = br["name"]
	home_lvl.text = "Уровень %d из %d" % [pv["level"], pv["levels"]]
	if pv["maxed"]:
		home_effect.text = "Всё куплено. Лучше уже некуда."
	else:
		home_effect.text = "Станет: " + str(pv["effect"])
	for cid in home_chips:
		var cb: Button = home_chips[cid]
		var sel: bool = (cid == id)
		var o: bool = game.home_level(cid) > 0
		var st := _sb(Color(0.14, 0.2, 0.4) if sel else Color(0.07, 0.1, 0.24), MINT if sel else Color("#34437a"), 3 if sel else 2, 22)
		for s in ["normal", "hover", "pressed", "focus", "disabled"]:
			cb.add_theme_stylebox_override(s, st)
		(cb.get_child(0) as Control).modulate = Color(1, 1, 1, 1.0 if o else 0.6)
	if pv["maxed"]:
		_set_btn(home_btn, "Максимум", -1, "done")
	elif game.coins >= int(pv["cost"]):
		_set_btn(home_btn, "Купить", int(pv["cost"]), "primary")
	else:
		home_btn.set_meta("fs", 26)
		_set_btn(home_btn, "Не хватает %d" % (int(pv["cost"]) - game.coins), -1, "locked")


func _on_buy_home() -> void:
	var id := scene.home_selected
	var r: Dictionary = game.buy_home(id)
	if r["ok"]:
		audio.play_buy()
		_toast("%s · ур. %d" % [Cfg.HOME_BRANCHES[id]["name"], game.home_level(id)])
	elif r["reason"] == "funds":
		audio.play_deny()
		_toast("Не хватает %d монет" % int(r["missing"]))
	refresh_home()


# ================================================================== навигация
func _on_nav(which: String) -> void:
	match which:
		"forge":
			set_view(SceneView.Mode.FORGE)
		"shop":
			set_view(SceneView.Mode.SHOP)
		"home":
			set_view(SceneView.Mode.HOME)


func set_view(m: int) -> void:
	if view == SceneView.Mode.FORGE and m != SceneView.Mode.FORGE:
		game.end_series()        # уход со сцены завершает серию
	for f in get_tree().get_nodes_in_group("floaters"):
		f.queue_free()
	view = m
	scene.mode = m
	var forge := (m == SceneView.Mode.FORGE)
	for key in screens:
		for n in screens[key]:
			(n as Control).visible = false
	letter_box.visible = false
	fade.visible = not forge
	title_lbl.visible = not forge
	mailbox_btn.visible = forge
	match m:
		SceneView.Mode.MAIL:
			title_lbl.text = "Письма"
			refresh_mail()
			mail_scroll.visible = true
			mail_box.visible = true
		SceneView.Mode.LETTER:
			letter_back.visible = true
			letter_box.visible = true
			letter_reward.visible = true
			letter_btn.visible = true
			refresh_letter()
		SceneView.Mode.SHOP:
			title_lbl.text = "Мастерская"
			shop_root.visible = true
			refresh_shop()
		SceneView.Mode.HOME:
			title_lbl.text = "Дом"
			home_root.visible = true
			refresh_home()
	if m == SceneView.Mode.LETTER:
		fade.visible = false
	var active := "forge"
	if m == SceneView.Mode.SHOP:
		active = "shop"
	elif m == SceneView.Mode.HOME:
		active = "home"
	for k in nav_btns:
		var b: Button = nav_btns[k]
		var on: bool = (k == active)
		var st := _sb(MINT if on else Color(0.07, 0.1, 0.24, 0.95), Color("#b8ffe6") if on else Color("#34437a"), 3 if on else 2, 20)
		for sn in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(sn, st)
		var ic: TextureRect = b.get_node("VBoxContainer/Icon") if b.has_node("VBoxContainer/Icon") else b.get_child(0).get_node("Icon")
		var tx: Label = b.get_child(0).get_node("Text")
		tx.add_theme_color_override("font_color", MINT_DARK if on else MUTED)
		ic.modulate = MINT_DARK if (on and k == "home") else (Color.WHITE if on or k != "home" else MUTED)
		if k == "home":
			ic.modulate = MINT_DARK if on else MUTED
		else:
			ic.modulate = Color.WHITE if on else Color(1, 1, 1, 0.75)
	_place_nav_line(active)
	_place_hotspots()
	_refresh_hud()


func _place_nav_line(active: String) -> void:
	await get_tree().process_frame
	var b: Button = nav_btns[active]
	nav_line.size = Vector2.ZERO


# ================================================================== ввод и удар
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		forge_tap(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		forge_tap(event.position)


func _tap_blocked(pos: Vector2) -> bool:
	if nav.get_global_rect().has_point(pos):
		return true
	if mailbox_btn.visible and mailbox_btn.get_global_rect().has_point(pos):
		return true
	return false


## Раздельная обработка: миска, пёс, письмо (ящик) и свободный тап. Тап по сцене = удар.
func forge_tap(pos: Vector2) -> bool:
	if settings_layer.visible or gear_btn.get_global_rect().has_point(pos):
		return false
	if view == SceneView.Mode.HOME:
		home_tap(pos)
		return false
	if view != SceneView.Mode.FORGE or _tap_blocked(pos):
		return false
	if feed_layer.visible:
		return false
	var a := scene.units_to_art(pos)
	if game.home_level("dog") >= 1:
		if scene.bowl_rect_art().has_point(a):
			open_feed()
			return true
		if scene.dog_visible() and scene.dog_rect_art().has_point(a):
			_pet_dog()
			return true
	var info: Dictionary = game.hit()
	if info["ignored"]:
		return true
	if not info["overheated"]:           # перегрев: тап ничего не делает, наковальня остывает
		scene.on_hit(info)
	_spawn_floater(info)
	if info["overheat_started"]:
		_float_text("Перегрев!", scene.art_to_units(scene.strike_point() + Vector2(-40, -150)), Color("#ff6a4a"), 44)
	_refresh_hud()
	return true


func _pet_dog() -> void:
	if scene.bark():
		audio.play_bark(game.dog_age())


func _spawn_floater(info: Dictionary) -> void:
	if info["overheated"]:
		if int(Time.get_ticks_msec()) - _cool_msg_ms > 900:
			_cool_msg_ms = Time.get_ticks_msec()
			_float_text("Остывает…", scene.art_to_units(scene.strike_point() + Vector2(-40, -190)), Color("#b4bcd8"), 40)
		return
	var txt := "+%d" % int(info["gain"])
	var col := GOLD
	var size := 52
	if info["rhythm"]:
		col = Color("#ffb03a")
		size = 64
	if info["overheated"]:
		col = Color("#b4bcd8")
		size = 44
	var T0: Vector2 = scene.strike_point()
	var p := scene.art_to_units(T0 + Vector2(randf_range(-30, 30), -190))
	_float_text(txt, p, col, size)
	if info["flash"]:
		_float_text("Вспышка! ×%d" % Cfg.FLASH_BOOST, scene.art_to_units(T0 + Vector2(-50, -240)), Color("#ffe27a"), 46)
	if info["order_done"] != "":
		_float_text("+%d" % int(info["reward"]), scene.art_to_units(T0 + Vector2(-20, -260)), MINT, 70)


# ---- кормление собаки
func _build_feed() -> void:
	feed_layer = Control.new()
	feed_layer.name = "FeedLayer"
	feed_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	feed_layer.visible = false
	feed_layer.z_index = 40
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.03, 0.1, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and Time.get_ticks_msec() - _feed_opened_ms > 250:
			close_feed())
	feed_layer.add_child(dim)
	feed_panel = PanelContainer.new()
	feed_panel.name = "FeedPanel"
	feed_panel.anchor_left = 0.0
	feed_panel.anchor_right = 1.0
	feed_panel.anchor_top = 1.0
	feed_panel.anchor_bottom = 1.0
	feed_panel.offset_left = 28
	feed_panel.offset_right = -28
	feed_panel.offset_bottom = -(NAV_H + 30)
	feed_panel.offset_top = feed_panel.offset_bottom
	feed_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feed_panel.add_theme_stylebox_override("panel", _sb(PANEL, MINT, 3, 30, Vector2(22, 20)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	feed_title = _wrap_lbl("Миска", 34, TXT, FONT_BOLD)
	v.add_child(feed_title)
	feed_info = _wrap_lbl("", 26, MUTED, FONT_SEMI)
	v.add_child(feed_info)
	feed_btn = _mk_btn("Покормить")
	feed_btn.name = "FeedButton"
	feed_btn.pressed.connect(_on_feed_pressed)
	v.add_child(feed_btn)
	feed_close = _mk_btn("Вернуться к ковке", "ghost")
	feed_close.custom_minimum_size = Vector2(0, 72)
	feed_close.add_theme_font_size_override("font_size", 30)
	feed_close.pressed.connect(close_feed)
	v.add_child(feed_close)
	feed_panel.add_child(v)
	feed_layer.add_child(feed_panel)
	safe.add_child(feed_layer)

	dog_bubble = PanelContainer.new()
	dog_bubble.name = "DogBubble"
	dog_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dog_bubble.visible = false
	dog_bubble.add_theme_stylebox_override("panel", _sb(Color(1.0, 0.95, 0.8, 0.96), Color("#c98b4e"), 3, 18, Vector2(14, 6)))
	dog_bubble_lbl = _lbl("Пора кормить", 26, INK, FONT_BOLD)
	dog_bubble.add_child(dog_bubble_lbl)
	safe.add_child(dog_bubble)


func _fmt_time(sec: int) -> String:
	return "%d:%02d" % [sec / 60, sec % 60]


func open_feed() -> void:
	# окно показывается после обработки нажатия, иначе то же нажатие попало бы в кнопку под пальцем
	call_deferred("_open_feed_now")


func _open_feed_now() -> void:
	if game.home_level("dog") < 1:
		return
	feed_btn.set_meta("key", "")
	game.end_series()
	_feed_opened_ms = Time.get_ticks_msec()
	feed_layer.visible = true
	refresh_feed()


func close_feed() -> void:
	feed_layer.visible = false


func refresh_feed() -> void:
	var st: String = game.dog_state()
	var cost: int = game.feed_cost()
	match st:
		"fed":
			feed_title.text = "Миска"
			var left: int = game.dog_feed_in()
			feed_info.text = "Пёс сыт. Следующее кормление — через %s активной игры. Можно покормить и заранее." % _fmt_time(left)
		"hungry":
			feed_title.text = "Пора кормить"
			feed_info.text = "Пёс ждёт у миски. Уйдёт через %s, если его не покормить." % _fmt_time(maxi(game.dog_leave_in(), 0))
		"gone":
			feed_title.text = "Пёс ушёл"
			feed_info.text = "Положи порцию в миску — пёс вернётся, лежанку покупать заново не нужно."
	feed_info.text += "\nПорция стоит %d: цена растёт вместе с доходом, а пёс с возрастом ест больше." % cost
	var key := "%s|%s|%d" % [st, str(game.coins >= cost), cost]
	if feed_btn.get_meta("key", "") != key:
		feed_btn.set_meta("key", key)
		feed_btn.set_meta("fs", 30)
		if game.coins >= cost:
			_set_btn(feed_btn, "Покормить · %d" % cost, cost, "primary") if false else _set_btn(feed_btn, "Покормить", cost, "primary")
		else:
			_set_btn(feed_btn, "Не хватает %d монет" % (cost - game.coins), -1, "locked")
		feed_btn.reset_size()


func _on_feed_pressed() -> void:
	var r: Dictionary = game.feed_dog()
	if r["ok"]:
		audio.play_buy()
		close_feed()
		_toast("Пёс вернулся, миска полная" if r["returned"] else "Миска полная, пёс сыт")
	else:
		audio.play_deny()
		close_feed()
		_toast("Не хватает %d монет — вернёмся к заработку" % int(r["missing"]))


func _on_dog_event(kind: String) -> void:
	match kind:
		"hungry":
			_toast("Пёс подошёл к миске — пора кормить")
		"left":
			_toast("Пёс ушёл голодным")
		"returned":
			pass
		"arrived":
			_toast("К кузне пришёл пёс")


func _update_bubble() -> void:
	var st: String = game.dog_state()
	var show := view == SceneView.Mode.FORGE and (st == "hungry" or st == "gone") and not feed_layer.visible
	dog_bubble.visible = show
	if not show:
		return
	dog_bubble_lbl.text = "Пора кормить" if st == "hungry" else "Пёс ушёл — нужна порция"
	dog_bubble.reset_size()
	var p := scene.dog_bubble_units() - safe.position
	var sz := dog_bubble.get_combined_minimum_size()
	dog_bubble.size = sz
	dog_bubble.position = Vector2(clampf(p.x - sz.x * 0.5, 6.0, safe.size.x - sz.x - 6.0), p.y - sz.y - 4.0)


func _float_text(text: String, pos: Vector2, col: Color, size: int) -> void:
	var l := _lbl(text, size, col, FONT_BOLD)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.15, 0.95))
	l.position = pos - safe.global_position
	l.z_index = 10
	l.add_to_group("floaters")
	safe.add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 120.0, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tw.chain().tween_callback(l.queue_free)


func _on_order_done(id: String, reward: int) -> void:
	_toast("Заказ выполнен · +%d" % reward)


func _toast(text: String) -> void:
	toast_lbl.text = text
	toast_panel.reset_size()
	var sz := toast_panel.get_combined_minimum_size()
	toast_panel.size = sz
	toast_panel.position = Vector2((safe.size.x - sz.x) * 0.5, safe.size.y - NAV_H - 40 - sz.y - (470.0 if view in [SceneView.Mode.MAIL, SceneView.Mode.SHOP, SceneView.Mode.HOME] else 0.0))
	if toast_tween:
		toast_tween.kill()
	toast_panel.modulate.a = 1.0
	toast_tween = create_tween()
	toast_tween.tween_interval(1.6)
	toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.4)


# ================================================================== HUD / цикл
func _refresh_hud() -> void:
	hud_coin_lbl.text = str(game.coins)
	hud_rhythm.visible = (view == SceneView.Mode.FORGE) and game.rhythm
	var pr: Dictionary = game.order_progress()
	hud_order.visible = (view == SceneView.Mode.FORGE) and not pr.is_empty()
	if not pr.is_empty():
		hud_order_lbl.text = "%s · %d/%d" % [pr["title"], pr["hits"], pr["total"]]
		if int(pr["rhythm_need"]) > 0:
			hud_order_lbl.text += " · ритм %d/%d" % [pr["rhythm"], pr["rhythm_need"]]
		hud_order.reset_size()
	_place_hud()


var _last_coins := -1
var _last_rhythm := false
var _last_over := false


func _process(d: float) -> void:
	game.update()
	if not _bg:
		game.tick(d)          # активное время: идёт во всех разделах, но не в фоне
	_update_bubble()
	if feed_layer.visible:
		refresh_feed()
	_refresh_hud()
	# обновление открытых экранов после покупок
	if _last_coins != game.coins:
		_last_coins = game.coins
		if view == SceneView.Mode.SHOP:
			refresh_shop()
		elif view == SceneView.Mode.HOME:
			refresh_home()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		handle_back()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_bg = true
		if game:
			game.end_series()
			game.save_game()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_bg = false
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if game:
			game.save_game()


# ================================================================== настройки и кнопка «Назад»
func _build_settings() -> void:
	settings_layer = Control.new()
	settings_layer.name = "SettingsLayer"
	settings_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_layer.visible = false
	settings_layer.z_index = 60
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.03, 0.1, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP         # сцена под панелью не получает касаний
	dim.gui_input.connect(func(ev):
		if (ev is InputEventMouseButton or ev is InputEventScreenTouch) and ev.pressed and Time.get_ticks_msec() - _settings_opened_ms > 250:
			close_settings())
	settings_layer.add_child(dim)
	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = 40
	panel.offset_right = -40
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", _sb(PANEL, MINT, 3, 30, Vector2(26, 24)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	var head := _lbl("Настройки", 44, TXT, FONT_BOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var lb := _lbl("Звук игры", 36, TXT, FONT_SEMI)
	lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lb)
	settings_sound_btn = Button.new()
	settings_sound_btn.name = "SoundToggle"
	settings_sound_btn.focus_mode = Control.FOCUS_NONE
	settings_sound_btn.custom_minimum_size = Vector2(150, 76)
	settings_sound_btn.pressed.connect(_toggle_sound)
	settings_sound_state = _lbl("Вкл", 34, MINT_DARK, FONT_BOLD)
	settings_sound_state.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_sound_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settings_sound_state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	settings_sound_btn.add_child(settings_sound_state)
	row.add_child(settings_sound_btn)
	v.add_child(row)
	var hint := _lbl("Выключает эффекты, лай пса и музыку проигрывателя.", 24, MUTED, FONT_REG)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	var close := _mk_btn("Закрыть")
	close.name = "SettingsClose"
	close.custom_minimum_size = Vector2(0, 92)
	close.set_meta("fs", 36)
	_style_btn(close, "primary")
	close.pressed.connect(close_settings)
	v.add_child(close)
	panel.add_child(v)
	settings_layer.add_child(panel)
	safe.add_child(settings_layer)


func open_settings() -> void:
	game.end_series()
	_settings_opened_ms = Time.get_ticks_msec()
	_style_sound()
	settings_layer.visible = true


func close_settings() -> void:
	settings_layer.visible = false


## Кнопка «Назад» Android: закрывает окно → возвращает на уровень выше → из кузни выходит из приложения.
func handle_back() -> String:
	if settings_layer.visible:
		close_settings()
		return "settings"
	if feed_layer.visible:
		close_feed()
		return "feed"
	match view:
		SceneView.Mode.LETTER:
			set_view(SceneView.Mode.MAIL)
			return "mail"
		SceneView.Mode.MAIL, SceneView.Mode.SHOP, SceneView.Mode.HOME:
			set_view(SceneView.Mode.FORGE)
			return "forge"
	game.save_game()
	get_tree().quit()
	return "quit"


## Касания комнаты: телевизор, кресло, проигрыватель; остальное выбирает покупку.
func home_tap(pos: Vector2) -> void:
	if view != SceneView.Mode.HOME or settings_layer.visible or _tap_blocked(pos):
		return
	if (home_root.get_child(0) as Control).get_global_rect().has_point(pos):
		return
	var id := scene.home_item_at(pos)
	if id == "" or game.home_level(id) < 1:
		return
	match id:
		"tv":
			scene.tv_on = not scene.tv_on
			audio.play_tick()
		"armchair":
			scene.smith_in_chair = not scene.smith_in_chair
			audio.play_tick()
		"player":
			if scene.player_on:
				scene.player_on = false
				audio.stop_melody()
			elif audio.play_melody():
				scene.player_on = true
			else:
				_toast("Звук выключен в настройках")
		"dog":
			pass
	scene.home_selected = id
	refresh_home()
