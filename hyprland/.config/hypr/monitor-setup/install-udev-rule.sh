#!/bin/sh
# Permite al grupo wheel escribir /sys/class/drm/card*-{HDMI,DP}-*/status y
# /sys/class/drm/card*/uevent (para emitir el evento de hotplug), para
# que hypr_monitor_manager.py pueda "desconectar y reconectar" el monitor por
# software (off -> detect) en vez de cambiarle el modo en vivo, que congela la
# imagen del HDMI en la GPU dedicada.
set -e
[ "$(id -u)" = 0 ] || { echo "Ejecuta con sudo"; exit 1; }
cat > /etc/udev/rules.d/99-hypr-connector-status.rules <<'RULE'
ACTION=="add|change", SUBSYSTEM=="drm", KERNEL=="card*-HDMI-A-*|card*-DP-*", RUN+="/bin/sh -c 'chgrp wheel /sys%p/status && chmod 0664 /sys%p/status'"
ACTION=="add|change", SUBSYSTEM=="drm", KERNEL=="card[0-9]*", ENV{DEVTYPE}=="drm_minor", RUN+="/bin/sh -c 'chgrp wheel /sys%p/uevent && chmod 0664 /sys%p/uevent'"
RULE
udevadm control --reload-rules
udevadm trigger --subsystem-match=drm --action=change
udevadm settle
ls -l /sys/class/drm/card*-HDMI-A-*/status /sys/class/drm/card[0-9]/uevent
