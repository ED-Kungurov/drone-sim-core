# AGENTS.md

## Обзор проекта и источники правды
- **Проект**: `drone-sim-core` — общее инфраструктурное ядро симуляции автономного Drone Racing для дипломного проекта (команда 3 человека; автопилоты CV и SNN разрабатываются в двух отдельных репозиториях).
- **Стек**: Ubuntu 24.04, ROS 2 Jazzy, Gazebo Harmonic, PX4 SITL, MAVSDK (Python `rclpy`), multi-arch Docker (`linux/amd64` + `linux/arm64`), noVNC / Foxglove Bridge.
- **Спецификация (требования и границы)**: [`docs/SPEC.md`](./docs/SPEC.md)
- **План (шаги и гейты верификации)**: [`docs/PLAN.md`](./docs/PLAN.md)
- **Прогресс (handoff и журнал решений)**: [`docs/PROGRESS.md`](./docs/PROGRESS.md)

При возобновлении работы в новой сессии или после `/compact` сначала прочитайте `docs/PROGRESS.md`.

## Основные команды
- **Сборка контейнера (CPU / multi-arch)**: `docker compose build`
- **Запуск симуляции (CPU)**: `docker compose up`
- **Запуск симуляции (NVIDIA GPU)**: `docker compose -f docker-compose.yml -f docker-compose.nvidia.yml up`
- **Сборка ROS 2**: `colcon build --symlink-install`
- **Тесты и линтер**: `ruff check ros2_ws/src` и `pytest` / `colcon test`
- **Smoke-проверка полёта**: `./scripts/smoke_flight.sh`

## Политика разработки и тестирования (Pragmatic Tests)
- Покрывать автоматическими тестами (`pytest` / `colcon test`) критическую логику: конвертацию осей `ENU/FLU ↔ NED/FRD`, safety/watchdog и clamping в `uav_control`, контракты `uav_interfaces`, а также расчёт метрик в `uav_benchmark`. Проверять Python-код линтером `ruff`.
- Не писать хрупкие юнит-тесты для декларативных SDF-миров, launch-файлов и `Dockerfile` — проверять их сборкой, валидацией `docker compose config` и воспроизводимым headless smoke-запуском.

## Архитектурные и кроссплатформенные инварианты
- В ROS 2 везде используется **ENU / FLU (`REP-103`)**; конвертация в **NED / FRD** для PX4/MAVSDK инкапсулируется строго внутри `uav_control`.
- `Dockerfile` не должен хардкодить архитектуру (обязательна поддержка `linux/amd64` и `linux/arm64`); визуализация работает кроссплатформенно через headless + noVNC / Foxglove Bridge.
- Все скрипты и конфиги хранятся строго с окончаниями строк LF (`.gitattributes`).

## Дисциплина Git и GitHub (`gh`)
- Репозиторий `SWAGA-AIR/drone-sim-core` уже инициализирован (`origin/main`). Не пересоздавать `.git` и не менять `origin`.
- Делать один **атомарный локальный коммит** после каждого шага, чей Verification Gate прошёл (`feat:`, `fix:`, `test:`, `docs:`, `chore:`).
- Не коммитить артефакты сборки (`build/`, `install/`, `log/`), секреты, токены и `.env`.
- **Запрещено без явного разрешения пользователя**: `git push`, `git push --force`, открытие PR/релизов, а также создание или изменение GitHub Issues и канбан-доски через `gh`.

## Матрица автономности
- **Автономно**: чтение файлов, правки внутри скоупа `docs/SPEC.md`, запуск `ruff`, `pytest`, `colcon`, `docker compose config` и smoke-проверок, обновление `docs/PROGRESS.md`, локальные атомарные коммиты после зелёных гейтов.
- **Сначала спросить**: добавление/обновление/удаление зависимостей, изменение утверждённых контрактов `uav_interfaces`, удаление файлов или данных, правка Do-Not-Touch областей из `docs/SPEC.md`, изменение скоупа, `git push` / PR, вызовы `gh` для синхронизации `[BACKLOG]` с Issues/Project.

## Верификация, Self-Review и Handoff
- Шаг **не завершён**, пока команда его Verification Gate не прошла с реальным выводом.
- Обновлять `docs/PROGRESS.md` на каждом чекпойнте (статус, решения, точный следующий шаг).
- Перед объявлением этапа `[NOW]` готовым выполнить **Self-Review** (`git diff`) против всех `AC`, `Non-Goals` и `Do-Not-Touch` из `docs/SPEC.md`.
- Строго соблюдать `Non-Goals` и избегать несогласованного рефакторинга.
