#!/bin/bash
# Создаёт виртуальный монитор "Sunshine", пока запущен sunshine, и удаляет его после остановки.

NAME="Sunshine"
state=off

has_output() {
    hyprctl monitors | grep -q "^Monitor ${NAME} "
}

cleanup() {
    has_output && hyprctl output remove "$NAME" >/dev/null
    exit 0
}
trap cleanup TERM INT

while true; do
    if pgrep -x sunshine >/dev/null; then
        if [ "$state" = off ]; then
            hyprctl output create headless "$NAME" >/dev/null
            state=on
        fi
    else
        if [ "$state" = on ] || has_output; then
            hyprctl output remove "$NAME" >/dev/null
        fi
        state=off
    fi
    sleep 2
done
