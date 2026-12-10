-- Directory editor
-- https://github.com/stevearc/oil.nvim

-- Helper function to parse output
local function parse_output(proc)
	local ret = {}
	if proc.code ~= 0 then
		return ret
	end
	for line in vim.gsplit(proc.stdout, "\n", { plain = true, trimempty = true }) do
		-- Remove trailing separators from directory entries
		ret[line:gsub("[/\\]+$", ""):gsub("\\", "/")] = true
	end
	return ret
end

local GIT_IGNORED_ARGS = { "git", "ls-files", "--ignored", "--exclude-standard", "--others", "--directory" }

-- Re-entering a directory re-renders it, and every fetch spawns a process.
local IGNORED_TTL = 5000

-- Shared for the empty case, since `get` runs once per listed entry
local EMPTY = {}

-- Both sides are `path -> true` maps
local function same_paths(a, b)
	for path in pairs(a) do
		if not b[path] then
			return false
		end
	end
	for path in pairs(b) do
		if not a[path] then
			return false
		end
	end
	return true
end

-- Build git-ignored file cache, keyed by repo root. The listing is relative to
-- the root, so every directory in a repo shares one `git ls-files` run.
local function new_git_status_ignored()
	local roots = {} -- dir -> repo root
	local ignored = {} -- repo root -> { at, paths } relative to that root
	local tasks = {} -- repo root -> vim.async task for the run in flight

	local function root_of(dir)
		if #dir > 1 then
			dir = dir:gsub("[/\\]+$", "")
		end
		dir = dir:gsub("\\", "/")
		local root = roots[dir]
		if not root then
			root = vim.fs.root(dir, ".git") or dir
			root = root:gsub("\\", "/")
			root = root:gsub("[/\\]+$", "")
			roots[dir] = root
		end
		return root
	end

	-- "<dir relative to root>/", or "" when dir is the root itself
	local function rel_prefix(dir, root)
		if #dir > 1 then
			dir = dir:gsub("[/\\]+$", "")
		end
		dir = dir:gsub("\\", "/")
		root = root:gsub("\\", "/"):gsub("/+$", "")
		if dir == root then
			return ""
		end
		return (dir:sub(#root + 1):gsub("^/+", "")) .. "/"
	end

	-- Load the listing in the background, then re-render oil if it changed.
	-- `force` skips the TTL after a file operation. The fetch runs as a
	-- detached vim.async task per repository: a forced revalidate closes the
	-- run in flight (stopping its git process) instead of queuing a refetch.
	-- Awaiting vim.system resumes in a fast event context, so `sleep(0)`
	-- returns through the schedule hook before any nvim API calls.
	local function revalidate(dir, force)
		local root = root_of(dir)
		local cached = ignored[root]
		if not force and cached and vim.uv.now() - cached.at < IGNORED_TTL then
			return
		end

		local task = tasks[root]
		if task then
			if force then
				task:close()
			else
				return
			end
		end

		task = vim.async
			.run(function()
				local proc = vim.async.await(3, vim.system, GIT_IGNORED_ARGS, {
					cwd = root,
					text = true,
					-- Read-only: don't refresh or lock the index
					env = { GIT_OPTIONAL_LOCKS = "0" },
				})
				vim.async.sleep(0)

				local paths = parse_output(proc)
				local previous = ignored[root] and ignored[root].paths
				ignored[root] = { at = vim.uv.now(), paths = paths }

				-- A reload re-scans the directory and puts the cursor back on line 1,
				-- so only pay for one when the ignored set actually changed.
				local changed
				if previous then
					changed = not same_paths(previous, paths)
				else
					changed = next(paths) ~= nil
				end

				if changed then
					local bufnr = vim.api.nvim_get_current_buf()
					local current = require("oil").get_current_dir(bufnr)
					if current and root_of(current) == root and not vim.bo[bufnr].modified then
						vim.cmd.edit({ bang = true })
					end
				end
			end)
			:detach()
		tasks[root] = task
		task:on_complete(function()
			if tasks[root] == task then
				tasks[root] = nil
			end
		end)
	end

	return {
		-- The first render shows ignored files and fills the cache in the
		-- background; the re-render above hides them a moment later.
		get = function(dir)
			local root = root_of(dir)
			revalidate(dir)
			local cached = ignored[root]
			return rel_prefix(dir, root), cached and cached.paths or EMPTY
		end,
		revalidate = revalidate,
	}
end

local function open_cwd()
	require("oil").open(vim.fn.getcwd())
end

return {
	"stevearc/oil.nvim",
	-- Eager: `default_file_explorer` must register before the startup
	-- directory buffer (`nvim .`) enters, so Oil claims it.
	lazy = false,
	keys = {
		{ "-", "<cmd>Oil<cr>", desc = "Oil: Open dir" },
		{ "_", open_cwd, desc = "Oil: Open cwd" },
	},

	opts = {
		buf_options = {
			buflisted = false,
			bufhidden = "hide",
		},
		columns = {
			{ "icon", add_padding = false },
		},
		constrain_cursor = "name",
		default_file_explorer = true,
		keymaps = {
			["-"] = "actions.parent",
			["<bs>"] = "actions.parent",
			["<c-w>s"] = "actions.select_split",
			["<c-w>t"] = "actions.select_tab",
			["<c-w>v"] = "actions.select_vsplit",
			["<cr>"] = "actions.select",
			["<tab>"] = "actions.preview",
			["_"] = "actions.open_cwd",
			["g?"] = "actions.show_help",
			["gs"] = "actions.change_sort",
			["q"] = "actions.close",
		},
		skip_confirm_for_simple_edits = true,
		use_default_keymaps = false,
		view_options = {
			is_always_hidden = function(name, _)
				return name == "." or name == ".."
			end,
			show_hidden = true,
		},
		win_options = {
			signcolumn = "yes:2",
		},
	},
	config = function(_, opts)
		local oil = require("oil")
		local actions = require("oil.actions")

		local git_status_ignored = new_git_status_ignored()

		-- Re-read ignored files in the background on refresh; the current listing
		-- stays valid until the new one arrives.
		local refresh = actions.refresh
		local orig_refresh = refresh.callback
		refresh.callback = function(...)
			local dir = oil.get_current_dir(vim.api.nvim_get_current_buf())
			if dir then
				git_status_ignored.revalidate(dir)
			end
			orig_refresh(...)
		end

		-- File operations change what is ignored; refetch now instead of waiting
		-- for the TTL to expire.
		vim.api.nvim_create_autocmd("BufWritePost", {
			pattern = "oil://*",
			callback = function(args)
				local dir = oil.get_current_dir(args.buf)
				if dir then
					git_status_ignored.revalidate(dir, true)
				end
			end,
		})

		-- Show git-ignored files as hidden
		opts.view_options.is_hidden_file = function(name, bufnr)
			local dir = oil.get_current_dir(bufnr)
			if not dir then
				return false
			end
			local rel, paths = git_status_ignored.get(dir)
			return paths[rel .. name] or false
		end

		oil.setup(opts)
	end,

	dependencies = {
		{ "nvim-tree/nvim-web-devicons" },
	},
}
