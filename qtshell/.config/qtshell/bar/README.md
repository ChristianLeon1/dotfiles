# qtbar

Barra superior, sidebar y pomodoro para Hyprland en Qt 6 (C++ + QML + layer-shell-qt).
Reemplaza por completo la configuración de eww (topbar, topbar_sec, sidebar,
sidebar_sec, pomodoro, auto_bar.sh y todos sus scripts).

## Compilar

    sudo dnf install layer-shell-qt-devel qt6-qtbase-devel qt6-qtdeclarative-devel cmake gcc-c++
    cmake -S ~/.config/qtshell/bar -B ~/.config/qtshell/bar/build -DCMAKE_BUILD_TYPE=Release
    cmake --build ~/.config/qtshell/bar/build -j

## Arrancar

En `hyprland.conf`:

    exec-once = ~/.config/qtshell/start.sh     # barra + fondo (ver ../README.md)

    layerrule = blur, qtbar-sidebar
    layerrule = ignorezero, qtbar-sidebar
    layerrule = blur, qtbar-pomodoro
    layerrule = ignorezero, qtbar-pomodoro
    layerrule = blur, qtbar-calendar
    layerrule = ignorezero, qtbar-calendar
    # opcional, blur detrás de las islas:  layerrule = blur, qtbar / ignorezero, qtbar

Reiniciar: `~/.config/qtshell/bar/start.sh &`  (o `pkill -x qtbar; ~/.config/qtshell/bar/build/qtbar &`)

## Comandos (para atajos de teclado)

    qtbar msg pomodoro toggle   # iniciar / pausar
    qtbar msg pomodoro reset
    qtbar msg pomodoro skip     # siguiente fase
    qtbar msg pomodoro show     # desplegar / plegar controles junto al reloj
    qtbar msg pomodoro log      # abrir / cerrar el registro de sesiones
    qtbar msg pomodoro history  # resumen en texto (hoy, racha, total)
    qtbar msg pomodoro status
    qtbar msg sidebar toggle
    qtbar msg calendar toggle   # abrir / cerrar el calendario
    qtbar msg calendar sync     # sincronizar ya con Google
    qtbar msg calendar today    # agenda de hoy en texto
    qtbar msg calendar link     # vincular la cuenta de Google

Ya configurado: `SUPER+ALT+P` → `qtbar msg pomodoro show`

## Pomodoro

Clic en el reloj (o en el tiempo de la isla) despliega los controles **en la barra,
a la izquierda del reloj**: sesiones del ciclo, ⏹ ▶/⏸ ⏭ y el resumen de hoy (󰋚 N · Mm).
Clic en ese resumen abre el **registro de sesiones** justo debajo: sesiones y minutos
de hoy, racha de días, gráfica de los últimos 7 días y las últimas sesiones.
Mientras corre y está plegado, queda una isla compacta con el tiempo y una barra de progreso.
Rueda del ratón sobre el tiempo: ±1 minuto. Clic central: play/pausa.

- Estado actual: `~/.cache/qtbar/pomodoro.json` (sobrevive a reinicios).
- Registro: `~/.local/share/qtshell/pomodoro_history.jsonl`, una línea JSON por sesión
  de trabajo: `start`, `end`, `seconds`, `minutes`, `completed` (false = saltada o
  reiniciada; solo se guardan si duraron ≥ 1 min), `planned`.

## Calendario (Google Calendar)

**Clic derecho en el reloj** abre el calendario, centrado bajo la barra (Esc o ✕ lo cierra):

- **Mes** con un punto de color por evento (color del evento o del calendario) y un
  punto hueco si ese día hay recordatorios. ‹ › cambia de mes, 󰃶 vuelve a hoy.
- **Agenda del día** elegido: eventos de todos tus calendarios visibles y los
  *recordatorios* (Google Tasks con fecha; las vencidas aparecen en hoy, en rojo).
  Al pasar el ratón: 󰏌 abrir en Google, 󰆴 borrar (pide confirmación). Clic en el
  círculo de un recordatorio = completarlo. Doble clic en un día = nuevo evento.
- **+ Evento** / **+ Recordatorio** (o `qtbar msg calendar new [event|task|birthday]`):
  pestañas **Evento · Recordatorio · Cumpleaños**, como en la app de Google Calendar.
  - Evento: calendario, todo el día, fecha/hora de inicio y fin (clic en la fecha y luego
    en un día del mes; rueda = ±1 día / ±15 min), zona horaria, repetición (diaria,
    semanal, mensual por día o «el tercer jueves», anual, laborables o personalizada con
    intervalo, días y fin), personas (Google les manda la invitación) con **Ver agendas**,
    Google Meet, ubicación, hasta 5 notificaciones (al empezar, 5/10/15/30 min, 1–2 h,
    1 día, 1 semana o personalizada), color, descripción, adjuntos de Google Drive
    (enlace), Ocupado/Disponible y visibilidad.
  - Recordatorio (Google Tasks): título, fecha, lista y detalles.
  - Cumpleaños: se repite cada año, con avisos y color.
  Enter guarda (el formulario solo se cierra si Google lo acepta), Esc cancela.
- **Notificaciones**: cada aviso emergente de los eventos (los que pones en Google
  Calendar, o los predeterminados del calendario) llega como notificación con sonido;
  clic en ella abre el evento. Los recordatorios avisan a `Config.calendarTaskHour`
  del día en que vencen. Si la barra arranca tarde (o tras suspender) los avisos
  pendientes salen igualmente.
- Al pasar el ratón por el reloj se ve el **próximo evento de hoy**.
- Se sincroniza cada `Config.calendarSyncMinutes` y al abrir el panel; sin red se
  muestra la última copia (`~/.cache/qtbar/gcal.json`).

### Vincular con Google (una sola vez)

Google exige que cada app de escritorio tenga su propio *cliente OAuth*:

1. Entra en <https://console.cloud.google.com/>, crea un proyecto (p. ej. «qtbar»).
2. **APIs y servicios → Biblioteca**: habilita **Google Calendar API** y **Google Tasks API**.
3. **Pantalla de consentimiento de OAuth** (*Google Auth Platform*): tipo **Externo**,
   pon nombre y tu correo, y en **Usuarios de prueba / Público** añade tu cuenta de Gmail.
   Después pulsa **Publicar app** (*En producción*): si se queda «En pruebas», Google
   caduca el acceso cada 7 días. No hace falta verificarla para uso personal; al
   vincular verás el aviso «Google no ha verificado esta app» → *Avanzado → Ir a qtbar*.
4. **Credenciales → Crear credenciales → ID de cliente de OAuth**, tipo **App de escritorio**.
   Descarga el JSON y guárdalo como `~/.config/qtshell/google_client.json`.
5. Clic derecho en el reloj → **Vincular con Google** → acepta en el navegador. Listo.

El token se guarda en `~/.local/share/qtshell/google_token.json` (permisos 600).
«Desvincular» (abajo a la izquierda del panel) lo revoca y borra la caché.

## Isla derecha

Icono y texto van como elementos separados, con `Config.iconTextGap` (5 px) entre
ellos; entre módulos, `Config.sideSpacing`. Al pasar el ratón por:

- **Red:** tarjeta con SSID, calidad de señal, tráfico ↓/↑ en vivo, velocidad de
  enlace, frecuencia/canal, seguridad, IP, puerta de enlace, DNS, interfaz y BSSID
  (en Ethernet: velocidad del puerto).
- **Bluetooth:** adaptador y cada dispositivo conectado (tipo, batería, dirección, estado).
- **Mando:** el icono 󰊗 solo aparece si hay un mando conectado (udev
  `ID_INPUT_JOYSTICK`; vale para GameSir en modo Xbox/Switch/DS4, por dock USB o
  Bluetooth). La tarjeta muestra nombre, marca, conexión, dock/receptor, batería (si
  el driver la publica), ID USB, driver y nodo `/dev/input`.

## Estructura

| Archivo | Qué hace |
|---|---|
| `qml/Config.qml` | Monitor principal, tamaños, fuentes, comandos de cada clic |
| `qml/Icons.qml` | Iconos Nerd Font y mapa clase-de-ventana → icono/nombre |
| `qml/Bar.qml` | Distribución de islas (principal / secundaria) |
| `qml/*.qml` | Cada módulo (Workspaces, Clock, SideStuff, Spotify, Gpu…) |
| `src/hyprland.cpp` | Socket de eventos de Hyprland: workspaces, foco, urgentes, ventana activa |
| `src/sysinfo.cpp` | CPU, RAM, temperatura, disco, batería, red (nmcli), Bluetooth (D-Bus), GPU AMD |
| `src/media.cpp` | Spotify vía MPRIS (D-Bus, por eventos) |
| `src/theme.cpp` | Colores de pywal; se recargan solos al ejecutar `wal` |
| `qml/Sidebar.qml`, `CoreGraph.qml`, `Section.qml` | Sidebar (CPU por núcleo, memoria, GPUs) |
| `qml/InfoPopup.qml` | Tarjetas de red, bluetooth y mando (al pasar el ratón) |
| `qml/PomodoroIsland.qml` | Isla del pomodoro junto al reloj (compacta / controles desplegados) |
| `qml/PomodoroPanel.qml` | Panel del registro de sesiones |
| `src/pomodoro.cpp` | Lógica del pomodoro, registro de sesiones, notificaciones (D-Bus) y sonido |
| `qml/CalendarPanel.qml` | Panel del calendario (mes, agenda del día, formulario) |
| `src/gcal.cpp` | Google Calendar/Tasks: OAuth (PKCE + 127.0.0.1), sincronización, caché y notificaciones |
| `src/barmanager.cpp` | Barra por monitor, sidebar (secundaria si hay 2+) y panel; se recrean al conectar/desconectar |

Los QML se leen desde disco: para cambios de estilo basta con reiniciar qtbar, no hace falta recompilar.
