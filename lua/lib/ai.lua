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

-- codediff owns its tabpage layout (its arrange assumes full editor
-- width), so a docked sidekick split there would be squeezed by explorer
-- toggles. Detect codediff panes without loading codediff: it flags them
-- with `codediff_restore` and its buffers carry `codediff*` filetypes.
M.in_codediff_tabpage = function()
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
		if ft:match("^codediff") or vim.w[win].codediff_restore == 1 then
			return true
		end
	end
	return false
end

--- Point sidekick at the layout for the current tabpage: float inside
--- codediff, docked split everywhere else. Mutates the live config (for
--- terminals created later) and every existing terminal's opts (their
--- layout was copied at creation). Call immediately before any
--- `sidekick.cli` send/show/focus that may open the terminal window.
M.prepare_sidekick_layout = function()
	local layout = M.in_codediff_tabpage() and "float" or "right"

	local ok_config, Config = pcall(require, "sidekick.config")
	if ok_config and Config.cli and Config.cli.win then
		Config.cli.win.layout = layout
	end

	local ok_terminal, Terminal = pcall(require, "sidekick.cli.terminal")
	if ok_terminal and Terminal.terminals then
		for _, terminal in pairs(Terminal.terminals) do
			if terminal.opts then
				terminal.opts.layout = layout
			end
		end
	end

	return layout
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
	M.prepare_sidekick_layout()
	cli.send({ name = tool, msg = msg })
end

--- Show/focus the configured agent terminal (layout per current tabpage).
M.show = function()
	local ok, cli = pcall(require, "sidekick.cli")
	if not ok then
		vim.notify("sidekick.nvim is not available", vim.log.levels.WARN)
		return
	end
	local tool = require("lib/env").get("AI_CODING_AGENT_TOOL")
	prefer_current_tab_window()
	M.prepare_sidekick_layout()
	cli.show({ name = tool })
end

return M
