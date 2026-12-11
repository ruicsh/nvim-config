-- Builtin multicursor keymaps.
-- https://neovim.io/doc/user/repeat/#multicursor
--
-- Nvim 0.13 ships multicursor. Cursors are extmarks in the "nvim.multicursor"
-- namespace; setting one starts a session and enables the display provider.
-- Native keys: `Q` toggle, `zq{motion}` place, `]C`/`[C` navigate, `gQ` restore,
-- `<c-l>` clear.

local ns = vim.api.nvim_create_namespace("nvim.multicursor")

---@return integer 0-indexed cursor row
local function cursor_row()
	return math.floor(vim.api.nvim_win_get_cursor(0)[1] - 1)
end

---@return integer 0-indexed cursor column
local function cursor_col()
	return vim.api.nvim_win_get_cursor(0)[2]
end

---True while the current buffer has extra cursors.
---@return boolean
local function active()
	return #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { limit = 1 }) > 0
end

---Forget both walks for the current buffer, so a fresh session restarts from
---the primary cursor.
local function reset_walk()
	vim.b.multicursor_down, vim.b.multicursor_up = nil, nil
	vim.b.multicursor_match_down_row, vim.b.multicursor_match_down_col = nil, nil
	vim.b.multicursor_match_up_row, vim.b.multicursor_match_up_col = nil, nil
end

---Add a cursor at a 0-indexed position, clamped to the line. Duplicates are
---discarded by the builtin.
---@param row integer
---@param col integer
local function add_cursor(row, col)
	local last = vim.api.nvim_buf_line_count(0)
	if row < 0 or row >= last then
		return
	end
	local line = vim.api.nvim_buf_get_lines(0, row, row + 1, true)[1] or ""
	vim.api.nvim_buf_set_extmark(0, ns, row, math.min(col, #line), {})
end

---Remove the cursor at a 0-indexed position, if any.
---@param row integer
---@param col integer
local function remove_cursor(row, col)
	for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, { row, 0 }, { row, -1 }, {})) do
		if mark[3] == col then
			vim.api.nvim_buf_del_extmark(0, ns, mark[1])
			return
		end
	end
end

---Rows of the extra cursors, sorted ascending (0-indexed).
---@return integer[]
local function cursor_rows()
	local rows = {}
	for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {})) do
		rows[#rows + 1] = mark[2]
	end
	table.sort(rows)
	return rows
end

---Row the next add/skip lands on. Anchors the walk after the last placed
---cursor so repeated presses advance down/up the column instead of retargeting
---the primary row. Skips advance the same walk without placing a cursor.
---@param direction integer -1 above, 1 below
---@return integer 0-indexed row
local function step_row(direction)
	local key = direction > 0 and "multicursor_down" or "multicursor_up"
	if not active() then
		reset_walk()
	end
	local anchor = vim.b[key]
	if type(anchor) ~= "number" then
		local rows, primary = cursor_rows(), cursor_row()
		anchor = direction > 0 and math.max(primary, rows[#rows] or primary) or math.min(primary, rows[1] or primary)
	end
	anchor = math.floor(anchor + direction)
	vim.b[key] = anchor
	return anchor
end

---Add or remove a cursor on the next line below/above the walk.
---@param direction integer -1 above, 1 below
---@param remove boolean
local function line_cursor(direction, remove)
	local row = step_row(direction)
	if remove then
		remove_cursor(row, cursor_col())
	else
		add_cursor(row, cursor_col())
	end
end

---Find the next/previous match after an exclusive 0-indexed position. Restores
---the primary cursor and viewport so the walk never moves the primary cursor.
---@param pattern string
---@param row integer
---@param col integer
---@param direction integer -1 previous, 1 next
---@return [integer, integer]|nil {0-indexed row, 0-indexed byte col}
local function find_match(pattern, row, col, direction)
	if row < 0 or row >= vim.api.nvim_buf_line_count(0) then
		return nil
	end
	local view = vim.fn.winsaveview()
	vim.api.nvim_win_set_cursor(0, { row + 1, col })
	local pos = vim.fn.searchpos(pattern, direction > 0 and "W" or "bW")
	vim.fn.winrestview(view)
	if pos[1] == 0 then
		return nil
	end
	return { math.floor(pos[1] - 1), math.floor(pos[2] - 1) }
end

---Add or remove a cursor at the next/previous match of the word under cursor.
---Repeated calls continue from the last match, like the line walk.
---@param direction integer -1 previous, 1 next
---@param remove boolean
local function match_cursor(direction, remove)
	local word = vim.fn.expand("<cword>")
	if word == "" then
		return
	end
	local pattern = "\\<" .. vim.fn.escape(word, "\\/.*$^~[]") .. "\\>"
	local prefix = direction > 0 and "multicursor_match_down" or "multicursor_match_up"
	if not active() then
		reset_walk()
	end
	local row, col = vim.b[prefix .. "_row"], vim.b[prefix .. "_col"]
	if type(row) ~= "number" or type(col) ~= "number" then
		row, col = cursor_row(), cursor_col()
	else
		row, col = math.floor(row), math.floor(col)
	end
	local found = find_match(pattern, row, col, direction)
	if not found then
		return
	end
	vim.b[prefix .. "_row"], vim.b[prefix .. "_col"] = found[1], found[2]
	if remove then
		remove_cursor(found[1], found[2])
	else
		add_cursor(found[1], found[2])
	end
end

local modes = { "n", "x" }

---Bind a cursor action to a direction, evaluated at keypress time.
---@param action fun(direction: integer, remove: boolean)
---@param direction integer
---@param remove boolean
---@return fun()
local function cmd(action, direction, remove)
	return function()
		action(direction, remove)
	end
end

local keys = {
	{ "<s-up>", cmd(line_cursor, -1, false), "MultiCursor: Add above" },
	{ "<s-down>", cmd(line_cursor, 1, false), "MultiCursor: Add below" },
	{ "<leader><s-up>", cmd(line_cursor, -1, true), "MultiCursor: Skip above" },
	{ "<leader><s-down>", cmd(line_cursor, 1, true), "MultiCursor: Skip below" },
	{ "<c-s-up>", cmd(match_cursor, -1, false), "MultiCursor: Add previous match" },
	{ "<c-s-down>", cmd(match_cursor, 1, false), "MultiCursor: Add next match" },
	{ "<leader><c-s-up>", cmd(match_cursor, -1, true), "MultiCursor: Skip previous match" },
	{ "<leader><c-s-down>", cmd(match_cursor, 1, true), "MultiCursor: Skip next match" },
}

for _, key in ipairs(keys) do
	vim.keymap.set(modes, key[1], key[2], { desc = key[3] })
end

-- Toggle a cursor at the primary position. `Q` also disables 'follow' mode.
vim.keymap.set(modes, "<leader>mm", "<cmd>normal! Q<cr>", { desc = "MultiCursor: Toggle" })

-- Clear cursors with <esc> while a session is active, otherwise keep default.
vim.keymap.set({ "n", "x" }, "<esc>", function()
	if active() then
		vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
		reset_walk()
		return ""
	end
	return "<esc>"
end, { expr = true, desc = "MultiCursor: Clear" })
