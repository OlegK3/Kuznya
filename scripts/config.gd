class_name Cfg
extends RefCounted
## Единый конфиг баланса и текстов: цены, длительности, письма — здесь.
## Таблицы уровней сгенерированы tools/gen_config_tables.py (рост цены ×1,25–1,30 за ступень);
## первые три ступени каждой ветки сохранены из первой версии.

# --- Выплата ---
const BASE_HIT := 1                      # монет за удар до улучшений

# --- «Ритм ×2» ---
const RHYTHM_WINDOW_MS := 20000          # непрерывная серия 20 с включает ритм ×2
const RHYTHM_PAUSE_RESET_MS := 1500      # пауза дольше сбрасывает серию
const RHYTHM_MULT := 2

# --- Темп замаха ---
# Удар не регистрируется чаще этого интервала: молот ещё в движении. Касание = не более одного удара.
const STRIKE_MIN_INTERVAL_MS := 330

# --- Перегрев ---
const HEAT_BASE_CAPACITY := 60           # секунд непрерывной ковки до перегрева (+бонус наковальни)
const HEAT_HOT_MS := 500                 # пока между ударами не больше — металл греется; дольше — остывает
const HEAT_COOL_PER_SEC := 3.0            # секунд жара снимается за секунду паузы
const OVERHEAT_MS := 5000                # наковальня остывает, удары ничего не дают

# --- Собака ---
const DOG_HUNGER_AT := 300.0             # секунд активной игры без корма до голода
const DOG_LEAVE_AT := 360.0              # ещё 60 с без еды — пёс уходит
const DOG_FEED_COST := 3                 # пробная цена кормления на старте (минимум)
const DOG_FEED_PAY_MULT := 3             # цена корма = доход за удар × это число: растёт вместе с доходом
const DOG_TEEN_AT := 1200.0              # секунд активной игры с приютом до подростка (20 мин)
const DOG_ADULT_AT := 3600.0             # ... до взрослого (60 мин)
const FLASH_PERIOD_MS := 3600            # заказ «Имя мастерской»: вспышка раз в период
const FLASH_LEN_MS := 1000               # ... длится столько
const FLASH_BOOST := 3                   # прогресс за удар во время вспышки (вместо 1)
const CLEAN_BONUS := 30                  # награда за аккуратную серию в заказе «Ручка для калитки»
const DOG_BOWL_FULL_UNTIL := 150.0       # столько секунд миска остаётся полной

# --- Мастерская: ветки улучшений ---
# tiers — уровни, с которых меняется основной рисунок; add — прирост; cost — цена.
const UPGRADES := {
	"hammer": {
		"tab": "Молот", "title": "Молот", "stat": "Доход за удар", "unit": "мон.",
		"tiers": [0, 5, 12, 20],
		"tier_names": ["Тяжёлая кувалда", "Кузнечный молот", "Окованный молот", "Мастерский молот"],
		"detail": "насечка на рукояти", "detail_plural": "насечек на рукояти",
		"finish": "золочёная отделка головы и рукояти",
		"levels": [{"cost": 25, "add": 1}, {"cost": 90, "add": 1}, {"cost": 250, "add": 2}, {"cost": 320, "add": 2}, {"cost": 410, "add": 2}, {"cost": 525, "add": 2}, {"cost": 670, "add": 2}, {"cost": 860, "add": 2}, {"cost": 1100, "add": 2}, {"cost": 1410, "add": 2}, {"cost": 1805, "add": 3}, {"cost": 2310, "add": 3}, {"cost": 2955, "add": 3}, {"cost": 3780, "add": 3}, {"cost": 4840, "add": 3}, {"cost": 6195, "add": 3}, {"cost": 7930, "add": 3}, {"cost": 10150, "add": 4}, {"cost": 12990, "add": 4}, {"cost": 16625, "add": 4}, {"cost": 21280, "add": 4}, {"cost": 27240, "add": 4}, {"cost": 34865, "add": 4}, {"cost": 44625, "add": 4}, {"cost": 57120, "add": 5}],
	},
	"anvil": {
		"tab": "Наковальня", "title": "Наковальня", "stat": "До перегрева", "unit": "сек",
		"tiers": [0, 5, 12, 20],
		"tier_names": ["Наковальня на колоде", "Наковальня на ящике", "Стальная наковальня с горном", "Мастерская наковальня"],
		"detail": "заклёпка на основании", "detail_plural": "заклёпок на основании",
		"finish": "полированная грань и золотая кромка",
		"levels": [{"cost": 60, "add": 6}, {"cost": 160, "add": 6}, {"cost": 400, "add": 8}, {"cost": 500, "add": 3}, {"cost": 625, "add": 3}, {"cost": 780, "add": 3}, {"cost": 975, "add": 3}, {"cost": 1220, "add": 3}, {"cost": 1525, "add": 3}, {"cost": 1905, "add": 3}, {"cost": 2380, "add": 3}, {"cost": 2975, "add": 3}, {"cost": 3720, "add": 4}, {"cost": 4650, "add": 4}, {"cost": 5810, "add": 4}, {"cost": 7260, "add": 4}, {"cost": 9075, "add": 4}, {"cost": 11345, "add": 4}, {"cost": 14180, "add": 4}, {"cost": 17725, "add": 4}, {"cost": 22155, "add": 4}, {"cost": 27695, "add": 5}, {"cost": 34620, "add": 5}, {"cost": 43275, "add": 5}, {"cost": 54095, "add": 5}],
	},
	"mastery": {
		"tab": "Кузнец", "title": "Мастерство кузнеца", "stat": "Доход за удар", "unit": "мон.",
		"tiers": [0, 5, 10, 15],
		"tier_names": ["Подмастерье", "Кузнец", "Мастер", "Старший мастер"],
		"detail": "инструмент и шов на поясе", "detail_plural": "деталей на поясе и фартуке",
		"finish": "золотая застёжка и тиснение на фартуке",
		"levels": [{"cost": 80, "add": 1}, {"cost": 240, "add": 1}, {"cost": 600, "add": 2}, {"cost": 780, "add": 2}, {"cost": 1015, "add": 2}, {"cost": 1320, "add": 2}, {"cost": 1715, "add": 2}, {"cost": 2230, "add": 2}, {"cost": 2900, "add": 2}, {"cost": 3770, "add": 3}, {"cost": 4900, "add": 3}, {"cost": 6370, "add": 3}, {"cost": 8280, "add": 3}, {"cost": 10765, "add": 3}, {"cost": 13995, "add": 3}, {"cost": 18195, "add": 4}, {"cost": 23655, "add": 4}, {"cost": 30750, "add": 4}, {"cost": 39975, "add": 4}, {"cost": 51970, "add": 4}],
	},
}
const UPGRADE_ORDER := ["hammer", "anvil", "mastery"]


## Номер основного рисунка (1..4) для уровня ветки.
static func tier(kind: String, level: int) -> int:
	var t: Array = UPGRADES[kind]["tiers"]
	var n := 1
	for i in range(1, t.size()):
		if level >= int(t[i]):
			n = i + 1
	return n


## Сколько накопительных деталей видно на объекте на этом уровне (в пределах рисунка).
static func details(kind: String, level: int) -> int:
	var t: Array = UPGRADES[kind]["tiers"]
	return level - int(t[tier(kind, level) - 1])


static func max_level(kind: String) -> int:
	return UPGRADES[kind]["levels"].size()


## Короткое описание изменения внешности при покупке ступени level (1-based).
static func look_text(kind: String, level: int) -> String:
	var u: Dictionary = UPGRADES[kind]
	var t: Array = u["tiers"]
	if level >= max_level(kind):
		return "Итоговая отделка: " + str(u["finish"])
	if level in t:
		return "Новый облик: " + str(u["tier_names"][tier(kind, level) - 1])
	return "Новая деталь: " + str(u["detail"]) + " (№%d)" % details(kind, level)


# --- Дом: семь покупок (торшер, полка, уголок пса — по 10 ступеней, остальные — одиночные) ---
# looks — номер рисунка по уровню (1,4,7,10 — смена рисунка); cost, effect — цена и подпись эффекта.
const HOME_BRANCHES := {
	"armchair": {
		"name": "Кресло", "item": "Кресло", "icon": "armchair",
		"levels": [{"cost": 40, "effect": "Кузнец садится в кресло и снимает перчатки"}],
	},
	"tv": {
		"name": "Телевизор", "item": "Телевизор", "icon": "television",
		"levels": [{"cost": 60, "effect": "Тап включает экран: голубой свет ложится на стену"}],
	},
	"rug": {
		"name": "Ковёр", "item": "Ковёр", "icon": "rug_home",
		"levels": [{"cost": 45, "effect": "Пёс устраивается на мягком ковре"}],
	},
	"player": {
		"name": "Проигрыватель", "item": "Проигрыватель", "icon": "record_player",
		"levels": [{"cost": 70, "effect": "Тап запускает или останавливает короткую мелодию"}],
	},
	"light": {
		"name": "Свет", "item": "Торшер", "icon": "lamp",
		"levels": [
			{"cost": 35, "effect": "Торшер зажёг тёплый свет в комнате и в окне кузни"},
			{"cost": 60, "effect": "Светлое пятно на полу стало шире"},
			{"cost": 95, "effect": "Мягкий отсвет лёг на стену"},
			{"cost": 140, "effect": "Новый торшер с тканевым абажуром"},
			{"cost": 200, "effect": "Свет стал теплее, пятно крупнее"},
			{"cost": 280, "effect": "Отблеск на потолке и подоконнике"},
			{"cost": 380, "effect": "Латунный торшер с наклонным плафоном"},
			{"cost": 510, "effect": "Тёплое сияние дотянулось до дивана"},
			{"cost": 680, "effect": "Окно кузни светится ярче"},
			{"cost": 900, "effect": "Двойной торшер: весь дом залит светом"},
		],
	},
	"plant": {
		"name": "Полка", "item": "Полка с растением", "icon": "plant",
		"levels": [
			{"cost": 55, "effect": "Горшок с растением на полке и в окне кузни"},
			{"cost": 85, "effect": "У горшка выросли новые листья"},
			{"cost": 125, "effect": "Рядом встал маленький горшок"},
			{"cost": 180, "effect": "Полка с суккулентом и вьюнком"},
			{"cost": 250, "effect": "Вьюнок разросся по полке"},
			{"cost": 340, "effect": "Добавился ещё один горшок"},
			{"cost": 460, "effect": "Пышная зелень и книги на полке"},
			{"cost": 610, "effect": "Побеги свесились вниз"},
			{"cost": 800, "effect": "Зелень выросла и в окне кузни"},
			{"cost": 1050, "effect": "Целый сад: монстера, плющ и лампа-свеча"},
		],
	},
	"dog": {
		"name": "Уголок пса", "item": "Миска и коврик", "icon": "bowl",
		"levels": [
			{"cost": 45, "effect": "Миска и коврик: к кузне приходит пёс"},
			{"cost": 70, "effect": "Рядом встал мешок корма"},
			{"cost": 105, "effect": "На коврике появилась бирка с лапкой"},
			{"cost": 150, "effect": "Мягкая лежанка вместо коврика"},
			{"cost": 210, "effect": "В лежанке появилась подушка"},
			{"cost": 290, "effect": "Рядом лежит угощение"},
			{"cost": 390, "effect": "Большая лежанка с высокими бортиками"},
			{"cost": 520, "effect": "На бортик лёг тёплый плед"},
			{"cost": 690, "effect": "Ещё одно угощение и тканевая бирка"},
			{"cost": 900, "effect": "Диванчик с пледом и подушками"},
		],
	},
}
const HOME_ORDER := ["armchair", "tv", "light", "rug", "player", "plant", "dog"]
const HOME_DEFAULT := {"armchair": 0, "tv": 0, "light": 0, "rug": 0, "player": 0, "plant": 0, "dog": 0}
const HOME_TIERS := [1, 4, 7, 10]       # уровни, на которых меняется основной рисунок


static func home_tier(level: int) -> int:
	var n := 0
	for i in HOME_TIERS.size():
		if level >= int(HOME_TIERS[i]):
			n = i + 1
	return n


# --- Письма и заказы ---
# need_mastery — уровень «Мастерства кузнеца»; rhythm_need — сколько ударов заказа должно
# быть в «Ритме ×2» (считаются по всему заказу, добрать можно и после изготовления деталей);
# legacy — условия старой версии для заказов, начатых до обновления.
const LETTERS := [
	{
		"id": "hinges", "title": "Петли для калитки", "author": "Сосед", "story": 1, "yard": "gate",
		"text": "Привет!\nВыкуешь две петли для калитки?\nУстановлю сам, как будут готовы.", "sign": "Сосед",
		"reward": 40, "part": "hinge", "part_name": "петля", "count": 2, "hits_each": 7, "rhythm_need": 0,
		"need_mastery": 0, "legacy": {"count": 2, "hits_each": 5},
	},
	{
		"id": "handle", "title": "Ручка для калитки", "author": "Сосед", "story": 2, "yard": "handle", "after": "hinges",
		"text": "Спасибо за петли — калитка ходит как по маслу!\nОсталась ручка. Если выкуешь все 12 ударов одной ровной серией, добавлю премию.", "sign": "Сосед",
		"reward": 90, "part": "handle", "part_name": "ручка", "count": 1, "hits_each": 12, "rhythm_need": 0, "clean_bonus": true,
		"need_mastery": 0, "legacy": {"count": 1, "hits_each": 8},
	},
	{
		"id": "hooks", "title": "Крючки для полки", "author": "Соседка",
		"text": "Здравствуй!\nПомоги с полкой: нужны три крючка.", "sign": "Соседка",
		"reward": 160, "part": "hook", "part_name": "крючок", "count": 3, "hits_each": 8, "rhythm_need": 0,
		"need_mastery": 2, "legacy": {"count": 3, "hits_each": 6},
	},
	{
		"id": "lantern", "title": "Фонарь во дворе", "author": "Соседка", "story": 3, "yard": "lantern", "after": "handle",
		"text": "Во дворе по вечерам темно.\nСделай кронштейн для фонаря у ящика. Работа долгая — делай короткие паузы, и металл не перегреется.", "sign": "Соседка",
		"reward": 300, "part": "bracket", "part_name": "кронштейн", "count": 2, "hits_each": 30, "rhythm_need": 6,
		"need_mastery": 1,
	},
	{
		"id": "sign", "title": "Имя мастерской", "author": "Соседи", "story": 4, "yard": "sign", "after": "lantern",
		"text": "Мастерская без имени — не мастерская!\nВыкуй вывеску. Когда металл вспыхнет, бей в этот момент — удар получится сильнее.", "sign": "Соседи двора",
		"reward": 500, "part": "bar", "part_name": "вывеска", "count": 1, "hits_each": 45, "rhythm_need": 0, "flash": true,
		"need_mastery": 2,
	},
	{
		"id": "shutters", "title": "Петли для ставней", "author": "Трактирщик",
		"text": "Добрый день!\nЧетыре петли для ставней. Пару ударов — в хорошем ритме, чтобы звенело.", "sign": "Трактирщик",
		"reward": 220, "part": "hinge", "part_name": "петля", "count": 4, "hits_each": 8, "rhythm_need": 2,
		"need_mastery": 4,
	},
	{
		"id": "horseshoes", "title": "Подковы для конюшни", "author": "Конюх",
		"text": "Мастер, привет!\nНужен комплект подков. Куй ровно и звонко.", "sign": "Конюх",
		"reward": 520, "part": "horseshoe", "part_name": "подкова", "count": 4, "hits_each": 10, "rhythm_need": 3,
		"need_mastery": 8,
	},
	{
		"id": "brackets", "title": "Скобы для балок", "author": "Плотник",
		"text": "Здравствуйте!\nШесть крепких скоб для новой балки. Не спеши, но и не зевай.", "sign": "Плотник",
		"reward": 1100, "part": "bracket", "part_name": "скоба", "count": 6, "hits_each": 8, "rhythm_need": 3,
		"need_mastery": 12,
	},
	{
		"id": "grate", "title": "Решётка для окна", "author": "Лавочница",
		"text": "Добрый вечер!\nНужна кованая решётка — пять прутьев. Красиво и надёжно.", "sign": "Лавочница",
		"reward": 2200, "part": "bar", "part_name": "прут", "count": 5, "hits_each": 12, "rhythm_need": 4,
		"need_mastery": 16,
	},
	{
		"id": "axe", "title": "Парадный топор", "author": "Староста",
		"text": "Мастер!\nК празднику нужен парадный топор. Вся улица ждёт.", "sign": "Староста",
		"reward": 4500, "part": "axe", "part_name": "топор", "count": 1, "hits_each": 60, "rhythm_need": 6,
		"need_mastery": 20,
	},
]


static func letter(id: String) -> Dictionary:
	for l in LETTERS:
		if l["id"] == id:
			return l
	return {}


## Условия заказа: с учётом старых условий для заказа, начатого до обновления.
static func order_spec(id: String, legacy := false) -> Dictionary:
	var l := letter(id)
	if l.is_empty():
		return {}
	var count: int = int(l["count"])
	var each: int = int(l["hits_each"])
	var rhythm: int = int(l["rhythm_need"])
	if legacy and l.has("legacy"):
		count = int(l["legacy"]["count"])
		each = int(l["legacy"]["hits_each"])
		rhythm = 0
	return {"count": count, "hits_each": each, "total": count * each, "rhythm_need": rhythm, "reward": int(l["reward"]),
			"flash": bool(l.get("flash", false)), "clean_bonus": CLEAN_BONUS if bool(l.get("clean_bonus", false)) else 0}


## Цена корма: растёт вместе с доходом за удар (не меньше пробных 3 монет).
static func feed_cost(base_pay: int) -> int:
	return maxi(DOG_FEED_COST, base_pay * DOG_FEED_PAY_MULT)


## Возраст пса по суммарному времени жизни у кузнеца: 0 щенок, 1 подросток, 2 взрослый.
static func dog_age(age_t: float) -> int:
	if age_t >= DOG_ADULT_AT:
		return 2
	if age_t >= DOG_TEEN_AT:
		return 1
	return 0
