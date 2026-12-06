-- Scratchpad.
-- https://github.com/folke/snacks.nvim/blob/main/docs/scratch.md

return {
	"folke/snacks.nvim",
	keys = function(_, keys)
		local f = function(method)
			return function()
				require("snacks").scratch[method]()
			end
		end

		vim.list_extend(keys, {
			{ "<leader>e", f("open"), desc = "Scratchpad: Toggle" },
			{ "<leader>E", f("select"), desc = "Scratchpad: Select" },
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
