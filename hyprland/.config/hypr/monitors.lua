-- Monitor layouts per desktop profile (single source of truth).
-- hyprland.lua applies the active profile on every load/reload, so an automatic reload (wallust
-- rewriting colors.lua, `hyprctl reload`, …) keeps the current profile instead of reverting to the
-- three-screen desktop layout. desktop-profile writes $XDG_RUNTIME_DIR/desktop-profile and then runs
-- `hyprctl eval "require('monitors').apply('<profile>')"`.
local M = {}

local benq = "desc:BNQ BenQ GL2580 73K03865SL0"

M.layouts = {
    portable = {
        { output = "eDP-2", disabled = false, mode = "preferred", position = "0x0", scale = 1.6, vrr = 0 },
        { output = "HDMI-A-1", disabled = true },
        { output = benq, disabled = true },
    },
    desktop = {
        { output = "HDMI-A-1", disabled = false, mode = "2560x1440@144", position = "0x0", scale = 1, vrr = 0 },
        { output = benq, disabled = false, mode = "preferred", position = "2560x-480", scale = 1, transform = 3, vrr = 0 },
        { output = "eDP-2", disabled = false, mode = "preferred", position = "3640x0", scale = 1.6, vrr = 0 },
    },
    gaming = {
        { output = "HDMI-A-1", disabled = false, mode = "2560x1440@144", position = "0x0", scale = 1, vrr = 3 },
        { output = benq, disabled = false, mode = "preferred", position = "2560x-480", scale = 1, transform = 3, vrr = 0 },
        { output = "eDP-2", disabled = false, mode = "preferred", position = "3640x0", scale = 1.6, vrr = 3 },
    },
}

-- Active profile from desktop-profile's state file; missing or unknown → desktop (startup layout).
function M.active()
    local file = io.open((os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/desktop-profile")
    if not file then
        return "desktop"
    end
    local profile = file:read("l")
    file:close()
    return M.layouts[profile] and profile or "desktop"
end

function M.apply(profile)
    for _, spec in ipairs(M.layouts[profile] or M.layouts.desktop) do
        hl.monitor(spec)
    end
end

return M
