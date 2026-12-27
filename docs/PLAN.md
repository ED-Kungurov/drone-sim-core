# План выполнения: `drone-sim-core`

> **Правило выполнения:** Работать последовательно. Не переходить к следующему шагу, пока Verification Gate текущего шага не прошёл с реальным выводом, не обновлён [`docs/PROGRESS.md`](./PROGRESS.md) и не сделан атомарный локальный коммит. При непредвиденной развилке или блокере остановиться и уточнить у пользователя.

---

## [NOW] Этап предзащиты (30% готовности — базовый end-to-end контур без ИИ)

### Фаза 1: Инфраструктура и контракты

#### Шаг 1: Гигиена репозитория и кроссплатформенный Docker-каркас [#9](https://github.com/SWAGA-AIR/drone-sim-core/issues/9)
- **Цель**: Обеспечить одинаковую сборку и запуск симуляции на Windows/WSL2 (`amd64`, CPU/NVIDIA GPU) и macOS (`arm64`, CPU) без проблем с CRLF и X11.
- **Целевые файлы**: `.gitattributes`, `.gitignore`, `docker/Dockerfile`, `docker/entrypoint.sh`, `docker-compose.yml`, `docker-compose.nvidia.yml`.
- **Подход (Pragmatic)**:
  - Создать `.gitattributes` с `eol=lf` для всех скриптов, конфигов, моделей, `.msg`/`.srv` и `Dockerfile`.
  - Создать `.gitignore` (`build/`, `install/`, `log/`, `__pycache__/`, `.env`, артефакты ОС/IDE).
  - Написать multi-arch `docker/Dockerfile` (`linux/amd64` + `linux/arm64`, без хардкода архитектуры) на Ubuntu 24.04 + ROS 2 Jazzy + Gazebo Harmonic + PX4 SITL + `mavsdk` + `ruff`/`pytest` + noVNC / Foxglove Bridge.
  - Добавить базовый CPU `docker-compose.yml` и опциональный `docker-compose.nvidia.yml`.
- **Verification Gate**: `docker compose config > /dev/null && docker compose -f docker-compose.yml -f docker-compose.nvidia.yml config > /dev/null && docker compose build` → Ожидаемо: код выхода 0, оба профиля валидны, образ собирается без архитектурного хардкода.
- **Commit Checkpoint**: `chore: add multi-arch docker setup, compose profiles, and LF gitattributes`

#### Шаг 2: Пакет интерфейсов `uav_interfaces` [#13](https://github.com/SWAGA-AIR/drone-sim-core/issues/13)
- **Цель**: Зафиксировать общие ROS 2 `.msg`/`.srv` контракты для обоих автопилотов (CV и SNN).
- **Целевые файлы**: `ros2_ws/src/uav_interfaces/package.xml`, `ros2_ws/src/uav_interfaces/CMakeLists.txt`, `ros2_ws/src/uav_interfaces/msg/ControlCommand.msg`, `ros2_ws/src/uav_interfaces/msg/VehicleStatus.msg`, `ros2_ws/src/uav_interfaces/srv/SetArm.srv`, `ros2_ws/src/uav_interfaces/srv/SetOffboard.srv`.
- **Подход (Pragmatic)**:
  - Реализовать `ControlCommand.msg` с обязательными `std_msgs/Header header`, `yaw_rate`, режимами `MODE_VELOCITY_BODY = 0` и `MODE_POSITION_LOCAL = 1`, `timeout_ms`.
  - Реализовать `VehicleStatus.msg`, `SetArm.srv`, `SetOffboard.srv` строго по `docs/SPEC.md` (R4).
- **Verification Gate**: `colcon build --packages-select uav_interfaces && ros2 interface show uav_interfaces/msg/ControlCommand` (внутри контейнера) → Ожидаемо: сборка без ошибок; в выводе присутствуют `std_msgs/Header header`, `yaw_rate` и `timeout_ms`.
- **Commit Checkpoint**: `feat(interfaces): define uav_interfaces messages and services`

---

### Фаза 2: Симуляция и управление

#### Шаг 3: Пакет симуляции `uav_sim` [#10](https://github.com/SWAGA-AIR/drone-sim-core/issues/10)
- **Цель**: Поднять мир Gazebo Harmonic с 1–2 гоночными воротами, единым конфигом ворот, моделью PX4 `x500_mono_cam` (EKF2), мостом `ros_gz_bridge` и визуализацией.
- **Целевые файлы**: `ros2_ws/src/uav_sim/package.xml`, `ros2_ws/src/uav_sim/CMakeLists.txt`, `ros2_ws/src/uav_sim/models/racing_gate/model.sdf`, `ros2_ws/src/uav_sim/worlds/basic_gates.sdf`, `ros2_ws/src/uav_sim/config/gates.yaml`, `ros2_ws/src/uav_sim/config/ros_gz_bridge.yaml`, `ros2_ws/src/uav_sim/launch/sim.launch.py`.
- **Подход (Pragmatic)**:
  - Создать переиспользуемую SDF-модель ворот, базовый мир с 1–2 воротами и единый YAML-конфиг координат/параметров ворот `config/gates.yaml` (единый источник правды для `uav_sim`, `dummy_flight` и `uav_benchmark`).
  - Настроить `ros_gz_bridge` для обязательного проброса `/clock`, `/camera/image_raw` и `/camera/camera_info`.
  - Добавить launch-файл для запуска PX4 SITL (`x500_mono_cam`), Gazebo (headless), моста и Foxglove Bridge / noVNC с параметром `use_sim_time: true` для всех ROS 2 узлов.
- **Verification Gate**: `colcon build --packages-select uav_sim` + headless запуск симуляции и проверка `ros2 topic echo --once /camera/camera_info` и `ros2 topic hz /camera/image_raw` → Ожидаемо: живые кадры, `/clock` и `camera_info` публикуются стабильно.
- **Commit Checkpoint**: `feat(sim): add Gazebo racing world, gates, x500_mono_cam bridge and launch files`

#### Шаг 4: Чистая логика `uav_control` (трансформы и safety) + тесты [#12](https://github.com/SWAGA-AIR/drone-sim-core/issues/12)
- **Цель**: Инкапсулировать математику координат и защитную логику отдельно от MAVSDK/ROS I/O и покрыть её юнит-тестами.
- **Целевые файлы**: `ros2_ws/src/uav_control/uav_control/transforms.py`, `ros2_ws/src/uav_control/uav_control/safety.py`, `ros2_ws/src/uav_control/test/test_transforms.py`, `ros2_ws/src/uav_control/test/test_safety.py`.
- **Подход (Pragmatic)**:
  - Реализовать преобразования **ENU / FLU (`REP-103`) ↔ NED / FRD** для позиций, скоростей, углов yaw и `yaw_rate`.
  - Реализовать проверку свежести команд по `header.stamp` и `timeout_ms` относительно переданного времени ROS-часов (`now_ns` от `get_clock().now()`; системное время `time.time()`/`time.monotonic()` запрещено для корректной работы при `RTF < 1.0`), переход в hold при устаревании, clamping скоростей/`yaw_rate`/высоты.
  - Написать целевые `pytest`-тесты на граничные случаи (знаки осей, устаревшие/будущие метки времени, сценарий `RTF < 1.0` с расхождением sim-time и wall-time, превышение лимитов).
- **Verification Gate**: `ruff check ros2_ws/src/uav_control && pytest ros2_ws/src/uav_control/test` → Ожидаемо: 0 замечаний линтера, все тесты зелёные.
- **Commit Checkpoint**: `feat(control): add ENU/NED transforms and safety watchdog with unit tests`

#### Шаг 5: Узел `uav_control` на Python (`rclpy` + `mavsdk`) [#7](https://github.com/SWAGA-AIR/drone-sim-core/issues/7)
- **Цель**: Реализовать Offboard-контроллер ROS 2, связывающий `/uav/cmd` и сервисы с PX4 SITL через MAVSDK.
- **Целевые файлы**: `ros2_ws/src/uav_control/package.xml`, `ros2_ws/src/uav_control/setup.py`, `ros2_ws/src/uav_control/uav_control/offboard_node.py`, `ros2_ws/src/uav_control/config/control.yaml`.
- **Подход (Pragmatic)**:
  - Зафиксировать `use_sim_time: true` в параметрах узла и `control.yaml`; передавать в `safety.py` текущее время строго через `self.get_clock().now()`.
  - Реализовать сервисы `SetArm`/`SetOffboard` (в `SetOffboard.srv` перед вызовом `offboard.start()` узел сам выполняет pre-stream начального setpoint — требование PX4), публикацию `/uav/odometry` (ENU/FLU) и `/uav/status`.
  - Обрабатывать `/uav/cmd` в режимах `VELOCITY_BODY` (с `yaw_rate`) и `POSITION_LOCAL`, используя `transforms.py` и `safety.py`.
- **Verification Gate**: `colcon build --packages-select uav_control && ruff check ros2_ws/src/uav_control && colcon test --packages-select uav_control` + запуск рядом с PX4 SITL и проверка `ros2 topic echo --once /uav/odometry` и `/uav/status` → Ожидаемо: пакет собран, тесты зелёные, телеметрия живая.
- **Commit Checkpoint**: `feat(control): implement MAVSDK offboard ROS 2 node`

---

### Фаза 3: End-to-End Dummy-полёт и Self-Review

#### Шаг 6: Dummy-миссия, базовый `uav_benchmark` и smoke-скрипт [#11](https://github.com/SWAGA-AIR/drone-sim-core/issues/11)
- **Цель**: Замкнуть базовый end-to-end контур без ИИ: автоматический взлёт, пролёт 1–2 ворот и фиксация результата.
- **Целевые файлы**: `ros2_ws/src/uav_control/uav_control/dummy_flight.py`, `ros2_ws/src/uav_benchmark/package.xml`, `ros2_ws/src/uav_benchmark/setup.py`, `ros2_ws/src/uav_benchmark/uav_benchmark/gate_logger.py`, `ros2_ws/src/uav_benchmark/test/test_gate_logger.py`, `scripts/smoke_flight.sh`.
- **Подход (Pragmatic)**:
  - Реализовать `dummy_flight.py` (`use_sim_time: true`): читает координаты ворот из единого `ros2_ws/src/uav_sim/config/gates.yaml` (без дублирования координат в коде), вызывает `SetArm`, переводит в `SetOffboard` (с автоматическим pre-stream в `uav_control`), летит через 1–2 ворота и зависает/садится.
  - Реализовать минимальный `gate_logger.py` (`use_sim_time: true`, читает те же ворота из `uav_sim/config/gates.yaml`, детекция пересечения плоскости ворот по `/uav/odometry` + замер времени по ROS-часам) и юнит-тест логики пересечения.
  - Собрать воспроизводимый `./scripts/smoke_flight.sh`.
- **Verification Gate**: `ruff check ros2_ws/src && colcon build && colcon test && ./scripts/smoke_flight.sh` → Ожидаемо: дрон взлетает в Offboard, проходит 1–2 ворота, чекер логирует прохождение и завершается с кодом 0.
- **Commit Checkpoint**: `feat(mission): add dummy gate flight, basic benchmark logger, and smoke script`

#### Шаг 7: Финальный Self-Review против `docs/SPEC.md` [#8](https://github.com/SWAGA-AIR/drone-sim-core/issues/8)
- **Цель**: Сверить итоговый diff этапа `[NOW]` со всеми критериями приёмки, `Non-Goals` и `Do-Not-Touch`.
- **Целевые файлы**: все изменённые/созданные файлы (`git diff`), `docs/PROGRESS.md`.
- **Чек-лист ревью**:
  - Подтвердить каждый критерий `AC1`–`AC6` реальным выводом команд.
  - Проверить LF-окончания строк и отсутствие хардкода архитектуры в `docker/Dockerfile`.
  - Убедиться, что нет лишних отладочных файлов, секретов, правок за рамками скоупа и артефактов сборки в Git.
  - Обновить `docs/PROGRESS.md` итоговым статусом этапа `[NOW]`.
- **Verification Gate**: полный прогон `docker compose config`, `ruff check ros2_ws/src`, `pytest` / `colcon test` и `./scripts/smoke_flight.sh` → Ожидаемо: все проверки зелёные.
- **Commit Checkpoint**: `docs: finalize progress after self-review of [NOW] milestone`

---

## [BACKLOG] Следующие этапы (синхронизация с GitHub Issues и канбан-доской через `gh` CLI)

> **Процесс синхронизации:** канбан-доска — [SWAGA-AIR Project #1](https://github.com/orgs/SWAGA-AIR/projects/1) (`--owner SWAGA-AIR`, номер проекта `1`). Для каждой задачи ниже создаётся Issue через `gh issue create --repo SWAGA-AIR/drone-sim-core ...`, карточка добавляется на канбан-доску через `gh project item-add 1 --owner SWAGA-AIR --url <URL>`, а плейсхолдер `[TBD — #N]` заменяется реальным номером `#N`.

- **B1**: Полная гоночная трасса (замкнутый круг 6–10 ворот, разная высота и углы, препятствия, параметризованный конфиг трассы) [#1](https://github.com/SWAGA-AIR/drone-sim-core/issues/1)
- **B2**: Интеграция VIO / визуальной одометрии в PX4 EKF2 (замена штатного GPS/ground-truth) [#2](https://github.com/SWAGA-AIR/drone-sim-core/issues/2)
- **B3**: Полноценный модуль бенчмарка (`uav_benchmark`): время круга, точность пролёта относительно центра ворот, замер end-to-end latency по `ControlCommand.header.stamp`, профилирование CPU/RAM, экспорт отчётов CSV/JSON [#3](https://github.com/SWAGA-AIR/drone-sim-core/issues/3)
- **B4**: Упаковка и публикация базового multi-arch Docker-образа (GHCR) и конфигурация `vcstool` (`*.repos`) для подключения `drone-sim-core` к репозиториям автопилотов (CV и SNN) [#4](https://github.com/SWAGA-AIR/drone-sim-core/issues/4)
- **B5**: Кастомная модель гоночного дрона и тюнинг параметров PX4/камеры (динамика, тяговооружённость, FOV/FPS) [#5](https://github.com/SWAGA-AIR/drone-sim-core/issues/5)
- **B6**: Настройка CI в GitHub Actions (`ruff`, `pytest`, `colcon build`/`colcon test`, проверка multi-arch сборки и LF-окончаний) [#6](https://github.com/SWAGA-AIR/drone-sim-core/issues/6)
