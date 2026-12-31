-- Hyprland: the keys and behavior of config/sway/common, with the look of
-- Hypr-dune (https://github.com/jemhv/hypr-dune, commit 55b626d).
--
-- Lua config, checked against Hyprland 0.57 (https://wiki.hypr.land/configuring/).
-- When you change a binding in config/sway/common, change it here too.
-- Validate an edit with:  Hyprland --verify-config -c config/hypr/hyprland.lua
--
-- Contexts (Mod+F1/F2/F3) and the apps opened at login are in profiles/fonn.lua.

---- Variables ----

local mod        = "SUPER"
-- The extra file holds the dune theme, font and padding; the main ghostty config
-- that sway uses stays as it is.
local term       = "ghostty --config-file=" .. os.getenv("HOME") .. "/.config/ghostty/hyprland"
local termBackup = "kitty"
local rofi       = "rofi -config ~/.config/rofi/dune.rasi"
local menu       = rofi .. " -show drun"
local bin        = os.getenv("HOME") .. "/.local/bin/"

local dsp = hl.dsp

---- Environment ----

-- Seen only by programs started from Hyprland, so sway keeps its own look.
local config = os.getenv("HOME") .. "/.config/"
hl.env("XCURSOR_SIZE", "23")
hl.env("KITTY_CONFIG_DIRECTORY", config .. "kitty-dune")

-- Puts our ghostty.desktop ahead of the packaged one, for rofi.
local share = config .. "hypr/share"
local dirs  = os.getenv("XDG_DATA_DIRS") or ""
if dirs == "" then dirs = "/usr/local/share:/usr/share" end
if not dirs:find(share, 1, true) then
    hl.env("XDG_DATA_DIRS", share .. ":" .. dirs)
end

---- Outputs ----

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

---- Look: Hypr-dune ----

-- Colors of the current theme. ~/.config/dune links to config/dune/blue or
-- config/dune/black; scripts/dune-theme (Mod+t) switches it.
local ok, theme = pcall(dofile, config .. "dune/hypr.lua")
if not ok then -- no theme linked yet: run scripts/symlinks.sh
    theme = {
        border_size = 2, active = "rgb(859ae5)", inactive = "rgb(595959)",
        tab_active = "rgb(859ae5)", tab_inactive = "rgb(131313)", background = "rgb(131313)",
    }
end

hl.config({
    general = {
        gaps_in     = 5,
        gaps_out    = 20,
        border_size = theme.border_size,
        layout      = "dwindle",
        col = {
            active_border   = theme.active,
            inactive_border = theme.inactive,
        },
    },

    decoration = {
        rounding           = 10,
        active_opacity     = 0.9,
        inactive_opacity   = 0.8,
        fullscreen_opacity = 1.0,

        shadow = {
            enabled      = true,
            range        = 30,
            render_power = 3,
            color        = 0x66000000,
        },

        blur = {
            enabled           = true,
            size              = 3,
            passes            = 2,
            new_optimizations = true,
            ignore_opacity    = false,
            xray              = true,
        },
    },

    animations = { enabled = true },

    -- Tabs (Mod+w / Mod+s). The rice has none, so these borrow its colors.
    group = {
        col = {
            border_active   = theme.active,
            border_inactive = theme.inactive,
        },
        groupbar = {
            col = {
                active   = theme.tab_active,
                inactive = theme.tab_inactive,
            },
            text_color = "rgb(f0fff0)",
        },
    },

    misc = {
        force_default_wallpaper = 0, -- swaybg draws the wallpaper
        disable_hyprland_logo   = true,
        background_color        = theme.background,
    },
})

hl.curve("myBezier", { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.05} } })

hl.animation({ leaf = "windows",     enabled = true, speed = 7,  bezier = "myBezier" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 7,  bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "border",      enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 8,  bezier = "default" })
hl.animation({ leaf = "fade",        enabled = true, speed = 7,  bezier = "default" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 6,  bezier = "default" })

---- Input and layout: behaves like sway ----

hl.config({
    dwindle = {
        preserve_split = true, -- needed by togglesplit (Mod+e)
        force_split    = 2,    -- new windows open right/below, like sway
    },

    binds = {
        movefocus_cycles_groupfirst = true, -- Mod+h/l walks the tabs first
    },

    input = {
        kb_layout    = "us",
        kb_options   = "ctrl:swapcaps",
        follow_mouse = 1,

        touchpad = {
            tap_to_click         = true,
            tap_and_drag         = true,
            drag_lock            = 0,    -- release the moment you lift
            clickfinger_behavior = true, -- two-finger press = right click
        },
    },
})

-- Three fingers to copy the highlighted text. sway uses a three-finger HOLD;
-- Hyprland's gestures have no hold or tap, so here it is a swipe down.
hl.gesture({
    fingers   = 3,
    direction = "down",
    action    = function() hl.exec_cmd(bin .. "sway-copy-selection") end,
})

---- Helpers ----

local function run(cmd) return dsp.exec_cmd(cmd) end

-- sway repeats a held binding by default; Hyprland has to be told.
local held = { repeating = true }

-- Mod+w / Mod+s. sway turns the whole container into tabs, while Hyprland's
-- group.toggle() only wraps the focused window, so pull in the other tiled
-- windows on the workspace as well. `stacked` is a global setting: switching
-- one group between tabs and a stack switches every group.
local function tab_workspace(stacked)
    return function()
        hl.config({ group = { groupbar = { stacked = stacked } } })
        local win = hl.get_active_window()
        if not win or win.floating or win.group then return end
        hl.dispatch(dsp.group.toggle())
        local group = win.group
        if not group then return end
        for _, other in ipairs(hl.get_workspace_windows(win.workspace)) do
            if other.address ~= win.address and not other.floating and not other.group then
                group:add(other)
            end
        end
        hl.dispatch(dsp.focus({ window = win }))
    end
end

-- Mod+e. Out of tabs if tabbed, otherwise flip the split direction.
local function toggle_split()
    local win = hl.get_active_window()
    if win and win.group then
        hl.dispatch(dsp.group.toggle())
    else
        hl.dispatch(dsp.layout("togglesplit"))
    end
end

-- Mod+space. Jump between the floating and the tiled windows.
local function focus_mode_toggle()
    local win = hl.get_active_window()
    if win and win.floating then
        hl.dispatch(dsp.window.cycle_next({ tiled = true }))
    else
        hl.dispatch(dsp.window.cycle_next({ floating = true }))
    end
end

-- Screenshots of the focused window or screen. scripts/shot asks swaymsg where
-- those are, so its `window` and `screen` modes fail here. Same result as shot:
-- clipboard plus a file in ~/Pictures/Screenshots.
local function grab(args)
    hl.exec_cmd([[d="$HOME/Pictures/Screenshots"; f="$d/$(date +%Y-%m-%d_%H-%M-%S).png"; mkdir -p "$d"; ]]
        .. "grim " .. args .. [[ "$f" && wl-copy --type image/png < "$f" && ]]
        .. [[notify-send -a shot -i camera-photo "Screenshot copied" "$(basename "$f")"]])
end

local function shot_window()
    local w = hl.get_active_window()
    if not w then return end
    grab(string.format("-g '%d,%d %dx%d'", w.at.x, w.at.y, w.size.x, w.size.y))
end

local function shot_screen()
    local m = hl.get_active_monitor()
    if m then grab("-o '" .. m.name .. "'") end
end

local directions = {
    { "H", "left" }, { "J", "down" }, { "K", "up" }, { "L", "right" },
    { "Left", "left" }, { "Down", "down" }, { "Up", "up" }, { "Right", "right" },
}

---- Workspaces ----

-- 1-5 are the screens of the current context, 6-10 are plain workspaces.
-- `follow = false` keeps you where you are, as sway does.
local contexts
local profile = io.open(config .. "hypr/profiles/fonn.lua")
if profile then -- else not linked yet: run scripts/symlinks.sh
    profile:close()
    contexts = dofile(config .. "hypr/profiles/fonn.lua")
end

local function go(i)
    if contexts and i <= 5 then return contexts.go(i) end
    return dsp.focus({ workspace = i })
end

local function move_to(i)
    if contexts and i <= 5 then return contexts.move(i) end
    return dsp.window.move({ workspace = i, follow = false })
end

---- Key bindings ----

-- Basics
hl.bind(mod .. " + Return",         run(term))
hl.bind(mod .. " + SHIFT + Return", run(termBackup))
hl.bind(mod .. " + Q",              dsp.window.close())
hl.bind(mod .. " + D",              run(menu))
hl.bind(mod .. " + SHIFT + C",      dsp.reload_config())
-- rofi asks, because hyprland-dialog cannot draw in a VM and stays invisible.
-- `test`, not `[`: Hyprland takes a leading [ as the start of window rules.
hl.bind(mod .. " + SHIFT + E", run("test \"$(printf 'Cancel\\nYes, exit' | " .. rofi
    .. " -dmenu -l 2 -p 'Exit Hyprland?')\" = 'Yes, exit' && hyprctl dispatch 'hl.dsp.exit()'"))

-- Lock screen. The rice uses Mod+L, which is focus right here.
hl.bind(mod .. " + Escape", run("pidof hyprlock || hyprlock"))

-- The rice's other keys, where yours leave them free. Its Mod+B, C, J, L, M, Q,
-- R, S and V are already taken or do what one of your keys does.
hl.bind(mod .. " + G", run(menu))
hl.bind(mod .. " + Tab", function()
    hl.dispatch(dsp.window.cycle_next())
    hl.dispatch(dsp.window.bring_to_top())
end, held)
hl.bind(mod .. " + mouse_down", dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up",   dsp.focus({ workspace = "e-1" }))

-- Blue or black theme
hl.bind(mod .. " + T", run(bin .. "dune-theme toggle"))

-- Mod + left drag moves a window, Mod + right drag resizes it
hl.bind(mod .. " + mouse:272", dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", dsp.window.resize(), { mouse = true })

-- Focus and move
for _, d in ipairs(directions) do
    hl.bind(mod .. " + " .. d[1],         dsp.focus({ direction = d[2] }), held)
    hl.bind(mod .. " + SHIFT + " .. d[1], dsp.window.move({ direction = d[2] }), held)
end

-- Workspaces
for i = 1, 10 do
    local key = i % 10
    hl.bind(mod .. " + " .. key,         go(i))
    hl.bind(mod .. " + SHIFT + " .. key, move_to(i))
end

-- Layout. Preselect applies to the next window only, not permanently.
hl.bind(mod .. " + B",             dsp.layout("preselect r")) -- splith
hl.bind(mod .. " + V",             dsp.layout("preselect d")) -- splitv
hl.bind(mod .. " + S",             tab_workspace(true))       -- stacking
hl.bind(mod .. " + W",             tab_workspace(false))      -- tabbed
hl.bind(mod .. " + E",             toggle_split)
hl.bind(mod .. " + F",             dsp.window.fullscreen())
hl.bind(mod .. " + SHIFT + Space", dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + Space",         focus_mode_toggle)
-- Mod+a (focus parent) has no Hyprland equivalent: there are no containers.

-- Scratchpad: a special workspace. It shows everything in it at once, where
-- sway cycles through one window at a time.
hl.bind(mod .. " + SHIFT + minus", dsp.window.move({ workspace = "special:scratchpad", follow = false }))
hl.bind(mod .. " + minus",         dsp.workspace.toggle_special("scratchpad"))

-- Audio
hl.bind("XF86AudioRaiseVolume", run("pactl set-sink-volume @DEFAULT_SINK@ +5%"), held)
hl.bind("XF86AudioLowerVolume", run("pactl set-sink-volume @DEFAULT_SINK@ -5%"), held)
hl.bind("XF86AudioMute",        run("pactl set-sink-mute @DEFAULT_SINK@ toggle"))
hl.bind("XF86AudioMicMute",     run("pactl set-source-mute @DEFAULT_SOURCE@ toggle"))

-- Brightness. --class=backlight because the panel's device number changes
-- between boots (see config/sway/common).
hl.bind(mod .. " + F8",         run("brightnessctl --class=backlight set 10%-"), held)
hl.bind(mod .. " + F9",         run("brightnessctl --class=backlight set +10%"), held)
hl.bind(mod .. " + SHIFT + F8", run("brightnessctl --device='system76::kbd_backlight' set 25-"), held)
hl.bind(mod .. " + SHIFT + F9", run("brightnessctl --device='system76::kbd_backlight' set +25"), held)

-- Screenshots
hl.bind("Print",                   run(bin .. "shot region"))
hl.bind("SHIFT + Print",           run(bin .. "shot full"))
hl.bind(mod .. " + Print",         shot_window)
hl.bind(mod .. " + SHIFT + Print", shot_screen)
hl.bind(mod .. " + SHIFT + S",     run(bin .. "shot region"))

-- Clipboard history
hl.bind(mod .. " + SHIFT + V", run("cliphist list | " .. rofi .. " -dmenu -p Clipboard | cliphist decode | wl-copy"))

-- Monitor input switching
hl.bind("F13", run("ddcutil --bus 25 setvcp 60 0x11"))
hl.bind("F14", run("ddcutil --bus 25 setvcp 60 0x19"))

---- Ctrl+S mode (CapsLock/Ctrl + S, then single keys; s or Escape leaves) ----

hl.bind("CTRL + S", dsp.submap("sway"))
hl.define_submap("sway", function()
    for i = 1, 10 do
        local key = tostring(i % 10)
        hl.bind(key, go(i))
        if i <= 5 then
            hl.bind("SHIFT + " .. key, move_to(i))
            hl.bind("CTRL + " .. key,  go(i))
        end
    end

    -- With and without Ctrl still held
    for _, prefix in ipairs({ "", "CTRL + " }) do
        hl.bind(prefix .. "Left",  dsp.focus({ workspace = "e-1" }), held)
        hl.bind(prefix .. "Right", dsp.focus({ workspace = "e+1" }), held)
        hl.bind(prefix .. "H",     dsp.focus({ direction = "left" }), held)
        hl.bind(prefix .. "J",     dsp.focus({ direction = "down" }), held)
        hl.bind(prefix .. "K",     dsp.focus({ direction = "up" }), held)
        hl.bind(prefix .. "L",     dsp.focus({ direction = "right" }), held)
    end

    hl.bind("Return",    run(term))
    hl.bind("D",         run(menu))
    hl.bind("Q",         dsp.window.close())
    hl.bind("F",         dsp.window.fullscreen())
    hl.bind("R",         dsp.reload_config())
    hl.bind("backslash", dsp.layout("preselect r"))
    hl.bind("minus",     dsp.layout("preselect d"))
    -- Leave the mode first, so slurp gets Escape.
    hl.bind("P", function()
        hl.dispatch(dsp.submap("reset"))
        hl.exec_cmd(bin .. "shot region")
    end)

    hl.bind("S",      dsp.submap("reset"))
    hl.bind("Escape", dsp.submap("reset"))
end)

---- Resize mode ----

hl.bind(mod .. " + R", dsp.submap("resize"))
hl.define_submap("resize", function()
    local step = {
        left = { x = -10, y = 0 }, right = { x = 10, y = 0 },
        up   = { x = 0, y = -10 }, down  = { x = 0, y = 10 },
    }
    for _, d in ipairs(directions) do
        local s = step[d[2]]
        hl.bind(d[1], dsp.window.resize({ x = s.x, y = s.y, relative = true }), held)
    end
    hl.bind("Return", dsp.submap("reset"))
    hl.bind("Escape", dsp.submap("reset"))
end)

---- Window rules ----

-- Picture-in-Picture: float, on every workspace, no border (as in sway).
-- Hyprland matches the whole string, hence the .* where sway needs none.
hl.window_rule({
    name        = "pip",
    match       = { title = ".*(Picture-in-Picture|Picture in picture).*" },
    float       = true,
    pin         = true,
    border_size = 0,
})
hl.window_rule({
    name  = "pip-zen",
    match = { class = ".*zen.*", title = ".*Picture-in-Picture.*" },
    size  = { 400, 225 },
    move  = { 1500, 800 },
})

-- Apps cannot maximize themselves out of the layout
hl.window_rule({
    name           = "suppress-maximize",
    match          = { class = ".*" },
    suppress_event = "maximize",
})

-- Small utilities opened from the bar
hl.window_rule({
    name  = "float-utilities",
    match = { class = "(nm-connection-editor|blueman-manager|.*pavucontrol)" },
    float = true,
})

-- rofi is a layer, not a window, so window blur does not reach it.
-- ignore_alpha keeps the blur out of its transparent rounded corners.
hl.layer_rule({
    name         = "rofi-blur",
    match        = { namespace = "rofi" },
    blur         = true,
    ignore_alpha = 0.5,
})

---- Startup: daemons (the apps are in profiles/fonn.lua) ----

-- Runs once per session, not on reload.
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP=Hyprland HYPRLAND_INSTANCE_SIGNATURE")
    hl.exec_cmd(bin .. "dune-theme wallpaper")
    hl.exec_cmd("waybar -c ~/.config/waybar/hyprland.jsonc -s ~/.config/waybar/hyprland.css")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("/usr/lib/polkit-kde-authentication-agent-1")
    hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
    hl.exec_cmd("swaync") -- sway uses dunst; see scripts/notification-daemon
    hl.exec_cmd("bluetoothctl")
    hl.exec_cmd("wl-clip-persist --clipboard regular")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
end)
