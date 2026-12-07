#!/bin/env bash

# Запускаем KeePassXC в фоне
org.keepassxc.KeePassXC &

# Ждём появления окна (максимум 3 секунды, проверяем каждые 0.2с)
WID=""
for i in {1..15}; do
    WID=$(xdotool search --class "keepassxc" 2>/dev/null | head -n 1)
    if [ -n "$WID" ]; then
        break
    fi
    sleep 0.2
done

# Если окно найдено, меняем размер и центрируем
if [ -n "$WID" ]; then
    # Получаем размеры активного монитора через xrandr
    RESOLUTION=$(xrandr | grep " connected " | grep -oE '[0-9]+x[0-9]+' | head -n 1)
    SCREEN_W=$(echo "$RESOLUTION" | cut -dx -f1)
    SCREEN_H=$(echo "$RESOLUTION" | cut -dx -f2)
    
    # Защита от сбоев (если xrandr вдруг не отдаст размер)
    SCREEN_W=${SCREEN_W:-1280}
    SCREEN_H=${SCREEN_H:-1024}
    
    # Считаем координаты X и Y для идеального центра
    X=$(( (SCREEN_W - 800) / 2 ))
    Y=$(( (SCREEN_H - 600) / 2 ))
    
    # Принудительно задаем размер 800x600 и перемещаем в центр
    xdotool windowsize "$WID" 800 600
    xdotool windowmove "$WID" "$X" "$Y"
fi
