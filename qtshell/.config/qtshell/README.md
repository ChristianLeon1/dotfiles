# qtshell

Apps de escritorio en Qt para Hyprland (reemplazan a eww).

| Carpeta | Qué es |
|---|---|
| `bar/` | **qtbar** (C++/QML): barra superior por monitor, sidebar, pomodoro con registro de sesiones. Ver `bar/README.md`. |
| `wallpaper/` | **qtwall** (Python + PySide6): fondo de pantalla de imagen o video y colores automáticos con pywal. |
| `start.sh` | Arranque de sesión: restaura el fondo y lanza qtbar (`exec-once` en `hyprland.conf`). |

## Atajos (hyprland.conf)

| Atajo | Acción |
|---|---|
| `SUPER+W` | Abrir qtwall |
| `SUPER+ALT+P` | Desplegar/plegar el pomodoro |
| `SUPER+M` | Gestor de monitores (`~/.config/hypr/monitor-setup`) |

## qtwall

    ~/.config/qtshell/wallpaper/qtwall                    # interfaz
    ~/.config/qtshell/wallpaper/qtwall --set RUTA         # aplicar imagen o video
    ~/.config/qtshell/wallpaper/qtwall --random           # aleatorio de la carpeta
    ~/.config/qtshell/wallpaper/qtwall --restore          # último fondo (al iniciar)
    ~/.config/qtshell/wallpaper/qtwall --no-colors ...    # sin tocar los colores

- **Imágenes** (jpg, png, webp, gif animado, …): `swww` con transición.
- **Videos** (mp4, mkv, webm, mov, …): `mpvpaper` sin audio, en bucle y en pausa
  cuando no se ve. Requiere `sudo dnf install mpvpaper` (está en el copr de Hyprland
  que ya tienes).
- **Colores**: pywal sobre un fotograma fijo. Se actualizan solos qtbar, Hyprland
  (bordes y sombras, sin `hyprctl reload`), terminales kitty, dunst, rofi
  (`nightwolf` vía `~/.cache/wal`) y, si está marcado, el launcher/powermenu
  (`~/.config/hypr/scripts/rofi/colors.rasi`; el original queda en `colors.rasi.orig`).
- La paleta se previsualiza antes de aplicar (no toca el tema actual).
- Opciones en `wallpaper/config.json` (se guarda desde la interfaz).
- `~/.cache/qtshell/wallpaper/lock.png` es el fondo de hyprlock.

## Recompilar qtbar

    cmake -S ~/.config/qtshell/bar -B ~/.config/qtshell/bar/build -DCMAKE_BUILD_TYPE=Release
    cmake --build ~/.config/qtshell/bar/build -j
    ~/.config/qtshell/bar/start.sh &
