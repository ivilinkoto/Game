# CARGO STATE

Мултиплейър транспортен симулатор по пътищата на България (Godot 4, Android).

## Структура

| Папка / файл | Какво съдържа |
|---|---|
| `godot/` | Играта (Godot 4.3) |
| `godot/scripts/main.gd` | Светът, поръчките с ремаркета, меню, запис |
| `godot/scripts/truck.gd`, `trailer.gd` | Влекач и полуремарке (физика, материали, огледала, уреди) |
| `godot/scripts/net.gd` | Мултиплейър (ENet, UDP 7780): вход, играчи, чат, поръчки, плащане, админ команди |
| `godot/scripts/accounts.gd` | Профили на сървъра (пароли с PBKDF2-SHA256) |
| `godot/scripts/game_data.gd` | Карта, бази, товари, заплащане – общи за играта и сървъра |
| `godot/scripts/updater.gd` | Проверка за нова версия и обновяване от самата игра |
| `godot/models/` | 3D модели; `models/src/build_models.py` ги прави в Blender, `models/parts/` е библиотеката от части |
| `godot/world/` | Картата (генерирана от `tools/build_world.gd`) |
| `godot/assets/` | PBR текстури и HDRI небе (Poly Haven, ambientCG – CC0); `tools/fetch_assets.py` ги изтегля |
| `godot/branding/` | Иконка, лого, фон (оригиналите от Scenario са в `source/`) |
| `site/` | Сайтът на играта (статичен HTML) |
| `scripts/deploy.sh` | Обновяване на VPS-а (код, сървър, сайт, APK) |
| `scripts/install-game-server.sh` | Сървърът на играта като услуга `cargogame` |

## Версии и APK

Всяка промяна в `godot/` автоматично (GitHub Actions):
1. изгражда APK с нов номер на версията (`0.5.<build>`);
2. го публикува като **GitHub Release** заедно с `version.json`;
3. изтрива по-старите версии (пазят се последните 5).

Последната версия винаги е на:
`https://github.com/ivilinkoto/Game/releases/latest/download/cargostate.apk`

Играта проверява `version.json` при пускане, тегли новия APK с лента за напредъка
и отваря инсталирането на Android (играчът натиска веднъж „Инсталиране“).

## VPS

Еднократно (като root): `deploy`

След това всичко е автоматично – на всеки 2 минути `cargo-deploy.timer` проверява за:
- нов код → обновява сайта и (ако е променена играта) рестартира сървъра на играта;
- нова версия на APK → изтегля я, за да я раздава сайтът.

| Какво | Команда |
|---|---|
| Ръчно обновяване | `deploy` |
| Лог на обновяването | `journalctl -u cargo-deploy -f` |
| Сървър на играта | `systemctl status cargogame --no-pager`, лог: `journalctl -u cargogame -f` |
| Сайт | `http://<IP на VPS-а>/` (nginx, файловете са в `/var/www/cargostate`) |
| Профили (резервно копие!) | `/home/omp/cargogame-data/accounts.json` |

Портове: **80/tcp** (сайт) и **7780/udp** (игра). Ако хостингът има защитна стена в панела си, отвори ги там.

## Повторно генериране (от папка `godot/`)

- Модели: `blender --background --python models/src/build_models.py -- models`
- Коли за трафика: `blender --background --python models/src/build_traffic.py -- models/traffic`
- Бензиностанции: `blender --background --python models/src/build_station.py -- models/stations`
- Сгради: `blender --background --python models/src/build_city.py -- models/city`
- Декор (дървета, лампи, далекопровод…): `blender --background --python models/src/build_props.py -- models/props`
- Музика и звуци (синтез, собствени): `python3 tools/make_audio.py assets/audio`
- Звук на камиона (двигател, въздух, гуми): `python3 tools/make_engine_audio.py assets/audio`
- Пешеходци: `blender --background --python models/src/build_people.py -- <mpfb>/data <system_assets> models/people`
- Персонажи на играчите: `blender --background --python models/src/build_characters.py -- <mpfb>/data <system_assets> models/characters assets/people`
- Бягане (запис на движение, CMU): изтегли `35.asf` и `35_17.amc` от http://mocap.cs.cmu.edu/subjects/35/ в една папка и пусни строенето на персонажите с `CS_MOCAP=<папката>` (без нея бягането е процедурно)
- Общежитие (сграда, фоайе, етаж, стая): `blender --background --python models/src/build_dorm.py -- models/dorm`
  (данни: папката `data/` от MPFB 2 – https://extensions.blender.org/add-ons/mpfb/ и
  MakeHuman system assets – https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip;
  кодът на MPFB не се ползва, само данните, CC0)
- Иконки за картата (по желание): `assets/icons/map_fuel.png`, `map_service.png`, `map_depot.png` – ако ги няма, се рисуват векторни
- Карта: `python3 tools/make_textures.py && godot --headless --import && xvfb-run godot --rendering-driver opengl3 -s res://tools/build_world.gd`
- Текстури и небе: `python3 tools/fetch_assets.py`
