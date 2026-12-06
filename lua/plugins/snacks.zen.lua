-- Zen mode and zoom.
-- https://github.com/folke/snacks.nvim/blob/main/docs/zen.md

local T = require("lib")

return {
	"folke/snacks.nvim",
	keys = function(_, keys)
		local f = function(method)
			return function()
				require("snacks").zen[method]()
			end
		end

		vim.list_extend(keys, {
			{ "<leader>z", f("zen"), desc = "ZenMode: Toggle" },
			{ "<c-w>z", f("zoom"), desc = "ZenMode: Zoom" },
		})
		return keys
	end,
	opts = {
		zen = {
			toggles = {
				dim = false,
			},
			win = {
				keys = {
					["q"] = false,
					["<leader>z"] = false,
				},
				width = T.env.get_number("ZEN_MODE_WINDOW_WIDTH"),
				zindex = 100,
			},
		},
	},
}
