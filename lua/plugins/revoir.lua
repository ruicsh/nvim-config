-- Inline review comments on a diff, send to sidekick
-- https://github.com/ruicsh/revoir.nvim

local T = require("lib")

return {
	"ruicsh/revoir.nvim",
	keys = {
		{ "<localleader>a", "<cmd>Revoir note<cr>", mode = { "n", "x" }, desc = "Revoir: Add review comment" },
		{ "<localleader>A", "<cmd>Revoir file<cr>", desc = "Revoir: File comment" },
		{ "<localleader>e", "<cmd>Revoir edit<cr>", desc = "Revoir: Edit comment" },
		{ "<localleader>d", "<cmd>Revoir delete<cr>", desc = "Revoir: Delete comment" },
		{ "<localleader>l", "<cmd>Revoir list<cr>", desc = "Revoir: List comments" },
		{ "<localleader>s", "<cmd>Revoir send<cr>", desc = "Revoir: Send comments" },
		{ "<localleader>S", "<cmd>Revoir preview<cr>", desc = "Preview comments" },
		{ "<localleader>q", "<cmd>Revoir close<cr>", desc = "Revoir: Close review" },
	},
	opts = {
		sidekick = {
			tool = T.env.get("AI_CODING_AGENT_TOOL"),
		},
		silent = true,
	},

	event = "VeryLazy",
}
