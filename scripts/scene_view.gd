class_name SceneView
extends Node2D
## Все фоновые сцены рисуются здесь из независимых PNG-слоёв.
## Координаты — в «пикселях арта»; вся сцена масштабируется целым числом экранных
## пикселей на пиксель арта с фильтром NEAREST (без размытия).

enum Mode { FORGE, MAIL, LETTER, SHOP, HOME }

const ART_W := 180.0
const FLOOR_Y := 164.0
const STRIKE_POINT := Vector2(101, 131)

var game: Node
var mode: int = Mode.FORGE
var vs := Vector2(540, 1080)        # размер вида в единицах
var unit_px := 1.0                  # экранных пикселей на единицу
var k := 3.0                        # единиц на пиксель арта
var shop_tab := "hammer"
var home_selected := "lamp"
var letter_id := ""

var _tex := {}
var _anim_start := -100000
var _disp_heat := 0.0
var _particles: Array = []
var _steam: Array = []
var _t := 0.0
var _last_t := 0.0
var _rows := 360.0                  # видимых строк арта по высоте (для режима 1:1)


func setup(g: Node) -> void:
	game = g
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


# ------------------------------------------------------------------ раскладка
func layout(view_size: Vector2, px_per_unit: float) -> void:
	vs = view_size
	unit_px = px_per_unit
	var cw := minf(vs.x, vs.y * 0.62)
	var n := maxi(1, int(floor(cw * unit_px / ART_W)))
	k = float(n) / unit_px
	_rows = vs.y / k
	queue_redraw()


func _snap(v: float) -> float:
	return roundf(v * unit_px) / unit_px


## Масштаб и смещение арта для текущего режима.
func cam() -> Dictionary:
	var ox := _snap((vs.x - ART_W * k) * 0.5)
	match mode:
		Mode.FORGE:
			var oy := _snap((_rows - 197.0) * 0.40 * k)
			return {"s": k, "org": Vector2(ox, oy)}
		Mode.MAIL:
			var s := k * 2.0
			return {"s": s, "org": Vector2(_snap(vs.x * 0.5 - 140.0 * s), _snap(56.0 - 52.0 * s))}
		Mode.HOME:
			return {"s": k, "org": Vector2(ox, _snap(vs.y * 0.05))}
		_:
			return {"s": k, "org": Vector2(ox, 0.0)}


func art_to_units(p: Vector2) -> Vector2:
	var c := cam()
	return c["org"] + p * float(c["s"])


func units_to_art(p: Vector2) -> Vector2:
	var c := cam()
	return (p - c["org"]) / float(c["s"])


func units_rect(r: Rect2) -> Rect2:
	var c := cam()
	return Rect2(c["org"] + r.position * float(c["s"]), r.size * float(c["s"]))


# ------------------------------------------------------------------ события
func on_hit(info: Dictionary) -> void:
	_anim_start = Time.get_ticks_msec()
	var n := 14 if info.get("rhythm", false) else 9
	if info.get("overheated", false):
		n = 4
	for i in n:
		var ang := randf_range(-PI * 0.95, -PI * 0.05)
		var sp := randf_range(30.0, 85.0)
		_particles.append({"p": STRIKE_POINT + Vector2(randf_range(-6, 6), 0), "v": Vector2(cos(ang), sin(ang)) * sp,
				"life": randf_range(0.25, 0.55), "age": 0.0, "big": randf() < 0.3})
	if info.get("overheat_started", false):
		for i in 8:
			_steam.append({"p": Vector2(randf_range(92, 120), 128), "age": -randf() * 0.4})


# ------------------------------------------------------------------ утилиты
func T(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load("res://art/%s.png" % name)
	return _tex[name]


func spr(name: String, x: float, y: float, mod := Color.WHITE) -> void:
	draw_texture(T(name), Vector2(x, y), mod)


func sprs(name: String, x: float, y: float, sc: float, mod := Color.WHITE) -> void:
	var t := T(name)
	draw_texture_rect(t, Rect2(x, y, t.get_width() * sc, t.get_height() * sc), false, mod)


func rc(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(x, y, w, h), c, true)


func tile(name: String, r: Rect2, mod := Color.WHITE) -> void:
	var t := T(name)
	var tw := float(t.get_width())
	var th := float(t.get_height())
	var x0 := floorf(r.position.x / tw) * tw
	var y0 := floorf(r.position.y / th) * th
	var big := Rect2(x0, y0, ceilf((r.end.x - x0) / tw) * tw, ceilf((r.end.y - y0) / th) * th)
	# обрезаем «ступеньку» через область рисования тайла целиком; границы закрываются соседними слоями
	draw_texture_rect(t, big, true, mod)


func vis() -> Rect2:
	var c := cam()
	var s: float = c["s"]
	var o: Vector2 = c["org"]
	return Rect2(-o.x / s - 2.0, -o.y / s - 2.0, vs.x / s + 4.0, vs.y / s + 4.0)


func glow(cx: float, cy: float, rx: float, ry: float, col: Color, bands := 4) -> void:
	# пиксельное свечение: вложенные эллипсы по строкам арта
	for b in bands:
		var f := 1.0 - float(b) / float(bands)
		var rxx := rx * f
		var ryy := ry * f
		var c := Color(col.r, col.g, col.b, col.a / float(bands))
		var y := -ryy
		while y <= ryy:
			var w := rxx * sqrt(maxf(0.0, 1.0 - (y * y) / (ryy * ryy)))
			if w >= 0.5:
				draw_rect(Rect2(floorf(cx - w), floorf(cy + y), ceilf(w * 2.0), 1.0), c, true)
			y += 1.0


func dashed(r: Rect2, col: Color) -> void:
	var step := 3.0
	var x := r.position.x
	while x < r.end.x:
		var w := minf(2.0, r.end.x - x)
		rc(x, r.position.y, w, 1, col)
		rc(x, r.end.y - 1, w, 1, col)
		x += step
	var y := r.position.y
	while y < r.end.y:
		var h := minf(2.0, r.end.y - y)
		rc(r.position.x, y, 1, h, col)
		rc(r.end.x - 1, y, 1, h, col)
		y += step


# ------------------------------------------------------------------ главный цикл
func _process(_d: float) -> void:
	var now_t := Time.get_ticks_msec() / 1000.0
	var dt := minf(now_t - _last_t, 0.05)
	_last_t = now_t
	_t = now_t
	# частицы
	for p in _particles:
		p["age"] += dt
		p["v"].y += 260.0 * dt
		p["p"] += p["v"] * dt
	_particles = _particles.filter(func(p): return p["age"] < p["life"])
	for s in _steam:
		s["age"] += dt
	_steam = _steam.filter(func(s): return s["age"] < 1.2)
	if game:
		_disp_heat = lerpf(_disp_heat, game.heat_ratio(), clampf(dt * 14.0, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	var c := cam()
	var s: float = c["s"]
	draw_set_transform(c["org"], 0.0, Vector2(s, s))
	match mode:
		Mode.FORGE:
			_draw_forge(true)
		Mode.MAIL:
			_draw_forge(false)
		Mode.LETTER:
			_draw_bench()
			_draw_letter()
		Mode.SHOP:
			_draw_bench()
			_draw_shop_item()
		Mode.HOME:
			_draw_home()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ================================================================== КУЗНЯ
func pose_name() -> String:
	var a := Time.get_ticks_msec() - _anim_start
	if a < 45:
		return "wind"
	if a < 120:
		return "strike"
	if a < 210:
		return "rebound"
	return "idle"


func _draw_forge(live: bool) -> void:
	var v := vis()
	var lamp_on: bool = game.home["lamp"]
	# --- стена
	tile("brick_tile", Rect2(v.position.x, v.position.y, v.size.x, v.size.y))
	# --- небо слева
	var sk := T("skyline")
	if v.position.x < 0.0:
		draw_texture_rect_region(sk, Rect2(v.position.x, 0, -v.position.x, 66), Rect2(0, 0, 1, 66))
	if v.position.y < 0.0:
		draw_texture_rect_region(sk, Rect2(0, v.position.y, 60, -v.position.y), Rect2(0, 0, 60, 1))
		if v.position.x < 0.0:
			draw_texture_rect_region(sk, Rect2(v.position.x, v.position.y, -v.position.x, -v.position.y), Rect2(0, 0, 1, 1))
	spr("skyline", 0, 0)
	# --- балкон, растения, окно
	spr("balcony", 6, 31)
	spr("plant_pot", 73, 27)
	spr("window_lit" if lamp_on else "window_dark", 99, 7)
	spr("window_sill", 93, 45)
	if lamp_on:
		glow(121, 28, 46, 34, Color(1.0, 0.62, 0.2, 0.16))
	spr("drainpipe", 163, 56)
	# --- пол
	tile("floor_tile", Rect2(v.position.x, FLOOR_Y, v.size.x, v.end.y - FLOOR_Y))
	rc(v.position.x, FLOOR_Y, v.size.x, 2, Color("#262648"))
	# --- гараж
	spr("garage_back", 27, 69)
	spr("tools_wall", 33, 98)
	rc(128, 150, 22, 14, Color("#2b3656"))
	rc(128, 150, 22, 2, Color("#5f74a0"))
	spr("furnace_%d" % (int(_t * 4.0) % 2), 129, 117)
	glow(139, 140, 18, 14, Color(1.0, 0.45, 0.1, 0.18))
	spr("column", 26, 70)
	spr("column", 146, 70)
	spr("column", 6, 70)
	spr("beam", 6, 56)
	spr("brace_l", 33, 71)
	spr("brace_r", 123, 71)
	spr("plant_hang", 55, 28)
	spr("lamp_hang", 72, 58)
	# --- почтовый ящик
	var bob := 0.0
	spr("mailbox", 155, 92)
	if game.unseen_count() > 0:
		bob = floorf(sin(_t * 5.0) * 0.99 + 0.5)
		spr("envelope", 157, 87 + bob)
		spr("red_dot", 168, 87 + bob)
	# --- крыльцо
	spr("crates", 153, 137)
	spr("plant_box", 2, 128)
	if game.home["bowl"]:
		spr("dog_%d" % (int(_t * 2.2) % 2), 136, 166)
	_draw_parts()
	# --- персонаж, молот, наковальня
	var pose := pose_name() if live else "idle"
	var lean := Vector2(1, 1) if pose == "strike" else Vector2.ZERO
	var heat := _disp_heat
	var over: bool = game.is_overheated()
	spr("character_body", 35 + lean.x, 89 + lean.y)
	var hmod := Color(1, 1, 1)
	if game.lv["hammer"] > 0:
		hmod = Color(1.08, 1.12, 1.3)
	spr("arm_" + pose, 35 + 30 + lean.x, 89 - 7 + lean.y, hmod)
	var bump := 1.0 if (pose == "strike") else 0.0
	var amod := Color(1.0, 1.0 - 0.30 * heat, 1.0 - 0.45 * heat)
	spr("anvil_%d" % (1 if game.lv["anvil"] > 0 else 0), 77, 133 + bump, amod)
	# краснеющий край наковальни
	if heat > 0.05:
		var ec := Color(1.0, 0.25, 0.1, minf(0.9, heat * heat * 1.1 + 0.1))
		rc(91, 135 + bump, 34, 1, ec)
		rc(78, 138 + bump, 14, 1, Color(ec.r, ec.g, ec.b, ec.a * 0.7))
		rc(121, 136 + bump, 6, 1, Color(ec.r, ec.g, ec.b, ec.a * 0.7))
	# заготовка
	var wmod := Color(1.0, 1.0 - 0.25 * heat, 1.0 - 0.55 * heat)
	if over:
		wmod = Color(0.8, 0.25, 0.15)
	spr("workpiece", 90, 131 + bump, wmod)
	glow(101, 134, 26 + 8 * heat, 10 + 4 * heat, Color(1.0, 0.5, 0.15, 0.10 + 0.20 * heat), 3)
	if live:
		_draw_forge_fx(pose, over)
	# свет лампы
	var cone := PackedVector2Array([Vector2(82, 80), Vector2(98, 80), Vector2(142, 166), Vector2(40, 166)])
	draw_colored_polygon(cone, Color(0.75, 1.0, 0.9, 0.055))
	var cone2 := PackedVector2Array([Vector2(86, 82), Vector2(94, 82), Vector2(120, 166), Vector2(62, 166)])
	draw_colored_polygon(cone2, Color(0.75, 1.0, 0.9, 0.05))
	# затемнение вечера и мягкое виньетирование снизу
	if not live:
		pass


func _draw_parts() -> void:
	var pr: Dictionary = game.order_progress()
	if pr.is_empty():
		return
	var done: int = pr["done"]
	var part: String = pr["part"]
	var slots := {
		"hinge": [Vector2(129, 152), Vector2(129, 159)],
		"handle": [Vector2(131, 156)],
		"hook": [Vector2(129, 154), Vector2(139, 154), Vector2(149, 154)],
	}
	var arr: Array = slots[part]
	for i in mini(done, arr.size()):
		var p: Vector2 = arr[i]
		spr("part_" + part, p.x, p.y)


func _draw_forge_fx(pose: String, over: bool) -> void:
	# взмах
	if pose == "wind" or pose == "strike":
		spr("swoosh", 93, 109, Color(1, 1, 1, 0.8))
	# вспышка контакта
	var a := Time.get_ticks_msec() - _anim_start
	if a >= 40 and a < 110:
		var f := Color(1.0, 0.95, 0.6, 0.95)
		rc(99, 129, 5, 3, f)
		rc(101, 126, 1, 9, f)
		rc(94, 131, 15, 1, Color(1, 0.8, 0.3, 0.8))
	# искры
	for p in _particles:
		var life: float = 1.0 - p["age"] / p["life"]
		var col := Color("#fff1a8") if life > 0.6 else (Color("#ffc94a") if life > 0.3 else Color("#ff8a1e"))
		var sz := 2.0 if p["big"] else 1.0
		rc(floorf(p["p"].x), floorf(p["p"].y), sz, sz, col)
	# шкала перегрева
	spr("gauge_frame", 137, 88)
	var inner := 28.0
	var rows := roundf(_disp_heat * inner)
	if rows > 0.0:
		var col := Color("#ffb03a")
		if _disp_heat > 0.8:
			col = Color("#ff3a2a")
		elif _disp_heat > 0.5:
			col = Color("#ff7a2a")
		if over and int(_t * 8.0) % 2 == 0:
			col = Color("#ffd0b0")
		rc(140, 90 + (inner - rows), 4, rows, col)
		rc(140, 90 + (inner - rows), 1, rows, Color(1, 1, 1, 0.25))
	# пар при перегреве
	for s in _steam:
		if s["age"] < 0.0:
			continue
		var y: float = s["p"].y - s["age"] * 30.0
		var al := clampf(1.0 - s["age"] / 1.2, 0.0, 1.0) * 0.55
		rc(floorf(s["p"].x + sin(s["age"] * 6.0 + s["p"].x) * 2.0), floorf(y), 3, 3, Color(0.8, 0.86, 1.0, al))


# ================================================================== ВЕРСТАК (письмо и мастерская)
func _bench_y() -> float:
	return _rows * 0.575


func _draw_bench() -> void:
	var v := vis()
	var by := _bench_y()
	tile("brick_tile", Rect2(v.position.x, v.position.y, v.size.x, v.size.y), Color(0.34, 0.37, 0.62))
	# верхняя тьма для читаемости шапки
	rc(v.position.x, v.position.y, v.size.x, 40, Color(0.03, 0.05, 0.16, 0.55))
	# полки и инструмент на стене
	spr("tools_wall", 6, by - 118)
	spr("shelf_boxes", 4, by - 154)
	spr("shelf_boxes", 112, by - 130)
	spr("plant_pot", 150, by - 160)
	# лампа и конус света
	spr("lamp_hang", 72, 10)
	draw_colored_polygon(PackedVector2Array([Vector2(82, 36), Vector2(98, 36), Vector2(160, by), Vector2(20, by)]),
			Color(1.0, 0.92, 0.6, 0.07))
	draw_colored_polygon(PackedVector2Array([Vector2(86, 36), Vector2(94, 36), Vector2(130, by), Vector2(50, by)]),
			Color(1.0, 0.92, 0.6, 0.06))
	# верстак
	rc(v.position.x, by - 3, v.size.x, 4, Color("#33201a"))
	tile("wood_tile", Rect2(v.position.x, by, v.size.x, v.end.y - by))
	rc(v.position.x, by, v.size.x, 1, Color("#c98b4e"))


func letter_paper_rect() -> Rect2:
	return Rect2(26, _bench_y() - 142, 128, 150)


func _draw_letter() -> void:
	var by := _bench_y()
	var pr := letter_paper_rect()
	spr("paper", pr.position.x, pr.position.y)
	spr("inkwell", 4, by + 2)
	spr("quill", 10, by - 40)
	spr("mug", 148, by - 10)
	# эскиз
	if letter_id != "":
		var l := Cfg.letter(letter_id)
		var sk: String = {"hinge": "hinge", "handle": "handle", "hook": "hooks"}[l["part"]]
		var t := T("sketch_" + sk)
		var cx := pr.position.x + (pr.size.x - t.get_width()) * 0.5
		if sk == "hinge":
			for i in int(l["count"]):
				draw_texture(t, Vector2(cx, pr.position.y + 14 + i * 20))
		else:
			draw_texture(t, Vector2(cx, pr.position.y + 22))
	# пар от кружки
	var ph := fmod(_t * 8.0, 12.0)
	rc(153, by - 14 - ph, 1, 3, Color(1, 1, 1, 0.35 * (1.0 - ph / 12.0)))


func _draw_shop_item() -> void:
	var by := _bench_y()
	match shop_tab:
		"anvil":
			var lvl := 1 if game.lv["anvil"] > 0 else 0
			sprs("anvil_%d" % lvl, 40, by - 64, 2.0)
			# искры над наковальней — как на макете
			for i in 9:
				var ph := fmod(_t * 0.9 + i * 0.37, 1.0)
				rc(60 + (i * 17) % 70, by - 78 - ph * 20, 1, 1, Color("#ffc94a", 1.0 - ph))
		"hammer":
			sprs("hammer_item", 40, by - 34, 2.0, Color(1.08, 1.12, 1.3) if game.lv["hammer"] > 0 else Color.WHITE)
			sprs("anvil_0", 44, by - 14, 1.0, Color(0.7, 0.7, 0.8))
		"mastery":
			sprs("character_body", 20, by - 150, 2.0)
			sprs("arm_idle", 20 + 60, by - 150 - 14, 2.0)


# ================================================================== ДОМ
const HOME_RECTS := {
	"lamp": Rect2(144, 140, 30, 54),
	"plant": Rect2(12, 108, 34, 32),
	"bowl": Rect2(128, 180, 24, 14),
}


func home_item_at(units: Vector2) -> String:
	var a := units_to_art(units)
	for id in ["lamp", "plant", "bowl"]:
		if HOME_RECTS[id].grow(4).has_point(a):
			return id
	return ""


func _draw_home() -> void:
	var v := vis()
	var lamp_on: bool = game.home["lamp"]
	# ночное небо
	for i in 12:
		var f := float(i) / 11.0
		rc(v.position.x, v.position.y + v.size.y * f / 1.0 * 0.0 + i * (v.size.y / 12.0), v.size.x, v.size.y / 12.0 + 1.0,
				Color(0.05 + 0.04 * (1 - f), 0.09 + 0.07 * (1 - f), 0.28 + 0.2 * (1 - f)))
	for st in [Vector2(16, 12), Vector2(40, 30), Vector2(150, 18), Vector2(170, 38), Vector2(120, 8), Vector2(8, 46)]:
		rc(st.x, st.y, 1, 1, Color(1, 1, 1, 0.6))
	# силуэты города по углам
	for b in [Rect2(-30, 30, 22, 120), Rect2(-8, 48, 14, 100), Rect2(176, 40, 18, 110), Rect2(190, 22, 20, 130)]:
		rc(b.position.x, b.position.y, b.size.x, b.size.y, Color("#0f1a4a"))
	for wy in range(60, 150, 9):
		rc(-4, wy, 2, 3, Color("#e6f0c0", 0.7))
		rc(180, wy + 3, 2, 3, Color("#7ee8c0", 0.7))
	# крыша
	draw_colored_polygon(PackedVector2Array([Vector2(-2, 66), Vector2(90, 0), Vector2(182, 66)]), Color("#252f5a"))
	draw_colored_polygon(PackedVector2Array([Vector2(8, 66), Vector2(90, 9), Vector2(172, 66)]), Color("#2c3560"))
	draw_line(Vector2(-2, 66), Vector2(90, 0), Color("#5f74a0"), 2.0)
	draw_line(Vector2(182, 66), Vector2(90, 0), Color("#5f74a0"), 2.0)
	for rx in [30.0, 60.0, 120.0, 150.0]:
		draw_line(Vector2(90, 9), Vector2(rx, 66), Color("#6a4a3a"), 1.0)
	# комната
	tile("brick_tile", Rect2(6, 66, 168, 128), Color(0.36, 0.40, 0.62))
	rc(6, 64, 168, 5, Color("#583822"))
	rc(6, 64, 168, 1, Color("#a56d3c"))
	rc(6, 66, 3, 128, Color("#1b2238"))
	rc(171, 66, 3, 128, Color("#1b2238"))
	spr("room_window", 68, 82)
	spr("pic_frame", 122, 86)
	spr("room_lamp", 76, 69)
	spr("plant_hang", 10, 70)
	spr("shelf_unit", 14, 106)
	spr("floor_plant", 6, 164)
	if game.home["plant"]:
		spr("shelf_plant", 21, 107 + 21 - 3)
	spr("sofa", 46, 160)
	spr("rug", 56, 188)
	spr("table", 82, 172)
	# пол комнаты
	tile("wood_tile", Rect2(6, 190, 168, 12), Color(0.9, 0.85, 0.95))
	rc(6, 190, 168, 1, Color("#c98b4e"))
	# миска
	if game.home["bowl"]:
		spr("bowl", 130, 184)
	# торшер
	if game.home["lamp"]:
		spr("floor_lamp", 150, 148)
	# перекрытие и гараж внизу
	rc(6, 200, 168, 7, Color("#33201a"))
	rc(6, 200, 168, 1, Color("#7a4f2e"))
	rc(6, 207, 168, 62, Color("#0e1430"))
	draw_texture_rect_region(T("garage_back"), Rect2(28, 207, 124, 62), Rect2(0, 0, 124, 62))
	spr("tools_wall", 34, 214)
	rc(128, 252, 22, 17, Color("#2b3656"))
	spr("furnace_%d" % (int(_t * 4.0) % 2), 126, 224)
	rc(24, 207, 6, 62, Color("#2f3b5e"))
	rc(150, 207, 6, 62, Color("#2f3b5e"))
	spr("lamp_hang", 72, 200)
	glow(90, 232, 30, 20, Color(0.7, 1.0, 0.9, 0.10))
	rc(6, 269, 168, 3, Color("#1b2238"))
	# свет и ночь в комнате
	if lamp_on:
		glow(159, 160, 44, 34, Color(1.0, 0.65, 0.2, 0.26), 5)
		glow(90, 120, 80, 50, Color(1.0, 0.7, 0.3, 0.07), 3)
	else:
		rc(8, 66, 164, 124, Color(0.02, 0.04, 0.16, 0.46))
	# предметы «на месте до покупки» — призрак и пунктир
	_home_ghost("lamp", "floor_lamp", Vector2(150, 148), lamp_on)
	_home_ghost("plant", "shelf_plant", Vector2(21, 125), game.home["plant"])
	_home_ghost("bowl", "bowl", Vector2(130, 184), game.home["bowl"])


func _home_ghost(id: String, sprite: String, pos: Vector2, owned: bool) -> void:
	if owned:
		return
	var sel: bool = (home_selected == id)
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	spr(sprite, pos.x, pos.y, Color(1, 1, 1, 0.32 + (0.18 * pulse if sel else 0.0)))
	var col := Color("#ffd266") if sel else Color(0.75, 0.82, 1.0, 0.55)
	dashed(HOME_RECTS[id], col)
