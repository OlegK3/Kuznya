# Кузня — первая играбельная версия

Вертикальный пиксельный кликер: Godot 4.3, GDScript, рендерер Compatibility, портрет.

## Запуск
1. Установите Godot 4.3+ (стандартная версия, не .NET): https://godotengine.org/download
2. Откройте папку проекта в Godot (файл `project.godot`) и дождитесь первого импорта, затем нажмите **F5**.
   Из консоли: `godot --path . --import` (один раз), затем `godot --path .`.
3. Играйте мышью или тачем: тап по свободному месту сцены — удар; ящик у двери — письма; внизу — Кузня / Мастерская / Дом.

## Тесты
- Логика (без окна):  `godot --headless --path . -s tests/test_logic.gd`
- Сквозной цикл на реальных кликах (нужен экран, на сервере — `xvfb-run`):
  `KUZNYA_SAVE=/tmp/e2e.json xvfb-run -a -s "-screen 0 540x1080x24" godot --path . --rendering-driver opengl3 --resolution 540x1080 -s tests/e2e.gd`

## Баланс
Все цены, длительности ритма/перегрева и тексты писем — `scripts/config.gd`.
Ядро — `scripts/game.gd`; сцены — `scripts/scene_view.gd`; интерфейс — `scripts/main.gd`.

## Графика
`python3 tools/make_sprites.py` пересобирает слои в `art/` (макеты плоские, поэтому слои нарисованы кодом в той же палитре).
Иконка — `icon/forge-*.png`, подключена как `config/icon` и launcher-иконка Android.

## Android
В `export_presets.cfg` есть пресет. Нужны Export Templates 4.3, Android SDK, JDK 17 и keystore (Editor Settings → Export → Android). APK здесь не собирался.

## Сборка APK через GitHub
1. Создайте репозиторий и загрузите в него содержимое этой папки (ветка `main`).
2. Вкладка **Actions** → «Android APK» → **Run workflow** (или просто сделайте push).
3. После зелёной сборки скачайте APK из **Artifacts → kuznya-apk**, перенесите на телефон и установите.
Это отладочный APK с автоматическим debug-ключом. Перед публикацией смените `package/unique_name` в `export_presets.cfg`.
