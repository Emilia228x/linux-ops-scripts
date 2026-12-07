# linux-ops-scripts

Коллекция Bash-скриптов для автоматизации и управления homelab-инфраструктурой на Podman, dinit, Hyprland и rTorrent.

## Скрипты

- **`flood-run.sh`** — запуск Flood (Web-UI для rTorrent) и открытие его в новой вкладке браузера.
- **`keepassxc-wrapper.sh`** — запуск KeePassXC с автоматическим центрированием окна на экране.
- **`podman-compose-update.sh`** — обновление всех compose-стеков (pull + перезапуск) с проверкой статуса контейнеров.
- **`rtorrent-run.sh`** — запуск rTorrent через dinit с настройкой FIFO и логированием.
- **`screenshot.sh`** — создание скриншотов (регион, монитор, весь экран) через `grim` и `slurp` с копированием в буфер.
- **`searxng-run.sh`** — управление контейнером SearXNG (создание, запуск, остановка) с логированием в файл.
- **`startlux-stack.sh`** — запуск стека StartLux (llama.cpp + startlux-decide) с ожиданием готовности.
- **`sunshine-display-watch.sh`** — создание/удаление виртуального монитора для Sunshine в Hyprland.

## Проверка
- `shellcheck *.sh` — проверка синтаксиса и безопасности.
- `bash -n *.sh` — проверка синтаксиса.
