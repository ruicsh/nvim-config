-- Navigation around the AST tree.
-- https://github.com/aaronik/treewalker.nvim

local T = require("lib")

return {
	"aaronik/treewalker.nvim",
	keys = function()
		local function action(name)
			return function()
				require("treewalker")[name]()
			end
		end

		local mappings = {
			{ "<c-h>", action("move_out"), desc = "AST: Jump to parent", mode = { "n", "v" } },
			{ "<c-j>", action("move_down"), desc = "AST: Jump to next sibling node", mode = { "n", "v" } },
			{ "<c-k>", action("move_up"), desc = "AST: Jump to previous sibling node", mode = { "n", "v" } },
			{ "<c-l>", action("move_in"), desc = "AST: Jump to child", mode = { "n", "v" } },
		}

		if T.fn.is_windows() then
			table.insert(mappings, { "<c-H>", action("swap_left"), desc = "AST: Swap left" })
			table.insert(mappings, { "<c-J>", action("swap_down"), desc = "AST: Swap down" })
			table.insert(mappings, { "<c-K>", action("swap_up"), desc = "AST: Swap up" })
			table.insert(mappings, { "<c-L>", action("swap_right"), desc = "AST: Swap right" })
		else
			table.insert(mappings, { "<c-s-h>", action("swap_left"), desc = "AST: Swap left" })
			table.insert(mappings, { "<c-s-j>", action("swap_down"), desc = "AST: Swap down" })
			table.insert(mappings, { "<c-s-k>", action("swap_up"), desc = "AST: Swap up" })
			table.insert(mappings, { "<c-s-l>", action("swap_right"), desc = "AST: Swap right" })
		end

		return mappings
	end,
	opts = {
		highlight = true,
		jumplist = "left",
	},
}
