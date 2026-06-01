# Repository Guidelines

## Project Overview
This repo is a collection of Bash utilities for a Linux desktop environment. Most scripts are interactive terminal frontends over existing system tools (`fzf`, `nmcli`, `bluetoothctl`, `spotify_player`, `protonvpn`) plus a few one-shot automation helpers for wallpapers, screenshots, downloads, and package installation.

User-facing text is Spanish. Keep new prompts, help text, and errors consistent.

## Architecture & Data Flow
- There is no `src/` tree or shared library layer; each top-level `*.bash` file is its own entrypoint.
- The larger scripts follow the same shape:
  1. shebang + strict mode (`#!/bin/bash`, usually `set -euo pipefail`)
  2. env-overridable binary/path config (`FOO_BIN="${FOO_BIN:-foo}"`)
  3. dependency guards (`require_cmd`)
  4. helper functions for trimming, sanitizing, caching, and command wrappers
  5. menu/data producers that emit tab-separated rows
  6. an `fzf` UI that returns a key
  7. a dispatcher that executes the selected action
- Data flow is usually: external CLI/API -> normalize into TSV rows -> `fzf` selection -> action runner -> optional cache/state refresh -> terminal output.
- `spotify-fzf.bash` layers Spotify Web API calls on top of `spotify_player`, with short-lived playback cache and longer-lived library caches under `~/.cache`.
- `protonvpn-fzf.bash` caches countries, cities, and status separately; its menu header and menu feed are exposed as separate CLI modes (`--main-menu-header`, `--main-menu-feed`).
- `wifi-config-terminal.bash` and `bluetooth-config-terminal.bash` include built-in self-test entrypoints (`--self-test`) and test-mode input injection via env vars.

## Key Directories
- `./` — all runnable scripts live at repo root.
- `tests/` — standalone shell test scripts for selected tools:
  - `tests/spotify-fzf.test.sh`
  - `tests/protonvpn-fzf.test.sh`
  - `tests/organize-downloads-types.test.sh`
- `.omc/`, `.omx/` — harness/state artifacts, not product code.

## Development Commands
Run scripts directly with Bash:

```bash
bash spotify-fzf.bash --help
bash protonvpn-fzf.bash --help
bash wifi-config-terminal.bash --inline
bash wifi-config-terminal.bash --self-test
bash bluetooth-config-terminal.bash --inline
bash bluetooth-config-terminal.bash --self-test
bash pacman-fzf.bash --help
```

Run the explicit test files individually:

```bash
bash tests/spotify-fzf.test.sh
bash tests/protonvpn-fzf.test.sh
bash tests/organize-downloads-types.test.sh
```

Useful non-interactive entrypoints when debugging:

```bash
bash wifi-config-terminal.bash --dump-adapters
bash wifi-config-terminal.bash --dump-visible wlan0
bash bluetooth-config-terminal.bash --dump-controllers
bash bluetooth-config-terminal.bash --dump-devices <controller>
bash protonvpn-fzf.bash --main-menu-header
bash protonvpn-fzf.bash --main-menu-feed
```

## Code Conventions & Common Patterns
- Shell: Bash only; do not introduce Node, Python, or build tooling.
- Naming:
  - functions: `snake_case`
  - env/config variables: `UPPERCASE_WITH_UNDERSCORES`
  - helper names are verb-first (`require_cmd`, `run_nmcli`, `refresh_status_snapshot`)
- Dependency injection pattern: binaries and paths are overridden through env vars, e.g. `SPOTIFY_PLAYER_BIN`, `PROTONVPN_BIN`, `NMCLI_BIN`, `BTCTL_BIN`.
- Error handling:
  - fail fast on missing dependencies
  - print user-facing errors to stderr
  - prefer wrappers that capture CLI stderr and re-raise a clean message
- Cache/state patterns:
  - XDG-aware cache roots (`${XDG_CACHE_HOME:-$HOME/.cache}`)
  - TTL checks via file mtime
  - atomic rewrites via temp file + `mv`
- UI patterns:
  - `fzf` rows are usually `key<TAB>display`
  - previews and reload bindings are embedded in the script itself instead of external helpers
- Safe filesystem handling:
  - quote expansions
  - prefer `find ... -print0` + `read -r -d ''` for file iteration
  - avoid overwrites; `organize-downloads-types.bash` uses numbered suffixes for collisions
- Tests often source a copy of the script or prepend fake binaries to `PATH`; preserve env-driven seams instead of hardcoding tool paths.

## Important Files
- `spotify-fzf.bash` — Spotify browser/player controller; most API-heavy script.
- `protonvpn-fzf.bash` — ProtonVPN selector with cache management and status refresh.
- `wifi-config-terminal.bash` — NetworkManager Wi-Fi TUI with built-in self-tests.
- `bluetooth-config-terminal.bash` — Bluetooth TUI with built-in self-tests.
- `organize-downloads-types.bash` — extension-based download organizer.
- `pacman-fzf.bash` — Arch package chooser/installer.
- `change_wallpaper.bash`, `start-wallpapers.sh` — Hyprland/Wayland wallpaper automation.
- `change_white_theme.sh` — `wallust` + `swww` theme/wallpaper switch.
- `grabacion_de_pantalla_parcial.bash`, `captura_de_pantalla_parcial.bash` — Wayland recording/screenshot helpers.
- `realtek-b832-bind.service`, `realtek-b832-bind.sh` — systemd + sysfs integration for a Realtek USB Wi-Fi adapter.

## Runtime/Tooling Preferences
- Runtime: Linux + Bash.
- Platform assumptions are strong: Arch-style tooling, `systemd`, `pacman`, Wayland/Hyprland utilities, desktop notifications, and hardware-specific helpers.
- Common external dependencies across the repo include:
  - `fzf`, `jq`, `curl`
  - `spotify_player`
  - `protonvpn` or `protonvpn-cli`
  - `nmcli`, `bluetoothctl`, `rfkill`
  - `hyprctl`, `swww`, `mpvpaper`, `wallust`, `grim`, `swappy`, `wf-recorder`, `slurp`, `dunstify`, `chafa`
- There is no package manager lockfile, build system, or formatter config in the repo. Treat this as a script collection, not an application workspace.

## Testing & QA
- Tests are plain shell scripts with custom assertions; there is no test runner.
- Preferred test style is behavior-first:
  - create isolated temp dirs with `mktemp -d`
  - stub external binaries by writing small scripts into a temp `bin/`
  - prepend that `bin/` to `PATH`
  - assert on output, cache files, and command logs
- Existing coverage is strongest for Spotify, ProtonVPN, and download organization. Wi-Fi and Bluetooth rely on built-in self-test modes inside the scripts themselves.
- When changing exported CLI behavior, update the corresponding test or self-test path instead of adding ad hoc manual steps.
- Keep tests deterministic; avoid live network, real device state, or user-specific directories unless the script explicitly targets them.