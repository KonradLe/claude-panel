#!/usr/bin/env bash
# Rysowanie na ekranie 3.5" - tryb przyrostowy + stworek.
# Port wykrywany po sygnaturze sprzetowej (AUTO), zmiana /dev/ttyACM* nie psuje.
# Zatrzymanie BEZ smieci na ekranie: utworz plik stop.flag w tym katalogu
# albo wyslij procesowi SIGTERM (petla konczy sie miedzy zapisami).
cd "$(dirname "$(readlink -f "$0")")" || exit 1
mkdir -p logs
echo "[$(date '+%F %T')] start nadzorcy ekranu" > logs/screen.log

PY="${PANEL_PYTHON:-python3}"
LANG_ARG="${PANEL_LANG:-pl}"

while :; do
  "$PY" -u render.py --serial AUTO --interval 2 --blink 0.6 --tick 0.15 \
      --lang "$LANG_ARG" >> logs/screen.log 2>&1
  # stop.flag / SIGTERM konczy render.py z kodem 0 - wtedy nie wskrzeszamy
  code=$?
  if [ -e stop.flag ] || [ $code -eq 0 ]; then
    echo "[$(date '+%F %T')] petla ekranu zatrzymana swiadomie" >> logs/screen.log
    exit 0
  fi
  echo "[$(date '+%F %T')] petla ekranu zakonczyla sie ($code), restart za 5 s" >> logs/screen.log
  sleep 5
done
