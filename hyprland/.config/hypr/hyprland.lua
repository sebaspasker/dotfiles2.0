require("colors")

local terminal = "foot"
local fileManager = "dolphin"
local menu = "fuzzel"
local browser = "zen"
local mainMod = "ALT"
local scripts = os.getenv("HOME") .. "/.config/scripts"
local hyprConfig = os.getenv("HOME") .. "/.config/hypr"

-- Monitors follow the active desktop profile (monitors.lua), so reloads don't undo Portátil/Juego.
local monitors = require("monitors")
monitors.apply(monitors.active())

hl.on("hyprland.start", function()
    hl.exec_cmd("hyprsunset")
    hl.exec_cmd("dunst")
    hl.exec_cmd("blueman-applet")
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    hl.exec_cmd("wallust run ~/.config/wallust/current")
    -- Teclado encendido con el color del tema guardado de wallscreen.
    hl.exec_cmd(scripts .. "/wallscreen-theme keyboard")
    hl.exec_cmd("hyprpm reload && hyprctl reload")
end)

hl.env("XCURSOR_THEME", "breeze_cursors")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

hl.config({
    general = {
        gaps_in = 3,
        gaps_out = 4,
        border_size = 1,
        resize_on_border = false,
        allow_tearing = true,
        layout = "master",
    },
    decoration = {
        rounding = 10,
        rounding_power = 2,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = {
            enabled = true,
            range = 4,
            render_power = 3,
            color = "rgba(1a1a1aee)",
        },
        blur = {
            enabled = true,
            size = 8,
            passes = 2,
        },
    },
    animations = {
        enabled = true,
    },
    dwindle = {
        preserve_split = true,
    },
    master = {
        new_status = "master",
    },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        -- Si hyprlock muere con la sesión bloqueada, permite relanzarlo
        -- (loginctl lock-session) en vez de quedarse en la pantalla roja.
        allow_session_lock_restore = true,
    },
    cursor = {
        no_hardware_cursors = true,
    },
    input = {
        kb_layout = "es",
        kb_variant = "",
        kb_model = "",
        kb_options = "",
        kb_rules = "",
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = {
            natural_scroll = false,
        },
    },
    xwayland = {
        force_zero_scaling = true,
    },
})
if hl.plugin.hyprexpo ~= nil then
    hl.config({
        plugin = {
            hyprexpo = {
                columns = 5,
                rows = 2,
                gaps_in = 8,
                gaps_out = 12,
                bg_col = "rgba(05070ff2)",
                workspace_method = "center current",
                gesture_fingers = 4,
                gesture_direction = "up",
                show_cursor = 1,
                keynav_enable = 1,
                label_enable = 1,
                label_position = "top-right",
                tile_rounding = 6,
                border_width = 2,
                border_color_current = "rgb(0af2ff)",
                border_color_focus = "rgb(ff2bd6)",
                border_color_hover = "rgb(b4ff3b)",
            },
        },
    })
end


hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })

hl.animation({ leaf = "global", enabled = true, speed = 5, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 0.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 0.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 0.5, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 0.49, bezier = "linear", style = "popin 87%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 0.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 0.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade", enabled = true, speed = 0.03, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = true, speed = 0.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 0.5, bezier = "linear", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 0.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 0.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 0.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesIn", enabled = true, speed = 0.21, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 0.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "zoomFactor", enabled = true, speed = 7, bezier = "quick" })

hl.layer_rule({
    name = "osd-blur",
    match = { namespace = "^(osd)$" },
    blur = true,
    ignore_alpha = 0.2,
    animation = "fade",
})

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.device({ name = "epic-mouse-v1", sensitivity = -0.5 })

local function command(key, value, options)
    hl.bind(key, hl.dsp.exec_cmd(value), options)
end

command(mainMod .. " + SHIFT + Return", terminal .. " -e herdr")
command(mainMod .. " + SHIFT + CTRL + Return", terminal)
-- Windows + < : plain terminal; Windows + Shift + < : terminal with herdr. "<" is the physical LSGT key
-- (code 94); bound by keycode because with Shift its keysym becomes ">".
command("SUPER + code:94", terminal)
command("SUPER + SHIFT + code:94", terminal .. " -e herdr")
hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.window.close())
command(mainMod .. " + SHIFT + E", "command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'")
command(mainMod .. " + SHIFT + B", browser)
command(mainMod .. " + SHIFT + X", scripts .. "/captura_de_pantalla_parcial.bash")
command(mainMod .. " + SHIFT + C", scripts .. "/grabacion_de_pantalla_parcial.bash")
command(mainMod .. " + SHIFT + V", scripts .. "/clipboard-menu")
hl.bind(mainMod .. " + Tab", function()
    if hl.plugin.hyprexpo ~= nil then
        hl.plugin.hyprexpo.expo("toggle")
    else
        hl.exec_cmd("notify-send -a Hyprexpo 'Reinicia la sesión para cargar Hyprexpo'")
    end
end)
command(mainMod .. " + CTRL + 1", scripts .. "/desktop-profile portable")
command(mainMod .. " + CTRL + 2", scripts .. "/desktop-profile desktop")
command(mainMod .. " + CTRL + 3", scripts .. "/desktop-profile gaming")
command(mainMod .. " + SHIFT + M", hyprConfig .. "/layout-cycle.sh next")
command(mainMod .. " + SHIFT + N", hyprConfig .. "/layout-cycle.sh prev")
command(mainMod .. " + M", hyprConfig .. "/layout-cycle.sh set master")
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ action = "toggle", mode = "maximized" }))
hl.bind(mainMod .. " + SHIFT + F", hl.dsp.window.fullscreen({ action = "toggle", mode = "fullscreen" }))
command(mainMod .. " + G", hyprConfig .. "/float-center.sh")
command(mainMod .. " + E", fileManager)
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
command(mainMod .. " + SHIFT + D", menu)
command(mainMod .. " + D", menu .. " --list-executables-in-path")
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo({ action = "toggle" }))
command(mainMod .. " + SHIFT + T", "blueman-manager")
command(mainMod .. " + SHIFT + R", "pavucontrol")
command(mainMod .. " + SHIFT + Y", "protonvpn-app")
command(mainMod .. " + SHIFT + Z", "hyprlock")
command(mainMod .. " + SHIFT + F12", hyprConfig .. "/fix-amd-outputs.sh --force")

-- Cycles the desktop sea theme (wallpaper, Waybar, keyboard, apps) via wallscreen-theme; two shortcuts.
command(mainMod .. " + SHIFT + minus", scripts .. "/wallscreen-theme next")
command("SUPER + space", scripts .. "/wallscreen-theme next")
-- Cycles the asusctl profile (Quiet/Balanced/Performance) and notifies old → new. º is physical code 49
-- (bound by keycode: with Shift its keysym becomes ª).
command(mainMod .. " + SHIFT + code:49", scripts .. "/asus-profile")
command("SUPER + SHIFT + space", scripts .. "/asus-profile")
-- Specific asusctl profile; 1/2/3 by keycode because with Shift (Spanish layout) they become ! " ·.
command("SUPER + SHIFT + code:10", scripts .. "/asus-profile quiet")
command("SUPER + SHIFT + code:11", scripts .. "/asus-profile balanced")
command("SUPER + SHIFT + code:12", scripts .. "/asus-profile performance")
-- Cycles the screen layout profile: Portátil → Escritorio → Juego.
command("SUPER + SHIFT + CTRL + space", scripts .. "/desktop-profile next")
command(mainMod .. " + SHIFT + plus", scripts .. "/kbd-light bright +10", { locked = true, repeating = true })
command(mainMod .. " + equal", scripts .. "/kbd-light bright +10", { locked = true, repeating = true })
command(mainMod .. " + minus", scripts .. "/kbd-light bright -10", { locked = true, repeating = true })

hl.bind(mainMod .. " + h", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + l", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + k", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + j", hl.dsp.focus({ direction = "down" }))
hl.bind(mainMod .. " + Return", hl.dsp.layout("swapwithmaster"))
hl.bind(mainMod .. " + SHIFT + h", hl.dsp.layout("mfact -0.025"))
hl.bind(mainMod .. " + SHIFT + l", hl.dsp.layout("mfact +0.02"))
hl.bind(mainMod .. " + CTRL + SHIFT + plus", hl.dsp.layout("addmaster"))
hl.bind(mainMod .. " + CTRL + SHIFT + minus", hl.dsp.layout("removemaster"))

hl.bind(mainMod .. " + period", hl.dsp.focus({ monitor = "+1" }))
hl.bind(mainMod .. " + comma", hl.dsp.focus({ monitor = "-1" }))
hl.bind(mainMod .. " + SHIFT + period", hl.dsp.window.move({ monitor = "-1" }))
hl.bind(mainMod .. " + SHIFT + comma", hl.dsp.window.move({ monitor = "+1" }))

for i = 1, 10 do
    local key = i % 10
    command(mainMod .. " + " .. key, hyprConfig .. "/ws-local.sh goto " .. i)
    command(mainMod .. " + SHIFT + " .. key, hyprConfig .. "/ws-local.sh move " .. i)
end

for i = 1, 10 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "eDP-2", persistent = false, default = i == 1 })
    hl.workspace_rule({ workspace = tostring(i + 10), monitor = "HDMI-A-1", persistent = false, default = i == 1 })
    hl.workspace_rule({
        workspace = tostring(i + 20),
        monitor = "desc:BNQ BenQ GL2580 73K03865SL0",
        persistent = false,
        default = i == 1,
    })
end

hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

command("XF86AudioRaiseVolume", "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+ && " .. scripts .. "/osd volume", { locked = true, repeating = true })
command("XF86AudioLowerVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- && " .. scripts .. "/osd volume", { locked = true, repeating = true })
command("XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && " .. scripts .. "/osd volume", { locked = true, repeating = true })
command("XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", { locked = true, repeating = true })
command("XF86MonBrightnessUp", "brightnessctl -n2 set 6%+ && " .. scripts .. "/osd brightness", { locked = true, repeating = true })
command("XF86MonBrightnessDown", "brightnessctl -n2 set 6%- && " .. scripts .. "/osd brightness", { locked = true, repeating = true })
command("XF86AudioNext", "playerctl next", { locked = true })
command("XF86AudioPause", "playerctl play-pause", { locked = true })
command("XF86AudioPlay", "playerctl play-pause", { locked = true })
command("XF86AudioPrev", "playerctl previous", { locked = true })

hl.window_rule({
    name = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name = "fix-xwayland-drags",
    match = {
        class = "^$",
        title = "^$",
        xwayland = true,
        float = true,
        fullscreen = false,
        pin = false,
    },
    no_focus = true,
})

hl.window_rule({
    name = "move-hyprland-run",
    match = { class = "hyprland-run" },
    move = "20 monitor_h-120",
    float = true,
})
