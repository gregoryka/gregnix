-- Home Manager prepends `local nix = { ... }` (see default.nix): env,
-- monitors, keyboard, terminal and screenshot command.
---@diagnostic disable: undefined-global

for name, value in pairs(nix.env) do
  hl.env(name, value)
end

for _, monitor in ipairs(nix.monitors) do
  hl.monitor(monitor)
end

hl.config({
  general = {
    gaps_in = 4,
    gaps_out = 8,
    border_size = 2,
  },
  input = {
    kb_layout = nix.kb_layout,
    kb_options = nix.kb_options,
    follow_mouse = 1,
  },
})

local mod = "SUPER"

hl.bind(mod .. " + Return", hl.dsp.exec_cmd(nix.terminal))
hl.bind(mod .. " + Q", hl.dsp.window.close())
hl.bind(mod .. " + SHIFT + E", hl.dsp.exit())
hl.bind(mod .. " + F", hl.dsp.window.fullscreen())
hl.bind(mod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + L", hl.dsp.exec_cmd("loginctl lock-session"))
hl.bind("Print", hl.dsp.exec_cmd(nix.screenshot))

for _, dir in ipairs({ "left", "right", "up", "down" }) do
  hl.bind(mod .. " + " .. dir, hl.dsp.focus({ direction = dir }))
  hl.bind(mod .. " + SHIFT + " .. dir, hl.dsp.window.move({ direction = dir }))
end

-- Moving a window to a workspace follows it there.
for ws = 1, 9 do
  hl.bind(mod .. " + " .. ws, hl.dsp.focus({ workspace = ws }))
  hl.bind(mod .. " + SHIFT + " .. ws, hl.dsp.window.move({ workspace = ws }))
end

hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.bind(
  "XF86AudioRaiseVolume",
  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
  { locked = true, repeating = true }
)
hl.bind(
  "XF86AudioLowerVolume",
  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
  { locked = true, repeating = true }
)
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
