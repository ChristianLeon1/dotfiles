#!/bin/bash
# =============================================================================
#  Actualizar Fedora (43 -> 45) y Hyprland (0.51 -> 0.57) con estos dotfiles
#
#    ./fedora-upgrade.sh pre    # 1) revisa, respalda, cambia repos y descarga
#    sudo dnf system-upgrade reboot   # 2) reinicia e instala (lo ofrece "pre")
#    ./fedora-upgrade.sh post   # 3) ya en Fedora 45: recompila y verifica
#
#  Variables: RELEASEVER=44 ./fedora-upgrade.sh pre   (por defecto 45)
#
#  Por qué hace falta:
#   - Fedora 43 dejó de tener soporte el 2026-12-02.
#   - El copr solopasha/hyprland está abandonado; sdegler/hyprland lo sustituye
#     y solo tiene builds para Fedora 44, 45 y rawhide.
#   - Hyprland 0.57 ya NO lee hyprland.conf: necesita ~/.config/hypr/hyprland.lua
#     (incluido en el paquete "hyprland" de este repo). hyprlock e hypridle
#     siguen usando sus .conf.
# =============================================================================
set -euo pipefail

RELEASEVER="${RELEASEVER:-45}"
HYPR="$HOME/.config/hypr"
QTSHELL="$HOME/.config/qtshell"
COPR_REPO=/etc/yum.repos.d/_copr:copr.fedorainfracloud.org:sdegler:hyprland.repo

say()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m[!] %s\033[0m\n' "$*"; }
die()  { printf '\033[1;31m[x] %s\033[0m\n' "$*"; exit 1; }
ask()  { read -rp "$1 [s/N] " r; [[ "$r" =~ ^[sSyY]$ ]]; }

[ "$(id -u)" -eq 0 ] && die "Ejecútalo como tu usuario (usa sudo por dentro)."

# ----------------------------------------------------------------------------- pre
pre() {
    local current
    current="$(rpm -E %fedora)"
    say "Fedora $current -> $RELEASEVER"
    [ "$current" -ge "$RELEASEVER" ] && die "Ya estás en Fedora $current."

    say "Comprobando la configuración Lua de Hyprland"
    [ -f "$HYPR/hyprland.lua" ] || die "Falta $HYPR/hyprland.lua (haz 'stow hyprland' desde ~/dotfiles)."
    if command -v luac >/dev/null; then
        luac -p "$HYPR/hyprland.lua" || die "hyprland.lua tiene errores de sintaxis"
        echo "  sintaxis Lua correcta"
    else
        warn "luac no está instalado: no se pudo revisar la sintaxis (sudo dnf install lua)"
    fi
    [ -x "$HYPR/scripts/hyprcompat" ] || die "Falta $HYPR/scripts/hyprcompat"

    say "Espacio en disco"
    local free_gb
    free_gb=$(df --output=avail -BG / | tail -1 | tr -dc '0-9')
    echo "  libres en /: ${free_gb} GB"
    if [ "$free_gb" -lt 15 ]; then
        warn "La actualización necesita ~10-15 GB libres (descarga + instalación)."
        warn "Libera espacio: sudo dnf clean all; flatpak uninstall --unused; docker system prune"
        ask "¿Continuar de todos modos?" || exit 1
    fi

    say "Respaldo de la configuración"
    local bk="$HOME/.config/hypr.antes-de-f$RELEASEVER-$(date +%Y%m%d-%H%M)"
    cp -a "$HYPR" "$bk" && echo "  $bk"

    say "Actualizando Fedora $current por completo (requisito de system-upgrade)"
    sudo dnf upgrade --refresh -y

    say "Repos: quitar solopasha/hyprland y añadir sdegler/hyprland"
    sudo rm -f /etc/yum.repos.d/_copr:copr.fedorainfracloud.org:solopasha:hyprland.repo
    # Escrito a mano (no con 'dnf copr enable') porque Fedora 43 no tiene chroot
    # en sdegler: así el repo usa $releasever y vale para la versión destino.
    sudo tee "$COPR_REPO" >/dev/null <<'REPO'
[copr:copr.fedorainfracloud.org:sdegler:hyprland]
name=Copr repo for hyprland owned by sdegler
baseurl=https://download.copr.fedorainfracloud.org/results/sdegler/hyprland/fedora-$releasever-$basearch/
type=rpm-md
skip_if_unavailable=True
gpgcheck=1
gpgkey=https://download.copr.fedorainfracloud.org/results/sdegler/hyprland/pubkey.gpg
repo_gpgcheck=0
enabled=1
enabled_metadata=1
REPO
    echo "  $COPR_REPO"

    say "Descargando Fedora $RELEASEVER (esto tarda)"
    # --allowerasing: algunos paquetes viejos de solopasha (p. ej. hyprland-uwsm)
    # no existen en sdegler y deben poder retirarse.
    sudo dnf system-upgrade download --releasever="$RELEASEVER" --allowerasing -y

    say "Listo para instalar"
    echo "  Al reiniciar se instala Fedora $RELEASEVER (20-40 min, no apagues)."
    echo "  Luego entra a Hyprland desde SDDM y ejecuta:  ~/dotfiles/fedora-upgrade.sh post"
    if ask "¿Reiniciar ahora para instalar?"; then
        sudo dnf system-upgrade reboot
    else
        echo "  Cuando quieras:  sudo dnf system-upgrade reboot"
    fi
}

# ---------------------------------------------------------------------------- post
post() {
    say "Fedora $(rpm -E %fedora) · $(rpm -q hyprland)"

    say "Paquetes de Hyprland y de qtshell"
    sudo dnf install -y --allowerasing \
        hyprland hypridle hyprlock xdg-desktop-portal-hyprland hyprpolkitagent \
        swww mpvpaper ffmpeg lua \
        qt6-qtbase-devel qt6-qtdeclarative-devel layer-shell-qt-devel cmake gcc-c++ \
        python3-pyside6 || warn "Algún paquete no se instaló; revisa la salida."

    say "Verificando hyprland.lua con el Hyprland instalado"
    if Hyprland --verify-config -c "$HYPR/hyprland.lua"; then
        echo "  configuración sin errores"
    else
        warn "Hyprland reportó errores en hyprland.lua: corrígelos antes de volver a entrar."
    fi
    if pgrep -x Hyprland >/dev/null; then
        hyprctl configerrors || true
    fi

    say "Recompilando qtbar (cambió la versión de Qt)"
    rm -rf "$QTSHELL/bar/build"
    cmake -S "$QTSHELL/bar" -B "$QTSHELL/bar/build" -DCMAKE_BUILD_TYPE=Release
    cmake --build "$QTSHELL/bar/build" -j"$(nproc)"

    say "Python: pywal16 y PySide6"
    # Si cambió la versión de Python, lo instalado con pip --user quedó en la
    # carpeta de la versión anterior. PySide6 ahora viene del paquete del sistema.
    python3 -c 'import PySide6' 2>/dev/null && echo "  PySide6 OK" || pip3 install --user PySide6
    command -v wal >/dev/null && wal --version >/dev/null 2>&1 && echo "  pywal OK" \
        || pip3 install --user --upgrade pywal16

    say "Regenerando colores (incluye ~/.cache/wal/colors-hyprland.lua)"
    "$QTSHELL/wallpaper/qtwall" --restore || warn "qtwall --restore falló"

    if pgrep -x Hyprland >/dev/null; then
        say "Reiniciando la barra"
        setsid -f "$QTSHELL/bar/start.sh" >/dev/null 2>&1 || true
    fi

    say "Hecho"
    echo "  Hyprland: $(hyprctl version -j 2>/dev/null | python3 -c 'import sys,json; print(json.load(sys.stdin).get("version","?"))' 2>/dev/null || echo '?')"
    echo "  Si algo falla, la config anterior está en ~/.config/hypr.antes-de-f*"
}

case "${1:-}" in
    pre)  pre ;;
    post) post ;;
    *)    sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
