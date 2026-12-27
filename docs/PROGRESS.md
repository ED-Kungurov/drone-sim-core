# Журнал прогресса и Handoff (`drone-sim-core`)

## Текущее состояние (Handoff)
- **Статус**: `In Progress`
- **Текущая фаза / шаг**: `Фаза 1 / Шаг 1 — конфиги готовы и запушены; docker compose build отложен пользователем на позже`
- **Последнее обновление**: `2026-12-27`
- **Режим Git**: `Существующий GitHub-репозиторий (SWAGA-AIR/drone-sim-core, ветка main)`
- **Изоляция выполнения**: `Standard (выкл.)`
- **Точный следующий шаг**: Завершить сборку `docker compose build` и smoke-проверку образа (Шаг 1, [#9](https://github.com/SWAGA-AIR/drone-sim-core/issues/9)) позже, либо параллельно начинать Шаг 2 (`uav_interfaces`, [#13](https://github.com/SWAGA-AIR/drone-sim-core/issues/13)) с командой.

## Выполненные чекпойнты
- [x] Тихий аудит воркспейса выполнен (`README.md`, `origin/main` = `SWAGA-AIR/drone-sim-core`, macOS `arm64`, установлены `docker` и `gh`)
- [x] Discovery-интервью завершено (Pragmatic tests, существующий GitHub-репо, Standard isolation, документация в `docs/`)
- [x] Созданы черновики `AGENTS.md`, `docs/SPEC.md`, `docs/PLAN.md`, `docs/PROGRESS.md`
- [x] Получено явное одобрение пользователя (Hard Approval Gate)
- [x] Локальный коммит утверждённых kickoff-документов (`bb42d4b`)
- [x] Синхронизация `[BACKLOG]` (`#1`–`#6`) и `[NOW]` (Шаги 1–7: `#9`, `#13`, `#10`, `#12`, `#7`, `#11`, `#8`) с GitHub Issues и канбан-доской [SWAGA-AIR Project #1](https://github.com/orgs/SWAGA-AIR/projects/1)
- [ ] Шаг 1: Гигиена репозитория и кроссплатформенный Docker-каркас (файлы созданы и проверены `docker compose config`/LF/multi-arch; `docker compose build` и smoke-проверка образа отложены пользователем)

## Журнал решений (Mini-ADR)
| Дата | Решение | Обоснование | Рассмотренные альтернативы |
| :--- | :--- | :--- | :--- |
| `2026-12-27` | Стек: Ubuntu 24.04 + ROS 2 Jazzy + Gazebo Harmonic + PX4 SITL в Docker | Актуальная LTS-пара с нативным `ros_gz_bridge`, единая среда для команды из 3 человек | Ubuntu 22.04 + Humble; нативная установка без Docker |
| `2026-12-27` | Кроссплатформенность: multi-arch `Dockerfile` (`linux/amd64` + `linux/arm64`), noVNC / Foxglove Bridge, `docker-compose.yml` (CPU) + `docker-compose.nvidia.yml` (GPU), `.gitattributes` (LF) | Команда работает на Windows/WSL2 (`amd64`) и macOS (`arm64`); единая визуализация без X11 и защита от CRLF | Hardcoded `amd64`, X11 forwarding |
| `2026-12-27` | `uav_control` на Python (`rclpy` + `mavsdk`); в `[NOW]` — `x500_mono_cam` + штатный PX4 EKF2 | Минимальный риск к предзащите (30%), при этом `mavsdk_server` работает на C++; VIO и кастомная рама в `[BACKLOG]` | C++ (`rclcpp` + MAVSDK-C++); кастомная рама и VIO сразу в `[NOW]` |
| `2026-12-27` | В `ControlCommand.msg` обязательны `std_msgs/Header` и `yaw_rate`; в ROS 2 — ENU/FLU (`REP-103`), конвертация в NED/FRD внутри `uav_control` | `Header` нужен для замера latency и watchdog; `yaw_rate` нужен для `VELOCITY_BODY` (CV/IBVS и SNN) | Команды без timestamp / без `yaw_rate` |
| `2026-12-27` | Политика тестирования: `Pragmatic tests` (`pytest` / `colcon test` + `ruff` + smoke-полёт) | Баланс скорости к предзащите и защиты критической логики (оси, safety, контракты) от регрессий | Strict TDD; No tests |
| `2026-12-27` | Изоляция выполнения: `Standard (выкл.)` | Явный выбор пользователя для работы в обычном workspace и ветках Git | Sandbox + Git worktrees; только worktrees; только sandbox |
| `2026-12-27` | Размещение документации: `AGENTS.md` в корне, остальные документы в `docs/` | Держит корень репозитория чистым рядом с `ros2_ws/`, `docker/` и `scripts/` | Все 4 файла в корне |
| `2026-12-27` | Синхронизация `[BACKLOG]` с GitHub Issues и канбан-доской через `gh` CLI с дописыванием `#N` в `docs/PLAN.md` | Единый трекинг бэклога для команды из 3 человек без ручного дублирования | Ручное ведение только в `docs/PLAN.md` |
| `2026-12-27` | `use_sim_time: true` для всех узлов; watchdog в `safety.py` строго по ROS-часам (`get_clock().now()`) | Защита от ложных срабатываний таймаута при `RTF < 1.0` на CPU (например, на macOS `arm64`) | Системное время (`time.time()` / `time.monotonic()`) |
| `2026-12-27` | Pre-stream начального setpoint внутри `SetOffboard.srv` в `uav_control` | Обязательное требование PX4 перед `offboard.start()`; внешним узлам и автопилотам не нужно дублировать логику | Pre-stream на стороне вызывающего узла |
| `2026-12-27` | Единый конфиг координат ворот `ros2_ws/src/uav_sim/config/gates.yaml` | Один источник правды для `uav_sim`, `dummy_flight` и `uav_benchmark` без рассинхрона координат | Захардкоженные точки в каждом пакете |
| `2026-12-27` | Канбан-доска бэклога: GitHub Project `#1` (`SWAGA-AIR`, `https://github.com/orgs/SWAGA-AIR/projects/1`) | Указана пользователем для синхронизации `B1`–`B6` | Новый проект |

## Ловушки и уроки (Pitfalls)
- **Кроссплатформенность `amd64` vs `arm64`**: при сборке PX4 SITL и Gazebo Harmonic нужно внимательно проверять доступность бинарных пакетов и сборочных флагов для обеих архитектур (без жёстких ссылок на `x86_64`/`amd64`).
- **Windows CRLF**: без `.gitattributes` (`eol=lf`) bash/python-скрипты и entrypoint, закоммиченные из Windows, будут падать внутри Linux-контейнера.
- **Системы координат**: рассинхрон ROS 2 `ENU / FLU` и PX4/MAVSDK `NED / FRD` — частая причина опасного поведения дрона; всю конвертацию держать строго в `uav_control/transforms.py` с юнит-тестами.
- **Доступ `gh` / `docker` в песочнице терминала**: при первичном аудите конфиги `~/.docker/config.json` и `~/.config/gh/config.yml` были недоступны в стандартном sandbox-режиме; для команд `docker build` / `gh` может потребоваться подтверждение пользователя.

## Блокеры и открытые вопросы
- `docker compose build` и дымовая проверка образа (Verification Gate Шага 1, [#9](https://github.com/SWAGA-AIR/drone-sim-core/issues/9)) отложены пользователем на позже — нужно выполнить перед закрытием Шага 1.
