#!/bin/sh
# Instala el greeter de SDDM fijado a la iGPU. Ejecutar con sudo.
set -e
install -m 755 "$(dirname "$0")/sddm-weston-igpu" /usr/local/bin/sddm-weston-igpu
restorecon -v /usr/local/bin/sddm-weston-igpu 2>/dev/null || true
cat > /etc/sddm.conf.d/10-wayland-igpu.conf <<'CONF'
[Wayland]
CompositorCommand=/usr/local/bin/sddm-weston-igpu
CONF
echo "Instalado. Se aplica la próxima vez que aparezca el login de SDDM."
