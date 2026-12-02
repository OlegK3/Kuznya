class_name Cfg
extends RefCounted
## Единый конфиг баланса: все цены, длительности и тексты заказов — здесь.

# --- Выплата ---
const BASE_HIT := 1                      # монет за удар до улучшений

# --- «Ритм ×2» ---
const RHYTHM_WINDOW_MS := 5000           # серия тапов дольше этого времени включает ритм
const RHYTHM_PAUSE_RESET_MS := 1500      # пауза дольше сбрасывает серию
const RHYTHM_MULT := 2

# --- Перегрев ---
const HEAT_BASE_CAPACITY := 12           # ударов до перегрева на старте
const HEAT_PER_HIT := 1.0                # нагрев за удар (в «ударах»)
const HEAT_COOL_PER_SEC := 0.5           # остывание во время серии
const HEAT_FAST_COOL_AFTER_MS := 600     # после такой паузы остывание ускоряется
const HEAT_FAST_COOL_PER_SEC := 3.0
const OVERHEAT_MS := 3000                # длительность перегрева (только базовая выплата)

# --- Мастерская: уровни улучшений ---
# add — прирост характеристики; cost — цена в монетах.
const UPGRADES := {
	"hammer": {
		"tab": "Молот", "title": "Молот", "stat": "Доход за удар", "unit": "мон.",
		"levels": [{"cost": 25, "add": 1}, {"cost": 90, "add": 1}, {"cost": 250, "add": 2}],
	},
	"anvil": {
		"tab": "Наковальня", "title": "Наковальня", "stat": "До перегрева", "unit": "ударов",
		"levels": [{"cost": 60, "add": 6}, {"cost": 160, "add": 6}, {"cost": 400, "add": 8}],
	},
	"mastery": {
		"tab": "Кузнец", "title": "Мастерство кузнеца", "stat": "Доход за удар", "unit": "мон.",
		"levels": [{"cost": 80, "add": 1}, {"cost": 240, "add": 1}, {"cost": 600, "add": 2}],
	},
}
const UPGRADE_ORDER := ["hammer", "anvil", "mastery"]

# --- Дом: однократные покупки ---
const HOME_ITEMS := {
	"lamp":  {"name": "Торшер", "cost": 35, "hint": "Зажжёт свет в комнате и в окне кузни"},
	"plant": {"name": "Полка с растением", "cost": 55, "hint": "Немного зелени над гаражом"},
	"bowl":  {"name": "Миска", "cost": 45, "hint": "У гаража появится пёс"},
}
const HOME_ORDER := ["lamp", "plant", "bowl"]

# --- Письма и заказы ---
# need_mastery — нужный уровень «Мастерства кузнеца»; part — спрайт детали.
const LETTERS := [
	{
		"id": "hinges", "title": "Петли для ворот", "author": "Сосед",
		"text": "Привет!\nВыкуешь две петли\nдля ворот?", "sign": "Сосед",
		"reward": 40, "part": "hinge", "count": 2, "hits_each": 5, "need_mastery": 0,
	},
	{
		"id": "handle", "title": "Ручка для двери", "author": "Столяр",
		"text": "Добрый вечер!\nНужна дверная ручка — простая, но крепкая.", "sign": "Столяр",
		"reward": 90, "part": "handle", "count": 1, "hits_each": 8, "need_mastery": 1,
	},
	{
		"id": "hooks", "title": "Крючки для полки", "author": "Соседка",
		"text": "Здравствуй!\nПомоги с полкой: нужны три крючка.", "sign": "Соседка",
		"reward": 160, "part": "hook", "count": 3, "hits_each": 6, "need_mastery": 2,
	},
]

static func letter(id: String) -> Dictionary:
	for l in LETTERS:
		if l["id"] == id:
			return l
	return {}
