#!/usr/bin/env bash

set -u

ROOT="$HOME/.compose"
DINIT_BOOT="$HOME/.config/dinit.d/boot.d"
FAILED=0
EXPECTED_NAMES=()     # контейнеры, которые должны быть запущены
EXPECTED_PROJECTS=()  # compose-проекты, которые должны быть запущены
ALLOWED=()            # всё, что должно быть запущено
PLAN=()               # сервисы boot.d: имя|тип|контейнер или проект

# Значение ключа из файла сервиса dinit (key = value)
svc_value() {
    sed -n "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*//p" "$1" | head -n 1
}

# Имя контейнера из строки «#podman-container: имя» в файле сервиса
svc_container() {
    sed -nE 's/^#podman-container:[[:space:]]*([^[:space:]]+).*/\1/p' "$1" | head -n 1
}

# in_list значение элементы...
in_list() {
    local v="$1" x
    shift
    for x in "$@"; do
        [[ "$x" == "$v" ]] && return 0
    done
    return 1
}

# Ждём, пока контейнер начнёт работать (обёртка создаёт его с задержкой)
wait_running() {
    local c="$1" i
    for i in $(seq 1 30); do
        [[ "$(podman inspect -f '{{.State.Running}}' "$c" 2>/dev/null)" == "true" ]] && return 0
        sleep 1
    done
    return 1
}

# Имя compose-проекта: name: из файла, иначе имя каталога
compose_project() {
    local wd="$1" file="$2" name=""
    [[ -n "$file" ]] || file=$(find "$wd" -maxdepth 1 -name '*compose*.y*ml' 2>/dev/null | head -n 1)
    if [[ -n "$file" && -f "$file" ]]; then
        name=$(sed -nE 's/^name:[[:space:]]*"?([^"[:space:]#]+).*/\1/p' "$file" | head -n 1)
    fi
    echo "${name:-$(basename "$wd")}"
}

# Запущенные контейнеры проекта: по меткам podman-compose и docker compose,
# а если меток нет, по префиксу имени <проект>_
project_containers() {
    local p="$1" out
    out=$(
        podman ps --filter "label=io.podman.compose.project=$p" --format '{{.Names}}'
        podman ps --filter "label=com.docker.compose.project=$p" --format '{{.Names}}'
    )
    if [[ -z "$out" ]]; then
        out=$(podman ps --format '{{.Names}}' | awk -v p="${p}_" 'index($0, p) == 1')
    fi
    printf '%s\n' "$out" | sort -u | sed '/^$/d'
}

# 1. Загрузка образов. Здесь ничего не запускаем.
mapfile -t DIRS < <(
    find "$ROOT" -type f \
        \( -name compose.yaml \
        -o -name compose.yml \
        -o -name docker-compose.yaml \
        -o -name docker-compose.yml \
        -o -name podman-compose.yml \) \
        -printf '%h\n' | sort -u
)

for DIR in "${DIRS[@]}"; do
    echo
    echo "=== Загрузка образов: $DIR ==="
    if ! (cd "$DIR" && podman compose pull); then
        echo "Ошибка загрузки образов: $DIR"
        FAILED=1
    fi
done

if (( FAILED == 0 )); then
    echo
    echo "=== Удаление неиспользуемых образов ==="
    podman image prune -f
else
    echo "Есть ошибки. Очистка образов пропущена."
fi

# 2. Разбор сервисов boot.d
if [[ ! -d "$DINIT_BOOT" ]]; then
    echo "Каталог $DINIT_BOOT не найден"
    exit 1
fi

echo
echo "=== Разбор сервисов из $DINIT_BOOT ==="
for SVC in "$DINIT_BOOT"/*; do
    [[ -e "$SVC" ]] || continue
    NAME=$(basename "$SVC")
    CMD=$(svc_value "$SVC" command)
    WD=$(svc_value "$SVC" working-dir)
    MARK=$(svc_container "$SVC")

    if [[ -n "$MARK" ]]; then
        echo "$NAME: контейнер $MARK (по метке в файле)"
        PLAN+=("$NAME|run|$MARK")
    elif [[ "$CMD" =~ podman[[:space:]]+(run|start)([[:space:]]|$) ]]; then
        C=$(echo "$CMD" | awk '{for (i = 1; i < NF; i++) if ($i == "--name" || $i == "start") { print $(i + 1); exit }}')
        if [[ -z "$C" ]]; then
            echo "Не найдено имя контейнера: $NAME"
            FAILED=1
            continue
        fi
        echo "$NAME: контейнер $C"
        PLAN+=("$NAME|run|$C")
    elif [[ "$CMD" =~ podman(-|[[:space:]]+)compose ]]; then
        CFILE=$(echo "$CMD" | sed -nE 's/.* -f ([^ ]+).*/\1/p')
        if [[ -z "$WD" && -n "$CFILE" ]]; then
            WD=$(dirname "$CFILE")
        fi
        if [[ -z "$WD" ]]; then
            echo "Нет working-dir, не могу определить проект: $NAME"
            FAILED=1
            continue
        fi
        P=$(compose_project "$WD" "$CFILE")
        echo "$NAME: compose-проект $P"
        PLAN+=("$NAME|compose|$P")
    else
        echo "Пропуск (не podman): $NAME"
    fi
done

# 3. Останавливаем сервисы в dinit, иначе сервис с restart = true
#    поднимет контейнер обратно, как только его остановят
echo
echo "=== Остановка сервисов из boot.d ==="
for ITEM in "${PLAN[@]}"; do
    dinitctl stop "${ITEM%%|*}" >/dev/null 2>&1
done

# 4. Останавливаем все контейнеры
echo
echo "=== Остановка всех контейнеров ==="
podman stop -a

# 5. Запускаем сервисы из boot.d
echo
echo "=== Запуск сервисов из boot.d ==="
for ITEM in "${PLAN[@]}"; do
    IFS='|' read -r NAME KIND ARG <<< "$ITEM"
    echo
    echo "--- $NAME ($KIND: $ARG)"
    if ! dinitctl start "$NAME"; then
        echo "Не удалось запустить сервис: $NAME"
        FAILED=1
        continue
    fi
    if [[ "$KIND" == run ]]; then
        EXPECTED_NAMES+=("$ARG")
    else
        EXPECTED_PROJECTS+=("$ARG")
    fi
done

# 6. Сверка
echo
echo "=== Сверка запущенных контейнеров ==="
for C in "${EXPECTED_NAMES[@]}"; do
    if wait_running "$C"; then
        echo "OK: контейнер $C"
        ALLOWED+=("$C")
    else
        echo "Не запущен: контейнер $C"
        FAILED=1
    fi
done

for P in "${EXPECTED_PROJECTS[@]}"; do
    mapfile -t PC < <(project_containers "$P")
    if (( ${#PC[@]} > 0 )); then
        echo "OK: проект $P (${PC[*]})"
        ALLOWED+=("${PC[@]}")
    else
        echo "Не запущен: проект $P"
        FAILED=1
    fi
done

echo
echo "=== Запущенные контейнеры вне boot.d ==="
while read -r RUN; do
    [[ -n "$RUN" ]] || continue
    in_list "$RUN" "${ALLOWED[@]}" || echo "Лишний: $RUN"
done < <(podman ps --format '{{.Names}}')

exit "$FAILED"
