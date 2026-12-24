#!/usr/bin/env bash

set -euo pipefail

hyprctl eval '
local window = hl.get_active_window()
if window == nil then
    return
end

if window.floating then
    hl.dispatch(hl.dsp.window.float({ window = window, action = "unset" }))
    return
end

local monitor = window.monitor or hl.get_active_monitor()
if monitor == nil then
    return
end

local width, height = monitor.width, monitor.height
if monitor.transform % 2 == 1 then
    width, height = height, width
end

hl.dispatch(hl.dsp.window.float({ window = window, action = "set" }))
hl.dispatch(hl.dsp.window.resize({
    window = window,
    x = math.floor(width / monitor.scale * 0.55),
    y = math.floor(height / monitor.scale * 0.55),
    relative = false,
}))
hl.dispatch(hl.dsp.window.center({ window = window }))
'
