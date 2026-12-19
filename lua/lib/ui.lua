local M = {}

-- Base window config for side panels (right-aligned, half-width float).
-- Used by lib/ui, sidekick.
M.side_panel_win_config = function()
	return {
		anchor = "NE",
		border = { "", "", "", "", "", "", "", "│" },
		col = vim.o.columns,
		height = vim.o.lines - vim.o.cmdheight,
		relative = "editor",
		row = 0,
		style = "minimal",
		width = math.floor(vim.o.columns * 0.5),
	}
end

local function create_floating_panel_window(options)
	options = options or {}

	-- Create a blank buffer or reuse the provided one
	local bufnr = options.bufnr or vim.api.nvim_create_buf(false, false)

	local win_config = vim.tbl_extend("force", M.side_panel_win_config(), {
		focusable = true,
	})
	local winnr = vim.api.nvim_open_win(bufnr, true, win_config)

	-- Identify the window as a side panel, content or wrapper
	vim.api.nvim_win_set_var(winnr, "side_panel", true)
	-- Add left padding to prevent content from being flush against the border
	vim.wo[winnr].signcolumn = "yes:1"
end

M.is_narrow_screen = function()
	return vim.o.columns < 170
end

-- Width of a right-aligned floating side panel (any plugin, geometric detection).
-- Cached: the winbar calls this on every redraw, per window.
local right_panel_width_cache = nil

local function compute_right_panel_width()
	local half = math.floor(vim.o.columns * 0.5)
	local width = 0
	for _, winnr in ipairs(vim.api.nvim_list_wins()) do
		local cfg = vim.api.nvim_win_get_config(winnr)
		if cfg.relative == "editor" and cfg.width >= half and cfg.col >= half then
			width = math.max(width, cfg.width)
		end
	end
	return width
end

vim.api.nvim_create_autocmd({ "WinNew", "WinClosed", "WinResized", "VimResized" }, {
	group = vim.api.nvim_create_augroup("ruicsh/lib/ui/right-panel-width", { clear = true }),
	callback = function()
		right_panel_width_cache = nil
	end,
})

M.right_panel_width = function()
	if right_panel_width_cache == nil then
		right_panel_width_cache = compute_right_panel_width()
	end
	return right_panel_width_cache
end

-- First non-floating (editing) window, preferring one that is not the
-- docked sidekick split itself (toggling wrap from the agent terminal
-- should wrap the editor window behind it).
local function find_editing_window()
	local fallback = nil
	for _, winnr in ipairs(vim.api.nvim_list_wins()) do
		local cfg = vim.api.nvim_win_get_config(winnr)
		if cfg.relative == "" then
			fallback = fallback or winnr
			if vim.bo[vim.api.nvim_win_get_buf(winnr)].filetype ~= "sidekick_terminal" then
				return winnr
			end
		end
	end
	return fallback
end

-- Toggle soft-wrap everywhere: the current window, or the editing window
-- behind it when invoked from a floating panel / sidekick terminal.
M.toggle_wrap = function()
	local win = vim.api.nvim_get_current_win()
	local buf = vim.api.nvim_win_get_buf(win)
	if vim.api.nvim_win_get_config(win).relative ~= "" or vim.bo[buf].filetype == "sidekick_terminal" then
		win = find_editing_window()
		if not win then
			vim.notify("No normal window to wrap", vim.log.levels.WARN)
			return
		end
		vim.api.nvim_set_current_win(win)
	end

	if vim.w[win].codediff_restore == 1 then
		-- Codediff's sync_wrap (plugins/codediff.lua) would snap a plain
		-- toggle back on the next window event; record intent for it
		-- (pre-toggle wrap, true == user turning off).
		vim.w[win].codediff_wrap_off = vim.wo[win].wrap
	end
	vim.wo[win].wrap = not vim.wo[win].wrap
end

-- Open a floating window on the right side, half the width of the screen
M.open_side_panel = function(options)
	options = options or {}

	M.close_side_panels()

	if options.cmd then
		vim.cmd(options.cmd)
	end

	if options.mode == "replace" then
		-- Take note of the current window, cursor position and buffer
		local winnr = vim.api.nvim_get_current_win()
		local pos = vim.api.nvim_win_get_cursor(winnr)
		local bufnr = vim.api.nvim_get_current_buf()

		-- Store visual selection if any
		local mode = vim.fn.mode()
		local visual_selection = nil
		if mode == "v" or mode == "V" or mode == "\22" then
			local start_pos = vim.fn.getpos("'<")
			local end_pos = vim.fn.getpos("'>")
			visual_selection = { start_pos = start_pos, end_pos = end_pos }
		end

		-- Replace the buffer in the options to open in the floating panel
		options.bufnr = bufnr

		create_floating_panel_window(options)

		-- Restore cursor position
		vim.api.nvim_win_set_cursor(0, pos)

		-- Restore visual selection if any
		if visual_selection then
			vim.api.nvim_win_set_cursor(0, { visual_selection.start_pos[2], visual_selection.start_pos[3] - 1 })
			vim.cmd("normal! v")
			vim.api.nvim_win_set_cursor(0, { visual_selection.end_pos[2], visual_selection.end_pos[3] - 1 })
		end

		-- Close the old window
		if vim.api.nvim_win_is_valid(winnr) then
			vim.api.nvim_win_close(winnr, true)
		end
	else
		create_floating_panel_window(options)
	end
end

-- Close all floating panels
M.close_side_panels = function()
	for _, winnr in ipairs(vim.api.nvim_list_wins()) do
		local ok, side_panel = pcall(vim.api.nvim_win_get_var, winnr, "side_panel")
		if ok and side_panel then
			vim.schedule(function()
				if vim.api.nvim_win_is_valid(winnr) then
					vim.api.nvim_win_close(winnr, true)
				end
			end)
		end
	end
end

return M
