-- Git diff
-- https://github.com/esmuellert/codediff.nvim

local T = require("lib")

return {
	"esmuellert/codediff.nvim",
	keys = function()
		local function review_branch()
			-- Diff the merge-base against the working tree so the review
			-- includes uncommitted work while still excluding the base
			-- branch's own changes.
			T.git.pick_review_base(function(_, merge_base)
				vim.cmd(("CodeDiff %s"):format(merge_base))
			end)
		end

		local function diff_back()
			if vim.v.count > 0 then
				require("codediff.commands").vscode_diff({ fargs = { "HEAD~" .. tostring(vim.v.count) } })
				return
			end

			require("snacks.input").input({
				prompt = "CodeDiff {git-rev}: ",
				default = "HEAD~1",
			}, function(input)
				if input then
					require("codediff.commands").vscode_diff({ fargs = { input } })
				end
			end)
		end

		return {
			{ "<leader>gd", "<cmd>CodeDiff<cr>", desc = "Git: Diff (explorer)" },
			{ "<leader>hM", review_branch, desc = "Git: Review branch vs merge-base" },
			{ "<leader>h~", diff_back, desc = "Git: Diff HEAD~{count}..HEAD" },
		}
	end,
	init = function()
		-- A deleted file's pane shows the old revision like any other buffer,
		-- so it reads as current code. codediff loads that content async, so
		-- wait for the loaded event, then drop syntax and paint the buffer
		-- with Comment. `single_side == "original"` is the deleted-file pane;
		-- added/untracked files use "modified".
		local ns_deleted = vim.api.nvim_create_namespace("codediff-deleted-dim")

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeDiffVirtualFileLoaded",
			callback = function(ev)
				local lifecycle = require("codediff.ui.lifecycle")
				local buf = ev.data.buf
				local tabpage = lifecycle.find_tabpage_by_buffer(buf)
				local session = tabpage and lifecycle.get_session(tabpage)
				if not session or session.single_side ~= "original" or session.original_bufnr ~= buf then
					return
				end

				vim.treesitter.stop(buf)
				vim.bo[buf].syntax = ""

				vim.api.nvim_buf_clear_namespace(buf, ns_deleted, 0, -1)
				vim.api.nvim_buf_set_extmark(buf, ns_deleted, 0, 0, {
					end_row = vim.api.nvim_buf_line_count(buf),
					end_col = 0,
					hl_group = "Comment",
					hl_eol = true,
					priority = 200,
				})
			end,
		})

		-- codediff forces 'wrap' off in its panes on every window event and
		-- render, so re-apply soft-wrap after those handlers have run: schedule,
		-- then act once codediff has flagged the window. A user toggle via
		-- <leader>w (lib/ui toggle_wrap) records `codediff_wrap_off`; respect
		-- it instead of snapping wrap back on.
		local function sync_wrap(win)
			vim.schedule(function()
				if not vim.api.nvim_win_is_valid(win) then
					return
				end

				local saved = vim.w[win].codediff_wrap_saved
				if vim.w[win].codediff_restore == 1 then
					if saved == nil then
						vim.w[win].codediff_wrap_saved = vim.wo[win].wrap
					end
					vim.wo[win].wrap = not vim.w[win].codediff_wrap_off
				elseif saved ~= nil then
					vim.wo[win].wrap = saved
					vim.w[win].codediff_wrap_saved = nil
					vim.w[win].codediff_wrap_off = nil
				end
			end)
		end

		local function sync_tabpage(tabpage)
			local lifecycle = require("codediff.ui.lifecycle")
			local original_win, mod_win = lifecycle.get_windows(tabpage)
			for _, win in ipairs({ original_win, mod_win }) do
				if win then
					sync_wrap(win)
				end
			end
		end

		vim.api.nvim_create_autocmd({ "BufWinEnter", "BufEnter", "WinEnter", "FileType" }, {
			callback = function()
				sync_wrap(vim.api.nvim_get_current_win())
			end,
		})

		-- Render turns 'wrap' off again after the open/enter handlers have
		-- re-applied it, which left async-loaded panes (e.g. markdown) unwrapped.
		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeDiffRender",
			callback = function(ev)
				sync_tabpage(ev.data.tabpage)
			end,
		})

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeDiffOpen",
			-- Forward <c-b>/<c-f> pressed in the explorer panel to the diff
			-- window, so page-up/page-down scroll the diff instead of the tree.
			callback = function(ev)
				local tabpage = ev.data.tabpage

				sync_tabpage(tabpage)

				local lifecycle = require("codediff.ui.lifecycle")
				local _, mod_win = lifecycle.get_windows(tabpage)
				local panel_view = lifecycle.get_panel_view(tabpage)
				if not panel_view or not mod_win then
					return
				end

				local opts = { buf = panel_view.bufnr, nowait = true }

				vim.keymap.set("n", "<c-b>", function()
					vim.api.nvim_win_call(mod_win, function()
						vim.cmd("normal! \x15")
					end)
				end, opts)

				vim.keymap.set("n", "<c-f>", function()
					vim.api.nvim_win_call(mod_win, function()
						vim.cmd("normal! \x04")
					end)
				end, opts)
			end,
		})
	end,
	opts = {
		diff = {
			layout = "inline",
			cycle_hunks_across_files = true,
		},
		explorer = {
			focus_on_select = true,
			initial_focus = "modified",
			line_stats = {
				enabled = true,
			},
			view_mode = "tree",
			width = 60,
		},
		keymaps = {
			view = {
				diff_get = false,
				diff_put = false,
				stage_hunk = "<leader>hs",
				unstage_hunk = "<leader>hu",
				discard_hunk = "<leader>hx",
				toggle_stage = false,
			},
			explorer = {
				stage_all = false,
				unstage_all = false,
				restore = false,
				fold_toggle = "<tab>",
			},
			conflict = {
				accept_current = "co",
				accept_incoming = "ct",
				accept_both = "cb",
				discard = "cx",
			},
		},
		highlights = {
			char_brightness = 1,
		},
	},

	cmd = "CodeDiff",
}
