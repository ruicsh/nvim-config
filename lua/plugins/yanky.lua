-- Improved Yank and Put actions
-- https://github.com/gbprod/yanky.nvim

return {
	"gbprod/yanky.nvim",
	keys = {
		{ "y", "<Plug>(YankyYank)", desc = "Clipboard: Yank", mode = { "n", "x" } },
		{ "p", "<Plug>(YankyPutAfter)", desc = "Clipboard: Put after", mode = { "n", "x" } },
		{ "P", "<Plug>(YankyPutBefore)", desc = "Clipboard: Put before", mode = { "n", "x" } },
		{ "gp", "<Plug>(YankyGPutAfter)", desc = "Clipboard: Put after (cursor)", mode = { "n", "x" } },
		{ "gP", "<Plug>(YankyGPutBefore)", desc = "Clipboard: Put before (cursor)", mode = { "n", "x" } },
		{ "<c-v>", "<Plug>(YankyPutAfter)", desc = "Clipboard: Put after", mode = { "n", "x" } },
		{ "]p", "<Plug>(YankyPutIndentAfterLinewise)", desc = "Clipboard: Put after (linewise)" },
		{ "[p", "<Plug>(YankyPutIndentBeforeLinewise)", desc = "Clipboard: Put before (linewise)" },
	},
	opts = {
		ring = {
			history_length = 0,
			sync_with_numbered_registers = false,
		},
		highlight = {
			timer = 200,
		},
	},

	dependencies = {
		"folke/snacks.nvim",
	},
}
