#!/bin/bash
# Copia la configuración EN USO al repo (~/.config -> ~/dotfiles/<paquete>).
# Úsalo mientras ~/.config tenga carpetas reales en vez de enlaces de stow:
#     ~/dotfiles/sync.sh && cd ~/dotfiles && git status
set -e
R="$(cd "$(dirname "$0")" && pwd)"
C="$HOME/.config"
EXCL=(--exclude='*.bak' --exclude='*.bak-*' --exclude='__pycache__')
# Secretos: nunca se copian al repo (credenciales OAuth de Google, tokens, claves…).
# El .gitignore los bloquea también, por si llegaran a copiarse a mano.
EXCL+=(--exclude='google_client.json' --exclude='google_token.json' --exclude='client_secret*.json'
       --exclude='*token*.json' --exclude='*credentials*' --exclude='*secret*' --exclude='.env' --exclude='.env.*'
       --exclude='*.pem' --exclude='*.key' --exclude='*.p12' --exclude='id_rsa*' --exclude='id_ed25519*')

# Hyprland (+ monitor-setup, scripts, hypridle, hyprlock)
rsync -a --delete "${EXCL[@]}" --exclude='scripts/rofi/colors.rasi' --exclude='scripts/rofi/colors.rasi.orig' \
    "$C/hypr/" "$R/hyprland/.config/hypr/"
# colors.rasi lo regenera qtwall con pywal: al repo va el original
if [ -f "$C/hypr/scripts/rofi/colors.rasi.orig" ]; then
    cp "$C/hypr/scripts/rofi/colors.rasi.orig" "$R/hyprland/.config/hypr/scripts/rofi/colors.rasi"
else
    cp "$C/hypr/scripts/rofi/colors.rasi" "$R/hyprland/.config/hypr/scripts/rofi/colors.rasi"
fi

# qtshell: qtbar (fuentes, sin build/) + qtwall
rsync -a --delete "${EXCL[@]}" --exclude='bar/build/' "$C/qtshell/" "$R/qtshell/.config/qtshell/"

# Resto de apps (sin --delete: solo agrega/actualiza)
rsync -a "${EXCL[@]}" --exclude='dunstrc.d' "$C/dunst/" "$R/dunst/.config/dunst/"
for pair in kitty:kitty rofi:rofi fastfetch:fastfetch yazi:yazi nvim:nvim wal:pywal; do
    src="${pair%%:*}" pkg="${pair##*:}"
    [ -d "$C/$src" ] && rsync -a "${EXCL[@]}" "$C/$src/" "$R/$pkg/.config/$src/"
done
cp "$HOME/.zshrc" "$R/zsh/.zshrc"
cp "$HOME/.p10k.zsh" "$R/zsh/.p10k.zsh"

echo "Sincronizado. Revisa con: git -C $R status"
