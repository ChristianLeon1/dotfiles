-- =============================================================================
--  HYPRLAND CONFIGURATION (Lua, Hyprland >= 0.57)
--  Traducción de hyprland.conf. Hyprland <= 0.56 ignora este archivo y sigue
--  leyendo hyprland.conf; desde la 0.57 solo se lee este.
--  Referencias: https://wiki.hypr.land/configuring/
-- =============================================================================

local HOME = os.getenv("HOME")

-- --- COLORES (pywal) ----------------------------------------------------------
-- pywal genera ~/.cache/wal/colors-hyprland.lua con la plantilla de
-- ~/.config/wal/templates/. Si aún no existe se usan colores neutros.
local ok, wal = pcall(dofile, HOME .. "/.cache/wal/colors-hyprland.lua")
if not ok or type(wal) ~= "table" then
    wal = { color1 = "#595959", color11 = "#33ccff", color14 = "#00ff99" }
end

-- --- 1. RUTAS -----------------------------------------------------------------
local hypr_dir    = HOME .. "/.config/hypr"
local scripts_dir = hypr_dir .. "/scripts"
local monitor_dir = hypr_dir .. "/monitor-setup"
local qtshell_dir = HOME .. "/.config/qtshell"
local polkit_agent = "/usr/libexec/hyprpolkitagent"

-- --- 2. COMANDOS Y APLICACIONES ----------------------------------------------
local terminal      = "kitty"
local menu_cmd      = "dash " .. scripts_dir .. "/launcher.sh"
local powermenu_cmd = "dash " .. scripts_dir .. "/powermenu.sh"
local monitor_mgr   = "python3 " .. monitor_dir .. "/hypr_monitor_manager.py"
local wallpaper_app = qtshell_dir .. "/wallpaper/qtwall"
local qtbar         = qtshell_dir .. "/bar/build/qtbar"
local lock_cmd      = "pidof hyprlock || hyprlock"
local ydotool       = "env YDOTOOL_SOCKET=" .. HOME .. "/.ydotool_socket ydotool"

local mainMod = "SUPER"

local function exec(cmd) return hl.dsp.exec_cmd(cmd) end

-- --- 3. MONITORES -------------------------------------------------------------
-- Cargar primero la tarjeta del eDP-1 (card2) y luego la del HDMI (card1):
-- hl.env("AQ_DRM_DEVICES", "/dev/dri/card2:/dev/dri/card1")

-- El HDMI está en la GPU dedicada (card1) y se copia desde la integrada (card2).
-- Con sincronización explícita entre GPUs, a veces un cambio de modo deja la
-- imagen del HDMI congelada hasta reconectar el cable. Requiere reiniciar Hyprland.
hl.env("AQ_MGPU_NO_EXPLICIT", "1")
-- Al cambiar el modo del HDMI, la dGPU rechaza los buffers de la copia con
-- modificador tiled ("Failed to submit a buffer with drmModeAddFB2WithModifiers")
-- y la imagen se congela hasta reconectar el cable. Sin modificadores explícitos
-- se usa drmModeAddFB2 normal. Requiere reiniciar Hyprland.
hl.env("AQ_NO_MODIFIERS", "1")

hl.monitor({ output = "eDP-1",    mode = "1920x1080@144", position = "0x0",  scale = "1" })
hl.monitor({ output = "HDMI-A-1", mode = "1600x900@60",   position = "auto", scale = "1" })

-- --- 4. AUTOSTART -------------------------------------------------------------
hl.on("hyprland.start", function()
    hl.dispatch(exec("blueman-applet"))
    -- qtshell: barra/sidebar/pomodoro (qtbar) + restaurar fondo y colores (qtwall)
    hl.dispatch(exec(qtshell_dir .. "/start.sh"))
    hl.dispatch(exec(scripts_dir .. "/battery_notification.sh"))
    hl.dispatch(exec("nm-applet --indicator"))
    hl.dispatch(exec("dunst"))
    hl.dispatch(exec("tuned-adm profile balanced"))
    hl.dispatch(exec(polkit_agent))
    hl.dispatch(exec("hypridle"))
    -- El HDMI (dGPU) arranca en 1024x768 y el cambio en vivo a 1600x900 lo
    -- congela: se reconecta por software para que arranque ya en su modo.
    hl.dispatch(exec(monitor_mgr .. " --startup"))
end)

-- --- 5. ENTRADA ---------------------------------------------------------------
hl.config({
    input = {
        kb_layout  = "latam, us",
        kb_variant = "",
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        follow_mouse = 1,
        sensitivity  = 0,

        touchpad = {
            natural_scroll   = false,
            tap_to_click     = true,
        },
    },
})

-- --- 6. APARIENCIA ------------------------------------------------------------
hl.config({
    general = {
        gaps_in     = 8,
        gaps_out    = 10,
        border_size = 2,

        col = {
            active_border   = { colors = { wal.color11, wal.color14 }, angle = 45 },
            inactive_border = wal.color1,
        },

        layout        = "dwindle",
        allow_tearing = false,
    },

    decoration = {
        rounding = 10,

        active_opacity   = 1.0,
        inactive_opacity = 0.80,

        blur = {
            enabled           = true,
            size              = 1,
            passes            = 3,
            new_optimizations = true,
            ignore_opacity    = true,
        },

        shadow = {
            enabled        = true,
            range          = 25,
            render_power   = 4,
            color          = wal.color11,
            color_inactive = wal.color1,
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        -- "pseudotile" ya no existe en 0.57: el pseudotiling siempre está disponible
        preserve_split = true,
        force_split    = 2,
    },

    misc = {
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        -- "disable_hyprland_qtutils_check" se eliminó en 0.57
    },

    -- El HDMI está en la dGPU y recibe una copia de lo que renderiza la iGPU.
    -- El cursor por hardware en esa pantalla sale como un cuadro negro (el
    -- buffer del cursor se importa entre GPUs) y además hace commits propios
    -- del plano del cursor que chocan con el page-flip de la copia ("Cannot
    -- commit when a page-flip is awaiting"), lo que congela el HDMI. Con
    -- cursor por software el cursor va dentro del propio cuadro.
    cursor = {
        no_hardware_cursors = true,
    },
})

hl.curve("overshot", { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.1} } })

-- En hyprland.conf había dos líneas para "workspaces"; la segunda (default) era
-- la que valía, así que se conserva esa. Para el efecto "overshot slide" usa:
-- hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "overshot", style = "slide" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 6,  bezier = "default" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 7,  bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "border",      enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 8,  bezier = "default" })
hl.animation({ leaf = "fade",        enabled = true, speed = 7,  bezier = "default" })

-- =============================================================================
--  ATAJOS DE TECLADO
-- =============================================================================
local function key(mods, k) return (mods ~= "" and (mods .. " + ") or "") .. k end
local SUPER       = mainMod
local SUPER_SHIFT = mainMod .. " + SHIFT"

-- --- APLICACIONES ---
hl.bind(key(SUPER, "Return"),     exec(terminal))
hl.bind(key(SUPER, "D"),          exec(menu_cmd))
hl.bind(key(SUPER_SHIFT, "E"),    exec(powermenu_cmd))
hl.bind(key(SUPER, "M"),          exec(monitor_mgr))
-- Rescate sin menú: reinicia el HDMI si se queda congelado
hl.bind(key(SUPER_SHIFT, "M"),    exec(monitor_mgr .. " --repair"))
hl.bind(key(SUPER, "W"),          exec(wallpaper_app))
hl.bind(key(SUPER .. " + ALT", "P"), exec(qtbar .. " msg pomodoro show"))

-- --- SISTEMA ---
hl.bind(key(SUPER_SHIFT, "Q"),     hl.dsp.window.close())
hl.bind(key(SUPER, "F"),           hl.dsp.window.fullscreen())
hl.bind(key(SUPER_SHIFT, "Space"), hl.dsp.window.float({ action = "toggle" }))
hl.bind(key(SUPER, "P"),           hl.dsp.window.pseudo())
hl.bind(key(SUPER, "E"),           hl.dsp.layout("togglesplit"))
hl.bind(key(SUPER_SHIFT, "L"),     exec(lock_cmd))

-- --- FOCO Y MOVER VENTANAS (J K L Ñ y flechas) ---
-- code:47 es la tecla Ñ (;) en latam
local dirs = {
    { "J", "left" }, { "K", "down" }, { "L", "up" }, { "code:47", "right" },
    { "left", "left" }, { "right", "right" }, { "up", "up" }, { "down", "down" },
}
for _, d in ipairs(dirs) do
    hl.bind(key(SUPER, d[1]),       hl.dsp.focus({ direction = d[2] }))
    hl.bind(key(SUPER_SHIFT, d[1]), hl.dsp.window.move({ direction = d[2] }))
end

-- --- WORKSPACES ---
for i = 1, 10 do
    local k = tostring(i % 10) -- 10 -> tecla 0
    hl.bind(key(SUPER, k),       hl.dsp.focus({ workspace = i }))
    hl.bind(key(SUPER_SHIFT, k), hl.dsp.window.move({ workspace = i }))
end
hl.bind(key(SUPER, "Tab"),       hl.dsp.focus({ workspace = "e+1" }))
hl.bind(key(SUPER_SHIFT, "Tab"), hl.dsp.focus({ workspace = "e-1" }))

-- --- MOUSE ---
hl.bind(key(SUPER, "mouse_down"), hl.dsp.focus({ workspace = "e+1" }))
hl.bind(key(SUPER, "mouse_up"),   hl.dsp.focus({ workspace = "e-1" }))
hl.bind(key(SUPER, "mouse:272"),  hl.dsp.window.drag(),   { mouse = true })
hl.bind(key(SUPER, "mouse:273"),  hl.dsp.window.resize(), { mouse = true })

-- --- HARDWARE Y MULTIMEDIA ---
local brillo  = [[dunstify -a "backlight" -u low -h string:x-dunst-stack-tag:brillo -h int:value:$(light -G | cut -d. -f1) "   BRILLO" " "]]
local volumen = [[dunstify -a "volumen" -u low -h string:x-dunst-stack-tag:volumen -h int:value:$(pamixer --get-volume) "   VOLUMEN" " "]]
local rep = { repeating = true }
hl.bind("XF86MonBrightnessUp",   exec("light -A 5 && " .. brillo),  rep)
hl.bind("XF86MonBrightnessDown", exec("light -U 5 && " .. brillo),  rep)
hl.bind("XF86AudioRaiseVolume",  exec("pamixer -i 5 && " .. volumen), rep)
hl.bind("XF86AudioLowerVolume",  exec("pamixer -d 5 && " .. volumen), rep)
hl.bind("XF86AudioMute",    exec([[pamixer -t && dunstify -a "volumen" -u low -h string:x-dunst-stack-tag:volumen "    VOLUMEN" " "]]))
hl.bind("XF86AudioMicMute", exec("pactl set-source-mute @DEFAULT_SOURCE@ toggle"))
hl.bind("XF86AudioPlay", exec("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", exec("playerctl previous"),   { locked = true })
hl.bind("XF86AudioNext", exec("playerctl next"),       { locked = true })

-- --- CAPTURAS DE PANTALLA ---
local caps = HOME .. "/Imagenes/Capturas"
hl.bind("CTRL + Print",  exec("grim " .. caps .. [[/Captura_$(date +'%Y-%m-%d_%H-%M-%S').png && notify-send "📸 Captura" "Guardada en Imágenes"]]))
hl.bind("SHIFT + Print", exec([[grim -g "$(slurp)" ]] .. caps .. [[/Recorte_$(date +'%Y-%m-%d_%H-%M-%S').png && notify-send "✂️ Recorte" "Guardado en Imágenes"]]))
hl.bind("Print",         exec([[grim -g "$(slurp)" - | wl-copy && notify-send "📋 Copiado" "Captura lista para pegar"]]))
hl.bind(key(SUPER, "Print"), exec([[grim - | wl-copy && notify-send "📸 Captura" "Copiada al portapapeles"]]))

-- --- MODO RESIZE ---
-- (en hyprland.conf la "l" estaba repetida; aquí J/K/L/Ñ siguen a las flechas)
hl.bind(key(SUPER, "R"), hl.dsp.submap("resize"))
hl.define_submap("resize", function()
    local steps = {
        { "J", -10, 0 }, { "K", 0, 10 }, { "L", 0, -10 }, { "code:47", 10, 0 },
        { "left", -10, 0 }, { "down", 0, 10 }, { "up", 0, -10 }, { "right", 10, 0 },
    }
    for _, s in ipairs(steps) do
        hl.bind(s[1], hl.dsp.window.resize({ x = s[2], y = s[3], relative = true }), rep)
    end
    hl.bind("escape",        hl.dsp.submap("reset"))
    hl.bind("return",        hl.dsp.submap("reset"))
    hl.bind(key(SUPER, "R"), hl.dsp.submap("reset"))
end)

-- --- EXTRAS Y YDOTOOL ---
hl.bind("mouse:276", exec(ydotool .. " key 16:1"))
hl.bind("mouse:276", exec(ydotool .. " key 16:0"), { release = true })
hl.bind("mouse:275", exec(ydotool .. " key 29:1 29:0"))

hl.bind(key(SUPER, "B"), exec("rofi-bluetooth"))
hl.bind(key(SUPER, "N"), exec("networkmanager_dmenu"))
hl.bind("XF86Launch2",   exec(scripts_dir .. "/system_mode.sh"))

-- =============================================================================
--  REGLAS
-- =============================================================================
-- "ignorezero" ya no existe: ignore_alpha = 0 hace lo mismo (descarta alfa 0)
local function blurLayer(ns, alpha)
    hl.layer_rule({
        name         = "blur-" .. ns,
        match        = { namespace = "^" .. ns .. "$" },
        blur         = true,
        ignore_alpha = alpha or 0,
    })
end
blurLayer("qtbar-sidebar")
blurLayer("qtbar-pomodoro")
blurLayer("qtbar-popup")
blurLayer("qtbar-calendar")
blurLayer("rofi")
blurLayer("dunst", 0.2)

hl.window_rule({
    name   = "qtwall",
    match  = { class = "^(qtwall)$" },
    float  = true,
    size   = "1100 720",
    center = true,
})

-- xfreerdp (RemoteApp), desactivado igual que en hyprland.conf:
-- hl.window_rule({
--     name  = "xfreerdp",
--     match = { class = "^(xfreerdp)$" },
--     float = true, no_anim = true, border_size = 0, no_shadow = true,
--     rounding = 0, no_max_size = true, no_focus = true,
-- })
