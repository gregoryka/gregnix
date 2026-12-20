-- Home Manager prepends `local nix = { ... }` (see default.nix): env,
-- monitors, keyboard, terminals, launchers, screenshot and media commands.
---@diagnostic disable: undefined-global

for name, value in pairs(nix.env) do
  hl.env(name, value)
end

for _, monitor in ipairs(nix.monitors) do
  hl.monitor(monitor)
end

hl.config({
  general = {
    gaps_in = 0,
    gaps_out = 0,
    border_size = 2,
  },
  input = {
    kb_layout = nix.kb_layout,
    kb_options = nix.kb_options,
    follow_mouse = 1,
  },
  misc = {
    middle_click_paste = true,
  },
})

local mod = "SUPER"

hl.bind(mod .. " + Return", hl.dsp.exec_cmd(nix.terminal))
hl.bind(mod .. " + SHIFT + Return", hl.dsp.exec_cmd(nix.fallback_terminal))
hl.bind(mod .. " + D", hl.dsp.exec_cmd(nix.launcher))
hl.bind(mod .. " + SHIFT + D", hl.dsp.exec_cmd(nix.fallback_launcher))
if nix.file_manager then
  hl.bind(mod .. " + E", hl.dsp.exec_cmd(nix.file_manager))
end
hl.bind(mod .. " + Q", hl.dsp.window.close())
hl.bind(mod .. " + SHIFT + E", nix.with_uwsm and hl.dsp.exec_cmd("uwsm stop") or hl.dsp.exit())
hl.bind(mod .. " + F", hl.dsp.window.fullscreen())
hl.bind(mod .. " + M", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
hl.bind(mod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + C", hl.dsp.window.center())
hl.bind(mod .. " + S", hl.dsp.workspace.toggle_special("scratchpad"))
hl.bind(mod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }))
hl.bind(mod .. " + G", hl.dsp.group.toggle())
hl.bind(mod .. " + bracketleft", hl.dsp.group.prev())
hl.bind(mod .. " + bracketright", hl.dsp.group.next())
hl.bind(mod .. " + L", hl.dsp.exec_cmd("loginctl lock-session"))
hl.bind("ALT + Tab", function()
  hl.dispatch(hl.dsp.window.cycle_next())
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top" }))
end)
hl.bind("Print", hl.dsp.exec_cmd(nix.screenshot))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd(nix.screenshot_full))

for _, dir in ipairs({ "left", "right", "up", "down" }) do
  hl.bind(mod .. " + " .. dir, hl.dsp.focus({ direction = dir }))
  hl.bind(mod .. " + SHIFT + " .. dir, hl.dsp.window.move({ direction = dir }))
end

hl.bind(mod .. " + CTRL + left", hl.dsp.workspace.move({ monitor = "l" }))
hl.bind(mod .. " + CTRL + right", hl.dsp.workspace.move({ monitor = "r" }))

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
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(nix.playerctl .. " play-pause"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(nix.playerctl .. " next"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(nix.playerctl .. " previous"), { locked = true })

hl.window_rule({
  name = "float-pavucontrol-qt",
  match = { class = "^(pavucontrol-qt)$" },
  float = true,
  center = true,
})

hl.window_rule({
  name = "float-tui",
  match = { class = "^(floating-tui)$" },
  float = true,
  center = true,
  size = "900 600",
})

hl.window_rule({
  name = "float-1password",
  match = { class = "^(1Password)$" },
  float = true,
  center = true,
})

hl.window_rule({
  name = "float-hyprpolkitagent",
  match = { class = "^(hyprpolkitagent)$" },
  float = true,
  center = true,
})

hl.window_rule({
  name = "float-kde-portal",
  match = { class = "^(org\\.freedesktop\\.impl\\.portal\\.desktop\\.kde)$" },
  float = true,
  center = true,
})

hl.window_rule({
  name = "float-satty",
  match = { class = "^(com\\.gabm\\.satty)$" },
  float = true,
  center = true,
})

hl.window_rule({
  name = "float-dolphin-dialogs",
  match = {
    class = "^(org\\.kde\\.dolphin)$",
    title = "^(Copying|Moving|Deleting|Progress Dialog).*$",
  },
  float = true,
  center = true,
})

hl.window_rule({
  name = "float-steam-popups",
  match = {
    class = "^(steam)$",
    title = "^(Friends List|Steam Settings).*$",
  },
  float = true,
  center = true,
})
