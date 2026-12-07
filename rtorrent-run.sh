#!/bin/sh
set -eu
umask 077

state="$HOME/.local/state/rtorrent"
mkdir -p "$state" "$HOME/Games"

exec 2>>"$state/startup.log"

PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin:$PATH"
export PATH

# dinit передаёт TERM=unknown, и ncurses падает. rtorrent работает без терминала,
# поэтому задаём обычный тип терминала.
TERM=xterm-256color
export TERM

bin=$(command -v rtorrent) || { echo "rtorrent: not found in PATH" >&2; exit 1; }

rm -f "$state/rpc.sock"
sed "s|__HOME__|$HOME|g" "$HOME/.config/rtorrent/template.rc" > "$state/rtorrent.rc"

fifo="$state/stdin.fifo"
rm -f "$fifo"
mkfifo "$fifo"
exec 0<>"$fifo"

exec "$bin" -n -o import="$state/rtorrent.rc" >>"$state/rtorrent.log" 2>&1
