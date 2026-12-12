# Dotfiles

Configuración personal de Fedora + Hyprland. Cada carpeta es un paquete de
[GNU Stow](https://www.gnu.org/software/stow/) (`stow hyprland` → `~/.config/hypr`).

```
curl -fsSL https://raw.githubusercontent.com/ChristianLeon1/dotfiles/refs/heads/main/install.sh | bash
```

## Paquetes

| Carpeta | Qué contiene |
|---|---|
| `hyprland` | `hyprland.conf`, `hypridle.conf`, `hyprlock.conf`, scripts y `monitor-setup` (gestor de monitores con rofi, incluido el duplicado de pantalla) |
| `qtshell` | Apps en Qt que reemplazan a eww: **qtbar** (barra, sidebar, pomodoro con registro de sesiones, tarjetas de red/bluetooth/control) y **qtwall** (fondos de imagen o video + colores pywal). Ver `qtshell/.config/qtshell/README.md` |
| `dunst`, `kitty`, `rofi`, `fastfetch`, `yazi`, `nvim`, `zsh` | Configuración de cada app |
| `pywal` | Plantillas de pywal (dunst, etc.) |
| `network_bt` | `networkmanager_dmenu` y `rofi-bluetooth` |
| `eww` | **Ya no se usa** (reemplazado por qtshell); se conserva como referencia |

## Atajos principales

| Atajo | Acción |
|---|---|
| `SUPER+W` | Fondos de pantalla (qtwall) |
| `SUPER+M` | Gestor de monitores |
| `SUPER+ALT+P` | Pomodoro |
| `SUPER+D` | Lanzador |

## Mantener el repo al día

Mientras `~/.config` tenga carpetas reales (no enlaces de stow), copia lo que uses al repo con:

```
~/dotfiles/sync.sh
cd ~/dotfiles && git add -A && git commit -m "..." && git push
```

Después de clonar en otra máquina hay que compilar qtbar (lo hace `install.sh`):

```
cmake -S ~/.config/qtshell/bar -B ~/.config/qtshell/bar/build -DCMAKE_BUILD_TYPE=Release
cmake --build ~/.config/qtshell/bar/build -j
```

## Hyprland 0.57 y la configuración en Lua

Esta configuración es para **Hyprland ≤ 0.56** (formato `hyprland.conf`).
Desde la **0.57** Hyprland ya no lee `hyprland.conf`: solo `hyprland.lua`.
El copr `solopasha/hyprland` está abandonado y `install.sh` usa ahora
`sdegler/hyprland`, que trae la 0.57: hasta migrar la configuración a Lua,
una instalación nueva no arrancará con esta config. hyprlock e hypridle siguen
usando su formato de siempre.
