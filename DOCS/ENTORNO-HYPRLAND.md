# Entorno Hyprland: mapa y mantenimiento

Este documento es la referencia operativa del escritorio. La instalación inicial sigue en [`../INSTALLATION.md`](../INSTALLATION.md).

## Fuente de verdad

El repositorio está en:

```text
~/Documentos/dotfiles/
```

`install.sh` enlaza los archivos del repositorio en `~/.config`. Edita siempre el archivo del repositorio, no el enlace activo.

| Componente | Fuente | Ruta activa |
|---|---|---|
| Hyprland | `hyprland/.config/hypr/hyprland.lua` | `~/.config/hypr/hyprland.lua` |
| Recuperación AMD/MST | `hyprland/.config/hypr/fix-amd-outputs.sh` | `~/.config/hypr/fix-amd-outputs.sh` |
| Perfiles de pantalla | `scripts/desktop-profile` | `~/.config/scripts/desktop-profile` |
| OSD | `scripts/osd` | `~/.config/scripts/osd` |
| Luz del teclado | `scripts/kbd-light` | `~/.config/scripts/kbd-light` |
| Tema del mar (fondo + Waybar + teclado), `ALT+SHIFT+-` | `scripts/wallscreen-theme` | `~/.config/scripts/wallscreen-theme` |
| Perfil ASUS siguiente + notificación, `ALT+SHIFT+º` | `scripts/asus-profile` | `~/.config/scripts/asus-profile` |
| Autodiagnóstico | `scripts/hypr-healthcheck` | `~/.config/scripts/hypr-healthcheck` |
| Orden de Descargas | `scripts/organize-downloads-types.bash` | `~/.config/scripts/organize-downloads-types` |
| Portapapeles | `scripts/clipboard-menu` | `~/.config/scripts/clipboard-menu` |
| Waybar | `waybar/.config/waybar/` | `~/.config/waybar/` |
| Servicios de usuario | `hyprland/.config/systemd/user/` | `~/.config/systemd/user/` |

La configuración activa de Hyprland 0.57+ es **Lua**. `hyprland.conf` queda solo como referencia histórica: no añadas cambios nuevos ahí.

## Temas del escritorio

`ALT+SHIFT+-` (o `~/.config/scripts/wallscreen-theme <tema|next>`) cambia a la vez el fondo de wallscreen, Waybar, el teclado y las apps: foot, notificaciones (dunst), vim, fish, starship, herdr y omp, y avisa con una notificación «anterior → nuevo». El atajo recorre solo los temas del mar: Azul Noche → Azul Día → Marrón Día → Rojo Día → Blanco → Azul Noche. Legacy solo se aplica por comando (`wallscreen-theme legacy`); desde Legacy el atajo vuelve a Azul Noche.

- Paletas: `wallust/.config/wallust/colorschemes/<tema>.json`. Mismo rango de luminosidad que la paleta original y un tono distinto por papel ANSI (rojo, verde, amarillo, azul, violeta, cian) para que el resaltado siga diferenciando palabras; `cursor` es el color de acento del tema.
- Se aplican con `wallust cs <tema>`, que renderiza todas las plantillas (también Hyprland, fuzzel, alacritty, zathura; los bordes de Hyprland cambian al recargar Hyprland) y recolorea en vivo las terminales abiertas.
- herdr: la plantilla `colors-herdr` genera `~/.config/herdr/wallscreen-theme.toml`; el script lo copia entre los marcadores `# >>> wallscreen-theme` / `# <<< wallscreen-theme` de `~/.config/herdr/config.toml` y recarga herdr.
- omp: la plantilla `colors-omp` genera el tema propio `~/.omp/agent/themes/wallscreen.json` y el script pone `theme.dark` en `wallscreen`.
- **Legacy = rollback.** `wallust/.config/wallust/legacy/` guarda los archivos tal cual estaban el 2026-11-28 (`manifest.tsv` dice dónde va cada uno), el bloque de tema de herdr (gruvbox) y el tema de omp (`dark-tundra`). `wallscreen-theme legacy` los restaura byte a byte. Waybar Legacy usa la paleta NETRUNNER original (`themes/legacy.css`).
- Copias previas de lo editado: `~/.config/wallust/templates/colors-starship.pre-theme` y `wallust/wallust.toml.pre-theme`.
- **Perfil Juego (`ALT+CTRL+3`)**: para el fondo animado y pone una imagen fija por pantalla con hyprpaper (unidad transitoria `gaming-wallpaper`): el dibujo original del Dragón, sin fuego, en HDMI-A-1, el Dragón vertical enroscado en la BenQ y el Oni y el Tengu en eDP-2. Usa la versión Noche u Original que esté guardada, con sus colores en Waybar, teclado y apps. Las imágenes se regeneran con `prototypes/dragon/still_pictures.sh` de `dynamic_wallscreen`. Al volver a Escritorio/Portátil, `wallscreen-theme restore` quita los fondos fijos y reaplica el tema guardado.
- **Fondo Dragón** (en `wallscreen-tui`, Effect → Dragón): el sol a la derecha de Waybar alterna Noche y Original. La barra es de laca oscura con Noche y de papel enmarcado en negro con Original. El teclado y las apps usan Rojo Día con Noche y Blanco con Original. Al elegir otro fondo desaparece el sol y vuelve el tema del mar guardado.

## Pantallas y perfiles

### Disposición de escritorio

| Pantalla | Selector estable | Modo y posición |
|---|---|---|
| AOC principal | `HDMI-A-1` | `2560x1440@144`, `0x0`, escala `1` |
| BenQ vertical | `desc:BNQ BenQ GL2580 73K03865SL0` | `preferred`, `2560x-480`, escala `1`, transformación `3` |
| Portátil | `eDP-2` | `preferred`, `3640x0`, escala `1.6` |

El conector del BenQ puede aparecer como `DP-10` u otro `DP-*` después de reiniciar. Por eso se configura por descripción y no por nombre de conector.

### Atajos

| Atajo | Perfil | Resultado |
|---|---|---|
| `ALT+CTRL+1` | Portátil | Solo eDP, VRR desactivado |
| `ALT+CTRL+2` | Escritorio | Tres pantallas, BenQ vertical |
| `ALT+CTRL+3` | Juego | Tres pantallas como en Escritorio; VRR en HDMI y eDP; fondos fijos del Dragón |
| `SUPER+SHIFT+CTRL+ESPACIO` | Siguiente | Portátil → Escritorio → Juego → Portátil |

Los perfiles no cambian el perfil de plataforma (Quiet/Balanced/Performance, que también fija la potencia de la NVIDIA): eso se ajusta solo con `asusctl`, mediante `asus-profile`. `SUPER+SHIFT+ESPACIO` (o `ALT+SHIFT+º`, o clic en Waybar) pasa al siguiente, y `SUPER+SHIFT+1/2/3` fija Quiet/Balanced/Performance.

En la izquierda de Waybar, dos iconos sin texto: perfil ASUS (hoja/balanza/cohete) y perfil de pantallas (portátil/monitor/mando); el nombre sale en el tooltip.

Los tres diseños de pantalla viven en `hypr/monitors.lua`, la única fuente. `desktop-profile` escribe primero `$XDG_RUNTIME_DIR/desktop-profile` y luego aplica `hyprctl eval "require('monitors').apply('<perfil>')"`. `hyprland.lua` aplica `monitors.active()` (ese estado; sin él, Escritorio) en cada carga. Así, cualquier recarga (la automática cuando wallust reescribe `colors.lua` al cambiar de tema, o un `hyprctl reload`) mantiene el perfil. Antes, esa recarga volvía a encender las otras dos pantallas en Portátil. Test: `scripts/tests/hypr-monitors.test.sh`.

Al pasar al perfil portátil, las ventanas de los espacios `11..30` se consolidan en `1..10`: `11` y `21` pasan a `1`, `12` y `22` a `2`, etc.

Los perfiles Portátil y Escritorio reinician `wallscreen.service` después de aplicar las pantallas, para recrear el fondo en la nueva topología. El perfil Juego lo para (`systemctl --user stop`) para no gastar GPU integrada mientras se juega; al volver a Escritorio o Portátil se recrea.

### Diagnóstico de pantallas

```bash
hyprctl monitors
hyprctl monitors all
cat /sys/class/drm/card*-*/status
```

El BenQ correcto debe figurar conectado, activo, con transformación `3` y descripción `BNQ BenQ GL2580 73K03865SL0`.

Si el BenQ/eDP queda negro o congelado por el enlace AMD/MST, con el HDMI principal encendido:

```bash
~/.config/hypr/fix-amd-outputs.sh --force
```

Atajo: `ALT+SHIFT+F12`. El script tiene una guarda para no apagar las salidas AMD sin una pantalla HDMI activa.

## Dynamic wallscreen

Proyecto y binario:

```text
~/Proyectos/dynamic_wallscreen/
~/Proyectos/dynamic_wallscreen/target/release/wallscreen
```

Servicio:

```text
~/.config/systemd/user/wallscreen.service
```

Comandos de mantenimiento:

```bash
systemctl --user status wallscreen.service
systemctl --user restart wallscreen.service
journalctl --user -u wallscreen.service -b
```

La versión actual enumera las salidas Wayland al arrancar; sus callbacks de alta, cambio y retirada de salida todavía no reconstruyen renderizadores en caliente. Los perfiles de pantalla y el recuperador AMD reinician el servicio para cubrir este límite. Si conectas o desconectas una pantalla fuera de esos flujos, reinicia el servicio manualmente.

Para compilar una modificación del proyecto:

```bash
cd ~/Proyectos/dynamic_wallscreen
cargo build --release -p wallscreen
systemctl --user restart wallscreen.service
```

Comprueba que existe una superficie `wallscreen` por salida activa:

```bash
hyprctl layers -j | jq '[to_entries[] | {monitor: .key, wallscreen: ([.value.levels[][] | select(.namespace == "wallscreen")] | length)}]'
```

## Waybar y aspecto

Archivos principales:

```text
waybar/.config/waybar/config.jsonc
waybar/.config/waybar/style.css
```

La configuración visual usa la misma línea cyberpunk que el OSD: cian/magenta, transparencia y bordes definidos. Hyprland aplica el blur a Waybar/OSD mediante reglas de capa en `hyprland.lua`.

Mantenimiento:

```bash
systemctl --user restart waybar.service
journalctl --user -u waybar.service -b
```

## OSD de volumen, brillo y teclado

- `scripts/osd`: proceso GTK persistente para volumen y brillo.
- `scripts/kbd-light`: controla la iluminación del teclado ASUS y alimenta el mismo OSD.
- `osd.service`: inicia el proceso al entrar en la sesión gráfica.
- Las teclas multimedia admiten repetición al mantenerlas pulsadas.
- La iluminación se interpola de forma fluida en lugar de saltar bruscamente.
- Volumen cambia en pasos de `5%`; brillo de pantalla en pasos de `6%`.

Diagnóstico:

```bash
systemctl --user status osd.service
journalctl --user -u osd.service -b
~/.config/scripts/osd volume
~/.config/scripts/osd brightness
```

## Navegación, capturas y portapapeles

Atajos relevantes:

| Atajo | Acción |
|---|---|
| `ALT+1..0` | Espacio local del monitor activo |
| `ALT+SHIFT+1..0` | Mover ventana al espacio local |
| `ALT+.` / `ALT+,` | Cambiar foco de monitor |
| `ALT+SHIFT+.` / `ALT+SHIFT+,` | Mover ventana entre monitores |
| `ALT+SHIFT+X` | Captura parcial con `grimblast` |
| `ALT+SHIFT+V` | Historial de portapapeles |
| `ALT+Tab` | Vista general Hyprexpo |

El portapapeles persistente usa:

```text
cliphist-text.service
cliphist-image.service
scripts/clipboard-menu
```

Hyprexpo se instala con `hyprpm`. `hyprland.lua` ejecuta `hyprpm reload` al iniciar y recarga la configuración después para aplicar sus opciones. Tras actualizar Hyprland o el plugin, reinicia la sesión; si falla, compara `hyprpm list` con `hyprctl plugin list`.

### Hyprexpo: qué se corrigió y dónde

El plugin figuraba como habilitado en `hyprpm list`, pero `hyprctl plugin list` no mostraba ningún plugin. Reiniciar la sesión no bastaba porque Hyprpm conserva qué plugins están habilitados, pero Hyprland no los carga por sí solo.

La corrección está íntegramente en:

```text
Fuente: ~/Documentos/dotfiles/hyprland/.config/hypr/hyprland.lua
Activo:  ~/.config/hypr/hyprland.lua (enlace a la fuente)
```

Se mantienen tres piezas:

1. En el evento `hyprland.start`, `hyprpm reload` carga todos los plugins habilitados. Después, `hyprctl reload` vuelve a evaluar el Lua para aplicar las opciones de Hyprexpo, que no existen antes de cargar el plugin.
2. El bloque `if hl.plugin.hyprexpo ~= nil` protege la configuración cuando el plugin no está disponible. Define una cuadrícula `5×2`, navegación por teclado, etiquetas y colores cian/magenta/lima acordes con Waybar.
3. `ALT+Tab` llama a `hl.plugin.hyprexpo.expo("toggle")`. Si el plugin no está cargado, muestra una notificación en vez de romper la configuración.

No se creó otro servicio ni un script auxiliar: la carga pertenece al ciclo de vida de Hyprland y queda en su configuración.

Comprobación y recuperación manual:

```bash
hyprpm list              # Hyprexpo debe figurar enabled: true
hyprctl plugin list      # Debe aparecer Plugin hyprexpo
hyprpm reload            # Carga los plugins habilitados en la sesión actual
hyprctl reload           # Aplica después sus opciones Lua
hyprctl configerrors     # Debe quedar vacío
```

Si `hyprpm reload` falla después de actualizar Hyprland, ejecuta `hyprpm update` y revisa el error antes de forzar la carga: los plugins C++ deben coincidir con la ABI de la versión activa.

## Suspensión, bloqueo y reanudación

Flujo:

1. `hypridle` bloquea a los 5 min. A los 10 min suspende (`systemctl suspend`, modo `s2idle`) **solo con batería**: si `/sys/class/power_supply/ACAD/online` vale `1`, se queda bloqueado sin suspender.
2. Antes de suspender ejecuta `loginctl lock-session`, que lanza `lock_cmd`. El bloqueo pide contraseña desde el primer momento: hyprlock 0.9.7 no tiene periodo de gracia por configuración (el antiguo `grace = 30` no existía y se eliminó de `hyprlock.conf`).
3. Al volver espera 8 s, recrea las salidas AMD con `fix-amd-outputs.sh --force`, reinicia Waybar y vuelve a pedir el bloqueo.
4. `fix-amd-outputs.sh` termina con `hyprctl reload`, que deja el layout de escritorio. Lee el perfil activo de `$XDG_RUNTIME_DIR/desktop-profile` (lo escribe `desktop-profile`) y, si es `gaming`, lo reaplica. En el perfil Portátil se aborta (falta HDMI) y no toca nada.

Archivos:

| Pieza | Fuente / ruta |
|---|---|
| Reglas de inactividad y suspensión | `hyprland/.config/hypr/hypridle.conf` |
| Aspecto del bloqueo | `hyprland/.config/hypr/hyprlock.conf` |
| Hyprlock con el fondo de wallscreen (binario local) | `~/.local/bin/hyprlock` → `~/.local/share/hyprlock-wallscreen/hyprlock` |
| Código fuente parcheado | `~/Proyectos/dynamic_wallscreen/.external/hyprlock-particles` (hyprlock `v0.9.8` + parche) |
| Parche del fondo | `~/Proyectos/dynamic_wallscreen/patches/hyprlock-wallscreen-particles.patch` |
| Relanzar bloqueo si hyprlock muere | `misc.allow_session_lock_restore = true` en `hyprland.lua` |
| Perfil activo para la recuperación | `$XDG_RUNTIME_DIR/desktop-profile` |
| Ahorro de la NVIDIA en suspensión | `/etc/modprobe.d/nvidia-s0ix.conf` (fuera del repositorio) |

`path = wallscreen` en `hyprlock.conf` muestra el mismo fondo que el escritorio: lee `effect`, `wave_theme` y `wave_pixel_size` de `~/.config/wallscreen/config.toml` al bloquear. El mar está portado de `pixel_waves.rs` a `SeaBackground.cpp`; si cambias los colores o la física en uno, cámbialos en el otro.

Con el dragón, el bloqueo muestra el mismo dragón animado que el escritorio, con fuego y siguiendo al ratón, en la variante guardada al bloquear (Noche u Original). Lo dibuja una copia de `wallscreen` instalada junto al hyprlock local; si falta o falla, queda una imagen fija y el bloqueo funciona igual. La posición, la letra y los colores de la hora y del anillo en este modo están en `styleForDragon` (`Renderer.cpp` del parche), no en `hyprlock.conf`. Tras cambiar el dragón, ejecuta `dynamic_wallscreen/prototypes/dragon/lock_pictures.sh` para regenerar las imágenes e instalar la copia.

### Ahorro de la NVIDIA durante la suspensión (S0ix)

`/etc/modprobe.d/nvidia-s0ix.conf` contiene `options nvidia NVreg_EnableS0ixPowerManagement=1`. Los módulos NVIDIA se cargan desde el initramfs (`/etc/mkinitcpio.conf.d/10-chwd.conf`), así que el cambio exige regenerarlo y reiniciar:

```bash
sudo limine-mkinitcpio
# reiniciar y comprobar:
grep 'S0ix' -A1 /proc/driver/nvidia/gpus/*/power   # Status: Enabled
```

Para deshacerlo: borra el archivo, ejecuta `sudo limine-mkinitcpio` y reinicia. Tras suspender, `journalctl -b -k | grep amd_pmc` no debería mostrar `Last suspend didn't reach deepest state`.

### Fallo corregido (2026-11-28)

El hyprlock con partículas es una compilación local enlazada contra las librerías de Hyprland. La actualización de `hyprgraphics` del 2026-11-15 eliminó `libhyprgraphics.so.4` y el binario dejó de arrancar:

```text
hyprlock: error while loading shared libraries: libhyprgraphics.so.4
```

Consecuencias: la sesión no se bloqueaba al suspender ni por inactividad, y al reanudar quedaba abierta. Se corrigió así:

- Se recompiló hyprlock `v0.9.7` con el parche de partículas. El binario anterior se conserva como `hyprlock.v0.9.6-broken`.
- `lock_cmd` usa el hyprlock del sistema (`/usr/bin/hyprlock`) si el local no arranca. Ese fallback mantiene la sesión protegida, pero muestra fondo liso porque no conoce `path = wallscreen`.
- El bloqueo por inactividad y tras reanudar pasa por `loginctl lock-session`, de modo que el fallback vive en un solo sitio.
- `hypr-healthcheck` comprueba que hyprlock arranca (`hyprlock --version`).

### Recompilar hyprlock tras actualizar Hyprland

Hazlo cuando `hypr-healthcheck` marque `hyprlock arranca` como fallo, o tras actualizar `hyprgraphics`, `hyprutils` o `hyprlang`:

```bash
cd ~/Proyectos/dynamic_wallscreen/.external/hyprlock-particles
# Opcional: mover el parche a la versión de hyprlock instalada en el sistema
git diff --cached HEAD > /tmp/particles.patch && git reset --hard -q && git fetch --tags origin && git checkout vX.Y.Z && git apply --index --3way /tmp/particles.patch
rm -rf build
cmake -DCMAKE_BUILD_TYPE=Release -S . -B build
cmake --build build --target hyprlock -j"$(nproc)"
g++ -std=c++23 tests/particle_background.cpp -o /tmp/particle_background && /tmp/particle_background
install -m755 build/hyprlock ~/.local/share/hyprlock-wallscreen/hyprlock
~/.local/bin/hyprlock --version
git diff --cached vX.Y.Z > ~/Proyectos/dynamic_wallscreen/patches/hyprlock-wallscreen-particles.patch
```

Prueba real: `loginctl lock-session`, desbloquea con la contraseña y repite con `systemctl suspend`.

### Diagnóstico de una reanudación

```bash
ldd ~/.local/bin/hyprlock | grep 'not found'                    # librerías perdidas
journalctl --user -u hypridle.service -b                         # errores de lock_cmd
cat "$XDG_RUNTIME_DIR/fix-amd-outputs.log"                       # recuperación de pantallas
journalctl -b -k | grep -E 'PM: suspend|DM_MST|amd_pmc|WARNING'  # kernel
coredumpctl list --since today                                   # cierres inesperados
```

### Limitaciones conocidas

- Con el cargador conectado no hay suspensión automática y las pantallas siguen encendidas con el bloqueo.
- Al cerrar la sesión, Hyprland, `hyprsunset` y `xdg-desktop-portal-hyprland` pueden generar coredumps en la salida. Ocurre al terminar, no al suspender.

## Terminal: foot + herdr + omp

`ALT+SHIFT+Return` abre `foot -e herdr`; omp se ejecuta dentro de un panel de herdr. La configuración de herdr está en `~/.config/herdr/config.toml` (fuera del repositorio).

`[ui] pane_scrollbars = false`: el scrollbar de herdr se dibujaba encima de la última columna del panel sin restarla del tamaño del terminal (`stty size` seguía en 292 columnas). omp usa esa columna para los bordes de sus bloques y la barra de estado, así que en cada repintado el borde derecho alternaba entre omp y el scrollbar: un parpadeo hacia dentro y hacia fuera en la esquina derecha. omp ya tiene su propio scroll.

Tras cambiar la configuración:

```bash
herdr server reload-config
```

## Bluetooth

Adaptador: Realtek RTL8852CU por USB (`0489:e122`, driver `btusb`/`btrtl`, firmware `rtl_bt/rtl8852cu_fw_v2.bin`). Comparte antena con el Wi‑Fi RTL8852CE; el Wi‑Fi va por 5 GHz, así que no compite con Bluetooth en 2,4 GHz.

Gestión: `bluetoothd` (bluez), `blueman-applet` (bandeja, arrancado desde `hyprland.lua`) y PipeWire/WirePlumber para el audio.

### Corrección del 2026-11-29: reconexión cada 60 s

El plugin AutoConnect de blueman tenía guardado el Sony WH‑1000XM3. Cada 60 s intentaba conectarlo aunque estuviera apagado: la radio buscaba el dispositivo unos segundos (paging), quitando tiempo de antena a los auriculares conectados, y llenaba el journal (`Unable to get Hands-Free Voice gateway SDP record: Host is down`, más de 1200 veces en un día).

Se vació la lista:

```bash
gsettings set org.blueman.plugins.autoconnect services "[]"
```

No hace falta: los dispositivos con `Trusted: yes` se reconectan solos cuando se encienden. Para volver a activarlo para un dispositivo concreto: blueman → clic derecho en el dispositivo → *Conexión automática*.

### Diagnóstico

```bash
bluetoothctl show                                    # adaptador encendido
bluetoothctl info <MAC>                              # Connected / Trusted
journalctl -b -u bluetooth                           # errores de bluetoothd
journalctl --user -b -u wireplumber | grep bluez5    # cortes de audio
coredumpctl list bluetoothd                          # cierres de bluetoothd
gsettings get org.blueman.plugins.autoconnect services
```

Observado y sin corregir:

- `bluetoothd` 5.88 se cerró una vez (SIGSEGV, 2026-11-28 22:06) justo al abrir el transporte de audio de los REDMI Buds 8 Pro. D-Bus lo relanzó al instante, pero el audio se cortó.
- WirePlumber avisa a ratos `Missing completion reports for packet … Bluetooth adapter firmware bug?` con LDAC. Si los cortes de audio molestan, fija una calidad LDAC menor (`bluez5.a2dp.ldac.quality = "sq"`) o usa AAC.

## Servicios mantenidos

| Servicio | Función |
|---|---|
| `wallscreen.service` | Fondo dinámico por salida |
| `osd.service` | OSD persistente |
| `hypr-healthcheck.service` | Revisión de salud de la sesión |
| `cliphist-text.service` | Historial de texto |
| `cliphist-image.service` | Historial de imágenes |
| `organize-downloads.service` | Al iniciar sesión ordena `~/Descargas` dentro de sí misma: `compressed/`, `imgs/`, `videos/`, `audio/`, `code/` (con subcarpeta por extensión), el resto en `Descargas/<extensión>/` (`pdf/`, `exe/`, `csv/`…) y las carpetas sueltas enteras en `dirs/` (sin tocar su contenido). Las carpetas del organizador llevan `.organizado` |

Estado global:

```bash
systemctl --user status wallscreen.service osd.service hypr-healthcheck.service cliphist-text.service cliphist-image.service organize-downloads.service
```

El autodiagnóstico también se puede lanzar directamente:

```bash
~/.config/scripts/hypr-healthcheck
```

## Cemu y mando virtual

Archivos activos fuera del repositorio de dotfiles:

```text
~/.config/scripts/cemu-gamepad
~/.config/scripts/cemu-gamepad-buttons.md
~/.config/scripts/cemu-no-gyro
~/.config/scripts/99-uinput.rules
```

Decisiones que deben conservarse:

- `L3` se emite con la tecla coma y `R3` con punto.
- No regenerar ni borrar el perfil completo del mando al cambiar una asignación.
- La zona muerta debe impedir que la cámara gire sola.
- `--sensitivity` aumenta o reduce cuánto gira la cámara por movimiento de ratón; el valor actual por defecto es `30000`.
- Los puzles de movimiento de BotW usan `cemu-no-gyro`; la vista GamePad separada no aporta giroscopio.

La guía de botones y ejemplos de sensibilidad están en `~/.config/scripts/cemu-gamepad-buttons.md`.

## Pruebas

Las pruebas nuevas son scripts autocontenidos:

```bash
./scripts/tests/desktop-profile.test.sh
./scripts/tests/hypr-healthcheck.test.sh
./scripts/tests/clipboard-menu.test.sh
```

Tras tocar `hyprland.lua`:

```bash
hyprctl reload
hyprctl configerrors
```

Tras tocar una unidad:

```bash
systemctl --user daemon-reload
systemctl --user restart NOMBRE.service
```

## Rutina de mantenimiento

1. Edita la fuente dentro de `~/Documentos/dotfiles`.
2. Ejecuta la prueba concreta del script modificado.
3. Recarga solo el componente afectado.
4. Revisa `hyprctl configerrors` o el journal de la unidad.
5. Si cambias nombres físicos de pantallas, actualiza tanto `hyprland.lua` como `scripts/desktop-profile` y su prueba.
6. Tras una actualización grande de Hyprland, ejecuta `hyprpm update`, recompila Hyprexpo si lo pide, ejecuta `hypr-healthcheck` (recompila hyprlock si falla) y reinicia la sesión.
