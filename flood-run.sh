#!/usr/bin/env bash
# flood-open.sh: поднимает flood через podman-compose, если он не отвечает,
# и открывает веб-интерфейс новой вкладкой в браузере по умолчанию.
#
# Переменные (необязательные):
#   FLOOD_DIR   папка compose-проекта          (по умолчанию ~/.compose/flood)
#   FLOOD_FILE  имя compose-файла              (по умолчанию podman-compose.yaml)
#   FLOOD_PORT  порт, на котором слушает flood (по умолчанию 3000)

set -euo pipefail

FLOOD_DIR="${FLOOD_DIR:-$HOME/.compose/flood}"
FLOOD_FILE="${FLOOD_FILE:-podman-compose.yml}"
FLOOD_PORT="${FLOOD_PORT:-3000}"
URL="http://localhost:${FLOOD_PORT}"
WAIT_SECONDS=30

is_up() {
    curl -fsS -o /dev/null --max-time 2 "$URL"
}

# Запуск в фоне без вывода в терминал
launch() {
    "$@" >/dev/null 2>&1 &
}

# Открывает URL новой вкладкой в браузере по умолчанию.
# xdg-open не задаёт способ открытия, поэтому браузер вызывается напрямую
# с флагом, который открывает вкладку, а не окно.
open_new_tab() {
    local desktop bin=""
    desktop=$(xdg-settings get default-web-browser 2>/dev/null || true)

    case "$desktop" in
        firefox.desktop)                           bin=firefox ;;
        librewolf.desktop)                         bin=librewolf ;;
        chromium.desktop|chromium-browser.desktop) bin=chromium ;;
        google-chrome.desktop)                     bin=google-chrome-stable ;;
        brave-browser.desktop)                     bin=brave ;;
        org.mozilla.firefox.desktop)
            launch flatpak run org.mozilla.firefox --new-tab "$URL"
            return ;;
    esac

    if [ -n "$bin" ] && command -v "$bin" >/dev/null; then
        case "$bin" in
            firefox|librewolf) launch "$bin" --new-tab "$URL" ;;
            *)                 launch "$bin" "$URL" ;;
        esac
    else
        # Браузер не в списке: отдаём ссылку системе
        launch xdg-open "$URL"
    fi
}

command -v podman-compose >/dev/null || { echo "podman-compose не найден" >&2; exit 1; }
command -v curl >/dev/null || { echo "curl не найден" >&2; exit 1; }

if is_up; then
    echo "flood уже работает: $URL"
else
    echo "flood не запущен, поднимаю через podman-compose..."
    [ -f "$FLOOD_DIR/$FLOOD_FILE" ] || { echo "нет файла $FLOOD_DIR/$FLOOD_FILE" >&2; exit 1; }
    (cd "$FLOOD_DIR" && podman-compose -f "$FLOOD_FILE" up -d)

    for _ in $(seq "$WAIT_SECONDS"); do
        is_up && break
        sleep 1
    done
    is_up || { echo "flood не ответил на $URL за ${WAIT_SECONDS} с" >&2; exit 1; }
    echo "flood поднят: $URL"
fi

open_new_tab
