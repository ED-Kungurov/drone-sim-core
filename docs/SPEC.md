# Спецификация: `drone-sim-core`

## 1. Цель и постановка задачи
`drone-sim-core` — общее инфраструктурное ядро симуляции (`ROS 2 + PX4 SITL + Gazebo`) для дипломного проекта по автономному Drone Racing (скоростной пролёт через трассу с воротами). Два независимых автопилота — классический CV (YOLO + solvePnP/IBVS) и биоинспирированный SNN (на базе коннектома MaleCNS) — разрабатываются в двух отдельных репозиториях; данный репозиторий обеспечивает для них идентичную физику, трассу, контракты и метрики для честного сравнения.

Ближайшая цель (`[NOW]`, предзащита — 30% готовности): рабочий сквозной end-to-end контур без ИИ — запуск Gazebo Harmonic + PX4 SITL с трассой и 1–2 воротами, живой видеопоток с камеры и телеметрия в ROS 2, плюс автономный dummy-полёт в Offboard через наш узел MAVSDK.

## 2. Пользователи и ключевые сценарии
- **Основные пользователи**: команда из 3 разработчиков дипломного проекта, работающих на разных ОС и архитектурах (Windows/WSL2 `amd64` с опциональным NVIDIA GPU и macOS `arm64` на CPU).
- **Ключевые сценарии**:
  1. **Единый кроссплатформенный запуск**: разработчик на Windows/WSL2 или macOS поднимает симуляцию командой `docker compose up` (либо с override `docker-compose.nvidia.yml` для NVIDIA GPU) и видит трассу/камеру в браузере через noVNC / Foxglove Bridge без настройки X11.
  2. **Базовый end-to-end полёт (`[NOW]`)**: запускается dummy-миссия без ИИ; дрон сам армируется, взлетает в Offboard через `uav_control` (MAVSDK) и пролетает 1–2 ворота по захардкоженным точкам, а базовый чекер подтверждает прохождение и время полёта.
  3. **Подключение автопилотов (`[BACKLOG]`)**: репозитории CV и SNN автопилотов подключаются к общей базе (`drone-sim-core`) поверх стабильных контрактов `uav_interfaces` и прогоняют сравнительный бенчмарк.

## 3. Функциональные требования (`[NOW]` — скоуп предзащиты 30%)
- [ ] **R1. Кроссплатформенный Docker и гигиена репозитория**:
  - Multi-arch `docker/Dockerfile` (`linux/amd64` и `linux/arm64`, без хардкода архитектуры) на базе Ubuntu 24.04 + ROS 2 Jazzy + Gazebo Harmonic + PX4 SITL + MAVSDK.
  - Базовый `docker-compose.yml` под CPU и опциональный `docker-compose.nvidia.yml` для Windows/Linux с NVIDIA GPU.
  - Визуализация через headless-режим + noVNC и/или Foxglove Bridge для одинаковой работы на Windows/WSL2 и macOS.
  - `.gitattributes` с правилом `eol=lf` для всех скриптов и конфигов (`.sh`, `.py`, `.yaml`, `.yml`, `.xml`, `.sdf`, `.msg`, `.srv`, `Dockerfile` и др.), чтобы Windows CRLF не ломал запуск в Linux-контейнере, плюс `.gitignore`.
- [ ] **R2. Пакет симуляции (`uav_sim`)**:
  - Переиспользуемая SDF-модель гоночных ворот и базовый мир Gazebo Harmonic с трассой из 1–2 ворот.
  - Единый YAML-конфиг координат и параметров ворот `ros2_ws/src/uav_sim/config/gates.yaml` — единственный источник правды для симуляции, `dummy_flight` и `uav_benchmark` (без дублирования координат в коде).
  - Стандартная модель PX4 `x500_mono_cam` (фронтальная моно-камера) и штатный PX4 EKF2.
  - ROS 2 launch-файлы (`use_sim_time: true` для всех узлов) и конфиги `ros_gz_bridge` для проброса камеры, `/clock` и моста визуализации (Foxglove / noVNC).
- [ ] **R3. Живой видеопоток и телеметрия в ROS 2**:
  - Активные топики:
    - `/camera/image_raw` (`sensor_msgs/Image`)
    - `/camera/camera_info` (`sensor_msgs/CameraInfo`)
    - `/uav/odometry` (`nav_msgs/Odometry`, ENU/FLU)
    - `/uav/status` (`uav_interfaces/VehicleStatus`)
- [ ] **R4. Пакет интерфейсов (`uav_interfaces`)**:
  - `ControlCommand.msg`:
    - `std_msgs/Header header` (обязательно — для замера latency и проверки устаревших команд)
    - `uint8 MODE_VELOCITY_BODY = 0`
    - `uint8 MODE_POSITION_LOCAL = 1`
    - `uint8 mode`
    - `float32 vx`, `float32 vy`, `float32 vz`, `float32 yaw_rate` (режим `VELOCITY_BODY` в системе FLU — для будущих CV/IBVS и SNN автопилотов)
    - `float32 x`, `float32 y`, `float32 z`, `float32 yaw` (режим `POSITION_LOCAL` в системе ENU — для dummy-полёта и навигации по точкам)
    - `uint32 timeout_ms` (таймаут актуальности команды для safety watchdog)
  - `VehicleStatus.msg`: `std_msgs/Header header`, `bool armed`, `bool offboard_active`, `bool in_air`, `bool failsafe`, `string flight_mode`.
  - Сервисы `SetArm.srv` (`bool arm` → `bool success`, `string message`) и `SetOffboard.srv` (`bool enable` → `bool success`, `string message`).
- [ ] **R5. Пакет управления (`uav_control`)**:
  - Python-узел (`rclpy` + `mavsdk`): подключение к PX4 SITL, arming/disarming, включение/выключение Offboard, публикация `/uav/odometry` и `/uav/status`, приём команд `/uav/cmd`.
  - **Симуляционное время**: все ROS 2 узлы запускаются с `use_sim_time: true`, а проверка свежести команд (`header.stamp` + `timeout_ms`) в `safety.py` выполняется строго по ROS-часам (`get_clock().now()`), а не по системному времени (на случай `RTF < 1.0` на CPU).
  - **Pre-stream Offboard**: перед включением Offboard в обработчике сервиса `SetOffboard.srv` узел `uav_control` самостоятельно выполняет pre-stream начального setpoint (обязательное требование PX4 перед `offboard.start()`).
  - Строгая инкапсуляция конвертации координат **ROS 2 ENU / FLU (`REP-103`) ↔ PX4 NED / FRD** в отдельном модуле `transforms.py`.
  - Safety-модуль `safety.py`: проверка свежести команд по `header.stamp` и `timeout_ms` относительно ROS-часов (безопасное зависание / hold при устаревании или потере команд), ограничение максимальных скоростей, `yaw_rate` и границ высоты.
- [ ] **R6. Dummy-полёт без ИИ**:
  - Узел/скрипт `dummy_flight` (`use_sim_time: true`), который читает координаты ворот из единого конфига `uav_sim/config/gates.yaml`, через сервисы `SetArm`/`SetOffboard` и топик `/uav/cmd` армирует дрон, взлетает в Offboard и пролетает 1–2 ворота по точкам из конфига.
- [ ] **R7. Базовый каркас бенчмарка (`uav_benchmark`)**:
  - Минимальный чекер/логгер (`use_sim_time: true`) прохождения ворот и общего времени полёта для smoke-проверки в `[NOW]`, читающий координаты ворот из того же единого конфига `uav_sim/config/gates.yaml`, с архитектурой под расширение метрик в `[BACKLOG]`.

## 4. Технический стек и архитектура
- **ОС / среда**: Ubuntu 24.04 (Docker multi-arch: `linux/amd64`, `linux/arm64`).
- **Симуляция и робототехника**: ROS 2 Jazzy, Gazebo Harmonic, `ros_gz_bridge`, PX4 SITL (`x500_mono_cam`, EKF2).
- **Управление**: Python 3 (`rclpy`) + `mavsdk` (`mavsdk-python`, бэкенд `mavsdk_server` на C++).
- **Визуализация**: headless-рендер + noVNC и/или Foxglove Bridge.
- **Качество и тестирование**: `pytest`, `colcon test`, `ruff`.
- **Системы координат**: ROS 2 `REP-103` (ENU мир, FLU тело дрона) ↔ PX4/MAVSDK (NED мир, FRD тело дрона); конвертация выполняется строго в `uav_control/transforms.py`.
- **Плановая структура репозитория**:
  - `AGENTS.md`, `.gitattributes`, `.gitignore`, `docker-compose.yml`, `docker-compose.nvidia.yml`
  - `docker/Dockerfile` (multi-arch), `docker/entrypoint.sh`
  - `docs/SPEC.md`, `docs/PLAN.md`, `docs/PROGRESS.md`
  - `ros2_ws/src/uav_interfaces/` — `.msg`/`.srv` контракты
  - `ros2_ws/src/uav_sim/` — миры Gazebo, SDF-модель ворот, единый конфиг ворот `config/gates.yaml`, конфиги `ros_gz_bridge`, launch-файлы
  - `ros2_ws/src/uav_control/` — `transforms.py`, `safety.py`, узел MAVSDK Offboard, `dummy_flight`, `test/`
  - `ros2_ws/src/uav_benchmark/` — базовый логгер прохождения ворот и времени полёта
  - `scripts/smoke_flight.sh` — воспроизводимая end-to-end smoke-проверка

## 5. Non-Goals (вне скоупа)
Явно **не** входит в этот репозиторий или в этап `[NOW]` (не реализовывать без согласования):
- **Вне репозитория навсегда**:
  - Код самих автопилотов (YOLO + solvePnP/IBVS и биоинспирированный SNN на коннектоме MaleCNS) — живут в отдельных репозиториях.
  - Прошивка, драйверы и развёртывание на физический дрон / реальное железо.
- **Отложено в `[BACKLOG]` (вне `[NOW]`)**:
  - Полная гоночная трасса (6–10+ ворот, препятствия, генератор конфигураций).
  - Интеграция VIO / визуальной одометрии вместо штатного PX4 EKF2.
  - Кастомная аэродинамическая/динамическая модель гоночного дрона и тюнинг камеры.
  - Полный бенчмарк (точность центра ворот, end-to-end latency, нагрузка CPU/RAM, отчёты CSV/JSON).
  - Публикация базового multi-arch Docker-образа (GHCR) и `vcstool` (`*.repos`) для подключения к репозиториям автопилотов.
  - Настройка CI в GitHub Actions.

## 6. Границы Do-Not-Touch
- Не модифицировать вручную исходный код PX4 или Gazebo (использовать только декларативные конфиги, модели, миры и launch-файлы данного репозитория).
- Не коммитить артефакты сборки (`build/`, `install/`, `log/`), кэши, секреты, токены и локальные `.env`.
- Не пересоздавать Git-репозиторий и не изменять `origin` (`SWAGA-AIR/drone-sim-core`).
- Не изменять поля и типы утверждённых контрактов `uav_interfaces` без явного согласования команды/пользователя.

## 7. Стратегия тестирования и верификации
- **Выбранный уровень**: **Pragmatic Tests**.
- **Обоснование**: быстрое продвижение к предзащите при обязательном покрытии критической математики, safety-логики и контрактов автотестами, а также воспроизводимой smoke-проверке всей симуляции.
- **Изоляция выполнения**: **Standard (выкл.)** — работа в обычном workspace и ветках Git без дополнительных ограничений песочницы/worktree в `AGENTS.md`.
- **Команды проверки**:
  - `docker compose config` и `docker compose -f docker-compose.yml -f docker-compose.nvidia.yml config` — валидация Compose-профилей CPU и NVIDIA GPU.
  - `docker compose build` — сборка multi-arch Docker-окружения.
  - `colcon build --symlink-install` — сборка ROS 2-пакетов (`uav_interfaces`, `uav_sim`, `uav_control`, `uav_benchmark`).
  - `ruff check ros2_ws/src` — линтинг Python-кода.
  - `pytest` / `colcon test` — юнит-тесты `uav_control` (конвертация осей, safety/watchdog) и базового чекера.
- **Smoke-проверка**: `./scripts/smoke_flight.sh` — headless запуск Gazebo + PX4 SITL + `uav_control` + `dummy_flight` + базовый чекер с проверкой живых топиков и пролёта 1–2 ворот.

## 8. Критерии приёмки (`[NOW]`)
Работа этапа предзащиты считается завершённой только при выполнении всех пунктов:
- [ ] **AC1**: Созданы и валидны `.gitattributes` (LF), multi-arch `docker/Dockerfile` (`linux/amd64` + `linux/arm64`), `docker-compose.yml` (CPU) и `docker-compose.nvidia.yml` (GPU) с визуализацией через noVNC / Foxglove Bridge.
- [ ] **AC2**: Пакет `uav_interfaces` собирается без ошибок; `ControlCommand.msg` содержит `std_msgs/Header header`, `yaw_rate`, режимы `VELOCITY_BODY`/`POSITION_LOCAL` и `timeout_ms`; присутствуют `VehicleStatus.msg`, `SetArm.srv`, `SetOffboard.srv`.
- [ ] **AC3**: При запуске `uav_sim` в ROS 2 публикуются живые сообщения в `/camera/image_raw`, `/camera/camera_info`, `/uav/odometry` и `/uav/status`.
- [ ] **AC4**: Узел `uav_control` (MAVSDK) работает с `use_sim_time: true`, корректно преобразует ENU/FLU ↔ NED/FRD, проверяет свежесть команд по `header.stamp`/`timeout_ms` строго через ROS-часы (`get_clock().now()`), выполняет pre-stream начального setpoint внутри `SetOffboard.srv` и соблюдает лимиты безопасности; `ruff` и юнит-тесты (`pytest` / `colcon test`) зелёные.
- [ ] **AC5**: `dummy_flight` автономно взлетает в Offboard и пролетает 1–2 ворота, читая их координаты (как и `uav_benchmark`) из единого `ros2_ws/src/uav_sim/config/gates.yaml`, что подтверждается логом базового чекера и нулевым кодом выхода `./scripts/smoke_flight.sh`.
- [ ] **AC6**: Все Verification Gates пройдены с реальным выводом, Non-Goals не добавлены, границы Do-Not-Touch не нарушены.
