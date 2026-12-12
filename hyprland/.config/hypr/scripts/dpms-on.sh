#!/bin/bash
# Enciende las pantallas tras suspender o tras inactividad.
#
# Al despertar, hypridle ejecutaba DOS "dpms on" casi a la vez (after_sleep_cmd
# y el on-resume del listener de DPMS). Con dos GPUs (eDP en la iGPU y HDMI en
# la dGPU) eso dispara un modeset doble y Hyprland 0.51 se cae en
# aquamarine/drmHandleEvent (ver ~/.cache/hyprland/hyprlandCrashReport*.txt).
# Aquí: un único "dpms on", con retardo para que la GPU termine de despertar,
# y solo si de verdad hay alguna pantalla apagada.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/hypr-dpms-on.lock"
flock -n 9 || exit 0          # ya hay otra instancia encendiendo las pantallas
sleep "${1:-1}"
if hyprctl monitors -j | grep -q '"dpmsStatus": *false'; then
    "$HOME/.config/hypr/scripts/hyprcompat" dispatch dpms on
fi
sleep 2                        # mantiene el lock: las llamadas duplicadas salen
