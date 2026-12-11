-- Sending editor context to the configured AI coding agent.

local M = {}

-- Sidekick takes context from the most recently visited window across all
-- tabpages, then calls `getcwd(winid)` on it. That fails with E5002 when the
-- window is in another tabpage, so mark a window in the current tabpage as
-- most recently visited first.
local function prefer_current_tab_window()
	local win = vim.api.nvim_get_current_win()
	if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "sidekick_terminal" then
		for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			if vim.bo[vim.api.nvim_win_get_buf(w)].filetype ~= "sidekick_terminal" then
				win = w
				break
			end
		end
	end
	if vim.api.nvim_win_is_valid(win) and vim.bo[vim.api.nvim_win_get_buf(win)].filetype ~= "sidekick_terminal" then
		vim.w[win].sidekick_visit = vim.uv.hrtime()
	end
end

--- Send `msg` to the configured agent. Supports sidekick placeholders such as
--- `{this}` and `{diagnostics}`.
M.send = function(msg)
	local ok, cli = pcall(require, "sidekick.cli")
	if not ok then
		vim.notify("sidekick.nvim is not available", vim.log.levels.WARN)
		return
	end
	local tool = require("lib/env").get("AI_CODING_AGENT_TOOL")
	prefer_current_tab_window()
	cli.send({ name = tool, msg = msg })
end

return M
