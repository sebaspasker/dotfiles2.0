#!/usr/bin/env bash
# dotfiles installer — Arch/Hyprland, sin Nix
# Idempotente: se puede re-ejecutar sin riesgo.
set -euo pipefail

REPO="$(CDPATH= cd "$(dirname "$0")" && pwd)"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
info()  { printf "${GREEN}[+]${NC} %s\n" "$*"; }
warn()  { printf "${YELLOW}[!]${NC} %s\n" "$*"; }
step()  { printf "\n${BLUE}══ %s${NC}\n" "$*"; }
die()   { printf "${RED}[✗]${NC} %s\n" "$*" >&2; exit 1; }

# Crea symlink; hace backup del fichero existente si no es ya un symlink.
lnk() {
    local src="$1" dst="$2"
    mkdir -p "$(dirname "$dst")"
    if [ -e "$dst" ] && [ ! -L "$dst" ]; then
        warn "Backup: $dst → $dst.bak"
        mv "$dst" "$dst.bak"
    fi
    ln -sf "$src" "$dst"
    info "  $dst"
}

# ── Hyprland ──────────────────────────────────────────────────────────────────
step "Hyprland"
mkdir -p "$HOME/.config/hypr"
for f in "$REPO"/hyprland/.config/hypr/*; do
    lnk "$f" "$HOME/.config/hypr/$(basename "$f")"
done
chmod +x "$HOME/.config/hypr/ws-local.sh" \
         "$HOME/.config/hypr/layout-cycle.sh" \
         "$HOME/.config/hypr/float-center.sh" \
         "$HOME/.config/hypr/focus-cycle.sh" \
         "$HOME/.config/hypr/fix-amd-outputs.sh" 2>/dev/null || true

# ── Waybar ────────────────────────────────────────────────────────────────────
step "Waybar"
mkdir -p "$HOME/.config/waybar/scripts"
lnk "$REPO/waybar/.config/waybar/config.jsonc" "$HOME/.config/waybar/config.jsonc"
lnk "$REPO/waybar/.config/waybar/style.css"    "$HOME/.config/waybar/style.css"
lnk "$REPO/waybar/.config/waybar/colors.css"   "$HOME/.config/waybar/colors.css"
lnk "$REPO/waybar/.config/waybar/themes"       "$HOME/.config/waybar/themes"
# theme.css = estado de ejecución (lo cambia wallscreen-theme); por defecto Azul Noche.
[ -e "$HOME/.config/waybar/theme.css" ] || ln -s themes/azul_noche.css "$HOME/.config/waybar/theme.css"
for f in "$REPO"/waybar/.config/waybar/scripts/*; do
    [ -f "$f" ] || continue
    chmod +x "$f"
    lnk "$f" "$HOME/.config/waybar/scripts/$(basename "$f")"
done

# ── Wallust ───────────────────────────────────────────────────────────────────
step "Wallust"
mkdir -p "$HOME/.config/wallust/templates"
lnk "$REPO/wallust/wallust.toml" "$HOME/.config/wallust/wallust.toml"
for f in "$REPO"/wallust/.config/wallust/templates/*; do
    lnk "$f" "$HOME/.config/wallust/templates/$(basename "$f")"
done
# Temas del escritorio (wallscreen-theme): paletas por tema e instantánea Legacy.
lnk "$REPO/wallust/.config/wallust/colorschemes" "$HOME/.config/wallust/colorschemes"
lnk "$REPO/wallust/.config/wallust/legacy"       "$HOME/.config/wallust/legacy"
mkdir -p "$HOME/.omp/agent/themes"

# ── Foot ──────────────────────────────────────────────────────────────────────
step "Foot (terminal)"
mkdir -p "$HOME/.config/foot"
lnk "$REPO/foot/foot.ini"        "$HOME/.config/foot/foot.ini"
lnk "$REPO/foot/foot-colors.ini" "$HOME/.config/foot/foot-colors.ini"

# ── Fish ──────────────────────────────────────────────────────────────────────
step "Fish"
mkdir -p "$HOME/.config/fish"
# Eliminar líneas específicas de Nix/Homebrew al instalar
grep -v 'nix-profile\|nix/var/nix\|linuxbrew' "$REPO/fish/config.fish" \
    | sed "s|/home/sebasp/|$HOME/|g" \
    > "$HOME/.config/fish/config.fish"
info "  $HOME/.config/fish/config.fish (rutas Nix eliminadas)"
lnk "$REPO/fish/keybind.fish" "$HOME/.config/fish/keybind.fish"

# ── Starship ──────────────────────────────────────────────────────────────────
step "Starship"
lnk "$REPO/starship/starship.toml" "$HOME/.config/starship.toml"

# ── Fuzzel ────────────────────────────────────────────────────────────────────
step "Fuzzel"
mkdir -p "$HOME/.config/fuzzel"
lnk "$REPO/fuzzel/fuzzel.ini" "$HOME/.config/fuzzel/fuzzel.ini"
lnk "$REPO/fuzzel/colors.ini" "$HOME/.config/fuzzel/colors.ini"

# ── Dunst ─────────────────────────────────────────────────────────────────────
step "Dunst"
mkdir -p "$HOME/.config/dunst"
lnk "$REPO/dunst/dunstrc" "$HOME/.config/dunst/dunstrc"

# ── Zathura ───────────────────────────────────────────────────────────────────
step "Zathura"
mkdir -p "$HOME/.config/zathura"
lnk "$REPO/zathura/zathurarc" "$HOME/.config/zathura/zathurarc"

# ── lf ────────────────────────────────────────────────────────────────────────
step "lf"
mkdir -p "$HOME/.config/lf"
lnk "$REPO/lf/lfrc" "$HOME/.config/lf/lfrc"
lnk "$REPO/lf/preview.sh" "$HOME/.config/lf/preview.sh"
chmod +x "$REPO/lf/preview.sh"

# ── Ranger ────────────────────────────────────────────────────────────────────
step "Ranger"
mkdir -p "$HOME/.config/ranger"
lnk "$REPO/ranger/.config/ranger/rc.conf"  "$HOME/.config/ranger/rc.conf"
lnk "$REPO/ranger/.config/ranger/scope.sh" "$HOME/.config/ranger/scope.sh"
chmod +x "$REPO/ranger/.config/ranger/scope.sh"

# ── Btop ──────────────────────────────────────────────────────────────────────
step "Btop"
mkdir -p "$HOME/.config/btop"
lnk "$REPO/btop/btop.conf" "$HOME/.config/btop/btop.conf"

# ── Alacritty ─────────────────────────────────────────────────────────────────
step "Alacritty"
mkdir -p "$HOME/.config/alacritty"
lnk "$REPO/alacritty/alacritty.toml" "$HOME/.config/alacritty/alacritty.toml"
lnk "$REPO/alacritty/colors.toml"    "$HOME/.config/alacritty/colors.toml"

# ── Vim ───────────────────────────────────────────────────────────────────────
step "Vim"
mkdir -p "$HOME/.vim/colors" "$HOME/.vim/autoload"
# En el .vimrc del repo las líneas de vim-plug están comentadas (Nix las gestiona).
# Para instalación sin Nix, las descomentamos.
sed 's/^"\(call plug#\)/\1/; s/^"\(Plug \)/\1/' \
    "$REPO/vim/.vimrc" > "$HOME/.vimrc"
info "  $HOME/.vimrc (vim-plug descomentado)"
lnk "$REPO/vim/mycolors.vim"      "$HOME/.vim/colors/mycolors.vim"
lnk "$REPO/vim/coc-settings.json" "$HOME/.vim/coc-settings.json"

if [ ! -f "$HOME/.vim/autoload/plug.vim" ]; then
    info "  Instalando vim-plug..."
    curl -fsSLo "$HOME/.vim/autoload/plug.vim" \
        https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
fi

# ── Scripts ───────────────────────────────────────────────────────────────────
step "Scripts → ~/.config/scripts"
mkdir -p "$HOME/.config/scripts"
for f in "$REPO"/scripts/*.bash "$REPO"/scripts/*.sh; do
    [ -f "$f" ] || continue
    chmod +x "$f"
    name="$(basename "$f")"
    lnk "$f" "$HOME/.config/scripts/$name"
    case "$name" in
        *.bash|*.sh) lnk "$f" "$HOME/.config/scripts/${name%.*}" ;;
    esac
done
for name in kbd-light osd hypr-healthcheck clipboard-menu desktop-profile wallscreen-theme asus-profile; do
    chmod +x "$REPO/scripts/$name"
    lnk "$REPO/scripts/$name" "$HOME/.config/scripts/$name"
done
# Comando `wallscreen` (abre la TUI del fondo) en el PATH.
mkdir -p "$HOME/.local/bin"
chmod +x "$REPO/scripts/wallscreen"
lnk "$REPO/scripts/wallscreen" "$HOME/.local/bin/wallscreen"

# ── Servicios systemd de usuario ──────────────────────────────────────────────
step "Servicios systemd de usuario"
mkdir -p "$HOME/.config/systemd/user"
for f in "$REPO"/hyprland/.config/systemd/user/*.service; do
    lnk "$f" "$HOME/.config/systemd/user/$(basename "$f")"
done
systemctl --user daemon-reload
systemctl --user enable waybar.service hypridle.service wallscreen.service \
    osd.service cliphist-text.service cliphist-image.service hypr-healthcheck.service \
    organize-downloads.service

# ── Wallpapers ────────────────────────────────────────────────────────────────
step "Wallpapers"
mkdir -p "$HOME/Imagenes/Wallpapers"
for f in "$REPO"/wallpapers/*; do
    [ -f "$f" ] || continue
    dst="$HOME/Imagenes/Wallpapers/$(basename "$f")"
    if [ ! -f "$dst" ]; then
        cp "$f" "$dst"
        info "  $(basename "$f")"
    fi
done
# Symlink "current" que usa wallust al arrancar Hyprland
INITIAL_WP="$HOME/Imagenes/Wallpapers/wallpaper2.png"
if [ ! -e "$HOME/.config/wallust/current" ]; then
    ln -sf "$INITIAL_WP" "$HOME/.config/wallust/current"
    info "  wallust/current → $INITIAL_WP"
fi

# ── Fuentes ───────────────────────────────────────────────────────────────────
step "Fuentes"
if ! fc-list | grep -qi "JetBrainsMono Nerd Font"; then
    warn "JetBrainsMono Nerd Font no encontrada."
    warn "Instala con: sudo pacman -S ttf-jetbrains-mono-nerd"
else
    info "  JetBrainsMono Nerd Font: OK"
fi

# ── Plugins de fish ───────────────────────────────────────────────────────────
step "Fish plugins"
if command -v fish &>/dev/null; then
    if ! fish -c "type fisher" &>/dev/null 2>&1; then
        info "  Instalando fisher..."
        fish -c "curl -sL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish \
            | source && fisher install jorgebucaran/fisher" || \
            warn "Fisher no se pudo instalar automáticamente. Ver INSTALLATION.md"
    fi
    fish -c "fisher install franciscolourenco/done PatrickF1/fzf.fish \
        jorgebucaran/autopair.fish meaningful-ooo/sponge" 2>/dev/null || \
        warn "Plugins de fish no instalados. Ejecuta manualmente (ver INSTALLATION.md)"
else
    warn "fish no encontrado — instálalo y vuelve a ejecutar este script"
fi

# ── Wallust: generar colores iniciales ────────────────────────────────────────
step "Wallust: generando colores iniciales"
if command -v wallust &>/dev/null; then
    wallust run "$HOME/Imagenes/Wallpapers/wallpaper2.png"
    info "  Colores generados desde wallpaper2.png"
else
    warn "wallust no instalado. Instala wallust-git (AUR) y ejecuta:"
    warn "  wallust run ~/Imagenes/Wallpapers/wallpaper2.png"
fi

# ── Resumen ───────────────────────────────────────────────────────────────────
printf "\n${GREEN}══ Instalación completa ══${NC}\n\n"
warn "Pasos manuales pendientes:"
echo "  1. Instalar plugins de vim:    vim +PlugInstall +qall"
echo "  2. Cambiar shell a fish:       chsh -s \$(which fish)"
echo "  3. Revisar monitores en:       ~/.config/hypr/hyprland.conf"
echo "  4. Revisar monitores en:       ~/.config/hypr/hyprpaper.conf"
echo "  5. Reiniciar sesión y lanzar Hyprland."
