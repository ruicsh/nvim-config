-- Scratchpad.
-- https://github.com/folke/snacks.nvim/blob/main/docs/scratch.md

return {
	"folke/snacks.nvim",
	keys = function(_, keys)
		local scratch = require("snacks").scratch

		vim.list_extend(keys, {
			{ "<leader>e", scratch.open, desc = "Scratchpad: Toggle" },
			{ "<leader>E", scratch.select, desc = "Scratchpad: Select" },
		})
		return keys
	end,
	opts = {
		scratch = {
			ft = "markdown",
			win = {
				footer_keys = false,
				noautocmd = true,
				wo = {
					wrap = true,
				},
			},
		},
	},
}
