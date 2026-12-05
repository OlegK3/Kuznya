class_name SceneView
extends Node2D
## Все сцены рисуются здесь из независимых PNG-слоёв.
## Мир — 720 «пикселей арта» по ширине (раньше 180). Экранный масштаб кратен 1/4
## физического пикселя (на 1080 px — ровно 1,5), фильтр NEAREST: края остаются ступенчатыми.
## Текст в сцене не рисуется: подписи делает UI штатным шрифтом.

enum Mode { FORGE, MAIL, LETTER, SHOP, HOME }

const ART_W := 720.0
const BASE_Y := 668.0                    # общая опора: ноги кузнеца, основание наковальни
const FLOOR_Y := 656.0
const SMITH_X := 90.0
const ANVIL_X := 300.0
const MAILBOX_RECT := Rect2(592, 328, 112, 144)

# Уголок пса в кузне (точки опоры — низ предмета). Калитка справа: пёс идёт слева направо к ней и обратно.
const GATE_POS := Vector2(612, 836)
const F_BED := Vector2(440, 812)
const F_BOWL := Vector2(290, 816)
const F_BAG := Vector2(196, 810)
const F_TREAT := Vector2(352, 826)
const F_DOG_BOWL_X := 345.0
# Уголок пса и предметы в комнате
const H_BED := Vector2(440, 768)
const H_BOWL := Vector2(518, 772)
const H_BAG := Vector2(104, 782)
const H_TREAT := Vector2(480, 782)
const H_RUG := Vector2(440, 772)
const H_TV := Vector2(250, 772)
const H_CHAIR := Vector2(334, 772)
const H_PLAYER := Vector2(588, 772)

var game: Node
var mode: int = Mode.FORGE
var vs := Vector2(540, 1080)
var unit_px := 1.0
var k := 0.75                            # единиц UI на пиксель арта
var shop_tab := "hammer"
var home_selected := "light"
var letter_id := ""
var preview_home := true                 # показывать в комнате призрак следующей ступени

var _tex := {}
var _anim_start := -100000
var _disp_heat := 0.0
var _particles: Array = []
var _steam: Array = []
var _t := 0.0
var _rows := 1440.0
var _base_xf := Transform2D()
var _sol_cache := {}

# --- собака (визуальное состояние) ---
var tv_on := false                       # телевизор в комнате (тап)
var player_on := false                   # проигрыватель (тап)
var smith_in_chair := true               # кузнец сидит в кресле
var _gate_t0 := -100.0                   # начало анимации калитки
var _gate_hold := 0.0
var _visit_t0 := -100.0                  # первый приход щенка в проходе
var _visit_wait := 0.0
var dog_mode := "away"                   # away | bed | to_bowl | at_bowl | to_bed | leaving | coming
var dog_x := -200.0
var dog_wait := 0.0
var _bark_t := -10.0
var _dog_init := false
var _was_gone := false


func setup(g: Node) -> void:
	game = g
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sync_dog(true)


# ------------------------------------------------------------------ раскладка
func layout(view_size: Vector2, px_per_unit: float) -> void:
	vs = view_size
	unit_px = px_per_unit
	var cw := minf(vs.x, vs.y * 0.62)
	# шаг масштаба 1/4 физического пикселя: края остаются ровными, поля минимальны
	var phys := floorf(cw * unit_px / ART_W * 4.0) / 4.0
	phys = maxf(phys, 0.5)
	k = phys / unit_px
	_rows = vs.y / k
	queue_redraw()


func _snap(v: float) -> float:
	return roundf(v * unit_px) / unit_px


func cam() -> Dictionary:
	var ox := _snap((vs.x - ART_W * k) * 0.5)
	match mode:
		Mode.FORGE:
			var oy := _snap((_rows - 800.0) * 0.40 * k)
			return {"s": k, "org": Vector2(ox, oy)}
		Mode.MAIL:
			var s := k * 2.0
			return {"s": s, "org": Vector2(_snap(vs.x * 0.5 - 560.0 * s), _snap(56.0 - 208.0 * s))}
		Mode.HOME:
			return {"s": k, "org": Vector2(ox, _snap(vs.y * 0.045))}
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
	## Один тап — один удар: анимация перезапускается, а контакт (искры, тряска, звук) наступает в кадре strike.
	_anim_start = Time.get_ticks_msec()
	_contacts.append({"at": _anim_start + WIND_MS, "info": info})


func _run_contacts() -> void:
	var now := Time.get_ticks_msec()
	var rest: Array = []
	for c in _contacts:
		if now >= int(c["at"]):
			_do_contact(c["info"])
		else:
			rest.append(c)
	_contacts = rest


func _do_contact(info: Dictionary) -> void:
	_contact_ms = Time.get_ticks_msec()
	var T := strike_point()
	var n := 14 if info.get("rhythm", false) else 9
	for i in n:
		var ang := randf_range(-PI * 0.95, -PI * 0.05)
		var sp := randf_range(120.0, 340.0)
		_particles.append({"p": T + Vector2(randf_range(-20, 20), 0), "v": Vector2(cos(ang), sin(ang)) * sp,
				"life": randf_range(0.25, 0.55), "age": 0.0, "big": randf() < 0.3})
	if info.get("overheat_started", false):
		for i in 8:
			_steam.append({"p": Vector2(T.x + randf_range(-40, 40), T.y - 30), "age": -randf() * 0.4})
	contact.emit(info)


func bark() -> bool:
	## Лай разрешён только пока пёс виден; наложение ограничено паузой 0,6 с.
	if not dog_visible():
		return false
	var t := Time.get_ticks_msec() / 1000.0
	if t - _bark_t < 0.6:
		return false
	_bark_t = t
	return true


# ------------------------------------------------------------------ утилиты
func T(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load("res://art/%s.png" % name)
	return _tex[name]


func spr(name: String, x: float, y: float, mod := Color.WHITE) -> void:
	draw_texture(T(name), Vector2(x, y), mod)


func spr_a(name: String, anchor: Vector2, at: Vector2, mod := Color.WHITE) -> void:
	## Спрайт по точке опоры (anchor — точка в самом спрайте).
	draw_texture(T(name), at - anchor, mod)


func rc(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(x, y, w, h), c, true)


func tile(name: String, r: Rect2, mod := Color.WHITE) -> void:
	var t := T(name)
	var tw := float(t.get_width())
	var th := float(t.get_height())
	var x0 := floorf(r.position.x / tw) * tw
	var y0 := floorf(r.position.y / th) * th
	var big := Rect2(x0, y0, ceilf((r.end.x - x0) / tw) * tw, ceilf((r.end.y - y0) / th) * th)
	draw_texture_rect(t, big, true, mod)


func vis() -> Rect2:
	var c := cam()
	var s: float = c["s"]
	var o: Vector2 = c["org"]
	return Rect2(-o.x / s - 2.0, -o.y / s - 2.0, vs.x / s + 4.0, vs.y / s + 4.0)


func glow(cx: float, cy: float, rx: float, ry: float, col: Color, bands := 4) -> void:
	for b in bands:
		var f := 1.0 - float(b) / float(bands)
		var rxx := rx * f
		var ryy := ry * f
		var c := Color(col.r, col.g, col.b, col.a / float(bands))
		var y := -ryy
		while y <= ryy:
			var w := rxx * sqrt(maxf(0.0, 1.0 - (y * y) / (ryy * ryy)))
			if w >= 0.5:
				draw_rect(Rect2(floorf(cx - w), floorf(cy + y), ceilf(w * 2.0), 2.0), c, true)
			y += 2.0


func dashed(r: Rect2, col: Color) -> void:
	var step := 12.0
	var x := r.position.x
	while x < r.end.x:
		var w := minf(8.0, r.end.x - x)
		rc(x, r.position.y, w, 3, col)
		rc(x, r.end.y - 3, w, 3, col)
		x += step
	var y := r.position.y
	while y < r.end.y:
		var h := minf(8.0, r.end.y - y)
		rc(r.position.x, y, 3, h, col)
		rc(r.end.x - 3, y, 3, h, col)
		y += step


func _xf(pos: Vector2, rot: float, sc := 1.0) -> void:
	draw_set_transform_matrix(_base_xf * Transform2D(rot, Vector2(sc, sc), 0.0, pos))


func _xf_base() -> void:
	draw_set_transform_matrix(_base_xf)


# ------------------------------------------------------------------ главный цикл
func _process(d: float) -> void:
	var dt := minf(d, 0.05)
	_t = Time.get_ticks_msec() / 1000.0
	for p in _particles:
		p["age"] += dt
		p["v"].y += 1000.0 * dt
		p["p"] += p["v"] * dt
	_particles = _particles.filter(func(p): return p["age"] < p["life"])
	_run_contacts()
	for s in _steam:
		s["age"] += dt
	_steam = _steam.filter(func(s): return s["age"] < 1.2)
	if game:
		_disp_heat = lerpf(_disp_heat, game.heat_ratio(), clampf(dt * 14.0, 0.0, 1.0))
		_sync_dog(false)
		_move_dog(dt)
		_update_visit()
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	var c := cam()
	var s: float = c["s"]
	_base_xf = Transform2D(Vector2(s, 0), Vector2(0, s), c["org"])
	draw_set_transform_matrix(_base_xf)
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
			_draw_shop_items()
		Mode.HOME:
			_draw_home()
	draw_set_transform_matrix(Transform2D())


# ================================================================== СОБАКА: состояние
func dog_present_state() -> String:
	return game.dog_state() if game else "none"


func _sync_dog(first: bool) -> void:
	var st: String = game.dog_state()
	if st == "none":
		dog_mode = "away"
		_dog_init = false
		_was_gone = false
		return
	if not _dog_init:
		_dog_init = true
		if st == "gone":
			dog_mode = "away"
			_was_gone = true
		elif st == "hungry":
			dog_mode = "at_bowl"
			dog_x = F_DOG_BOWL_X
		else:
			dog_mode = "bed"
			dog_x = F_BED.x
		return
	match st:
		"fed":
			if _was_gone or dog_mode == "away" or dog_mode == "leaving":
				if dog_mode != "coming":
					dog_mode = "coming"
					dog_x = _gate_x()
					gate_open_for(3.2)
			elif dog_mode == "to_bowl" or dog_mode == "at_bowl":
				# покормили: пёс ест у миски, затем идёт на лежанку
				if dog_mode == "to_bowl" or dog_wait <= 0.0:
					dog_mode = "at_bowl"
					dog_wait = 1.8
			_was_gone = false
		"hungry":
			if dog_mode in ["bed", "to_bed", "coming"]:
				dog_mode = "to_bowl"
		"gone":
			if dog_mode != "away" and dog_mode != "leaving":
				dog_mode = "leaving"
				gate_open_for(3.2)
			_was_gone = true


func _move_dog(dt: float) -> void:
	var v := 240.0 * dt
	match dog_mode:
		"to_bowl":
			dog_x = move_toward(dog_x, F_DOG_BOWL_X, v)
			if absf(dog_x - F_DOG_BOWL_X) < 1.0:
				dog_mode = "at_bowl"
				dog_wait = 0.0
		"coming":
			dog_x = move_toward(dog_x, F_DOG_BOWL_X, v)
			if absf(dog_x - F_DOG_BOWL_X) < 1.0:
				dog_mode = "at_bowl"
				dog_wait = 1.8
		"at_bowl":
			if game.dog_state() == "fed":
				dog_wait -= dt
				if dog_wait <= 0.0:
					dog_mode = "to_bed"
		"to_bed":
			dog_x = move_toward(dog_x, F_BED.x, v)
			if absf(dog_x - F_BED.x) < 1.0:
				dog_mode = "bed"
		"leaving":
			# уходит через калитку
			var gx := GATE_POS.x if game.yard_has("gate") else 900.0
			dog_x = move_toward(dog_x, gx + 30.0, v)
			if dog_x >= gx + 29.0:
				dog_mode = "away"


func dog_visible() -> bool:
	if mode == Mode.HOME:
		return game.dog_state() in ["fed", "hungry"]
	return dog_mode != "away" and game.dog_state() != "none"


func _bed_feet_offset(tier: int) -> float:
	return [10.0, 14.0, 22.0, 38.0][clampi(tier, 1, 4) - 1]


func dog_age() -> int:
	return game.dog_age() if game else 0


## Ест ли пёс сейчас (в кадре eat миска нарисована самим кадром, отдельную прячем).
func dog_eating() -> bool:
	if game == null or not dog_visible() or game.dog_state() != "fed":
		return false
	if mode == Mode.HOME:
		return game.dog_t < 1.8
	return mode != Mode.HOME and dog_mode == "at_bowl"


func _home_dog_spot() -> Vector2:
	var tier := Cfg.home_tier(game.home_level("dog"))
	if game.home_level("rug") >= 1 and tier < 3:          # лежанки ещё нет — пёс выбирает ковёр
		return Vector2(H_RUG.x, H_RUG.y - 4.0)
	return Vector2(H_BED.x, H_BED.y - _bed_feet_offset(tier))


## Состояние для рисования: {pose, flip, pos(опора), key}
func _dog_draw() -> Dictionary:
	var lvl: int = game.home_level("dog")
	var tier := Cfg.home_tier(lvl)
	var pose := "idle"
	var flip := false
	var pos := Vector2(dog_x, F_BED.y)
	var barking := (_t - _bark_t) < 0.7
	var wag := "wag1" if int(_t * 3.0) % 2 == 0 else "wag2"
	var walk := "walk1" if int(_t * 6.0) % 2 == 0 else "walk2"
	if mode == Mode.HOME:
		var hungry: bool = game.dog_state() == "hungry"
		if hungry:
			pos = Vector2(H_BOWL.x + 58.0, H_BOWL.y)
			pose = "hungry"
		elif dog_eating():
			pos = H_BOWL
			pose = "eat"
			flip = false
		else:
			pos = _home_dog_spot()
			pose = "sleep" if fmod(_t, 16.0) > 6.0 else wag
		if barking and not hungry:
			pose = "bark" if int((_t - _bark_t) * 7.0) % 2 == 0 else "idle"
		return {"pose": pose, "flip": flip, "pos": pos}
	match dog_mode:
		"bed":
			pos = Vector2(F_BED.x, F_BED.y - _bed_feet_offset(tier))
			pose = "sleep" if fmod(_t, 16.0) > 6.0 else wag
		"to_bowl", "coming":
			pos = Vector2(dog_x, F_BED.y + 4.0 - absf(sin(_t * 10.0)) * 3.0)
			pose = walk
		"at_bowl":
			if dog_eating():
				pos = F_BOWL
				pose = "eat"
			else:
				pos = Vector2(F_DOG_BOWL_X, F_BED.y + 4.0)
				pose = "hungry" if game.dog_state() == "hungry" else "idle"
		"to_bed":
			pos = Vector2(dog_x, F_BED.y + 4.0 - absf(sin(_t * 10.0)) * 3.0)
			pose = walk
			flip = true
		"leaving":
			pos = Vector2(dog_x, F_BED.y + 4.0 - absf(sin(_t * 10.0)) * 3.0)
			pose = walk
			flip = true
	if barking and dog_mode in ["bed", "at_bowl"] and pose != "eat":
		var ph := int((_t - _bark_t) * 7.0) % 2
		pose = "bark" if ph == 0 else "idle"
		pos.y -= 4.0 if ph == 0 else 0.0
	return {"pose": pose, "flip": flip, "pos": pos}


func _dog_key(d: Dictionary) -> String:
	return "dg%d_%s%s" % [dog_age(), d["pose"], "_r" if d["flip"] else ""]


func dog_rect_art() -> Rect2:
	if not dog_visible():
		return Rect2()
	var d := _dog_draw()
	var m: Dictionary = ArtMeta.M[_dog_key(d)]
	var a: Vector2 = m["anchor"]
	var sz: Vector2 = m["size"]
	return Rect2(d["pos"] - a, sz)


func bowl_rect_art() -> Rect2:
	if game.home_level("dog") < 1:
		return Rect2()
	var m: Dictionary = ArtMeta.M["bowl_empty"]
	var sz: Vector2 = m["size"]
	var anchor := H_BOWL if mode == Mode.HOME else F_BOWL
	return Rect2(anchor - Vector2(sz.x * 0.5, sz.y), sz).grow(14.0)


func dog_bubble_units() -> Vector2:
	var r := dog_rect_art()
	if r.size == Vector2.ZERO:
		r = bowl_rect_art()
	return art_to_units(Vector2(r.position.x + r.size.x * 0.5, r.position.y - 6.0))


func _draw_dog() -> void:
	if not dog_visible():
		return
	var d := _dog_draw()
	var key := _dog_key(d)
	var a: Vector2 = ArtMeta.M[key]["anchor"]
	var p: Vector2 = d["pos"]
	if d["pose"] != "eat":
		var w: float = float(ArtMeta.M[key]["size"].x)
		rc(p.x - w * 0.4, p.y - 4, w * 0.8, 6, Color(0, 0, 0, 0.22))
	spr_a(key, a, p)


func _draw_dog_corner(bed: Vector2, bowl: Vector2, bag: Vector2, treat: Vector2, level: int, alpha: float,
		bowl_is_full: bool) -> void:
	if level < 1:
		return
	var m := Color(1, 1, 1, alpha)
	var tier := Cfg.home_tier(level)
	var bm: Dictionary = ArtMeta.M["bed_t%d" % tier]
	var ba: Vector2 = bm["anchor"]
	spr_a("bed_t%d" % tier, ba, bed, m)
	var bsz: Vector2 = bm["size"]
	var top := bed.y - bsz.y
	if level >= 3:      # бирка с лапкой
		var tx := bed.x - 56.0
		rc(tx, bed.y - 20, 18, 14, Color("#8a5a2e", alpha))
		rc(tx + 2, bed.y - 18, 14, 10, Color("#d8a860", alpha))
		rc(tx + 6, bed.y - 15, 6, 5, Color("#5a3a1a", alpha))
	if level >= 5 and tier < 4:   # подушка
		var py := top + (6.0 if tier == 3 else 0.0)
		rc(bed.x - 50, py + 10, 42, 22, Color("#e8dcc0", alpha))
		rc(bed.x - 50, py + 10, 42, 4, Color("#fff4dc", alpha))
		rc(bed.x - 50, py + 28, 42, 4, Color("#b9a888", alpha))
	if level >= 8 and tier < 4:   # плед
		rc(bed.x + 8, top + 14, 48, 28, Color("#4f7a5a", alpha))
		for i in 4:
			rc(bed.x + 8 + i * 12, top + 14, 4, 28, Color("#7fa888", alpha))
		rc(bed.x + 8, top + 26, 48, 4, Color("#35574a", alpha))
	var bowl_m := Color(1, 1, 1, alpha)
	var bn := "bowl_full" if bowl_is_full else "bowl_empty"
	if alpha < 0.99 or not dog_eating():
		spr_a(bn, ArtMeta.M[bn]["anchor"], bowl, bowl_m)
	if level >= 2:
		spr_a("food_bag", ArtMeta.M["food_bag"]["anchor"], bag, m)
	if level >= 6:
		spr_a("treat", ArtMeta.M["treat"]["anchor"], treat, m)
	if level >= 9:
		spr_a("treat", ArtMeta.M["treat"]["anchor"], treat + Vector2(40, 4), m)
		rc(bed.x + 40, bed.y - 12, 24, 6, Color("#d8a860", alpha))     # тканевая бирка


# ================================================================== ОБЪЕКТЫ: молот, наковальня, кузнец
const SMITH_OX := -75.0                  # левый край холста кадров кузнеца (мир)
const WIND_MS := 50                      # длительность кадров анимации
const STRIKE_MS := 130
const REBOUND_MS := 220
const POSE_PSI := {"idle": 95.0, "wind": -105.0, "rebound": -25.0}   # куда смотрит боёк от хвата, градусы
signal contact(info: Dictionary)
var _contacts: Array = []                # отложенные контакты: {at, info}
var _contact_ms := -10000


func _smith_origin(_tier: int) -> Vector2:
	return Vector2(SMITH_OX, BASE_Y - float(ArtMeta.M["smithf_t1_idle"]["feet"]))


func smith_grip(st: int, pose: String) -> Vector2:
	return _smith_origin(st) + Vector2(ArtMeta.M["smithf_t%d_%s" % [st, pose]]["grip"])


## Решение удара: x наковальни подбирается так, чтобы боёк молота встал на её рабочую точку
## при хвате кулака в кадре strike.
func _solve(st: int, ht: int, at: int) -> Dictionary:
	var key := "%d_%d_%d" % [st, ht, at]
	if _sol_cache.has(key):
		return _sol_cache[key]
	var hm: Dictionary = ArtMeta.M["hammer_t%d" % ht]
	var am: Dictionary = ArtMeta.M["anvil_t%d" % at]
	var hand := smith_grip(st, "strike")
	var gl: float = (Vector2(hm["face"]) - Vector2(hm["grip"])).length()
	var slide := 0.0
	var gdelta := Vector2.ZERO
	var wy: float = BASE_Y - float(am["size"].y) + float(am["work"].y)
	var dy := wy - hand.y
	if dy > gl - 0.5:
		# кулак ниже обычного хвата не опустить: сдвигаем хват к торцу рукояти
		var u := (Vector2(hm["grip"]) - Vector2(hm["butt"])).normalized()
		var lo := 0.0
		var hi := (Vector2(hm["grip"]) - Vector2(hm["butt"])).length() * 0.9
		for i in 24:
			var mid := (lo + hi) * 0.5
			if (Vector2(hm["face"]) - (Vector2(hm["grip"]) - u * mid)).length() < dy + 0.5:
				lo = mid
			else:
				hi = mid
		slide = hi
		gdelta = -u * slide
		gl = (Vector2(hm["face"]) - (Vector2(hm["grip"]) + gdelta)).length()
	var dx := sqrt(maxf(0.0, gl * gl - dy * dy))
	var wx := hand.x + dx
	var tp := Vector2(wx, wy)
	var psi := (tp - hand).angle()
	var res := {"hand": hand, "T": tp, "anvil_x": wx - float(am["work"].x), "psi": psi, "gl": gl, "dy": dy, "gdelta": gdelta,
			"err": (hand + Vector2.from_angle(psi) * gl - tp).length() + maxf(0.0, dy - gl)}
	_sol_cache[key] = res
	return res


func _anvil_origin(tier: int) -> Vector2:
	var e := _equip_tiers()
	var sol := _solve(e[0], e[1], tier)
	return Vector2(float(sol["anvil_x"]), BASE_Y - float(ArtMeta.M["anvil_t%d" % tier]["size"].y))


func _equip_tiers() -> Array:
	return [Cfg.tier("mastery", game.lv["mastery"]), Cfg.tier("hammer", game.lv["hammer"]),
			Cfg.tier("anvil", game.lv["anvil"])]


## Рабочая точка наковальни в мире.
func strike_point() -> Vector2:
	var e := _equip_tiers()
	return Vector2(_solve(e[0], e[1], e[2])["T"])


var pose_override := ""                  # только для снимков и тестов


func anim_age() -> int:
	return Time.get_ticks_msec() - _anim_start


func pose_at(a: int) -> String:
	if a < WIND_MS:
		return "wind"
	if a < STRIKE_MS:
		return "strike"
	if a < REBOUND_MS:
		return "rebound"
	return "idle"


func pose_name() -> String:
	if pose_override != "":
		return pose_override
	return pose_at(anim_age())


func hammer_psi(sol: Dictionary, pose: String) -> float:
	if pose == "strike":
		return float(sol["psi"])
	return deg_to_rad(float(POSE_PSI[pose]))


# --- накопительные детали ---
func _hammer_details(tier: int, level: int, butt: Vector2) -> void:
	## Координаты — спрайт молота в мировом масштабе, начало — точка хвата.
	var n := Cfg.details("hammer", level)
	var u := (-butt).normalized()
	var nrm := Vector2(-u.y, u.x)
	var tiers: Array = Cfg.UPGRADES["hammer"]["tiers"]
	var span := (int(tiers[tier]) if tier < tiers.size() else 25) - int(tiers[tier - 1])
	var cnt := maxi(2, span - 1)
	var start := butt + u * 9.0
	var run := 52.0
	for i in n:
		var p := start + u * (float(i) * run / float(cnt - 1))
		var wrap := (i % 2 == 1)
		draw_line(p - nrm * 4.5, p + nrm * 4.5, Color("#d9b27a") if wrap else Color("#2b180c"), 2.5)
		draw_line(p - nrm * 4.5 + u * 2.5, p + nrm * 4.5 + u * 2.5, Color("#7a5430") if wrap else Color("#8a5a30"), 1.2)
	if level >= Cfg.max_level("hammer"):
		for q in [0.0, 1.0]:
			var p2: Vector2 = butt + u * (6.0 + float(q) * 58.0)
			draw_line(p2 - nrm * 5.5, p2 + nrm * 5.5, Color("#ffd266"), 3.0)
		draw_circle(butt, 5.0, Color("#ffd266"))
		draw_circle(butt, 2.0, Color("#fff0a8"))


func _draw_hammer(grip_pos: Vector2, rot: float, level: int, f: float, tint := Color.WHITE, gdelta := Vector2.ZERO) -> void:
	var tier := Cfg.tier("hammer", level)
	var m: Dictionary = ArtMeta.M["hammer_t%d" % tier]
	var tex := "hammer_big_t%d" % tier if f > 1.01 else "hammer_t%d" % tier
	_xf(grip_pos, rot, 1.0)
	draw_texture(T(tex), -(Vector2(m["grip"]) + gdelta) * f, tint)
	_xf(grip_pos, rot, f)
	_hammer_details(tier, level, Vector2(m["butt"]) - Vector2(m["grip"]) - gdelta)
	_xf_base()


func _draw_anvil(origin: Vector2, level: int, f: float, tint := Color.WHITE, bump := 0.0) -> void:
	var tier := Cfg.tier("anvil", level)
	var m: Dictionary = ArtMeta.M["anvil_t%d" % tier]
	var big := f > 1.01
	var tex := "anvil_big_t%d" % tier if big else "anvil_t%d" % tier
	var o := origin + Vector2(0, bump)
	draw_texture(T(tex), o, tint)
	var sz: Vector2 = Vector2(m["size"]) * f
	var n := Cfg.details("anvil", level)
	var tiers: Array = Cfg.UPGRADES["anvil"]["tiers"]
	var span := (int(tiers[tier]) if tier < tiers.size() else 25) - int(tiers[tier - 1])
	var cnt := maxi(1, span - 1)
	var ry := sz.y - 22.0 * f
	for i in n:
		var rx := o.x + sz.x * (0.20 + 0.60 * float(i) / float(maxi(cnt - 1, 1)))
		var s := 3.0 * f
		rc(rx - s - 1, o.y + ry - s - 1, s * 2 + 2, s * 2 + 2, Color("#241608"))
		rc(rx - s, o.y + ry - s, s * 2, s * 2, Color("#c9b37a"))
		rc(rx - s, o.y + ry - s, s, s, Color("#fff0b8"))
	if level >= Cfg.max_level("anvil"):
		var w: Vector2 = Vector2(m["work"]) * f
		rc(o.x + w.x - 56 * f, o.y + w.y - 1.0 * f, 112 * f, 3.0 * f, Color("#ffd266"))
		rc(o.x + w.x - 44 * f, o.y + w.y - 1.0 * f, 14 * f, 2.0 * f, Color("#fff6c8"))
		rc(o.x + sz.x * 0.12, o.y + sz.y - 8 * f, sz.x * 0.76, 3.0 * f, Color("#ffd266"))


## Крепления на поясе и фартуке мастера (накопительно) — в координатах спрайта кузнеца.
func _smith_details(o: Vector2, level: int, tier: int) -> void:
	var n := Cfg.details("mastery", level)
	var hip := {1: Vector2(52, 214), 2: Vector2(50, 214), 3: Vector2(52, 214), 4: Vector2(52, 214)}[tier] as Vector2
	var seam := Color("#e8d0a0")
	var dark := Color("#2a1a10")
	# n=1 шов на фартуке, 2 — клещи, 3 — молоточек, 4 — кармашек
	if n >= 1:
		for j in 8:
			rc(o.x + hip.x + 46 + 0, o.y + 168 + j * 10, 2, 5, seam)
			rc(o.x + hip.x - 4, o.y + 168 + j * 10, 2, 5, seam)
	if n >= 2:    # клещи на поясе
		rc(o.x + hip.x + 6, o.y + hip.y, 4, 34, dark)
		rc(o.x + hip.x + 12, o.y + hip.y, 4, 34, dark)
		rc(o.x + hip.x + 6, o.y + hip.y, 10, 4, Color("#9aa4bf"))
		rc(o.x + hip.x + 7, o.y + hip.y + 4, 2, 28, Color("#7f8aa8"))
		rc(o.x + hip.x + 13, o.y + hip.y + 4, 2, 28, Color("#7f8aa8"))
	if n >= 3:    # молоточек
		rc(o.x + hip.x + 22, o.y + hip.y + 6, 4, 26, Color("#6b4423"))
		rc(o.x + hip.x + 18, o.y + hip.y + 2, 14, 8, Color("#8e98b4"))
		rc(o.x + hip.x + 18, o.y + hip.y + 2, 14, 2, Color("#c6cfe6"))
	if n >= 4:    # кармашек
		rc(o.x + hip.x + 32, o.y + hip.y + 6, 16, 18, Color("#4a2e1c"))
		rc(o.x + hip.x + 32, o.y + hip.y + 6, 16, 3, Color("#8a5a34"))
		rc(o.x + hip.x + 38, o.y + hip.y + 12, 4, 4, Color("#d8a860"))
	if level >= Cfg.max_level("mastery"):
		# итоговая отделка: золотая застёжка и тиснение на фартуке
		rc(o.x + hip.x + 16, o.y + 150, 24, 8, Color("#ffd266"))
		rc(o.x + hip.x + 22, o.y + 146, 12, 16, Color("#ffd266"))
		rc(o.x + hip.x + 26, o.y + 150, 4, 8, Color("#fff6c8"))
		for j in 5:
			rc(o.x + hip.x + 4 + j * 9, o.y + 262, 5, 4, Color("#ffd266"))


# ================================================================== ДВОР: калитка, фонарь, вывеска
const LANTERN_POS := Vector2(628, 148)
const SIGN_POS := Vector2(255, 46)
const FONT5 := {
	"К": ["10010", "10100", "11000", "11000", "10100", "10010", "10001"],
	"У": ["10001", "10001", "01010", "00100", "00100", "01000", "10000"],
	"З": ["01110", "10001", "00001", "00110", "00001", "10001", "01110"],
	"Н": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"Я": ["01111", "10001", "10001", "01111", "00101", "01001", "10001"],
}


func _gate_x() -> float:
	return GATE_POS.x if game.yard_has("gate") else 820.0


func gate_open_for(hold: float) -> void:
	_gate_t0 = _t
	_gate_hold = hold


func gate_state() -> String:
	var d := _t - _gate_t0
	if d < 0.0 or d > 0.5 + _gate_hold:
		return "closed"
	if d < 0.25 or d > 0.25 + _gate_hold:
		return "ajar"
	return "open"


func gate_tap() -> void:
	## Тап: закрыта → приоткрыта → открыта → (через паузу) обратно.
	gate_open_for(1.8)


func gate_rect_art() -> Rect2:
	if not game.yard_has("gate"):
		return Rect2()
	var m: Dictionary = ArtMeta.M["gate_closed"]
	var b: Array = m["box"]
	var o: Vector2 = GATE_POS - Vector2(m["anchor"].x, float(b[3]))
	return Rect2(o.x + float(b[0]), o.y + float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))


func _gate_origin() -> Vector2:
	var m: Dictionary = ArtMeta.M["gate_closed"]
	return GATE_POS - Vector2(m["anchor"])


func _draw_gate() -> void:
	if not game.yard_has("gate"):
		return
	var st := gate_state()
	var o := _gate_origin()
	draw_texture(T("gate_" + st), o)
	if st == "closed" and game.yard_has("handle"):
		# ручка, выкованная по заказу: на правой створке у засова
		var hx := o.x + 112.0
		var hy := o.y + 150.0
		rc(hx - 1, hy - 7, 8, 3, Color("#1a120c"))
		rc(hx - 1, hy + 11, 8, 3, Color("#1a120c"))
		rc(hx + 5, hy - 7, 3, 21, Color("#1a120c"))
		rc(hx, hy - 6, 6, 2, Color("#c9b37a"))
		rc(hx, hy + 12, 6, 2, Color("#c9b37a"))
		rc(hx + 5, hy - 6, 2, 19, Color("#e8d08a"))
	# первый приход щенка в проходе
	if _visit_t0 > -50.0:
		var vt := _t - _visit_t0
		if vt > 0.3 and vt < 4.6:
			var pose := "wag1" if int(_t * 3.0) % 2 == 0 else "wag2"
			var key := "dg0_" + pose
			spr_a(key, ArtMeta.M[key]["anchor"], Vector2(GATE_POS.x + 4.0, GATE_POS.y - 8.0))


func _update_visit() -> void:
	## Щенок впервые показывается в проходе, когда калитка стала видимой; запоминаем, что показали.
	if mode != Mode.FORGE or game == null or not game.yard_has("gate") or game.puppy_seen:
		return
	if _visit_t0 < -50.0:
		_visit_wait += get_process_delta_time()
		if _visit_wait > 1.0:
			_visit_t0 = _t
			gate_open_for(4.6)
	elif _t - _visit_t0 > 4.8:
		game.mark_puppy_seen()


func _draw_lantern() -> void:
	var lit: bool = game.yard_has("lantern")
	var col := Color.WHITE if lit else Color(0.38, 0.40, 0.55)
	spr("courtyard_lantern", LANTERN_POS.x, LANTERN_POS.y, col)
	if lit:
		var fl := 0.9 + 0.1 * sin(_t * 7.0)
		glow(LANTERN_POS.x + 52, LANTERN_POS.y + 70, 60, 50, Color(1.0, 0.7, 0.25, 0.20 * fl), 5)
		glow(LANTERN_POS.x + 52, LANTERN_POS.y + 130, 100, 80, Color(1.0, 0.7, 0.25, 0.07), 4)


func _draw_sign() -> void:
	if not game.yard_has("sign"):
		return
	spr("forge_sign", SIGN_POS.x, SIGN_POS.y)
	# слово «Кузня» поверх основы: пиксельные буквы 5×7
	var cell := 3.0
	var word := "КУЗНЯ"
	var w := (word.length() * 6 - 1) * cell
	var x0 := SIGN_POS.x + 66.5 - w * 0.5
	var y0 := SIGN_POS.y + 46.0
	for pass_i in 2:
		for li in word.length():
			var rows: Array = FONT5[word[li]]
			for r in 7:
				for c in 5:
					if rows[r][c] == "1":
						var px := x0 + (li * 6 + c) * cell
						var py := y0 + r * cell
						if pass_i == 0:
							rc(px - 1, py - 1, cell + 2, cell + 2, Color("#1a1208"))
						else:
							rc(px, py, cell, cell, Color("#ffd266") if r < 3 else Color("#f0a838"))
	glow(SIGN_POS.x + 66, SIGN_POS.y + 62, 80, 36, Color(1.0, 0.75, 0.3, 0.05), 3)


# ================================================================== ДОМ: новые предметы
func _draw_rug(alpha: float) -> void:
	spr_a("rug_home", ArtMeta.M["rug_home"]["anchor"], H_RUG + Vector2(0, 10), Color(1, 1, 1, alpha))


func _tv_screen_rect() -> Rect2:
	var sz: Vector2 = ArtMeta.M["television"]["size"]
	var o: Vector2 = H_TV - Vector2(ArtMeta.M["television"]["anchor"])
	return Rect2(o.x + sz.x * 0.17, o.y + sz.y * 0.26, sz.x * 0.52, sz.y * 0.28)


func _draw_tv(alpha: float) -> void:
	var col := Color(1, 1, 1, alpha)
	spr_a("television", ArtMeta.M["television"]["anchor"], H_TV, col)
	if tv_on and alpha > 0.99:
		var r := _tv_screen_rect()
		var ph := int(_t * 6.0) % 3
		rc(r.position.x, r.position.y, r.size.x, r.size.y, [Color("#7fd8ff"), Color("#9ce6ff"), Color("#62c4f0")][ph])
		for i in 4:
			rc(r.position.x, r.position.y + float((i * 7 + int(_t * 20.0)) % int(r.size.y)), r.size.x, 2, Color(1, 1, 1, 0.35))
	if not game.home_level("armchair") >= 1 and tv_on and alpha > 0.99:
		_draw_smith_standing(H_TV.x - 62.0)


func _draw_tv_fx() -> void:
	if not tv_on:
		return
	var fl := 0.9 + 0.1 * sin(_t * 9.0)
	glow(H_TV.x, 690.0, 150, 110, Color(0.45, 0.8, 1.0, 0.13 * fl), 5)
	glow(H_TV.x, 600.0, 110, 150, Color(0.45, 0.8, 1.0, 0.05), 4)


func _smith_tier() -> int:
	return Cfg.tier("mastery", game.lv["mastery"])


func _draw_smith_standing(x: float) -> void:
	var t := _smith_tier()
	draw_set_transform_matrix(_base_xf * Transform2D(0.0, Vector2(0.30, 0.30), 0.0, Vector2(x, 772.0)))
	draw_texture(T("smith_t%d_idle" % t), Vector2(-256.0, -461.0))
	_xf_base()


func _draw_armchair(alpha: float) -> void:
	var col := Color(1, 1, 1, alpha)
	var m: Dictionary = ArtMeta.M["armchair"]
	var sz: Vector2 = m["size"]
	var o: Vector2 = H_CHAIR - Vector2(m["anchor"])
	spr_a("armchair", m["anchor"], H_CHAIR, col)
	if alpha < 0.99 or not smith_in_chair:
		return
	# кузнец сидит: торс из кадра idle, нижняя часть кресла поверх «обрезает» ноги
	var t := _smith_tier()
	var sc := 0.30
	var seat_y := o.y + sz.y * 0.50
	var cut := 300.0                                     # строка кадра на уровне пояса
	draw_set_transform_matrix(_base_xf * Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2(H_CHAIR.x + 4.0, seat_y)))
	draw_texture_rect_region(T("smith_t%d_idle" % t), Rect2(-256.0, -cut, 512.0, cut), Rect2(0, 0, 512.0, cut))
	_xf_base()
	draw_texture_rect_region(T("armchair"), Rect2(o.x, o.y + sz.y * 0.50, sz.x, sz.y * 0.50), Rect2(0, sz.y * 0.50, sz.x, sz.y * 0.50))
	# перчатки на подлокотнике
	var gx := o.x + sz.x * 0.80
	var gy := o.y + sz.y * 0.47
	rc(gx - 1, gy - 1, 14, 8, Color("#1a120c"))
	rc(gx, gy, 12, 6, Color("#8a5a30"))
	rc(gx + 1, gy, 4, 2, Color("#b98350"))
	rc(gx + 12, gy + 2, 10, 5, Color("#1a120c"))
	rc(gx + 12, gy + 3, 8, 4, Color("#7a4e28"))
	# чтение письма при включённом торшере
	if game.home_level("light") >= 1:
		var px := H_CHAIR.x - 12.0
		var py := seat_y - 30.0
		rc(px - 1, py - 1, 22, 24, Color("#1a120c"))
		rc(px, py, 20, 22, Color("#f4ead0"))
		for i in 4:
			rc(px + 3, py + 4 + i * 4, 14 - (i % 2) * 4, 1, Color("#8a7a5a"))
		rc(px + 14, py + 16, 4, 4, Color("#c8442e"))


func _draw_player(alpha: float) -> void:
	var m: Dictionary = ArtMeta.M["record_player"]
	spr_a("record_player", m["anchor"], H_PLAYER, Color(1, 1, 1, alpha))
	if player_on and alpha > 0.99:
		var sz: Vector2 = m["size"]
		var o: Vector2 = H_PLAYER - Vector2(m["anchor"])
		var c := Vector2(o.x + sz.x * 0.45, o.y + sz.y * 0.36)
		var a := _t * 6.0
		draw_line(c, c + Vector2(cos(a), sin(a) * 0.35) * 14.0, Color("#ffd8b0"), 2.0)
		for i in 3:
			var ph := fmod(_t * 0.7 + i * 0.33, 1.0)
			var nx := c.x + 14.0 + ph * 40.0 + sin(ph * 9.0 + i) * 5.0
			var ny := c.y - 22.0 - ph * 70.0
			var al := 1.0 - ph
			rc(nx, ny, 6, 6, Color(1.0, 0.85, 0.4, al))
			rc(nx + 4, ny - 8, 2, 9, Color(1.0, 0.85, 0.4, al))


func _draw_gifts(base: Vector2, count: int) -> void:
	## Подарки от соседей на полке: по одному за каждый сюжетный заказ.
	var xs := [base.x + 54.0, base.x + 22.0, base.x - 10.0, base.x - 42.0]
	var y := base.y - 62.0
	for i in mini(count, 4):
		var x: float = xs[i]
		match i:
			0:    # банка варенья
				rc(x - 1, y - 15, 14, 17, Color("#1a120c"))
				rc(x, y - 14, 12, 15, Color("#b8283a"))
				rc(x, y - 18, 12, 4, Color("#e8d8b0"))
				rc(x + 2, y - 12, 3, 8, Color("#e86a7a"))
			1:    # кружка
				rc(x - 1, y - 13, 15, 15, Color("#1a120c"))
				rc(x, y - 12, 12, 13, Color("#e8d0a0"))
				rc(x + 11, y - 9, 4, 7, Color("#e8d0a0"))
			2:    # свёрток
				rc(x - 1, y - 15, 17, 17, Color("#1a120c"))
				rc(x, y - 14, 15, 15, Color("#7a9ad0"))
				rc(x + 6, y - 14, 3, 15, Color("#f4ead0"))
				rc(x, y - 8, 15, 3, Color("#f4ead0"))
			3:    # книга
				rc(x - 1, y - 17, 16, 19, Color("#1a120c"))
				rc(x, y - 16, 14, 17, Color("#3a8a5a"))
				rc(x + 2, y - 12, 8, 2, Color("#ffd266"))


# ================================================================== КУЗНЯ
func _draw_forge(live: bool) -> void:
	var v := vis()
	var light_lv: int = game.home_level("light")
	var lamp_on := light_lv >= 1
	var e := _equip_tiers()
	tile("brick_tile", Rect2(v.position.x, v.position.y, v.size.x, v.size.y))
	# небо слева: растягиваем крайние пиксели за пределы картинки
	var sk := T("skyline")
	if v.position.x < 0.0:
		draw_texture_rect_region(sk, Rect2(v.position.x, 0, -v.position.x, 264), Rect2(0, 0, 1, 264))
	if v.position.y < 0.0:
		draw_texture_rect_region(sk, Rect2(0, v.position.y, 240, -v.position.y), Rect2(0, 0, 240, 1))
		if v.position.x < 0.0:
			draw_texture_rect_region(sk, Rect2(v.position.x, v.position.y, -v.position.x, -v.position.y), Rect2(0, 0, 1, 1))
	spr("skyline", 0, 0)
	spr("balcony", 24, 124)
	spr("plant_pot", 292, 108)
	spr("window_lit" if lamp_on else "window_dark", 396, 28)
	_draw_window_home(light_lv, game.home_level("plant"))
	spr("window_sill", 372, 180)
	if lamp_on:
		glow(484, 112, 120 + light_lv * 8, 90 + light_lv * 6, Color(1.0, 0.62, 0.2, 0.12 + 0.012 * light_lv))
	spr("drainpipe", 652, 224)
	_draw_lantern()
	_draw_sign()
	tile("floor_tile", Rect2(v.position.x, FLOOR_Y, v.size.x, v.end.y - FLOOR_Y))
	rc(v.position.x, FLOOR_Y, v.size.x, 8, Color("#262648"))
	spr("garage_back", 108, 276)
	spr("tools_wall", 132, 392)
	spr("furnace_base", 512, 600)
	spr("furnace_%d" % (int(_t * 4.0) % 2), 516, 464)
	glow(556, 560, 72, 56, Color(1.0, 0.45, 0.1, 0.18))
	spr("column", 104, 280)
	spr("column", 584, 280)
	spr("column", 24, 280)
	spr("beam", 24, 224)
	spr("brace_l", 132, 284)
	spr("brace_r", 492, 284)
	spr("plant_hang", 220, 112)
	spr("lamp_hang", 288, 232)
	spr("mailbox", 620, 368)
	if game.unseen_count() > 0:
		var bob := floorf(sin(_t * 5.0) * 0.99 + 0.5) * 4.0
		spr("envelope", 628, 348 + bob)
		spr("red_dot", 672, 348 + bob)
	spr("crates", 612, 548)
	spr("plant_box", 8, 512)
	_draw_parts()
	# --- кузнец (тело без молотовой руки), наковальня, молот ---
	var pose := pose_name() if live else "idle"
	var heat := _disp_heat
	var over: bool = game.is_overheated()
	var so := _smith_origin(e[0])
	var bump := 4.0 if pose == "strike" else 0.0
	var sol := _solve(e[0], e[1], e[2])
	draw_texture(T("smith_t%d_%s" % [e[0], pose]), so)
	var hm: Dictionary = ArtMeta.M["hammer_t%d" % e[1]]
	var hand := smith_grip(e[0], pose)
	var psi := hammer_psi(sol, pose)
	var gd: Vector2 = sol["gdelta"] if pose == "strike" else Vector2.ZERO
	var rot := psi - (Vector2(hm["face"]) - Vector2(hm["grip"]) - gd).angle()
	_draw_hammer(hand, rot, game.lv["hammer"], 1.0, Color.WHITE, gd)
	# маска кисти: пальцы поверх рукояти
	draw_texture(T("smith_t%d_%s_fist" % [e[0], pose]), so + Vector2(ArtMeta.M["smithf_t%d_%s" % [e[0], pose]]["fist_off"]))
	var flash_on: bool = mode == Mode.FORGE and game.flash_active()
	var amod := Color(1.0, 1.0 - 0.30 * heat, 1.0 - 0.45 * heat)
	var ao := _anvil_origin(e[2])
	_draw_anvil(ao, game.lv["anvil"], 1.0, amod, bump)
	if flash_on:
		var fp := 0.55 + 0.45 * sin(_t * 18.0)
		var wp := strike_point()
		glow(wp.x, wp.y - 6, 90, 56, Color(1.0, 0.95, 0.5, 0.30 * fp), 6)
		glow(wp.x, wp.y - 6, 46, 30, Color(1.0, 1.0, 0.8, 0.45 * fp), 4)
	var T0: Vector2 = sol["T"]
	if heat > 0.05:
		var ec := Color(1.0, 0.25, 0.1, minf(0.9, heat * heat * 1.1 + 0.1))
		rc(T0.x - 60, T0.y + bump, 120, 4, ec)
	var wmod := Color(1.0, 1.0 - 0.25 * heat, 1.0 - 0.55 * heat)
	if over:
		wmod = Color(0.8, 0.25, 0.15)
	draw_texture(T("workpiece"), Vector2(T0.x - 52, T0.y - 22 + bump), wmod)
	glow(T0.x, T0.y - 8, 100 + 30 * heat, 40 + 16 * heat, Color(1.0, 0.5, 0.15, 0.10 + 0.20 * heat), 3)
	_draw_gate()
	# уголок пса поверх фона пола
	var dl: int = game.home_level("dog")
	_draw_dog_corner(F_BED, F_BOWL, F_BAG, F_TREAT, dl, 1.0, game.bowl_full())
	_draw_dog()
	if live:
		_draw_forge_fx(pose, over, T0)
	# свет лампы
	draw_colored_polygon(PackedVector2Array([Vector2(328, 320), Vector2(392, 320), Vector2(568, 664), Vector2(160, 664)]),
			Color(0.75, 1.0, 0.9, 0.055))
	draw_colored_polygon(PackedVector2Array([Vector2(344, 328), Vector2(376, 328), Vector2(480, 664), Vector2(248, 664)]),
			Color(0.75, 1.0, 0.9, 0.05))


func _draw_window_home(light_lv: int, plant_lv: int) -> void:
	# свет и зелень видны в окне кузни: предметы стоят на подоконнике внутри окна
	if plant_lv >= 1:
		var pt := Cfg.home_tier(plant_lv)
		spr("win_plant_t%d" % pt, 506, 178.0 - float(ArtMeta.M["win_plant_t%d" % pt]["size"].y))
	if light_lv >= 1:
		var lt := Cfg.home_tier(light_lv)
		spr("win_lamp_t%d" % lt, 404, 178.0 - float(ArtMeta.M["win_lamp_t%d" % lt]["size"].y))


func _draw_parts() -> void:
	var pr: Dictionary = game.order_progress()
	if pr.is_empty():
		return
	var part: String = pr["part"]
	var done: int = pr["done"]
	var tex := T("part_" + part)
	var cols := mini(int(pr["count"]), 6)
	var step := minf(100.0, 300.0 / float(maxi(cols, 1)))
	for i in mini(done, 6):
		draw_texture(tex, Vector2(404 + i * step, 712 - tex.get_height() * 0.5))
	# недокованная заготовка: показываем следующую деталь пунктиром
	if done < pr["count"] and done < 6:
		var a := 0.25 + 0.2 * sin(_t * 4.0)
		draw_texture(tex, Vector2(404 + done * step, 712 - tex.get_height() * 0.5), Color(1, 1, 1, a))


func _draw_forge_fx(pose: String, over: bool, T0: Vector2) -> void:
	if pose == "wind" or pose == "strike":
		draw_texture(T("swoosh"), Vector2(T0.x - 150, T0.y - 220), Color(1, 1, 1, 0.55))
	var a := Time.get_ticks_msec() - _contact_ms
	if a >= 0 and a < 70:
		var f := Color(1.0, 0.95, 0.6, 0.95)
		rc(T0.x - 10, T0.y - 12, 22, 12, f)
		rc(T0.x - 2, T0.y - 40, 4, 36, f)
		rc(T0.x - 40, T0.y - 4, 80, 4, Color(1, 0.8, 0.3, 0.8))
	for p in _particles:
		var life: float = 1.0 - p["age"] / p["life"]
		var col := Color("#fff1a8") if life > 0.6 else (Color("#ffc94a") if life > 0.3 else Color("#ff8a1e"))
		var sz := 8.0 if p["big"] else 4.0
		rc(floorf(p["p"].x), floorf(p["p"].y), sz, sz, col)
	# шкала перегрева
	spr("gauge_frame", 548, 352)
	var inner := 112.0
	var rows := roundf(_disp_heat * inner / 4.0) * 4.0
	if rows > 0.0:
		var col := Color("#ffb03a")
		if _disp_heat > 0.8:
			col = Color("#ff3a2a")
		elif _disp_heat > 0.5:
			col = Color("#ff7a2a")
		if over and int(_t * 8.0) % 2 == 0:
			col = Color("#ffd0b0")
		rc(560, 360 + (inner - rows), 16, rows, col)
		rc(560, 360 + (inner - rows), 4, rows, Color(1, 1, 1, 0.25))
	for s in _steam:
		if s["age"] < 0.0:
			continue
		var y: float = s["p"].y - s["age"] * 120.0
		var al := clampf(1.0 - s["age"] / 1.2, 0.0, 1.0) * 0.55
		rc(floorf(s["p"].x + sin(s["age"] * 6.0 + s["p"].x) * 8.0), floorf(y), 12, 12, Color(0.8, 0.86, 1.0, al))


# ================================================================== ВЕРСТАК (письмо и мастерская)
func _bench_y() -> float:
	return 740.0 if mode == Mode.SHOP else _rows * 0.575


func _draw_bench() -> void:
	var v := vis()
	var by := _bench_y()
	tile("brick_tile", Rect2(v.position.x, v.position.y, v.size.x, v.size.y), Color(0.34, 0.37, 0.62))
	rc(v.position.x, v.position.y, v.size.x, 160, Color(0.03, 0.05, 0.16, 0.55))
	spr("tools_wall", 24, by - 472)
	spr("shelf_boxes", 16, by - 616)
	spr("shelf_boxes", 448, by - 520)
	spr("plant_pot", 600, by - 640)
	spr("lamp_hang", 288, 40)
	draw_colored_polygon(PackedVector2Array([Vector2(328, 144), Vector2(392, 144), Vector2(640, by), Vector2(80, by)]),
			Color(1.0, 0.92, 0.6, 0.07))
	draw_colored_polygon(PackedVector2Array([Vector2(344, 144), Vector2(376, 144), Vector2(520, by), Vector2(200, by)]),
			Color(1.0, 0.92, 0.6, 0.06))
	rc(v.position.x, by - 12, v.size.x, 16, Color("#33201a"))
	tile("wood_tile", Rect2(v.position.x, by, v.size.x, v.end.y - by))
	rc(v.position.x, by, v.size.x, 4, Color("#c98b4e"))


func letter_paper_rect() -> Rect2:
	return Rect2(104, _bench_y() - 568, 512, 600)


const SKETCH := {"hinge": "sketch_hinge", "handle": "sketch_handle", "hook": "sketch_hooks",
		"horseshoe": "sketch_horseshoe", "bracket": "sketch_bracket", "bar": "sketch_bar", "axe": "sketch_axe"}


func _draw_letter() -> void:
	var by := _bench_y()
	var pr := letter_paper_rect()
	spr("paper", pr.position.x, pr.position.y)
	spr("inkwell", 16, by + 8)
	spr("quill", 40, by - 160)
	spr("mug", 592, by - 40)
	if letter_id != "":
		var l := Cfg.letter(letter_id)
		var t := T(SKETCH[l["part"]])
		var cx := pr.position.x + (pr.size.x - t.get_width()) * 0.5
		draw_texture(t, Vector2(cx, pr.position.y + 44))
	var ph := fmod(_t * 32.0, 48.0)
	rc(612, by - 56 - ph, 4, 12, Color(1, 1, 1, 0.35 * (1.0 - ph / 48.0)))


## Положение «сейчас» и «станет» в мастерской (для подписей UI).
func shop_slot_centers() -> Array:
	return [Vector2(190, 560), Vector2(530, 560)]


func _draw_shop_items() -> void:
	var by := _bench_y()
	var lvl: int = game.lv[shop_tab]
	var nxt := mini(lvl + 1, Cfg.max_level(shop_tab))
	var slots := shop_slot_centers()
	var items := [lvl]
	if nxt != lvl:
		items.append(nxt)
	var centers: Array = slots if items.size() == 2 else [Vector2(360, 560)]
	for i in items.size():
		var c: Vector2 = centers[i]
		var L: int = items[i]
		# мягкий пьедестал и свечение
		rc(c.x - 140, by - 20, 280, 12, Color(0, 0, 0, 0.25))
		if i == 1 or items.size() == 1 and lvl >= Cfg.max_level(shop_tab):
			glow(c.x, c.y, 150, 150, Color(1.0, 0.8, 0.3, 0.12))
		match shop_tab:
			"hammer":
				var tier := Cfg.tier("hammer", L)
				var m: Dictionary = ArtMeta.M["hammer_t%d" % tier]
				var sz: Vector2 = Vector2(m["size"]) * 2.0
				var grip := c - sz * 0.5 + Vector2(m["grip"]) * 2.0
				_draw_hammer(grip, 0.0, L, 2.0)
			"anvil":
				var tier := Cfg.tier("anvil", L)
				var f := 1.0 / ArtMeta.SC["anvil"]
				var sz: Vector2 = Vector2(ArtMeta.M["anvil_t%d" % tier]["size"]) * f
				_draw_anvil(Vector2(c.x - sz.x * 0.5, by - 36 - sz.y), L, f)
				for j in 5:
					var ph := fmod(_t * 0.9 + j * 0.37, 1.0)
					rc(c.x - 50 + (j * 37) % 110, by - 60 - sz.y - ph * 70, 4, 4, Color("#ffc94a", 1.0 - ph))
			"mastery":
				var tier := Cfg.tier("mastery", L)
				var sz: Vector2 = Vector2(ArtMeta.M["smith_t%d" % tier]["size"])
				var o := Vector2(c.x - sz.x * 0.5, by - 36 - sz.y)
				draw_texture(T("smith_big_t%d" % tier), o)
				_smith_details(o, L, tier)


# ================================================================== ДОМ
const HOME_RECTS := {
	"light": Rect2(600, 520, 110, 260),
	"plant": Rect2(24, 600, 190, 180),
	"tv": Rect2(206, 650, 90, 126),
	"armchair": Rect2(280, 650, 120, 126),
	"rug": Rect2(356, 740, 170, 36),
	"dog": Rect2(380, 690, 150, 90),
	"player": Rect2(540, 650, 96, 126),
}


func home_item_at(units: Vector2) -> String:
	var a := units_to_art(units)
	for id in ["tv", "armchair", "player", "light", "dog", "plant", "rug"]:
		if HOME_RECTS[id].has_point(a):
			return id
	return ""


func _draw_light(level: int, alpha: float) -> void:
	if level < 1:
		return
	var tier := Cfg.home_tier(level)
	var n := "lamp_t%d" % tier
	var m: Dictionary = ArtMeta.M[n]
	var base := Vector2(640, 776)
	spr_a(n, m["anchor"], base, Color(1, 1, 1, alpha))
	if level >= 10:
		spr_a("lamp_t1", ArtMeta.M["lamp_t1"]["anchor"], Vector2(70, 776), Color(1, 1, 1, alpha))


func _draw_light_fx(level: int) -> void:
	if level < 1:
		return
	var f := float(level)
	glow(640, 740, 90 + 14 * f, 40 + 6 * f, Color(1.0, 0.65, 0.2, 0.18 + 0.012 * f), 5)       # пятно на полу
	if level >= 3:
		glow(630, 560, 60 + 10 * f, 120 + 8 * f, Color(1.0, 0.7, 0.3, 0.05 + 0.005 * f), 4)   # отсвет на стене
	if level >= 6:
		glow(560, 296, 160, 26, Color(1.0, 0.8, 0.4, 0.10), 3)                                  # потолок
	glow(360, 520, 200 + 16 * f, 130 + 8 * f, Color(1.0, 0.7, 0.3, 0.03 + 0.004 * f), 3)


func _draw_plant(level: int, alpha: float) -> void:
	if level < 1:
		return
	var tier := Cfg.home_tier(level)
	var n := "plant_t%d" % tier
	var m: Dictionary = ArtMeta.M[n]
	var col := Color(1, 1, 1, alpha)
	var ax := 126.0 if tier != 3 else 100.0
	var base := Vector2(ax, 772)
	if level >= 5:
		spr("plant_hang", 30, 292, col)                         # вьюнок со стены
	if level >= 8:
		spr("plant_hang", 214, 300, col)
	spr_a(n, m["anchor"], base, col)
	var sz: Vector2 = m["size"]
	var topy := base.y - sz.y
	if tier < 4:
		if level in [2, 3, 5, 6, 8, 9]:   # лишние маленькие горшки накапливаются
			var pots := [2, 3, 6, 9]
			var nn := 0
			for p in pots:
				if level >= p:
					nn += 1
			for q in nn:
				draw_set_transform_matrix(_base_xf * Transform2D(0.0, Vector2(0.55, 0.55), 0.0, Vector2(214 + q * 38, 692 - q * 4)))
				draw_texture(T("plant_pot"), Vector2.ZERO, col)
				_xf_base()
		if level >= 7:   # книги на полке
			rc(base.x + 40, topy + sz.y - 62, 14, 40, Color("#8a4a3a", alpha))
			rc(base.x + 54, topy + sz.y - 54, 12, 32, Color("#3a6a8a", alpha))
	if level >= 9 and tier >= 3:
		glow(base.x + 40, topy + 80, 70, 50, Color(0.6, 1.0, 0.6, 0.06), 3)


func _draw_home() -> void:
	var v := vis()
	var light_lv: int = game.home_level("light")
	var plant_lv: int = game.home_level("plant")
	var dog_lv: int = game.home_level("dog")
	for i in 12:
		var f := float(i) / 11.0
		rc(v.position.x, v.position.y + i * (v.size.y / 12.0), v.size.x, v.size.y / 12.0 + 4.0,
				Color(0.05 + 0.04 * (1 - f), 0.09 + 0.07 * (1 - f), 0.28 + 0.2 * (1 - f)))
	for st in [Vector2(64, 48), Vector2(160, 120), Vector2(600, 72), Vector2(680, 152), Vector2(480, 32), Vector2(32, 184)]:
		rc(st.x, st.y, 4, 4, Color(1, 1, 1, 0.6))
	for b in [Rect2(-120, 120, 88, 480), Rect2(-32, 192, 56, 400), Rect2(704, 160, 72, 440), Rect2(760, 88, 80, 520)]:
		rc(b.position.x, b.position.y, b.size.x, b.size.y, Color("#0f1a4a"))
	for wy in range(240, 600, 36):
		rc(-16, wy, 8, 12, Color("#e6f0c0", 0.7))
		rc(720, wy + 12, 8, 12, Color("#7ee8c0", 0.7))
	draw_colored_polygon(PackedVector2Array([Vector2(-8, 264), Vector2(360, 0), Vector2(728, 264)]), Color("#252f5a"))
	draw_colored_polygon(PackedVector2Array([Vector2(32, 264), Vector2(360, 36), Vector2(688, 264)]), Color("#2c3560"))
	draw_line(Vector2(-8, 264), Vector2(360, 0), Color("#5f74a0"), 8.0)
	draw_line(Vector2(728, 264), Vector2(360, 0), Color("#5f74a0"), 8.0)
	for rx in [120.0, 240.0, 480.0, 600.0]:
		draw_line(Vector2(360, 36), Vector2(rx, 264), Color("#6a4a3a"), 4.0)
	# комната
	tile("brick_tile", Rect2(24, 264, 672, 512), Color(0.36, 0.40, 0.62))
	rc(24, 256, 672, 20, Color("#583822"))
	rc(24, 256, 672, 4, Color("#a56d3c"))
	rc(24, 264, 12, 512, Color("#1b2238"))
	rc(684, 264, 12, 512, Color("#1b2238"))
	spr("room_window", 272, 328)
	spr("pic_frame", 488, 344)
	spr("room_lamp", 304, 276)
	spr("rug", 220, 752)
	tile("wood_tile", Rect2(24, 760, 672, 48), Color(0.9, 0.85, 0.95))
	rc(24, 760, 672, 4, Color("#c98b4e"))
	# ветки дома
	if game.home_level("rug") >= 1:
		_draw_rug(1.0)
	_draw_plant(plant_lv, 1.0)
	if plant_lv >= 1:
		_draw_gifts(Vector2(126.0 if Cfg.home_tier(plant_lv) != 3 else 100.0, 772.0), game.story_count())
	if game.home_level("tv") >= 1:
		_draw_tv(1.0)
	if game.home_level("armchair") >= 1:
		_draw_armchair(1.0)
	if game.home_level("player") >= 1:
		_draw_player(1.0)
	_draw_dog_corner(H_BED, H_BOWL, H_BAG, H_TREAT, dog_lv, 1.0, game.bowl_full())
	_draw_dog()
	_draw_light(light_lv, 1.0)
	# перекрытие и гараж внизу
	rc(24, 800, 672, 28, Color("#33201a"))
	rc(24, 800, 672, 4, Color("#7a4f2e"))
	rc(24, 828, 672, 248, Color("#0e1430"))
	draw_texture_rect_region(T("garage_back"), Rect2(112, 828, 496, 248), Rect2(0, 0, 496, 248))
	spr("tools_wall", 136, 856)
	rc(512, 1008, 88, 68, Color("#2b3656"))
	spr("furnace_%d" % (int(_t * 4.0) % 2), 504, 896)
	rc(96, 828, 24, 248, Color("#2f3b5e"))
	rc(600, 828, 24, 248, Color("#2f3b5e"))
	spr("lamp_hang", 288, 800)
	glow(360, 928, 120, 80, Color(0.7, 1.0, 0.9, 0.10))
	rc(24, 1076, 672, 12, Color("#1b2238"))
	# свет и ночь в комнате
	if light_lv >= 1:
		_draw_light_fx(light_lv)
	else:
		rc(32, 264, 656, 496, Color(0.02, 0.04, 0.16, 0.46))
	_draw_tv_fx()
	# предпросмотр покупки: призрак следующей ступени в комнате
	if preview_home:
		_home_preview()


func _home_preview() -> void:
	var br := home_selected
	if game.home_maxed(br):
		return
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	var alpha := 0.45 + 0.2 * pulse
	var nxt: int = game.home_level(br) + 1
	match br:
		"light":
			_draw_light(nxt, alpha)
			if nxt == 1:
				glow(640, 740, 100, 44, Color(1.0, 0.8, 0.3, 0.12 * pulse), 4)
		"plant":
			_draw_plant(nxt, alpha)
		"dog":
			_draw_dog_corner(H_BED, H_BOWL, H_BAG, H_TREAT, nxt, alpha, nxt == 1 or game.bowl_full())
		"rug":
			_draw_rug(alpha)
		"tv":
			_draw_tv(alpha)
		"armchair":
			_draw_armchair(alpha)
		"player":
			_draw_player(alpha)
	dashed(HOME_RECTS[br], Color("#ffd266"))
