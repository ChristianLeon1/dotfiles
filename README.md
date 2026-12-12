# Dotfiles

Configuración personal de Fedora + Hyprland. Cada carpeta es un paquete de
[GNU Stow](https://www.gnu.org/software/stow/) (`stow hyprland` → `~/.config/hypr`).

```
curl -fsSL https://raw.githubusercontent.com/ChristianLeon1/dotfiles/refs/heads/main/install.sh | bash
```

> Requiere **Fedora 44 o posterior**: el copr `sdegler/hyprland` no tiene builds para
> Fedora 43. Ojo: `install.sh` borra y vuelve a clonar `~/dotfiles`; sube tus cambios antes.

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

Desde la **0.57** Hyprland ya no lee `hyprland.conf`, solo `hyprland.lua`.
Este repo trae **las dos** en `hyprland/.config/hypr/`:

| Archivo | Lo usa |
|---|---|
| `hyprland.conf` | Hyprland ≤ 0.56 (la 0.51 de Fedora 43) |
| `hyprland.lua` | Hyprland ≥ 0.57 (copr `sdegler/hyprland`, Fedora 44/45) |
| `scripts/hyprcompat` | Scripts, qtwall y el gestor de monitores: traduce `hyprctl keyword` / `dispatch` a `hyprctl eval` en la 0.57 |
| `~/.config/wal/templates/colors-hyprland.lua` | Plantilla de pywal: colores de bordes para `hyprland.lua` |

hyprlock e hypridle siguen usando sus `.conf` también en la 0.57.
**Si cambias algo de Hyprland, cámbialo en los dos archivos** hasta actualizar.

### Actualizar Fedora 43 → 45 y Hyprland 0.51 → 0.57

```
~/dotfiles/fedora-upgrade.sh pre     # revisa, respalda, cambia el copr y descarga
sudo dnf system-upgrade reboot       # instala (lo ofrece el paso anterior)
~/dotfiles/fedora-upgrade.sh post    # ya en Fedora 45: verifica hyprland.lua, recompila qtbar
```
