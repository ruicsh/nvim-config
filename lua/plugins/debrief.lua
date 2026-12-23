-- Direct agent tour of a coding round (headless agent, no sidekick)
-- https://github.com/ruicsh/debrief.nvim

local T = require("lib")

return {
	"ruicsh/debrief.nvim",
	keys = {
		{ "<localleader>t", "<cmd>Debrief toggle<cr>", desc = "Toggle agent tour" },
		{ "<localleader>T", "<cmd>Debrief request<cr>", desc = "Ask agent for a tour" },
		{ "]t", "<cmd>Debrief next<cr>", desc = "Next tour step" },
		{ "[t", "<cmd>Debrief prev<cr>", desc = "Previous tour step" },
		{ "]f", "<cmd>Debrief also-next<cr>", desc = "Next also location" },
		{ "[f", "<cmd>Debrief also-prev<cr>", desc = "Previous also location" },
	},
	opts = {
		silent = true,
		agent = {
			tool = T.env.get("AI_CODING_AGENT_TOOL"),
			model = T.env.get("DEBRIEF_AGENT_MODEL"),
		},
	},
}
