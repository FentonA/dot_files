-- Contexts: config/sway/profiles/fonn.config for Hyprland. Loaded by
-- hyprland.lua. Three separate sets of workspaces, driven by scripts/hypr-ctx:
--
--   alf         11-19   Mod+F1   layouts/alf.layout   (where login lands)
--   clickk      21-29   Mod+F2   layouts/clickk.layout
--   careerplug  31-39   Mod+F3   layouts/careerplug.layout
--
-- The layout files are shared with Sway: change one and both follow.

local ctx = os.getenv("HOME") .. "/.local/bin/hypr-ctx "

hl.bind("SUPER + F1", hl.dsp.exec_cmd(ctx .. "use alf"))
hl.bind("SUPER + F2", hl.dsp.exec_cmd(ctx .. "use clickk"))
hl.bind("SUPER + F3", hl.dsp.exec_cmd(ctx .. "use careerplug"))

-- Mail: aerc in its own ghostty (sway uses Thunderbird). The class is what rules
-- match on, and it has to be a dotted GTK id or ghostty will not start. Accounts
-- are in ~/.config/aerc/accounts.conf, which never goes in the repo.
-- aerc keeps running when its window closes, and the next one then stays blank,
-- so setpriv ends it together with the shell around it.
local mailClass = "com.mitchellh.ghostty.aerc"
local mail = "command -v aerc >/dev/null && exec ghostty --config-file=" .. os.getenv("HOME")
    .. "/.config/ghostty/hyprland --class=" .. mailClass .. " --title=aerc"
    .. " -e sh -c 'setpriv --pdeathsig TERM aerc; :'"

-- It owns no screen: Mod+minus shows the scratchpad it lives in.
hl.window_rule({
    name      = "aerc-scratchpad",
    match     = { class = "com\\.mitchellh\\.ghostty\\.aerc" },
    workspace = "special:scratchpad silent",
})

-- Mod+m does the same, and starts aerc again if you quit it.
hl.bind("SUPER + M", function()
    local open = false
    for _, w in ipairs(hl.get_windows()) do
        if w.class == mailClass then open = true end
    end
    if not open then
        hl.exec_cmd(mail)
        if hl.get_active_special_workspace() then return end -- already showing
    end
    hl.dispatch(hl.dsp.workspace.toggle_special("scratchpad"))
end)

-- TickTick lives on alf's screen 3, also when reopened from the tray or rofi.
hl.window_rule({
    name      = "ticktick-alf",
    match     = { class = "[Tt]ick[Tt]ick" },
    workspace = "13 silent",
})

-- Login only, not on reload. Whatever is not installed is skipped. For a faster
-- login that opens only alf, use `use alf` instead of `startup`.
hl.on("hyprland.start", function()
    hl.exec_cmd(mail)
    hl.exec_cmd(ctx .. "startup")
    hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/vpn-connect United_States Seattle")
end)

-- hyprland.lua binds Mod+1..5, Mod+Shift+1..5 and the Ctrl+S mode's 1..5 to
-- these. They mean "screen n of the current context", not workspace n. (Binding
-- a key twice runs both in Hyprland, so they cannot be overridden from here.)
return {
    go   = function(n) return hl.dsp.exec_cmd(ctx .. "go " .. n) end,
    move = function(n) return hl.dsp.exec_cmd(ctx .. "move " .. n) end,
}
