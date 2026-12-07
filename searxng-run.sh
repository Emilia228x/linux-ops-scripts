#!/bin/sh
# SearXNG для LibreChat, без compose.
#   searxng-run run   пересоздать контейнер и запустить в переднем плане (для dinit)
#   searxng-run stop  остановить контейнер
# Весь вывод скрипта и podman пишется в ~/.local/state/searxng/searxng.log

set -eu

HOME="${HOME:-$HOME}"
export HOME
XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export XDG_RUNTIME_DIR

# Логирование: всё, что выводится дальше, уходит в файл
LOG_DIR="$HOME/.local/state/searxng"
LOG="$LOG_DIR/searxng.log"
mkdir -p "$LOG_DIR"
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 5242880 ]; then
    mv -f "$LOG" "$LOG.1"
fi
exec >>"$LOG" 2>&1

PODMAN=/usr/bin/podman
NAME=librechat-searxng
IMAGE=docker.io/searxng/searxng:latest
FRONT_NET=librechat_front   # сеть LibreChat, alias searxng нужен для SEARXNG_INSTANCE_URL
TOR_NET=tor_default         # сеть compose-проекта tor, там живёт tor-client
HOST_IP="${HOST_IP:-192.168.0.90}"
CONF_DIR="$HOME/.config/searxng"
CONTACT_URL="${CONTACT_URL:-mailto:admin@example.com}"

log() {
    printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

create() {
    if ! "$PODMAN" network exists "$TOR_NET"; then
        log "сети $TOR_NET нет: сначала поднимите compose-проект tor"
        return 1
    fi
    "$PODMAN" network exists "$FRONT_NET" || "$PODMAN" network create "$FRONT_NET" >/dev/null
    "$PODMAN" image exists "$IMAGE" || "$PODMAN" pull "$IMAGE" >/dev/null
    "$PODMAN" rm -f "$NAME" >/dev/null 2>&1 || true
    "$PODMAN" create \
        --name "$NAME" \
        --network "$FRONT_NET:alias=searxng" \
        --network "$TOR_NET" \
        -p "$HOST_IP:8282:8282" \
        -e SEARXNG_CONTACT_URL="$CONTACT_URL" \
        -e SEARXNG_BASE_URL="http://$HOST_IP:8282/" \
        -e SEARXNG_BIND_ADDRESS=0.0.0.0 \
        -e SEARXNG_PORT=8282 \
        -v "$CONF_DIR:/etc/searxng:ro" \
        --tmpfs /tmp \
        --cap-drop ALL \
        --cap-add CHOWN --cap-add SETUID --cap-add SETGID \
        --security-opt no-new-privileges:true \
        "$IMAGE" >/dev/null
}

wait_net() {
    i=0
    while ! "$PODMAN" network exists "$TOR_NET"; do
        i=$((i + 1))
        if [ "$i" -gt 60 ]; then
            return 1
        fi
        sleep 2
    done
    return 0
}

run() {
    log "старт"
    sleep 5
    if ! wait_net; then
        log "сети $TOR_NET не появилось за 2 минуты"
        sleep 60
        exit 1
    fi
    if ! create; then
        log "не удалось создать контейнер $NAME"
        sleep 60
        exit 1
    fi
    log "запускаю $NAME"
    exec "$PODMAN" start --attach "$NAME"
}

stop() {
    log "останавливаю $NAME"
    "$PODMAN" stop -t 10 "$NAME" >/dev/null 2>&1 || true
    log "$NAME остановлен"
}

case "${1:-}" in
    run)  run ;;
    stop) stop ;;
    *)    echo "использование: $0 run|stop" >&2; exit 2 ;;
esac
