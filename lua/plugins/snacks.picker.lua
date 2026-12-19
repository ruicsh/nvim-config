-- Pickers.
-- https://github.com/folke/snacks.nvim/blob/main/docs/picker.md

local T = require("lib")

local snacks_picker = function(name)
	return function()
		require("snacks").picker[name]()
	end
end

local git_log_on_confirm = function(picker, item)
	picker:close()
	local selected = picker:selected()
	require("lazy").load({ plugins = { "codediff.nvim" } })
	local diff = require("codediff.commands").vscode_diff
	if #selected == 1 then
		diff({ fargs = { selected[1].commit .. "~1", "HEAD" } })
	elseif #selected > 1 then
		diff({ fargs = { selected[#selected].commit .. "~1", selected[1].commit } })
	else
		diff({ fargs = { item.commit .. "~1", item.commit } })
	end
end

-- `git log -L` for the visual selection. Snacks' `git_log_line` only covers
-- the cursor line, so pass the range as raw git args.
local git_log_range = function()
	local start_line = vim.fn.line("v")
	local end_line = vim.fn.line(".")
	-- `git log -L` needs a forward range
	if start_line > end_line then
		start_line, end_line = end_line, start_line
	end
	local range = string.format("%d,%d:%s", start_line, end_line, vim.fn.expand("%:p"))
	require("snacks").picker.git_log({ cmd_args = { "-L", range } })
end

local lsp_calls = { auto_confirm = false }

-- File location for an item (`@path:line`), or nil when it is not a file.
---@param item table
---@return string?
local function loc_text(item)
	if item.commit then
		return nil
	end

	local ok_path, path = pcall(function()
		return require("snacks.picker.util").path(item)
	end)
	if not ok_path or not path then
		return nil
	end

	local ok_loc, Loc = pcall(require, "sidekick.cli.context.location")
	if not ok_loc then
		return path
	end

	local pos, end_pos = item.pos, item.end_pos
	local row, col = pos and pos[1], pos and (pos[2] or 0)
	-- Snacks columns are 0-based; a jump without a column has none to send,
	-- so fall back to a line-only location.
	local range = pos and end_pos and { from = { row, col }, to = { end_pos[1], end_pos[2] or 0 } } or nil
	local loc = Loc.get({
		buf = item.buf,
		cwd = item.cwd,
		name = path,
		row = row,
		col = col,
		range = range,
	}, { kind = col and col > 0 and "position" or "line" })[1]

	if not loc then
		return path
	end

	local Text = require("sidekick.text")
	return Text.to_string(Text.to_text(loc))
end

-- Text for items that are not file locations (commits, branches, ...).
---@param item table
---@return string?
local function item_text(item)
	if item.commit then
		return "commit " .. item.commit
	end

	if item.branch then
		return "branch " .. item.branch
	end
	if item.stash then
		return "stash " .. item.stash
	end
	if item.text and item.text ~= "" then
		return item.text
	end
end

-- `<c-g>`: `<c-o>` is the tmux prefix and `c-b`/`c-f` scroll
local git_browse_keys = {
	input = {
		keys = {
			["<c-g>"] = { "git_browse", mode = { "n", "i" } },
		},
	},
	list = {
		keys = {
			["<c-g>"] = { "git_browse", mode = { "n", "x" } },
		},
	},
	preview = {
		keys = {
			["<c-g>"] = { "git_browse", mode = "n" },
		},
	},
}

-- Branch and remote of a repo, read once per `cwd` when browsing a selection.
local git_browse_repo = function(cwd)
	local branch = vim.fn.systemlist({ "git", "-C", cwd, "rev-parse", "--abbrev-ref", "HEAD" })[1]
	if vim.v.shell_error ~= 0 or not branch then
		return
	end

	local remote = vim.fn.systemlist({ "git", "-C", cwd, "remote", "get-url", "origin" })[1]
	if vim.v.shell_error ~= 0 or not remote then
		return
	end

	return { branch = branch, remote = remote }
end

-- `Snacks.gitbrowse` resolves the file from the current buffer, so file items
-- (git_status) build the URL from the item instead of switching buffers.
---@param repos table<string, { branch: string, remote: string }|false>
local git_browse_file = function(item, repos)
	local cwd, relative = item.cwd, item.file
	if not (cwd and relative) then
		return
	end

	local repo = repos[cwd]
	if repo == nil then
		repo = git_browse_repo(cwd) or false
		repos[cwd] = repo
	end
	if not repo then
		return
	end

	local gitbrowse = require("snacks.gitbrowse")
	local opts = Snacks.config.get("gitbrowse", { what = "file" })
	local url = gitbrowse.get_url(gitbrowse.get_repo(repo.remote, opts), {
		branch = repo.branch,
		file = relative,
		line_start = 1,
		line_end = 1,
	}, opts)
	opts.open = opts.open or vim.ui.open
	opts.open(url)
end

local git_browse = function(picker, item)
	local selected = picker:selected()
	if #selected == 0 and item then
		selected = { item }
	end

	local repos = {}
	for _, selected_item in ipairs(selected) do
		if selected_item.commit then
			require("snacks").gitbrowse({ what = "commit", commit = selected_item.commit })
		else
			git_browse_file(selected_item, repos)
		end
	end
end

-- Snacks' `git_restore` runs `git restore <file>`, which fails on untracked
-- files with "pathspec ... did not match any file(s) known to git". Delete
-- those instead; tracked changes keep the upstream behavior.
local git_restore = function(picker, item)
	local items = picker:selected({ fallback = true })
	if #items == 0 then
		return
	end

	for _, it in ipairs(items) do
		if it.diff then
			-- git_diff / git_log items: let the upstream action handle them
			return require("snacks.picker.actions").git_restore(picker, item)
		end
	end

	local files = vim.tbl_map(function(it)
		return Snacks.picker.util.path(it) or it.file
	end, items)
	local msg = #items == 1 and ("Discard changes to `%s`?"):format(files[1])
		or ("Discard changes to %d files?"):format(#items)

	Snacks.picker.util.confirm(msg, function()
		local pending = #items
		local function finish()
			pending = pending - 1
			if pending > 0 then
				return
			end
			vim.schedule(function()
				picker:refresh()
				vim.cmd.startinsert()
				vim.cmd.checktime()
			end)
		end

		for i, it in ipairs(items) do
			if it.status == "??" then
				vim.fn.delete(files[i], "rf")
				finish()
			elseif it.status then
				Snacks.picker.util.cmd({ "git", "restore", "--", it.file }, finish, { cwd = it.cwd })
			else
				finish()
			end
		end
	end)
end

local function layout_with_preview(preview, list)
	if preview then
		return {
			preview = true,
			layout = {
				backdrop = false,
				border = "rounded",
				box = "vertical",
				height = 0.9,
				title = "{title} {live} {flags}",
				title_pos = "center",
				width = 0.7,
				{ win = "input", height = 1, border = "bottom" },
				{ win = "list", border = "none", height = list or 0.3 },
				{ win = "preview", title = "{preview}", border = "top" },
			},
		}
	else
		return {
			preview = false,
			layout = {
				backdrop = false,
				border = "rounded",
				box = "vertical",
				height = 0.9,
				title = "{title}",
				title_pos = "center",
				width = 0.7,
				{ win = "input", height = 1, border = "bottom" },
				{ win = "list", border = "none" },
			},
		}
	end
end

-- Diff against the file's own repo, else the file. Snacks' `git_diff` runs
-- `git -C <picker cwd>`, so refs from another project fail and clean files
-- show an empty pane.
local diff_or_file = function(ctx)
	local file = ctx.item.file
	local root = file and vim.fs.root(file, ".git")
	local diff = root and vim.fn.systemlist({ "git", "-C", root, "diff", "HEAD", "--", file })

	if diff and vim.v.shell_error == 0 and #diff > 0 then
		ctx.item.diff = table.concat(diff, "\n")
		return require("snacks.picker.preview").diff(ctx)
	end

	return require("snacks.picker.preview").file(ctx)
end

-- Runs inside a vim.async task: `await(3, vim.system, ...)` suspends until
-- fd exits instead of blocking the UI on `proc:wait()`. Cancellation stops
-- the process (SystemObj is Closable). `:h lua-async`, `:h SystemObj:close()`
-- Await resumes in a fast event context (E5560 on nvim API calls); the
-- `sleep(0)` returns through the schedule hook, so the rest runs normally.
local function get_dirs(cwd)
	if vim.fn.executable("fd") == 1 then
		local result = vim.async.await(
			3,
			vim.system,
			{ "fd", "--type", "directory", "--hidden", "--no-ignore-vcs", "--exclude", ".git", ".", cwd },
			{ text = true }
		)
		vim.async.sleep(0)
		if result.code == 0 then
			local dirs = {}
			for line in vim.gsplit(result.stdout, "\n", { trimempty = true }) do
				table.insert(dirs, line)
			end
			if #dirs > 0 then
				return dirs
			end
		end
	end

	return require("plenary.scandir").scan_dir(cwd, {
		only_dirs = true,
		respect_gitignore = true,
	})
end

local grep_directory = function()
	local snacks = require("snacks")
	local cwd = vim.fn.getcwd()

	vim.async.run(function()
		local dirs = get_dirs(cwd)

		if #dirs == 0 then
			vim.notify("No directories found", vim.log.levels.WARN)
			return
		end

		local items = {}
		for i, item in ipairs(dirs) do
			table.insert(items, { idx = i, file = item, text = item })
		end

		snacks.picker({
			confirm = function(picker, item)
				-- Scope stays out of the prompt: the grep finder prepends the
				-- directory as an fff trailing-slash constraint to the typed
				-- pattern, so the picker opens empty for the pattern itself
				local rel = vim.fs.relpath(cwd, item.file) or ""
				if rel == "." then
					rel = ""
				end
				-- Open the grep picker before closing this one: `close()`
				-- stopinserts (its deferred layout teardown re-invokes it),
				-- which would cancel the new picker's input insert mode.
				-- With the grep input current, that stopinsert no-ops on
				-- its prompt-buffer guard and insert mode survives.
				T.fff.live_grep({
					dir = rel ~= "" and rel or nil,
					title = rel ~= "" and ("Grep: " .. rel) or nil,
				})
				picker:close()
			end,
			items = items,
			format = function(item, _)
				local a = Snacks.picker.util.align
				local icon, icon_hl = Snacks.util.icon(item.file.ft, "directory")
				local path = item.file:gsub("^" .. vim.pesc(cwd) .. "/", "")
				return {
					{ a(icon, 3), icon_hl },
					{ " " },
					{ a(path, 20), "Directory" },
				}
			end,
			layout = { preview = false, preset = "vertical" },
			title = "Grep in directory",
		})
	end)
end

return {
	"folke/snacks.nvim",
	keys = {
		{ "<leader><space>", T.fff.smart, desc = "Files & Buffers" },
		{ "<leader>,", snacks_picker("buffers"), desc = "Buffers" },

		{ "<leader>/", T.fff.live_grep, desc = "Search: Workspace" },
		{ "<leader>?", grep_directory, desc = "Search: Directory" },
		{ "<leader>g/", T.fff.grep_word, desc = "Search: Current word" },

		{ "<leader>'", snacks_picker("marks"), desc = "Marks" },
		{ "<leader>.", snacks_picker("resume"), desc = "Last picker" },
		{ "<leader>;", snacks_picker("jumps"), desc = "Jumps" },
		{ "<leader>u", snacks_picker("undo"), desc = "Command history" },
		{ '<leader>"', snacks_picker("registers"), desc = "Registers" },

		{ "<leader>h$", snacks_picker("git_log_line"), desc = "Git: Blame line" },
		{ "<leader>h%", snacks_picker("git_log_file"), desc = "Git: Log for file" },
		{ "<leader>hh", snacks_picker("git_status"), desc = "Git: Status" },
		{ "<leader>hl", snacks_picker("git_log"), desc = "Git: Search Log" },
		{ "<leader>hl", git_log_range, mode = "v", desc = "Git: Range history" },

		-- Override default LSP keymaps with snacks.picker variants
		{ "gO", snacks_picker("lsp_symbols"), desc = "LSP: Symbols", unique = false },
		{ "grr", snacks_picker("lsp_references"), desc = "LSP: References", unique = false },
		{ "grI", snacks_picker("lsp_incoming_calls"), desc = "LSP: Incoming Calls" },
		{ "grO", snacks_picker("lsp_outgoing_calls"), desc = "LSP: Outgoing Calls" },
		-- Instead of using quickfix list, use snacks.picker
		{ "<leader>dD", snacks_picker("diagnostics"), desc = "LSP: Diagnostics (workspace)" },
		{ "<leader>dd", snacks_picker("diagnostics_buffer"), desc = "LSP: Diagnostics (file)" },

		{ "<leader>na", snacks_picker("autocmds"), desc = "Autocmds" },
		{ "<leader>nh", snacks_picker("help"), desc = "Help" },
		{ "<leader>nH", snacks_picker("highlights"), desc = "Highlights" },
		{ "<leader>nk", snacks_picker("keymaps"), desc = "Keymaps" },
	},
	priority = 1000, -- Ensure this is loaded before other plugins that might use snacks
	-- Nvim 0.13 routes `:browse`, `:recover`, `:tselect` and `z=` through
	-- `vim.ui.select`. Wire it at startup, loading snacks on first use so it
	-- works even before the `VeryLazy` event fires.
	init = function()
		vim.ui.select = function(items, opts, on_choice)
			require("lazy").load({ plugins = { "snacks.nvim" } })
			require("snacks").picker.select(items, opts, on_choice)
		end
	end,
	opts = {
		picker = {
			actions = {
				git_browse = git_browse,
				git_restore = git_restore,
				sidekick_send = function(picker)
					local ok_cli, cli = pcall(require, "sidekick.cli")
					local ok_text, Text = pcall(require, "sidekick.text")
					if not (ok_cli and ok_text) then
						vim.notify("sidekick.nvim is not available", vim.log.levels.WARN)
						return
					end

					local lines = {}
					for _, item in ipairs(picker:selected({ fallback = true })) do
						-- Items with a raw patch in `item.diff` (file_refs previews,
						-- Snacks' diff pickers) are self-describing, so send the
						-- fenced diff instead of a location
						local line = item.diff and T.git.patch_block(item.diff) or loc_text(item) or item_text(item)
						if line then
							lines[#lines + 1] = line
						end
					end

					picker:close()
					if #lines == 0 then
						vim.notify("Nothing to send", vim.log.levels.WARN)
						return
					end

					local text = Text.to_text(table.concat(lines, "\n\n"))
					vim.schedule(function()
						T.ai.prepare_sidekick_layout()
						cli.send({ name = T.env.get("AI_CODING_AGENT_TOOL"), text = text })
					end)
				end,
			},
			db = { sqlite3_path = T.env.get("SNACKS_PICKER_DB_SQLITE3_PATH") },
			enabled = true,
			formatters = {
				file = {
					filename_first = true,
				},
			},
			icons = {
				diagnostics = {
					Error = "E",
					Warn = "W",
					Info = "I",
					Hint = "H",
				},
			},
			jump = {
				reuse_win = true,
			},
			layout = "default",
			layouts = {
				default = layout_with_preview(true),
				no_preview = layout_with_preview(false),
				file_refs = layout_with_preview(true, 5),
			},
			matcher = {
				cwd_bonus = true,
				frecency = true,
				history_bonus = true,
			},
			previewers = {
				diff = {
					style = "syntax",
				},
			},
			sources = {
				-- files/smart/grep/grep_word intentionally replace Snacks' built-ins so
				-- every consumer (our keymaps, sidekick, other plugins) uses fff.
				-- Options that fff owns (dirs, cwd, hidden, ignored, follow, exclude)
				-- are not forwarded: fff uses its own root, .gitignore and .ignore.
				buffers = {
					filter = {
						filter = function(item)
							return item.name ~= ""
						end,
					},
					format = "file",
					sort_lastused = true,
				},
				-- Shared by `Snacks.picker.files()` and sidekick's `<c-f>`
				files = {
					finder = T.fff.file_finder,
					format = "file",
					live = true,
					limit_live = 200,
					preview = "file",
					show_empty = true,
					supports_live = true,
					title = "Files",
				},
				git_log = {
					confirm = git_log_on_confirm,
					title = "Git: Search log",
					win = git_browse_keys,
				},
				git_log_file = {
					confirm = git_log_on_confirm,
					title = "Git: Search log for file",
					win = git_browse_keys,
				},
				git_log_line = {
					title = "Git: Search log for line",
					win = git_browse_keys,
				},
				git_status = {
					win = {
						input = {
							keys = {
								["<tab>"] = false,
								["<c-r>"] = false,
								["<c-s>"] = { "git_stage", mode = { "n", "i" } },
								["<c-x>"] = { "git_restore", mode = { "n", "i" }, nowait = true },
								["<c-g>"] = { "git_browse", mode = { "n", "i" } },
							},
						},
						list = {
							keys = {
								["<c-x>"] = { "git_restore", mode = { "n", "x" }, nowait = true },
								["<c-g>"] = { "git_browse", mode = { "n", "x" } },
							},
						},
						preview = {
							keys = {
								["<c-x>"] = { "git_restore", mode = "n", nowait = true },
								["<c-g>"] = { "git_browse", mode = "n" },
							},
						},
					},
				},
				grep = {
					finder = T.fff.grep_finder,
					format = "file",
					-- Matches the previous Snacks grep behavior (rg regex mode)
					grep_mode = "regex",
					live = true,
					limit_live = 200,
					preview = "file",
					show_empty = true,
					supports_live = true,
					title = "Grep",
				},
				grep_word = {
					finder = T.fff.grep_finder,
					format = "file",
					grep_mode = "plain",
					live = true,
					limit_live = 200,
					preview = "file",
					show_empty = true,
					supports_live = true,
					title = "Grep word",
				},
				help = {
					confirm = function(picker, item)
						picker:close()
						T.ui.open_side_panel({
							cmd = "help " .. item.tag,
							mode = "replace",
						})
					end,
				},
				lsp_incoming_calls = lsp_calls,
				lsp_outgoing_calls = lsp_calls,
				registers = {
					layout = "no_preview",
				},
				scratch = {
					win = {
						input = {
							keys = {
								["<c-n>"] = { "list_down", mode = { "n", "i" } },
							},
						},
					},
				},
				-- Open buffers + fff files (replaces Snacks' multi-source smart)
				smart = {
					finder = T.fff.smart_finder,
					format = "file",
					live = true,
					limit_live = 200,
					matcher = { sort_empty = false },
					multi = false,
					preview = "file",
					show_empty = true,
					supports_live = true,
					title = "Smart",
				},
				-- Items come from `lib.file_refs`, collected from a terminal buffer
				file_refs = {
					format = "file",
					layout = "file_refs",
					preview = diff_or_file,
					title = "Files referenced",
				},
				undo = {
					win = {
						input = {
							keys = {
								["<c-y>"] = { "yank_add", mode = { "n", "i" } },
								["<c-d>"] = { "yank_del", mode = { "n", "i" } },
							},
						},
					},
				},
			},
			ui_select = true,
			win = {
				input = {
					keys = {
						["<c-bslash>"] = { "sidekick_send", mode = { "n", "i" } },
						["<esc>"] = { "close", mode = { "n", "i" } },
						["<c-d>"] = { "close", mode = { "n", "i" } },
					},
				},
				list = {
					keys = {
						["<c-bslash>"] = { "sidekick_send", mode = { "n", "x" } },
					},
				},
				preview = {
					wo = {
						foldenable = false,
					},
				},
			},
		},
	},

	event = "VeryLazy",
	dependencies = {
		{ "nvim-lua/plenary.nvim" },
	},
}
