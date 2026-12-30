-- Refer to the wiki for more information.
-- https://wiki.hypr.land/Configuring/Start/

require("devices")
require("ui")
require("start")
require("keybinds")
require("workspaces")
require("visuals")
require("misc")

-- For Noctalia Color templates
require("noctalia").apply_theme()


-- Noctalia theme overrides

hl.config({

general = {
	col = { 
		inactive_border = "rgba(595959aa)", 
		active_border   = { colors = {"rgba(33ccffee)", "rgba(253,93,180,0.95)"}, angle = 135 },
		},
	},
})
