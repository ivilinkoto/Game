# CARGO STATE

Truck simulator сървър за SA-MP / open.mp – целият San Andreas като една логистична мрежа.
Играе се еднакво добре на PC и на мобилни устройства: всичко е на бутон **Y** или в менюта.

## Спецификации

| Файл | Статус |
|---|---|
| [docs/specs/mvp.md](docs/specs/mvp.md) | Основа + Trucking MVP – одобрена. Етап 1 (основа) е готов, етап 2 (превози) предстои. |

## Код

| Файл | За какво е |
|---|---|
| `gamemodes/cargo.pwn` | Главният файл на gamemode-а |
| `gamemodes/core/config.inc` | Настройки: начални пари, спаун, нива, CB канали |
| `gamemodes/core/` | Цветове, диалози, данни на играча, база, команди, пароли (BCrypt) |
| `gamemodes/modules/auth.inc` | Регистрация (парола → пол → скин) и вход |
| `gamemodes/modules/money.inc` | Пари само на сървъра (`Money_Give` / `Money_Take` / `Money_Set`) |
| `gamemodes/modules/levels.inc` | Опит и нива 1–5 (`Level_GiveExp`) |
| `gamemodes/modules/hud.inc` | HUD: пари, скорост, състояние на двигателя |
| `gamemodes/modules/chat.inc` | Общ чат, `/pm`, `/r`, CB радио (`/cb`, `/cbch`) |
| `gamemodes/modules/menu.inc` | Главно меню (Y или `/menu`): работа, GPS, профил, CB, настройки, помощ |
| `gamemodes/modules/gps.inc` | GPS по категории (`/gps`, админ: `/gpsadd`, `/gpslist`, `/gpsdel`) |
| `gamemodes/modules/admin.inc` | Админ нива, админ парола, банове, `/veh`, пари (`/ahelp`) |
| `scripts/build.sh` | Компилиране (UTF-8 → Windows-1251 → `cargo.amx`) |
| `scripts/deploy.sh` | Обновяване на сървъра |

Текстът в HUD-а е на латиница – шрифтовете на SA не показват кирилица. Чатът и диалозите са на български.

## Сървър (VPS)

open.mp е в `/home/omp/Server` и работи като услуга `omp`. Хранилището е клонирано в `/home/omp/cargo`.

**Еднократно – премахване на HOTFIX ONLINE и пускане на CARGO STATE** (като root):

```bash
cd /home/omp/hotfix && runuser -u omp -- git fetch origin ccr-9762dda4-kqdp20 && runuser -u omp -- git reset --hard FETCH_HEAD && bash scripts/cleanup-hotfix.sh
```

Скриптът спира сървъра, архивира и изтрива старите файлове на HOTFIX (архивът е в `/root`),
оправя `config.json`, мести хранилището в `/home/omp/cargo`, пренасочва `deploy` и стартира CARGO STATE.
След това обновяването е само `deploy`.

| Какво | Команда |
|---|---|
| Обновяване | `deploy` |
| Състояние | `systemctl status omp --no-pager` |
| Рестарт | `systemctl restart omp` |
| Лог на живо | `journalctl -u omp -f` |

## Първи собственик

1. В `/home/omp/Server/config.json` трябва да има RCON парола: `"rcon": { "password": "..." }`.
2. В играта: `/rcon login ПАРОЛАТА`, после `/makeadmin [твоето ID] 5`.
3. `/alogin` – при първото влизане всеки админ създава своя админ парола.

Админ нива: 1 Хелпър, 2 Модератор, 3 Администратор, 4 Главен администратор, 5 Собственик.

GPS точките (индустрии, бензиностанции, депа) се добавят от админ на място: `/gpsadd [категория] [име]`.

## Кредити

- Streamer плъгин – samp-incognito ([GitHub](https://github.com/samp-incognito/samp-streamer-plugin))
- samp-bcrypt – Sreyas-Sreelal ([GitHub](https://github.com/Sreyas-Sreelal/samp-bcrypt), MIT)

## Собствена игра (Godot 4) — папка `godot/`

| Файл | Какво прави |
|---|---|
| `godot/scripts/main.gd` | Светът, поръчките с ремаркета, меню, запис |
| `godot/scripts/truck.gd`, `trailer.gd` | Влекач и полуремарке (физика) |
| `godot/scripts/net.gd` | Мултиплейър (ENet, UDP порт 7780): вход, играчи, позиции, чат, поръчки и плащане |
| `godot/scripts/accounts.gd` | Профили на сървъра (пароли с PBKDF2-SHA256), `accounts.json` |
| `godot/scripts/game_data.gd` | Бази, товари и заплащане – общи за играта и сървъра |
| `godot/scripts/remote_player.gd` | Чуждите камиони в мултиплейъра |
| `godot/world/` | Картата (world.scn), материали и текстури – генерирани, не се пипат на ръка |
| `godot/tools/build_world.gd` | Изгражда картата по `game_data.gd`: терен, магистрала, градове, бази, гори, табели |
| `godot/tools/make_textures.py` | Процедурни текстури (трева, асфалт, фасади…) |
| `godot/scripts/daynight.gd`, `minimap.gd` | Ден и нощ (30 мин денонощие), миникарта |
| `godot/models/parts/` | Библиотека от части (фар, огледало, броня, сенник, рамка на решетката) – от тях се сглобяват камионите |
| `godot/assets/` | PBR текстури и HDRI небе (Poly Haven, ambientCG – CC0); `tools/fetch_assets.py` ги изтегля |
| `godot/models/` | 3D модели (влекач, полуремарке), генерирани от `models/src/build_models.py` в Blender |
| `godot/branding/` | Иконка, лого, фон и екран при пускане (оригиналите от Scenario са в `source/`, `build_branding.py` ги подготвя) |
| `scripts/install-game-server.sh` | Сървърът на играта на VPS-а като услуга `cargogame` |

Картата се прави наново с (от папка `godot/`):
`python3 tools/make_textures.py && godot --headless --import && xvfb-run godot --rendering-driver opengl3 -s res://tools/build_world.gd`

Моделите се правят наново с: `blender --background --python godot/models/src/build_models.py -- godot/models`

APK-то за Android се прави автоматично в GitHub Actions (Artifacts → `cargostate-apk`).
`deploy` обновява и сървъра на играта; ако има защитна стена извън `ufw` (напр. в панела на хостинга),
трябва да се отвори **UDP порт 7780**.

| Какво | Команда |
|---|---|
| Състояние | `systemctl status cargogame --no-pager` |
| Лог | `journalctl -u cargogame -f` |
| Профили (резервно копие!) | `/home/omp/cargogame-data/accounts.json` |
