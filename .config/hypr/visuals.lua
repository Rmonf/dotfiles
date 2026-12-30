-----------------------
---- LOOK AND FEEL ----
-----------------------

-- Refer to https://wiki.hypr.land/Configuring/Basics/Variables/
hl.config({
    general = {
        gaps_in  = 3,
        gaps_out = 6,

        border_size = 2,

        col = {
            active_border   = { colors = {"rgba(33ccffee)", "rgba(00ff99ee)"}, angle = 45 },
            inactive_border = "rgba(595959aa)",
        },

        layout = "dwindle",
    
	-- Please see https://wiki.hypr.land/Configuring/Advanced-and-Cool/Tearing/ before you turn this on
        allow_tearing = false,

    },

    decoration = {
        rounding       = 5,
        rounding_power = 2,

        -- Change transparency of focused and unfocused windows
        active_opacity   = 1.0,
        inactive_opacity = 0.85,

        shadow = {
            enabled      = true,
            range        = 4,
            render_power = 3,
            color        = 0xee1a1a1a,
        },

        blur = {
            enabled   = true,
            size      = 7,
            passes    = 2,
            vibrancy  = 0.25,
	    noise     = 0.015,
        },
    },
    animations = {
        enabled = true,
    },
})



-- Animations --
----------------

-- Default curves and animations, see https://wiki.hypr.land/Configuring/Advanced-and-Cool/Animations/

hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1}    } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}       } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1}    } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}     } })
hl.curve( "overshoot",	   { type = "bezier", points = { {0.5, 0.9}, {0.1, 1.1}     } })

-- Default springs
hl.curve("easy",       	   { type = "spring", mass = 1, stiffness = 238.1191, dampening = 24.21279333 })
hl.curve( "rubber", 	   { type = "spring", mass = 1, stiffness = 70, dampening = 10 })

hl.animation({ leaf = "global",        enabled = true,  speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",        enabled = true,  speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",       enabled = true,  speed = 4.79, spring = "easy" })
hl.animation({ leaf = "windowsIn",     enabled = true,  speed = 3.1,  spring = "easy",         style = "popin 87%" })
hl.animation({ leaf = "windowsOut",    enabled = true,  speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fadeIn",        enabled = true,  speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",       enabled = true,  speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",          enabled = true,  speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",        enabled = true,  speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",      enabled = true,  speed = 4,    bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true,  speed = 1.5,  bezier = "linear",       style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true,  speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true,  speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces",    enabled = true,  speed = 1.64, bezier = "easeOutQuint", style = "slidefadevert 15%" })
hl.animation({ leaf = "workspacesIn",  enabled = true,  speed = 1.71, bezier = "easeOutQuint", style = "slidefade 5%" })
hl.animation({ leaf = "workspacesOut", enabled = true,  speed = 2.44, bezier = "easeOutQuint", style = "slidefade 10%" })
hl.animation({ leaf = "zoomFactor",    enabled = true,  speed = 7,    bezier = "quick" })

-- Cosmetic Window Rules --
---------------------------

hl.window_rule({ match = { class = "kitty" },			opacity = "1.00 0.90" })
hl.window_rule({ match = { class = "yazi" },			opacity = "1.00 0.95" })
hl.window_rule({ match = { class = "vivaldi-stable" },		opacity = "1.00 1.10" })
hl.window_rule({ match = { class = "code-oss" },		opacity = "1.00 1.15" })
hl.window_rule({ match = { class = "thunar|Thunar" },		opacity = "0.85 0.70" })
hl.window_rule({ match = { class = ".*libreoffice.*" },		opacity = "1.00 1.15" })

hl.window_rule({ match = { class = "xdg-desktop-portal-gtk",
			   title = "(.*Open.*|.*Files.*)" },	opacity = "0.85 0.90" })
hl.window_rule({ match = { class = "vivaldi-stable",
                           title = ".*Settings.*" },    	opacity = "0.90 0.90" })


-- Old / Uninstalled apps --
----------------------------

-- hl.window_rule({ match = { class = "md.obsidian.Obsidian" },	opacity = "1.00 1.15" })

