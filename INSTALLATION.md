# Instalación de dotfiles (sin Nix)

Entorno completo: **Hyprland** + **Waybar** + **Foot** + **Fish** + **Vim** + **Wallust**.  
Probado en Arch Linux / CachyOS. En otras distros solo cambia el gestor de paquetes.

Mapa técnico y mantenimiento: [`DOCS/ENTORNO-HYPRLAND.md`](DOCS/ENTORNO-HYPRLAND.md).

---

## 1. Paquetes necesarios

### Core del escritorio
```bash
sudo pacman -S hyprland hyprpaper hypridle hyprlock hyprsunset hyprpm \
               hyprutils xdg-desktop-portal-hyprland \
               qt6-wayland qt5-wayland
```

### Hypr ecosystem (autenticación, bloqueo)
```bash
sudo pacman -S hyprpolkitagent hyprlock
```

### Vista general Hyprexpo
```bash
hyprpm update
hyprpm add https://github.com/sandwichfarm/hyprexpo
hyprpm enable hyprexpo
```

Reinicia la sesión de Hyprland después de compilar o actualizar el plugin.

### Terminal y shell
```bash
sudo pacman -S foot fish starship zoxide fzf bat ripgrep tmux xclip
```

### Lanzador y barra
```bash
sudo pacman -S fuzzel waybar cliphist wl-clipboard
```

### Gestor de archivos
```bash
sudo pacman -S dolphin kio kio-extras
```

### Notificaciones
```bash
sudo pacman -S dunst libnotify
```

### Editor (vim con soporte de portapapeles)
```bash
sudo pacman -S gvim nodejs          # gvim incluye el clipboard system
```

### Visualizador de PDFs
```bash
sudo pacman -S zathura zathura-pdf-mupdf
```

### Monitores y sistema
```bash
sudo pacman -S btop brightnessctl upower playerctl
```

### Audio
```bash
sudo pacman -S pipewire pipewire-pulse wireplumber pavucontrol
```

### Red y bluetooth
```bash
sudo pacman -S networkmanager blueman
```

### Fuente
```bash
sudo pacman -S ttf-jetbrains-mono-nerd
```

### Utilidades de scripts
```bash
sudo pacman -S chafa jq imagemagick python
```

### lf y ranger
```bash
sudo pacman -S lf ranger
```

### fastfetch
```bash
sudo pacman -S fastfetch
```

### Wallust (AUR)
```bash
# Con paru:
paru -S wallust-git

# Con yay:
yay -S wallust-git

# Manual:
git clone https://aur.archlinux.org/wallust-git.git
cd wallust-git && makepkg -si
```

### Browser (Zen, AUR — o sustituye por firefox)
```bash
paru -S zen-browser-bin
# Alternativa: sudo pacman -S firefox
```

### ProtonVPN (AUR, opcional)
```bash
paru -S protonvpn-app
```

---

## 2. Clonar el repositorio

```bash
git clone <url-del-repo> ~/Documentos/dotfiles
cd ~/Documentos/dotfiles
```

---

## 3. Ejecutar el instalador

```bash
chmod +x install.sh
./install.sh
```

El script:
- Crea symlinks de todos los configs en sus ubicaciones correctas.
- Hace backup (`*.bak`) de cualquier config existente.
- Instala **vim-plug** automáticamente.
- Instala **fisher** y los plugins de fish.
- Copia los wallpapers a `~/Imagenes/Wallpapers/`.
- Genera la paleta de colores inicial con wallust.
- Crea el symlink `~/.config/wallust/current` apuntando al wallpaper activo.

---

## 4. Pasos manuales post-instalación

### 4.1 Instalar plugins de Vim
```bash
vim +PlugInstall +qall
```
Esto descarga e instala todos los plugins declarados en el `.vimrc` (coc.nvim, nerdtree, fzf-vim, etc.).

coc.nvim requiere Node.js; si faltan extensiones de lenguaje:
```vim
:CocInstall coc-pyright coc-tsserver coc-rust-analyzer
```

### 4.2 Cambiar shell a fish
```bash
# Comprobar que fish está en /etc/shells
grep fish /etc/shells || echo /usr/bin/fish | sudo tee -a /etc/shells

chsh -s $(which fish)
```

### 4.3 Configurar monitores y perfiles

La configuración activa de Hyprland 0.57+ es Lua:

```text
~/.config/hypr/hyprland.lua
```

Comprueba los nombres y descripciones disponibles con:

```bash
hyprctl monitors all
```

Actualiza en `hyprland.lua` y `~/.config/scripts/desktop-profile` los selectores,
modos, posiciones y escalas. El BenQ vertical se selecciona por descripción
porque su nombre `DP-*` puede cambiar entre arranques.

Los espacios se calculan directamente en `hyprland.lua`; `ws-local.sh` y
`hyprland.conf` ya no son la fuente de verdad. La topología, los perfiles y
la recuperación de pantallas están documentados en
[`DOCS/ENTORNO-HYPRLAND.md`](DOCS/ENTORNO-HYPRLAND.md).

### 4.4 Activar servicios de audio y red
```bash
systemctl --user enable --now pipewire pipewire-pulse wireplumber
sudo systemctl enable --now NetworkManager bluetooth
```

### 4.5 Plugins de fish (si el instalador falló)
```bash
# Instalar fisher manualmente
fish -c "curl -sL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source && fisher install jorgebucaran/fisher"

# Instalar plugins
fish -c "fisher install franciscolourenco/done PatrickF1/fzf.fish jorgebucaran/autopair.fish meaningful-ooo/sponge"
```

---

## 5. Lanzar Hyprland

Desde una TTY (sin display manager):
```bash
Hyprland
```

Con display manager (SDDM recomendado):
```bash
sudo pacman -S sddm
sudo systemctl enable sddm
```

---

## 6. Mapa de teclas (mod = ALT)

| Atajo | Acción |
|-------|--------|
| `ALT+SHIFT+Return` | Terminal (foot) |
| `ALT+SHIFT+Q` | Cerrar ventana |
| `ALT+SHIFT+D` | Lanzador (fuzzel) |
| `ALT+D` | Solo ejecutables (fuzzel) |
| `ALT+SHIFT+B` | Browser (zen) |
| `ALT+E` | Gestor de archivos (dolphin) |
| `ALT+SHIFT+Z` | Bloquear pantalla (hyprlock) |
| `ALT+SHIFT+X` | Captura de pantalla parcial |
| `ALT+SHIFT+R` | pavucontrol |
| `ALT+SHIFT+V` | Historial del portapapeles |
| `ALT+Tab` | Vista general Hyprexpo |
| `ALT+CTRL+1` | Perfil portátil: eDP y ahorro |
| `ALT+CTRL+2` | Perfil escritorio: tres pantallas y equilibrado |
| `ALT+CTRL+3` | Perfil juego: tres pantallas, VRR y fondos fijos |
| `ALT+SHIFT+T` | blueman-manager |
| `ALT+V` | Toggle float |
| `ALT+1..0` | Workspace local del monitor |
| `ALT+SHIFT+1..0` | Mover ventana a workspace |
| `ALT+.` / `ALT+,` | Foco entre monitores |
| `ALT+SHIFT+.` / `ALT+SHIFT+,` | Mover ventana entre monitores |
| `ALT+Return` | Swap con master (layout master) |
| `ALT+SHIFT+H/L` | Redimensionar panel master |

### Teclas de fish (terminal)
| Atajo | Acción |
|-------|--------|
| `Ctrl+O` | lf (gestor de ficheros) |
| `Ctrl+T` | bpytop |
| `Ctrl+F` | cdfzf (navegar con fzf) |
| `Ctrl+R` | Búsqueda en historial |
| `Ctrl+W` | tmux |
| `Ctrl+E` | Editar línea en vim |
| `Ctrl+C` | Limpiar línea |

---

## 7. Cambiar wallpaper

```bash
# Con selector fzf (recomendado):
~/.config/scripts/change_wallpaper.bash --fzf ~/Imagenes/Wallpapers

# Directamente:
~/.config/scripts/change_wallpaper.bash ~/Imagenes/Wallpapers/wallpaper2.png --no-ask
```

El script actualiza `hyprpaper.conf`, aplica el wallpaper en todos los
monitores en caliente y puede ejecutarse wallust para regenerar colores:
```bash
wallust run ~/Imagenes/Wallpapers/tu-wallpaper.png
```

---

## 8. Estructura del repositorio

```
dotfiles/
├── alacritty/          → ~/.config/alacritty/       (terminal alternativo)
├── btop/               → ~/.config/btop/
├── dunst/              → ~/.config/dunst/
├── fish/               → ~/.config/fish/
├── foot/               → ~/.config/foot/             (terminal principal)
├── fuzzel/             → ~/.config/fuzzel/
├── hyprland/
│   └── .config/hypr/   → ~/.config/hypr/
├── lf/                 → ~/.config/lf/
├── ranger/             → ~/.config/ranger/
├── scripts/            → ~/.config/scripts/
├── starship/           → ~/.config/starship.toml
├── vim/                → ~/.vimrc, ~/.vim/
├── wallpapers/         → ~/Imagenes/Wallpapers/      (copiados, no enlazados)
├── wallust/            → ~/.config/wallust/
├── waybar/
│   └── .config/waybar/ → ~/.config/waybar/
└── zathura/            → ~/.config/zathura/
```

---

## 9. Notas

- **Teclado en español**: configurado en `hyprland.conf` (`kb_layout = es`). Cambia a `us`, `fr`, etc. si necesitas otro.
- **NVIDIA**: los scripts de waybar (`nvidia-status.sh`) detectan automáticamente si hay GPU NVIDIA. Si no tienes, los módulos `custom/gpu` y `custom/vram` no aparecen.
- **Wallust**: genera colores dinámicos a partir del wallpaper activo. Los templates en `wallust/.config/wallust/templates/` cubren alacritty, foot, waybar, hyprland, vim, dunst, fuzzel y zathura.
- **fish config**: las variables `CLAUDE_CODE_USE_OPENAI`, `OPENAI_BASE_URL` y `OPENAI_MODEL` en `~/.config/fish/config.fish` son para integración con Ollama local. Elimínalas si no las necesitas.
- **Homebrew en fish**: la línea `eval "$(brew shellenv fish)"` solo aplica si tienes Linuxbrew instalado. El instalador la elimina automáticamente.
