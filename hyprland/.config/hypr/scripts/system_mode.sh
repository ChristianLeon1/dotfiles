#!/bin/bash

#!/bin/bash

WALL_STATIC="$HOME/Documentos/WallPapers/fondo.png"

# --- OPCIONES DEL MENÚ (Iconos + Texto) ---
OP_NORMAL="Modo Normal"
OP_JUEGO="Modo Juego"
OP_AHORRO="Ahorro de Energía"

# --- LANZAR ROFI ---
# Muestra el menú y guarda la elección en la variable CHOICE
CHOICE=$(echo -e "$OP_NORMAL\n$OP_JUEGO\n$OP_AHORRO" | rofi -dmenu -i -p "Modo de Sistema:")

# --- LÓGICA DE SELECCIÓN ---
case "$CHOICE" in
    "$OP_AHORRO")
        notify-send -u low "Modo Ahorro de Energía" 
        
        "$HOME/.config/hypr/scripts/hyprcompat" keyword monitor "eDP-1, 1920x1080@60, 0x0, 1"
        killall mpvpaper
        # swww img "$WALL_STATIC" --transition-type simple
        
        "$HOME/.config/hypr/scripts/hyprcompat" keyword decoration:shadow:enabled 0
        "$HOME/.config/hypr/scripts/hyprcompat" keyword animations:enabled 0
        
        # Perfil TuneD para ahorro máximo de batería
        tuned-adm profile powersave
        ;;
        
    "$OP_NORMAL")
        notify-send -u normal "Modo Normal" 
        
        "$HOME/.config/hypr/scripts/hyprcompat" keyword monitor "eDP-1, 1920x1080@144, 0x0, 1"
        "$HOME/.config/hypr/scripts/hyprcompat" keyword decoration:shadow:enabled 1
        "$HOME/.config/hypr/scripts/hyprcompat" keyword animations:enabled 1
        sleep 0.5
        # swww img "$WALL_STATIC" --transition-type simple
        
        # Perfil TuneD equilibrado
        tuned-adm profile balanced
        ;;
        
    "$OP_JUEGO")
        notify-send -u critical "Modo Juego"
        
        "$HOME/.config/hypr/scripts/hyprcompat" keyword monitor "eDP-1, 1920x1080@144, 0x0, 1"
        
        killall mpvpaper
        # swww img "$WALL_STATIC" --transition-type simple
        
        "$HOME/.config/hypr/scripts/hyprcompat" keyword decoration:shadow:enabled 0
        "$HOME/.config/hypr/scripts/hyprcompat" keyword animations:enabled 1
        
        # Perfil TuneD para juegos (prioriza baja latencia y alto rendimiento)
        tuned-adm profile throughput-performance 
        ;;
esac
