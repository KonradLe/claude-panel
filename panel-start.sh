#!/usr/bin/env bash
# Uruchamia oba nadzorcze skrypty w tle - odpowiednik panel-start.vbs.
# Na Ubuntu wygodniej przez systemd (install.sh), to jest wariant "bez niczego".
cd "$(dirname "$(readlink -f "$0")")" || exit 1

setsid ./run-server.sh </dev/null >/dev/null 2>&1 &
# Ekran pobiera dane z serwera, wiec dajemy serwerowi chwile na wstanie.
sleep 4
setsid ./run-screen.sh </dev/null >/dev/null 2>&1 &

echo "Claude Panel wystartowal -> http://127.0.0.1:${PANEL_PORT:-4747}"
