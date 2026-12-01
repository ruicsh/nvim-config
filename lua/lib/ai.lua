-- Sending editor context to the configured AI coding agent.

local M = {}

--- Send `msg` to the configured agent. Supports sidekick placeholders such as
--- `{this}` and `{diagnostics}`.
M.send = function(msg)
	local ok, cli = pcall(require, "sidekick.cli")
	if not ok then
		vim.notify("sidekick.nvim is not available", vim.log.levels.WARN)
		return
	end
	local tool = require("lib/env").get("AI_CODING_AGENT_TOOL")
	cli.send({ name = tool, msg = msg })
end

return M
