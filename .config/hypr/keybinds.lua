---------------------
---- MY PROGRAMS ----
---------------------

-- Set programs that you use
local terminal    = "kitty"
local fileManager_tui = "kitty --class yazi -e yazi"                -- Passing --class yazi makes it so this terminal window is treated as a unique type
local fileManager_gui = "uwsm app -- thunar"
local browser = "uwsm app -- vivaldi"
local ide = "uwsm app -- code"
---------------------
---- KEYBINDINGS ----
---------------------
-- See https://wiki.hypr.land/Configuring/Basics/Binds/ for more info


-- Assigned variables --
------------------------

local mainMod = "SUPER" 	-- Sets "Windows" key as main modifier



-- Control binds --
-------------------

-- Exit hyprland to a new login
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"))

hl.bind(mainMod .. " + C", hl.dsp.window.close())				-- Close Window (keyboard)
hl.bind(mainMod .. " + mouse:274", hl.dsp.window.close())			-- Close Window (mouse)
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))		-- Toggle floating window
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())				-- Toggle Pseudo-Tiling (Tiles stretch but app UI doesn't)

-- Toggle vertical split, dwindle mode only
hl.bind(mainMod .. " + SHIFT + down", hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + SHIFT + up", hl.dsp.layout("togglesplit"))

-- Fullscreen
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ action = "toggle", mode = "fullscreen"}))

-- Move focus with mainMod + arrow keys
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })


-- Quickshell components --
---------------------------

hl.bind(mainMod .. "+ H", 	hl.dsp.exec_cmd("qs ipc call shell toggleHome"))	            -- Control center (Home)
hl.bind(mainMod .. "+ B", 	hl.dsp.exec_cmd("qs ipc call shell toggleBar"))		            -- Toggle topbar
hl.bind(mainMod .. "+ SHIFT + B",   hl.dsp.exec_cmd("qs ipc call shell toggleBarMode"))	    -- Switch topbar modes
hl.bind(mainMod .. "+ SPACE", 	    hl.dsp.exec_cmd("qs ipc call shell toggleLauncher"))	-- Toggle Launcher

-- Window switcher: hold ALT, tap TAB, release ALT to switch.
-- Quickshell reads these as Hyprland events, so no process is spawned. The release bind is
-- only enabled between ALT + Tab and the next ALT release; normal ALT use never triggers it.
local switcherRelease
switcherRelease = hl.bind("code:64", function()		-- 64 = left ALT; "Alt_L" would not fire while TAB is still held
    switcherRelease:set_enabled(false)
    hl.dispatch(hl.dsp.event("qs-switcher:release"))
end, { release = true, non_consuming = true, transparent = true, ignore_mods = true, dont_inhibit = true })
switcherRelease:set_enabled(false)

hl.bind("ALT + Tab", function()
    switcherRelease:set_enabled(true)
    hl.dispatch(hl.dsp.event("qs-switcher:next"))
end)

hl.bind(mainMod .. "+ comma",   hl.dsp.exec_cmd("qs ipc call shell togglePlayground"))          -- Open settings menu

hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("sh -c 'grim -t ppm - | satty -f -'"))   -- Screenshot || annotate
--hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("~/.config/quickshell/scripts/screenshot.sh"))   -- Screenshot || annotate

-- Noctalia components --
-------------------------

--hl.bind(mainMod .. "+ SHIFT + SPACE", hl.dsp.exec_cmd("noctalia msg panel-toggle launcher"))	    -- Launcher
--hl.bind(mainMod .. "+ SHIFT + H", hl.dsp.exec_cmd("noctalia msg panel-toggle control-center"))	-- Control center (Home)
--hl.bind(mainMod .. "+ comma", hl.dsp.exec_cmd("noctalia msg settings-toggle"))                    -- Settings
--hl.bind("ALT + SHIFT + Tab", hl.dsp.exec_cmd("noctalia msg window-switcher hold"))				-- Window switcher
--hl.bind(mainMod .. "+ SHIFT + B", hl.dsp.exec_cmd("noctalia msg bar-toggle topbar"))		        -- Toggle default bar	

--hl.bind(mainMod .. "+ SHIFT + S", hl.dsp.exec_cmd("noctalia msg screenshot-annotate"))

-- Multimedia keys for volume and LCD brightness --
---------------------------------------------------

hl.bind("XF86AudioPlay", 	hl.dsp.exec_cmd("playerctl play-pause"))		-- Play/Pause current media player via headset button
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true, repeating = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, repeating = true })

hl.bind("XF86MonBrightnessUp",  hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"),                  { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown",hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"),                  { locked = true, repeating = true })



-- App binds --
---------------

hl.bind(mainMod .. " + Q", 		hl.dsp.exec_cmd(terminal))		-- Open the terminal 			(kitty)
hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.exec_cmd(terminal, {
    float = true,
    move  = { "cursor_x-(window_w*0.5)", "cursor_y-(window_h*0.5)" },
    size  = { 900, 600 },
}))										-- Open the terminal as a floating window (@cursor)

hl.bind(mainMod .. " + A", 		hl.dsp.exec_cmd(fileManager_tui))	-- Open the default file explorer 	(yazi)
hl.bind(mainMod .. " + SHIFT + A", 	hl.dsp.exec_cmd(fileManager_gui)) 	-- Open the GUI file manager 		(thunar via uwsm)
hl.bind(mainMod .. " + W", 		hl.dsp.exec_cmd(browser))		-- Open the default browser 		(vivaldi via uwsm)
hl.bind(mainMod .. " + D", 		hl.dsp.exec_cmd("uwsm app -- discord"))	-- Open Discord via uwsm
hl.bind(mainMod .. " + E",		hl.dsp.exec_cmd(ide))			-- Open the default ide 		(code via uwsm)
hl.bind(mainMod .. " + SHIFT + E",	hl.dsp.exec_cmd("uwsm app -- t3code"))	-- Open T3-code via uwsm 		(desktop app)



-- Workspace binds --
---------------------

for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    hl.bind(mainMod .. " + " .. key,             hl.dsp.focus({ workspace = i}))		-- Switch workspaces with mainMod + [0-9]
    hl.bind(mainMod .. " + SHIFT + " .. key,     hl.dsp.window.move({ workspace = i }))		-- Move active window to a workspace with mainMod + SHIFT + [0-9]		
end

-- Scroll through all workspaces with mainMod + scroll
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "-1" }))
hl.bind(mainMod .. " + mouse_down",   hl.dsp.focus({ workspace = "+1" }))

-- Scroll through all workspaces with Ctrl + mainMod + arrow keys
hl.bind("CTRL + " .. mainMod .. " + left", hl.dsp.focus({ workspace = "-1" }))
hl.bind("CTRL + " .. mainMod .. " + right", hl.dsp.focus({ workspace = "+1" }))

-- Special workspace / scratchpad
hl.bind(mainMod .. " + S",         	hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + CTRL + down",    hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + mouse:274", hl.dsp.window.move({ workspace = "special:magic" }))


