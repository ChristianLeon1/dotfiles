#!/bin/bash

set -e

smart_clone() {
    local REPO_URL=$1
    # Si no das un nombre de carpeta, extrae el nombre del repo de la URL
    local REPO_DIR=${2:-$(basename "$REPO_URL" .git)}

    if [ -d "$REPO_DIR" ]; then
        echo "--> [Aviso]: La carpeta '$REPO_DIR' ya existe. Saltando clonado."
    else
        echo "--> [Info]: Clonando en '$REPO_DIR' con --depth=1..."
        git clone --depth=1 "$REPO_URL" "$REPO_DIR"
    fi
}

echo "░█▀▄░▀█▀░█▀▀░█▀█░█░█░█▀▀░█▀█░▀█▀░█▀▄░█▀█░░░█▀▀░█▀█░▀█▀░█▀▀░█▄█░█▀█"
echo "░█▀▄░░█░░█▀▀░█░█░▀▄▀░█▀▀░█░█░░█░░█░█░█░█░░░█▀▀░█░█░░█░░█░█░█░█░█▀█"
echo "░▀▀░░▀▀▀░▀▀▀░▀░▀░░▀░░▀▀▀░▀░▀░▀▀▀░▀▀░░▀▀▀░░░▀▀▀░▀░▀░▀▀▀░▀▀▀░▀░▀░▀░▀"

echo "Iniciando la instalación de Hyprland y herramientas relacionadas en Fedora"
sleep 2 

# --------------------------- Instalación de paquetes y dependencias -------------------------
#
echo "Actualizando el sistema..."
sudo dnf update -y

echo "Habilitando repositorios RPM Fusion para drivers y multimedia..."
sudo dnf install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm \
                    https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm
# Para Hyprland y herramientas relacionadas.
# solopasha/hyprland está abandonado (sin builds para Fedora 44+); sdegler/hyprland es
# su continuación. OJO: sdegler trae Hyprland >= 0.57, que ya NO lee hyprland.conf
# (solo hyprland.lua). Ver README: "Hyprland 0.57 y la configuración en Lua".
sudo dnf copr remove -y solopasha/hyprland 2>/dev/null || true
sudo dnf copr enable -y < /dev/null sdegler/hyprland

# Para Yazi (terminal file manager)
sudo dnf copr enable -y < /dev/null varlad/yazi 


echo "Instalando dependencias..."

PAQUETES=(
    # Herramientas Base y Compilación
    git stow wget curl gcc gcc-c++ make cmake cargo rust 
    nodejs npm ripgrep fd-find unzip wl-clipboard
    
    # Python y Qt (Desarrollo)
    python3 python3-pip python3-devel python3-gobject python3-neovim
    qt6-qtbase-devel qt6-qtsvg qt6-qtvirtualkeyboard qt6-qtmultimedia
    # qtshell: qtbar (C++/QML + layer-shell) y qtwall (PySide6)
    qt6-qtdeclarative-devel layer-shell-qt-devel python3-pyside6 rsync
    # spotify_status.py
    python3-dbus

    # Entorno Hyprland (rofi 2.x ya incluye el soporte Wayland de rofi-wayland)
    hyprland hypridle hyprlock xdg-desktop-portal-hyprland dunst fastfetch kitty yazi rofi
    grim slurp light brightnessctl pamixer playerctl ydotool sddm luarocks ImageMagick ImageMagick-devel
    # Scripts: dash (launcher/powermenu), pactl (micrófono), notify-send
    dash pulseaudio-utils libnotify
    # Fondos: imágenes (swww), videos (mpvpaper), fotogramas/miniaturas (ffmpeg de RPM Fusion)
    swww mpvpaper ffmpeg lua
    # Applets (polkit-gnome ya no existe en Fedora 44+: se usa hyprpolkitagent del copr)
    blueman network-manager-applet hyprpolkitagent
    # Terminal y Extras
    zsh neovim flatpak bluez tuned-ppd
    
    # Documentación (LaTeX) - TEN CUIDADO CON EL ESPACIO EN DISCO
    texlive-scheme-full latexmk zathura zathura-pdf-mupdf readline-devel
)

sudo dnf install -y --allowerasing --skip-broken --skip-unavailable "${PAQUETES[@]}" 

sudo systemctl daemon-reload
sudo systemctl disable power-profiles-daemon.service 2>/dev/null || true
sudo systemctl enable --now tuned.service

sudo systemctl enable --now bluetooth.service

# ydotoold como servicio de usuario: los atajos del ratón (mouse:275/276) usan
# YDOTOOL_SOCKET=$HOME/.ydotool_socket. /dev/uinput lo da logind (uaccess) a la sesión.
mkdir -p "$HOME/.config/systemd/user"
cat > "$HOME/.config/systemd/user/ydotool.service" <<'UNIT'
[Unit]
Description=Ydotool Daemon Service

[Service]
Type=simple
ExecStart=/usr/bin/ydotoold --socket-path=%h/.ydotool_socket
Restart=always
RestartSec=3

[Install]
WantedBy=default.target
UNIT
systemctl --user daemon-reload
systemctl --user enable ydotool.service

echo "Configurando SDDM como gestor de inicio de sesión principal..."
sudo systemctl disable gdm.service 2>/dev/null || true
sudo systemctl enable --force sddm.service
# pywal16 (fork mantenido de pywal; qtwall usa PYWAL_CACHE_DIR para la vista previa)
pip3 install --user --upgrade pywal16

# ---------------------------- Configuración de Oh My Zsh --------------------------------------- 
echo "Configurando Oh My Zsh..." 

ZSH_PLUGINS_DIR="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins"

if [ ! -d "$HOME/.oh-my-zsh" ]; then
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
fi
sudo chsh -s $(which zsh) $(whoami)  

if [ ! -d "$ZSH_PLUGINS_DIR/zsh-syntax-highlighting" ]; then
    git clone https://github.com/zsh-users/zsh-syntax-highlighting.git "$ZSH_PLUGINS_DIR/zsh-syntax-highlighting"
fi

if [ ! -d "$ZSH_PLUGINS_DIR/zsh-autosuggestions" ]; then
    git clone https://github.com/zsh-users/zsh-autosuggestions.git "$ZSH_PLUGINS_DIR/zsh-autosuggestions"
fi


# --------------------------- Configuración de dotfiles con Stow -------------------------

DOTFILES_DIR="$HOME/dotfiles"
REPO_URL="https://github.com/ChristianLeon1/dotfiles.git"

echo "Descargando dotfiles..."

if [ -d "$DOTFILES_DIR" ]; then
    echo "--> [Aviso]: La carpeta '$DOTFILES_DIR' ya existe. Eliminando." 
    rm -rf "$DOTFILES_DIR"
fi
git clone --depth=1 "$REPO_URL" "$DOTFILES_DIR" 

echo "Desplegando configuraciones con Stow..."
DOTFILES_DIR="$HOME/dotfiles"
cd "$DOTFILES_DIR"

rm -f "$HOME/.zshrc"

# eww ya no se usa (lo reemplaza qtshell); su carpeta queda en el repo como referencia.
carpetas=(dunst fastfetch hyprland kitty nvim pywal qtshell rofi yazi zsh)

for carpeta in "${carpetas[@]}"; do
    if [ -d "$carpeta" ]; then
        stow "$carpeta"
        echo "Directorio enlazado: $carpeta"
    else
        echo "Aviso: No existe el directorio $carpeta"
    fi
done 

cp -r "$DOTFILES_DIR/WallPapers" "$HOME/Documentos/"

# --------------------------- qtshell (barra + fondos) -----------------------------------

echo "Compilando qtbar..."
cmake -S "$HOME/.config/qtshell/bar" -B "$HOME/.config/qtshell/bar/build" -DCMAKE_BUILD_TYPE=Release
cmake --build "$HOME/.config/qtshell/bar/build" -j"$(nproc)"
chmod +x "$HOME/.config/qtshell/start.sh" "$HOME/.config/qtshell/bar/start.sh" \
         "$HOME/.config/qtshell/wallpaper/qtwall" "$HOME/.config/hypr/scripts/"*.sh

# Entrada en el lanzador para qtwall
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/qtwall.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Fondos de pantalla
Comment=Cambiar el fondo (imagen o video) y los colores del sistema
Exec=$HOME/.config/qtshell/wallpaper/qtwall
Icon=preferences-desktop-wallpaper
Terminal=false
Categories=Settings;DesktopSettings;
StartupWMClass=qtwall
DESKTOP

# Colores de pywal en dunst (drop-in)
mkdir -p "$HOME/.config/dunst/dunstrc.d"
ln -sf "$HOME/.cache/wal/dunstrc" "$HOME/.config/dunst/dunstrc.d/99-wal.conf"

# Primer tema de colores a partir de un fondo
"$HOME/.config/qtshell/wallpaper/qtwall" --set "$HOME/Documentos/WallPapers/Wall_1.jpg" || true

# -------------- Configuración de networkmanager-dmenu y rofi-bluetooth ------------------

chmod +x "$DOTFILES_DIR/network_bt/networkmanager_dmenu" 
chmod +x "$DOTFILES_DIR/network_bt/rofi-bluetooth"
sudo mv "$DOTFILES_DIR/network_bt/networkmanager_dmenu" /usr/bin/
sudo mv "$DOTFILES_DIR/network_bt/rofi-bluetooth" /usr/bin/

# --------------------------- Configuración de Flathub y Spotify -------------------------

echo "Configurando Flathub e instalando Spotify..."
sudo dnf install -y flatpak
flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install -y flathub com.spotify.Client

# --------------------------- Instalando NerdFonts -------------------------------- 

bash "$HOME/dotfiles/Fonts/install_nerdfonts.sh" 
curl -fsS https://dl.brave.com/install.sh | sh 

# --------------------------- Configuración de SDDM ---------------------------------------  
bash -c "$(curl -fsSL https://raw.githubusercontent.com/keyitdev/sddm-astronaut-theme/master/setup.sh)"

echo "Proceso finalizado."
