#!/bin/bash
# qtshell: arranque de sesión (exec-once en hyprland.conf)
#   1. restaura el último fondo (imagen con swww o video con mpvpaper)
#   2. arranca qtbar (barra, sidebar y pomodoro)
DIR="$(cd "$(dirname "$0")" && pwd)"
"$DIR/wallpaper/qtwall" --restore &
exec "$DIR/bar/start.sh"
