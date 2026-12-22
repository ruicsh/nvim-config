-- Git buffer integration
-- https://github.com/lewis6991/gitsigns.nvim

local T = require("lib")

local icons = {
	Add = "┃",
	Change = "┋",
	ChangeDelete = "┃",
	Delete = "",
	TopDelete = "",
	Untracked = "┃",
}

-- gitsigns already skips non-normal buffers (buftype ~= ""), so UI, picker,
-- and terminal buffers need no entry here.
local EXCLUDE_FILETYPES = {
	"fugitive",
	"gitcommit",
	"gitrebase",
}

-- CodeDiff marks its diff windows with this window variable (and clears it on
-- teardown). gitsigns may attach there for its signs, but its keymaps must stay
-- out: codediff owns hunk navigation.
local PANE_MARKER = "codediff_restore"

-- Whether `bufnr` is displayed in a CodeDiff diff pane.
local function in_diff_pane(bufnr)
	for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
		if vim.w[win][PANE_MARKER] then
			return true
		end
	end
	return false
end

-- Buffers gitsigns attached to while displayed in a CodeDiff pane. Their
-- keymaps were skipped there, and on_attach never runs again for a buffer,
-- so they are owed back once the buffer is edited outside a pane.
local pending = {}

-- Buffers sync installed keymaps for while a CodeDiff session still claims
-- them (suspended in another tab). CodeDiff snapshotted "no mapping" for
-- these, so handing ours back on pane re-entry lets its resume reinstall.
local reinstalled = {}

-- Whether `bufnr` is shown in a CodeDiff pane in the current tabpage.
local function in_current_pane(bufnr)
	local tabpage = vim.api.nvim_get_current_tabpage()
	for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
		if vim.api.nvim_win_get_tabpage(win) == tabpage and vim.w[win][PANE_MARKER] == 1 then
			return true
		end
	end
	return false
end

-- Visual selection as a sorted line range.
local function selected_range()
	local first, last = vim.fn.line("v"), vim.fn.line(".")
	return math.min(first, last), math.max(first, last)
end

-- Whether the selection covers exactly one gitsigns hunk.
local function is_hunk_selection(first, last)
	for _, hunk in ipairs(require("gitsigns").get_hunks(0) or {}) do
		local start = hunk.added.start
		if first == start and last == start + math.max(hunk.added.count - 1, 0) then
			return true
		end
	end
	return false
end

-- Buffer-local gitsigns keymaps for `bufnr`.
local function install_keymaps(bufnr)
	local gs = require("gitsigns")

	local function k(mode, lhs, rhs, desc)
		vim.keymap.set(mode, lhs, rhs, { buf = bufnr, silent = true, desc = desc })
	end

	-- In diff mode, defer to diff's own hunk motions.
	local function nav_hunk(direction)
		local cmd = direction == "next" and "]c" or "[c"
		return function()
			if vim.wo.diff then
				vim.cmd("normal! " .. cmd)
			else
				gs.nav_hunk(direction)
			end
		end
	end

	k("n", "]c", nav_hunk("next"), "Git: next hunk")
	k("n", "[c", nav_hunk("prev"), "Git: prev hunk")

	-- Hunk text object: `dih`, `cih`, `yih`, `vih`
	k({ "o", "x" }, "ih", gs.select_hunk, "Git: hunk textobject")

	-- On a hunk selection, send the diff lines; on any other selection,
	-- fall back to sidekick's usual visual send.
	k("x", "<c-bslash>", function()
		vim.async.run(function()
			local first, last = selected_range()
			local patch = is_hunk_selection(first, last) and T.git.hunk_patch(first)
			if not patch then
				T.ai.send("{this} ")
				return
			end

			local ok_cli, cli = pcall(require, "sidekick.cli")
			local ok_text, Text = pcall(require, "sidekick.text")
			if not (ok_cli and ok_text) then
				vim.notify("sidekick.nvim is not available", vim.log.levels.WARN)
				return
			end
			T.ai.prepare_sidekick_layout()
			cli.send({ name = T.env.get("AI_CODING_AGENT_TOOL"), text = Text.to_text(T.git.patch_block(patch)) })
		end)
	end, "AI: Send hunk or selection")

	-- Stage (also unstages when the cursor is on a staged hunk)
	k("n", "<leader>hs", gs.stage_hunk, "Git: stage hunk")
	k("n", "<leader>hS", gs.stage_buffer, "Git: stage file")
	k("v", "<leader>hs", function()
		local first, last = selected_range()
		gs.stage_hunk({ first, last })
	end, "Git: stage hunk")

	-- Reset
	k("n", "<leader>hr", gs.reset_hunk, "Git: discard hunk")
	k("n", "<leader>hR", gs.reset_buffer, "Git: discard file")
	k("v", "<leader>hr", function()
		gs.reset_hunk({ vim.fn.line("'<"), vim.fn.line("'>") })
	end, "Git: reset hunk")
end

-- The maps install_keymaps sets, with their descriptions. Used to hand
-- exactly those slots back to CodeDiff without touching its own maps.
local OUR_MAPS = {
	{ "n", "]c", "Git: next hunk" },
	{ "n", "[c", "Git: prev hunk" },
	{ "o", "ih", "Git: hunk textobject" },
	{ "x", "ih", "Git: hunk textobject" },
	{ "x", "<c-bslash>", "AI: Send hunk or selection" },
	{ "n", "<leader>hs", "Git: stage hunk" },
	{ "n", "<leader>hS", "Git: stage file" },
	{ "v", "<leader>hs", "Git: stage hunk" },
	{ "n", "<leader>hr", "Git: discard hunk" },
	{ "n", "<leader>hR", "Git: discard file" },
	{ "v", "<leader>hr", "Git: reset hunk" },
}

local function delete_our_keymaps(bufnr)
	for _, entry in ipairs(OUR_MAPS) do
		local mode, lhs, desc = entry[1], entry[2], entry[3]
		local current = vim.api.nvim_buf_call(bufnr, function()
			return vim.fn.maparg(lhs, mode, false, true)
		end)
		if current and current.buffer == 1 and current.desc == desc then
			vim.keymap.del(mode, lhs, { buf = bufnr })
		end
	end
end

-- Keep a pending buffer's keymaps in step with where it is displayed:
-- CodeDiff owns them inside its panes, gitsigns owns them everywhere else.
local function sync_keymaps(bufnr)
	if not vim.api.nvim_buf_is_valid(bufnr) then
		pending[bufnr] = nil
		reinstalled[bufnr] = nil
		return
	end

	if in_current_pane(bufnr) then
		if reinstalled[bufnr] then
			delete_our_keymaps(bufnr)
			reinstalled[bufnr] = nil
			pending[bufnr] = true
		end
	elseif pending[bufnr] then
		install_keymaps(bufnr)
		pending[bufnr] = nil
		reinstalled[bufnr] = true
	end
end

return {
	"lewis6991/gitsigns.nvim",
	event = { "BufReadPre", "BufNewFile" },
	init = function()
		local group = vim.api.nvim_create_augroup("ruicsh/plugins/gitsigns", { clear = true })

		vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "BufWinEnter" }, {
			group = group,
			callback = function()
				sync_keymaps(vim.api.nvim_get_current_buf())
			end,
		})

		-- Deferred: CodeDiffClose fires before codediff hands its claimed
		-- keys back, so reinstall only after teardown has run.
		vim.api.nvim_create_autocmd("User", {
			group = group,
			pattern = "CodeDiffClose",
			callback = function()
				local bufs = {}
				for buf in pairs(pending) do
					bufs[#bufs + 1] = buf
				end
				vim.schedule(function()
					for _, buf in ipairs(bufs) do
						sync_keymaps(buf)
					end
				end)
			end,
		})

		vim.api.nvim_create_autocmd("BufWipeout", {
			group = group,
			callback = function(ev)
				pending[ev.buf] = nil
				reinstalled[ev.buf] = nil
			end,
		})
	end,
	opts = {
		-- Keep gitsigns' glyphs on top of mini.diff's blank overlay signs.
		sign_priority = 200,
		signs = {
			add = { text = icons.Add },
			change = { text = icons.Change },
			delete = { text = icons.Delete },
			topdelete = { text = icons.TopDelete },
			changedelete = { text = icons.ChangeDelete },
			untracked = { text = icons.Untracked },
		},
		signs_staged = {
			add = { text = icons.Add },
			change = { text = icons.Change },
			delete = { text = icons.Delete },
			topdelete = { text = icons.TopDelete },
			changedelete = { text = icons.ChangeDelete },
			untracked = { text = icons.Untracked },
		},
		attach_to_untracked = true,
		on_attach = function(bufnr)
			-- Don't attach to excluded filetypes
			if vim.tbl_contains(EXCLUDE_FILETYPES, vim.bo[bufnr].filetype) then
				return
			end

			-- CodeDiff drives hunk navigation in its panes (and is the only
			-- side that can cross file boundaries). Attach for the signs, but
			-- skip the keymaps there and owe them back (see sync_keymaps).
			if in_diff_pane(bufnr) then
				pending[bufnr] = true
				return
			end

			install_keymaps(bufnr)
		end,
	},
}
