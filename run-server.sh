#!/usr/bin/env bash
# Serwer danych panelu. Petla podnosi go z powrotem, gdyby padl.
# Pod systemd nieuzywane - tam restartem zajmuje sie Restart=always.
cd "$(dirname "$(readlink -f "$0")")" || exit 1
mkdir -p logs
echo "[$(date '+%F %T')] start nadzorcy serwera" > logs/server.log

while :; do
  node server.js >> logs/server.log 2>&1
  echo "[$(date '+%F %T')] serwer zakonczyl sie, restart za 5 s" >> logs/server.log
  sleep 5
done
