-- Refer to the wiki for more information.
-- https://wiki.hypr.land/Configuring/Start/

require("devices")
require("ui")
require("start")
require("keybinds")
require("workspaces")
require("visuals")
require("misc")

-- For Matugen Color templates (colors.lua does not exist until matugen has run once)
if package.searchpath("colors", package.path) then
    require("colors").apply_theme()
end


-- Theme overrides

--hl.config({

--general = {
--	col = { 
--		inactive_border = "rgba(595959aa)", 
--		active_border   = { colors = {"rgba(33ccffee)", "rgba(253,93,180,0.95)"}, angle = 135 },
--		},
--	},
--})
