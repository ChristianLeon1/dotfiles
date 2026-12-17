#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import json
import os
import subprocess
import time

# -------------------------------------------
#   Configuración Global
# -------------------------------------------
# Vuelve a poner el fondo actual (imagen con swww o video con mpvpaper) en las
# pantallas que hayan cambiado.
WALLPAPER_CMD = [os.path.expanduser("~/.config/qtshell/wallpaper/qtwall"), "--restore"]


# -------------------------------------------
#   Nueva Función de Notificación
# -------------------------------------------
def notify(message, title="Display Manager", urgency="normal"):
    """
    Envía una notificación al sistema usando notify-send.
    urgency: 'low', 'normal', 'critical'
    """
    try:
        # -u: urgencia, -t: tiempo en ms (3000ms = 3s)
        subprocess.run(["notify-send", "-u", urgency, "-t", "3000", title, message])
    except FileNotFoundError:
        # Si no tiene notify-send, hacemos fallback a print para no romper el script
        print(f"[{title}] {message}")


# -------------------------------------------
#   Helpers (Rofi & Hyprland)
# -------------------------------------------


def run_cmd(cmd_list):
    try:
        result = subprocess.run(cmd_list, capture_output=True, text=True)
        return result.stdout.strip()
    except Exception as e:
        notify(f"Error ejecutando comando: {e}", urgency="critical")
        return ""


def panel_output():
    """Nombre del panel interno (eDP), que nunca pasa por la copia entre GPUs."""
    import glob
    for path in glob.glob("/sys/class/drm/card*-eDP-*"):
        return os.path.basename(path).split("-", 1)[1]
    return None


def rofi_menu(options: list, prompt: str, lines=None, custom_input=False):
    cmd = ["rofi", "-dmenu", "-p", prompt, "-i"]
    # rofi se abre siempre en el panel interno: si el HDMI está congelado, rofi
    # se abría ahí invisible y, al capturar todo el teclado, parecía que la
    # tecla líder y los atajos de workspaces dejaban de funcionar.
    panel = panel_output()
    if panel:
        cmd.extend(["-m", panel])
    if lines:
        cmd.extend(["-l", str(lines)])

    input_str = "\n".join([str(x) for x in options])

    try:
        result = subprocess.run(cmd, input=input_str, capture_output=True, text=True)
    except FileNotFoundError:
        notify("Rofi no está instalado", urgency="critical")
        return None

    selection = result.stdout.strip()
    if result.returncode != 0:
        return None

    if selection in options or custom_input:
        return selection
    return None


def get_monitors_data():
    try:
        output = run_cmd(["hyprctl", "monitors", "all", "-j"])
        data = json.loads(output)
        # mirrorOf viene como ID ("0"), no como nombre: se traduce a nombre
        id_to_name = {str(m["id"]): m["name"] for m in data}

        monitors_dict = {}
        for m in data:
            name = m["name"]
            monitors_dict[name] = {
                "id": m["id"],
                "current_res": f"{m['width']}x{m['height']}@{m['refreshRate']:.2f}Hz",
                "current_pos": f"{m['x']}x{m['y']}",
                "current_scale": m["scale"],
                "transform": m["transform"],
                "available_modes": m["availableModes"],
                "description": f"{m['make']} {m['model']}",
                "width": m["width"],
                "height": m["height"],
                "disabled": m.get("disabled", False),
                "mirror_of": None if str(m.get("mirrorOf", "none")) in ("none", "", "None")
                else id_to_name.get(str(m["mirrorOf"]), str(m["mirrorOf"])),
            }
        return monitors_dict
    except Exception as e:
        notify(f"Error leyendo monitores: {e}", urgency="critical")
        return {}


def monitor_rule(mon, cfg):
    """Regla `monitor=` de Hyprland para un monitor."""
    if not cfg.get("enabled", True):
        return f"{mon}, disable"
    res = str(cfg.get("res", "preferred")).replace("Hz", "")
    rule = f"{mon}, {res}, {cfg.get('pos', 'auto')}, {cfg.get('scale', 1)}"
    if cfg.get("mirror"):
        # Espejo real: Hyprland copia la imagen de `mirror` en este monitor.
        # (Antes se ponían ambos en 0x0: eso solo los superpone, no duplica.)
        rule += f", mirror, {cfg['mirror']}"
    if cfg.get("transform"):
        rule += f", transform, {cfg['transform']}"
    return rule


# -------------------------------------------
#   Multi-GPU (HDMI en la dedicada, eDP en la integrada)
# -------------------------------------------
# Cambiar el modo de un monitor de la GPU secundaria mientras tiene un cuadro
# pendiente deja la imagen congelada ("page-flip cancelled by modeset") hasta
# reconectar el cable. Apagarlo antes y encenderlo con la regla nueva hace lo
# mismo que reconectar: un modeset limpio.


def connector_card(name):
    import glob
    for path in glob.glob(f"/sys/class/drm/card*-{name}"):
        return os.path.basename(path).split("-", 1)[0]
    return None


def secondary_gpu_monitors(names):
    """Monitores que no están en la GPU del panel interno (la principal)."""
    primary = next((connector_card(n) for n in names if n.startswith("eDP")), None)
    if not primary:
        return []
    return [n for n in names if connector_card(n) not in (None, primary)]


def hypr_batch(batch):
    compat = os.path.expanduser("~/.config/hypr/scripts/hyprcompat")
    cmd = [compat, "batch", batch] if os.path.exists(compat) else ["hyprctl", "--batch", batch]
    return cmd, subprocess.run(cmd, capture_output=True, text=True)


# Reconexión por software
# -------------------------
# Causa real del congelamiento (log de aquamarine): al cambiar el modo en vivo
# solo se reasignan los buffers de la iGPU; la copia en la dGPU se queda con el
# tamaño del modo anterior y `drmModeAddFB2` falla -> imagen congelada. Cuando
# el cable se reconecta, el output se crea desde cero con el modo correcto.
# Así que se hace lo mismo sin tocar el cable: escribir "off" y luego "detect"
# en /sys/class/drm/cardN-<conector>/status y emitir un evento HOTPLUG=1 en
# /sys/class/drm/cardN/uevent. Necesita permiso de escritura en ambos: ver
# install-udev-rule.sh.

INSTALL_HINT = "Ejecuta una vez: sudo ~/.config/hypr/monitor-setup/install-udev-rule.sh"


def connector_status_path(name):
    import glob
    for path in glob.glob(f"/sys/class/drm/card*-{name}/status"):
        return path
    return None


def card_uevent_path(name):
    card = connector_card(name)
    return f"/sys/class/drm/{card}/uevent" if card else None


def can_replug(name):
    paths = (connector_status_path(name), card_uevent_path(name))
    return all(p and os.access(p, os.W_OK) for p in paths)


def _write_status(name, value):
    with open(connector_status_path(name), "w") as f:
        f.write(value)
    # amdgpu cambia el estado pero no emite el evento de hotplug: se envía uno
    # sintético a la tarjeta para que aquamarine vuelva a leer los conectores.
    import uuid
    with open(card_uevent_path(name), "w") as f:
        f.write(f"change {uuid.uuid4()} HOTPLUG=1")


def _wait_listed(names, present, timeout):
    """Espera a que Hyprland deje de listar (present=False) o vuelva a listar
    (present=True) los monitores."""
    end = time.time() + timeout
    while time.time() < end:
        listed = set(get_monitors_data())
        if all((n in listed) == present for n in names):
            return True
        time.sleep(0.2)
    return False


def software_replug(names, rules=None):
    """Desconecta y reconecta `names` por software. Las `rules` se aplican
    mientras están desconectados, para que al volver arranquen directamente
    con el modo nuevo (sin el cambio de modo en vivo que falla)."""
    try:
        for n in names:
            _write_status(n, "off")
        _wait_listed(names, present=False, timeout=4)
        if rules:
            hypr_batch(" ; ".join(f"keyword monitor {r}" for r in rules))
        time.sleep(0.5)
    finally:
        # Pase lo que pase, nunca dejar el conector forzado a apagado.
        for n in names:
            try:
                _write_status(n, "detect")
            except OSError:
                pass
    return _wait_listed(names, present=True, timeout=6)


# Suspensión
# ----------
# Crash 2026-12-15: al despertar, Hyprland volvía a hacer modeset del HDMI
# (dGPU, que se apaga del todo al suspender) con los buffers de antes y moría
# con SIGBUS en eglCreateSyncKHR. Solución: antes de dormir se "desenchufa" el
# HDMI por software, para que no exista ningún output en la dGPU al suspender,
# y al despertar se vuelve a enchufar (se crea desde cero, como con el cable).

SLEEP_STATE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hypr-unplugged-for-sleep")


def unplug_for_sleep():
    info = get_monitors_data()
    targets = [m for m in secondary_gpu_monitors(list(info))
               if not info[m]["disabled"] and can_replug(m)]
    if not targets:
        return
    with open(SLEEP_STATE, "w") as f:
        f.write("\n".join(targets))
    for n in targets:
        _write_status(n, "off")
    _wait_listed(targets, present=False, timeout=4)


def replug_after_sleep(delay=2.0):
    try:
        with open(SLEEP_STATE) as f:
            targets = [l.strip() for l in f if l.strip()]
    except FileNotFoundError:
        return
    time.sleep(delay)          # que la dGPU termine de despertar
    for n in targets:
        try:
            _write_status(n, "detect")
        except OSError:
            pass
    os.remove(SLEEP_STATE)
    _wait_listed(targets, present=True, timeout=6)


def needs_modeset(info, cfg):
    """¿Aplicar cfg obliga a cambiar el modo de vídeo (lo que congela el HDMI)?"""
    if not cfg.get("enabled", True):
        return False          # apagar no reasigna buffers
    if info is None or info["disabled"]:
        return True
    res = str(cfg.get("res", "preferred"))
    if "@" not in res or "x" not in res:
        return True           # preferred / highres / highrr
    try:
        w_h, hz = res.replace("Hz", "").split("@")
        cur_wh, cur_hz = info["current_res"].replace("Hz", "").split("@")
        return w_h != cur_wh or abs(float(hz) - float(cur_hz)) > 0.5
    except ValueError:
        return True


def repair_frozen(monitors=None, quiet=False):
    """Desconecta y reconecta por software los monitores de la GPU secundaria
    (lo mismo que sacar y meter el cable). Hyprland les vuelve a aplicar su
    última regla al reconectarse."""
    info = get_monitors_data()
    targets = monitors or [m for m in secondary_gpu_monitors(list(info)) if not info[m]["disabled"]]
    if not targets:
        if not quiet:
            notify("No hay monitores en la GPU secundaria activos", urgency="low")
        return
    if all(can_replug(m) for m in targets):
        ok = software_replug(targets)
        if not quiet or not ok:
            notify(("Reconectado: " if ok else "⚠ No volvió: ") + ", ".join(targets),
                   urgency="low" if ok else "critical")
        return
    # Sin permiso sobre sysfs: método antiguo (apagar/encender), menos fiable.
    id_cfg = {}
    for m in targets:
        i = info[m]
        id_cfg[m] = {"enabled": True, "res": i["current_res"], "pos": i["current_pos"],
                     "scale": i["current_scale"], "transform": i["transform"], "mirror": i["mirror_of"]}
    hypr_batch(" ; ".join(f"keyword monitor {m}, disable" for m in targets))
    time.sleep(0.6)
    hypr_batch(" ; ".join(f"keyword monitor {monitor_rule(m, c)}" for m, c in id_cfg.items()))
    notify("Reiniciado (modo limitado). " + INSTALL_HINT, urgency="normal")


def same_state(info, cfg):
    """¿El monitor ya está exactamente como pide cfg?"""
    if not cfg.get("enabled", True):
        return info["disabled"]
    if info["disabled"]:
        return False
    res = str(cfg.get("res", "preferred"))
    pos = str(cfg.get("pos", "auto"))
    if res in ("preferred", "highres", "highrr") or "x" not in pos:
        return False
    if not res.endswith("Hz"):
        res += "Hz"
    try:
        w_h, hz = res[:-2].split("@")
        cur_wh, cur_hz = info["current_res"][:-2].split("@")
        if w_h != cur_wh or abs(float(hz) - float(cur_hz)) > 0.5:
            return False
        if abs(float(cfg.get("scale", 1)) - float(info["current_scale"])) > 0.01:
            return False
    except ValueError:
        return False
    return (pos == info["current_pos"]
            and int(cfg.get("transform") or 0) == int(info["transform"] or 0)
            and (cfg.get("mirror") or None) == info["mirror_of"])


def normalize_config(config_dict):
    """Limpia configuraciones guardadas: 'mirror' con un ID ("0") se traduce a
    nombre, y un monitor apagado no puede ser espejo de nada."""
    current = get_monitors_data()
    id_to_name = {str(v["id"]): k for k, v in current.items()}
    out = {}
    for mon, cfg in config_dict.items():
        cfg = dict(cfg)
        src = cfg.get("mirror")
        if src is not None and str(src) in id_to_name:
            cfg["mirror"] = id_to_name[str(src)]
        if not cfg.get("enabled", True) or not cfg.get("mirror"):
            cfg["mirror"] = None
        out[mon] = cfg
    return out


def apply_config(config_dict):
    """
    Aplica la configuración en un solo `hyprctl --batch` y notifica.
    Orden: primero los monitores normales (las fuentes del espejo), luego los
    espejos y al final los que se apagan; así nunca se queda todo sin pantalla
    ni se intenta duplicar un monitor que aún no está configurado.
    """
    config_dict = normalize_config(config_dict)

    def order(item):
        _, cfg = item
        if not cfg.get("enabled", True):
            return 2
        return 1 if cfg.get("mirror") else 0

    items = sorted(config_dict.items(), key=order)

    # Validaciones del espejo
    for mon, cfg in items:
        src = cfg.get("mirror")
        if not src:
            continue
        if src == mon or src not in config_dict or not config_dict[src].get("enabled", True):
            notify(f"{mon}: la fuente del espejo ({src}) no está activa", urgency="critical")
            return
        if config_dict[src].get("mirror"):
            notify(f"{src} ya es un espejo: no puede ser fuente de otro", urgency="critical")
            return

    # Solo se tocan los monitores que cambian: re-aplicar la misma regla fuerza
    # un modeset inútil que cancela el page-flip en curso.
    current = get_monitors_data()
    changed = [(m, c) for m, c in items if m not in current or not same_state(current[m], c)]
    if not changed:
        notify("La configuración ya está aplicada", urgency="low")
        return
    items = changed

    # Los monitores de la GPU secundaria que cambian de modo (o se encienden)
    # NO se cambian en vivo: se desconectan por software, se aplica su regla y
    # se reconectan (ver software_replug). Apagar/encender con `disable` no
    # sirve: aquamarine recrea el renderer con el tamaño anterior.
    secondary = set(secondary_gpu_monitors(list(current)))
    replug = [(m, c) for m, c in items
              if m in secondary and needs_modeset(current.get(m), c)]
    if replug and not all(can_replug(m) for m, _ in replug):
        notify("El HDMI puede congelarse: falta permiso para reconectarlo "
               "por software.\n" + INSTALL_HINT, urgency="critical")
        replug = []
    replug_names = {m for m, _ in replug}
    live = [(m, c) for m, c in items if m not in replug_names]

    result = None
    cmd = None
    if live:
        rules = [monitor_rule(mon, cfg) for mon, cfg in live]
        batch = " ; ".join(f"keyword monitor {r}" for r in rules)
        # hyprcompat traduce a `hyprctl eval` en Hyprland >= 0.57 (config Lua)
        cmd, result = hypr_batch(batch)
    if replug:
        if not software_replug([m for m, _ in replug], [monitor_rule(m, c) for m, c in replug]):
            notify("⚠ " + ", ".join(replug_names) + " no volvió a conectarse", urgency="critical")
    out = (result.stdout + result.stderr).strip() if result else ""
    if result and (result.returncode != 0 or any(l.strip() not in ("", "ok") for l in out.splitlines())):
        notify(f"Hyprland respondió:\n{out}", urgency="critical")
    elif cmd:
        # Al salir de un espejo, Hyprland 0.57 a veces ignora la posición la
        # primera vez: si no coincide se vuelve a aplicar.
        time.sleep(0.5)
        now = get_monitors_data()
        wrong = [m for m, c in items
                 if c.get("enabled", True) and not c.get("mirror")
                 and "x" in str(c.get("pos", "")) and m in now
                 and now[m]["current_pos"] != str(c["pos"])]
        if wrong:
            subprocess.run(cmd, capture_output=True, text=True)

    summary = []
    for mon, cfg in items:
        if not cfg.get("enabled", True):
            summary.append(f"{mon}: OFF")
        elif cfg.get("mirror"):
            summary.append(f"{mon}: espejo de {cfg['mirror']}")
        else:
            summary.append(f"{mon}: {str(cfg.get('res')).replace('Hz', '')}")

    # Comprobar que el espejo quedó activo
    time.sleep(1.0)
    now = get_monitors_data()
    for mon, cfg in items:
        if cfg.get("mirror") and now.get(mon, {}).get("mirror_of") != cfg["mirror"]:
            summary.append(f"⚠ {mon} no quedó en espejo")

    notify("Configuración aplicada:\n" + "\n".join(summary), urgency="normal")

    # Restaurar wallpaper
    try:
        subprocess.Popen(WALLPAPER_CMD, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass


# -------------------------------------------
#   Espejo (duplicar pantalla)
# -------------------------------------------


def parse_modes(modes):
    """['1920x1080@144.00Hz', ...] -> {(w, h): mejor_refresco}"""
    out = {}
    for m in modes:
        try:
            res, hz = m.replace("Hz", "").split("@")
            w, h = map(int, res.split("x"))
            out[(w, h)] = max(out.get((w, h), 0.0), float(hz))
        except ValueError:
            continue
    return out


def mirror_config(monitors_info, source, target, common_res=None):
    """`target` duplica a `source`. Con common_res ambos usan esa resolución
    (imagen nítida, sin reescalar); si no, cada uno su modo preferido."""
    src_modes = parse_modes(monitors_info[source]["available_modes"])
    dst_modes = parse_modes(monitors_info[target]["available_modes"])
    cfg = {}
    if common_res:
        w, h = common_res
        cfg[source] = {"enabled": True, "res": f"{w}x{h}@{src_modes[common_res]:.2f}", "pos": "0x0",
                       "scale": 1, "transform": 0}
        cfg[target] = {"enabled": True, "res": f"{w}x{h}@{dst_modes[common_res]:.2f}", "pos": "auto",
                       "scale": 1, "transform": 0, "mirror": source}
    else:
        cfg[source] = {"enabled": True, "res": "preferred", "pos": "0x0", "scale": 1, "transform": 0}
        cfg[target] = {"enabled": True, "res": "preferred", "pos": "auto", "scale": 1, "transform": 0,
                       "mirror": source}
    return cfg


def best_common_resolution(monitors_info, a, b):
    common = set(parse_modes(monitors_info[a]["available_modes"])) & set(
        parse_modes(monitors_info[b]["available_modes"]))
    return max(common, key=lambda r: r[0] * r[1]) if common else None


def mirror_menu(monitors_info, source, target):
    common = best_common_resolution(monitors_info, source, target)
    opts = []
    if common:
        opts.append(f"Resolución común {common[0]}x{common[1]} (recomendado)")
    opts.append("Resolución nativa de cada pantalla (escalado)")
    sel = rofi_menu(opts, f"Duplicar {source} en {target}:")
    if not sel:
        return None
    return mirror_config(monitors_info, source, target, common if sel.startswith("Resolución común") else None)


# -------------------------------------------
#   Lógica Avanzada de Posicionamiento
# -------------------------------------------


def calculate_relative_pos(target_pos_str, target_res_str, relation):
    try:
        t_x, t_y = map(int, target_pos_str.split("x"))
        res_part = target_res_str.split("@")[0]
        t_w, t_h = map(int, res_part.split("x"))

        if relation == "same-as":
            return f"{t_x}x{t_y}"
        elif relation == "right-of":
            return f"{t_x + t_w}x{t_y}"
        elif relation == "left-of":
            return f"{t_x - t_w}x{t_y}"
        elif relation == "below":
            return f"{t_x}x{t_y + t_h}"
        elif relation == "above":
            return f"{t_x}x{t_y - t_h}"
        return "0x0"
    except:
        return "0x0"


# -------------------------------------------
#   Menú de Configuración Avanzada
# -------------------------------------------


def advanced_config_menu(connected_monitors):
    config_buffer = {}
    mon_data = get_monitors_data()

    for m in connected_monitors:
        curr = mon_data.get(m, {})
        config_buffer[m] = {
            "enabled": not curr.get("disabled", False),
            "res": curr.get("current_res", "preferred"),
            "pos": curr.get("current_pos", "0x0"),
            "scale": str(curr.get("current_scale", "1")),
            "transform": curr.get("transform", 0),
            "mirror": curr.get("mirror_of"),
        }

    while True:
        options = ["== SAVE & APPLY ==", "== EXIT =="] + [
            f"Edit: {m}" for m in connected_monitors
        ]
        sel = rofi_menu(options, "Advanced Config > Select Monitor:")

        if not sel:
            break
        if sel == "== EXIT ==":
            return None
        if sel == "== SAVE & APPLY ==":
            save_option = rofi_menu(["Yes", "No"], "Save to file?")
            if save_option == "Yes":
                save_config_to_json(config_buffer)
            return config_buffer

        target_mon = sel.replace("Edit: ", "")

        while True:
            c = config_buffer[target_mon]
            status_str = "ON" if c["enabled"] else "OFF"

            pos_str = f"Mirror of {c['mirror']}" if c.get("mirror") else c["pos"]
            menu_opts = [
                f"Status: [{status_str}]",
                f"Resolution: [{c['res']}]",
                f"Position: [{pos_str}]",
                f"Scale: [{c['scale']}]",
                f"Transform: [{c['transform']}]",
                "Back",
            ]

            attr_sel = rofi_menu(menu_opts, f"Configuring {target_mon}:")
            if not attr_sel or attr_sel == "Back":
                break

            if "Status:" in attr_sel:
                s = rofi_menu(["ON", "OFF"], "Set Status:")
                if s:
                    config_buffer[target_mon]["enabled"] = s == "ON"
            elif "Resolution:" in attr_sel:
                modes = mon_data.get(target_mon, {}).get("available_modes", [])
                clean_modes = [x.split()[0] for x in modes]
                if not clean_modes:
                    clean_modes = ["preferred", "1920x1080@60", "1600x900@60"]
                r = rofi_menu(clean_modes, "Select Resolution:")
                if r:
                    config_buffer[target_mon]["res"] = r
            elif "Position:" in attr_sel:
                pos_opts = ["0x0 (Origin)", "Manual Input"]
                others = [x for x in connected_monitors if x != target_mon]
                for o in others:
                    pos_opts.extend([f"Right of {o}", f"Left of {o}", f"Mirror of {o}"])

                p = rofi_menu(pos_opts, "Select Position:")
                if p:
                    if not p.startswith("Mirror of"):
                        config_buffer[target_mon]["mirror"] = None
                    if "Origin" in p:
                        config_buffer[target_mon]["pos"] = "0x0"
                    elif "Manual" in p:
                        man = rofi_menu([], "Type XxY:", custom_input=True)
                        if man:
                            config_buffer[target_mon]["pos"] = man
                    elif "Right of" in p:
                        ref_mon = p.replace("Right of ", "")
                        config_buffer[target_mon]["pos"] = calculate_relative_pos(
                            config_buffer[ref_mon]["pos"],
                            config_buffer[ref_mon]["res"],
                            "right-of",
                        )
                    elif "Left of" in p:
                        notify(
                            "Nota: Para 'Left-of' asegúrate de no solapar coordenadas negativas.",
                            urgency="low",
                        )
                        ref_mon = p.replace("Left of ", "")
                        config_buffer[target_mon]["pos"] = calculate_relative_pos(
                            config_buffer[ref_mon]["pos"],
                            config_buffer[target_mon]["res"],
                            "left-of",
                        )
                    elif p.startswith("Mirror of"):
                        ref_mon = p.replace("Mirror of ", "")
                        if config_buffer[ref_mon].get("mirror"):
                            notify(f"{ref_mon} ya es espejo de otro monitor", urgency="normal")
                        else:
                            config_buffer[target_mon]["mirror"] = ref_mon
                            config_buffer[target_mon]["pos"] = "auto"

            elif "Scale:" in attr_sel:
                sc = rofi_menu(
                    ["1", "1.25", "1.5", "0.8"], "Select Scale:", custom_input=True
                )
                if sc:
                    config_buffer[target_mon]["scale"] = sc
            elif "Transform:" in attr_sel:
                tr_map = {
                    "Normal": 0,
                    "90 deg": 1,
                    "180 deg": 2,
                    "270 deg": 3,
                    "Flipped": 4,
                }
                t = rofi_menu(list(tr_map.keys()), "Orientation:")
                if t:
                    config_buffer[target_mon]["transform"] = tr_map[t]


# -------------------------------------------
#   Cargar / Guardar
# -------------------------------------------

CONFIG_FILE = os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "hypr_mon_config.json"
)


def save_config_to_json(config_buffer):
    name = rofi_menu([], "Name configuration:", custom_input=True)
    if not name:
        return

    saved_data = {}
    if os.path.exists(CONFIG_FILE):
        with open(CONFIG_FILE, "r") as f:
            try:
                saved_data = json.load(f)
            except:
                pass

    saved_data[name] = config_buffer
    with open(CONFIG_FILE, "w") as f:
        json.dump(saved_data, f, indent=4)

    notify(f"Configuración '{name}' guardada.", urgency="low")


def load_config_menu():
    if not os.path.exists(CONFIG_FILE):
        notify("No hay configuraciones guardadas.", urgency="low")
        return None

    with open(CONFIG_FILE, "r") as f:
        data = json.load(f)

    sel = rofi_menu(list(data.keys()), "Load Configuration:")
    return data[sel] if sel else None


# --------------------------------------------------------
#   MAIN
# --------------------------------------------------------


def monitor_width(info):
    """Ancho lógico del modo preferido (un monitor apagado o en espejo reporta
    el tamaño de la fuente o 0: no sirve para calcular posiciones)."""
    if info.get("width") and not info.get("disabled") and not info.get("mirror_of"):
        return int(info["width"] / float(info.get("current_scale") or 1))
    modes = parse_modes(info.get("available_modes", []))
    return max((w for w, _ in modes), default=1920)


def main():
    monitors_info = get_monitors_data()
    connected = list(monitors_info.keys())

    if not connected:
        notify("No se detectaron monitores activos.", urgency="critical")
        return

    options = ["Auto (Reset)", "Advanced Config", "Load Saved Config"]
    if secondary_gpu_monitors(connected):
        options.append("Reparar pantalla congelada")
    if len(connected) == 2:
        a, b = connected[0], connected[1]
        options[1:1] = ["Quick Dual: Right", "Quick Dual: Left",
                        f"Quick Mirror: {a} → {b}", f"Quick Mirror: {b} → {a}"]

    sel = rofi_menu(options, f"Displays ({len(connected)})")
    final_config = None

    if sel == "Auto (Reset)":
        final_config = {}
        x_off = 0
        for m in connected:
            w = monitor_width(monitors_info[m])
            final_config[m] = {
                "enabled": True,
                "res": "preferred",
                "pos": f"{x_off}x0",
                "scale": 1,
                "transform": 0,
            }
            x_off += w

    elif sel == "Quick Dual: Right":
        m1, m2 = connected[0], connected[1]
        w1 = monitor_width(monitors_info[m1])
        final_config = {
            m1: {
                "enabled": True,
                "res": "preferred",
                "pos": "0x0",
                "scale": 1,
                "transform": 0,
            },
            m2: {
                "enabled": True,
                "res": "preferred",
                "pos": f"{w1}x0",
                "scale": 1,
                "transform": 0,
            },
        }

    elif sel == "Quick Dual: Left":
        m1, m2 = connected[0], connected[1]
        w2 = monitor_width(monitors_info[m2])
        final_config = {
            m2: {
                "enabled": True,
                "res": "preferred",
                "pos": "0x0",
                "scale": 1,
                "transform": 0,
            },
            m1: {
                "enabled": True,
                "res": "preferred",
                "pos": f"{w2}x0",
                "scale": 1,
                "transform": 0,
            },
        }

    elif sel and sel.startswith("Quick Mirror: "):
        source, target = [x.strip() for x in sel.replace("Quick Mirror: ", "").split("→")]
        final_config = mirror_menu(monitors_info, source, target)

    elif sel == "Advanced Config":
        final_config = advanced_config_menu(connected)

    elif sel == "Load Saved Config":
        final_config = load_config_menu()

    elif sel == "Reparar pantalla congelada":
        repair_frozen()

    if final_config:
        apply_config(final_config)


if __name__ == "__main__":
    import sys
    if "--repair" in sys.argv[1:]:
        repair_frozen()
    elif "--sleep" in sys.argv[1:]:
        unplug_for_sleep()
    elif "--wake" in sys.argv[1:]:
        replug_after_sleep()
    elif "--startup" in sys.argv[1:]:
        # Al iniciar Hyprland el HDMI arranca en su modo preferido (1024x768) y
        # luego se le aplica el de la config en vivo -> se congela. Una
        # reconexión por software lo deja arrancar ya con el modo correcto.
        # Si la sesión anterior murió dormida, el HDMI sigue forzado a "off".
        replug_after_sleep(delay=0)
        time.sleep(3)
        repair_frozen(quiet=True)
    else:
        main()
