#!/bin/bash
# Arranque de qtbar (barra, sidebar y pomodoro). Reemplaza a eww/auto_bar.sh.
# qtbar gestiona sola las barras de cada monitor y las recrea al conectar o
# desconectar pantallas: no hace falta escuchar eventos aquí.
DIR="$(cd "$(dirname "$0")" && pwd)"
pkill -x qtbar
while pgrep -x qtbar >/dev/null; do sleep 0.1; done
exec "$DIR/build/qtbar"
