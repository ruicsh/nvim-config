-- Inline review comments on a diff, send to sidekick
-- https://github.com/ruicsh/revoir.nvim

local T = require("lib")

return {
	"ruicsh/revoir.nvim",
	opts = {
		sidekick = {
			tool = T.env.get("AI_CODING_AGENT_TOOL"),
		},
		silent = true,
	},

	event = "VeryLazy",
	dependencies = {
		"esmuellert/codediff.nvim",
	},
}
