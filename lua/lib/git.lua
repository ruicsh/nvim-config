local M = {}

-- Run git and await the result, then yield back to a normal context.
-- Awaiting `vim.system` resumes in a fast event context, and `sleep(0)`
-- returns through the schedule hook before any further API calls.
-- Must be called from a `vim.async` task.
---@param args string[]
---@param opts? vim.SystemOpts
local function run_git(args, opts)
	local proc = vim.async.await(3, vim.system, args, opts)
	vim.async.sleep(0)
	return proc
end

M.default_branch = function()
	-- Use `git symbolic-ref` to directly get the default branch name
	local args = { "git", "symbolic-ref", "refs/remotes/origin/HEAD" }

	local result = run_git(args)
	if not result or result.code ~= 0 or not result.stdout then
		return nil, "Could not find HEAD branch"
	end

	-- Remove trailing newline
	local branch = result.stdout:gsub("%s+$", "")
	if branch == "" then
		return nil, "Could not find HEAD branch"
	end
	return branch
end

-- Remote-tracking branches, newest first. Reads local refs; no network.
---@return string[]
local function remote_branches()
	local result = run_git({
		"git",
		"for-each-ref",
		"--format=%(refname)",
		"--sort=-committerdate",
		"refs/remotes",
	}, { text = true })

	if not result or result.code ~= 0 or not result.stdout then
		return {}
	end

	local branches = {}
	for line in vim.gsplit(result.stdout, "\n", { trimempty = true }) do
		if not line:match("/HEAD$") then
			branches[#branches + 1] = line:gsub("^refs/remotes/", "")
		end
	end
	return branches
end

-- Commit where `ref` and the current HEAD diverged, or nil. Diffing against
-- this commit includes uncommitted work, unlike `<ref>...` which stops at HEAD.
---@param ref string
---@return string?
M.merge_base = function(ref)
	local result = run_git({ "git", "merge-base", ref, "HEAD" }, { text = true })
	if not result or result.code ~= 0 or not result.stdout then
		return nil
	end

	local sha = result.stdout:gsub("%s+$", "")
	if sha == "" then
		return nil
	end
	return sha
end

--- Pick the base to review against: the default branch first, then remote
--- branches newest-first. Calls `cb` with the chosen ref and the commit where
--- it diverged from HEAD.
---@param cb fun(base: string, merge_base: string)
M.pick_review_base = function(cb)
	vim.async.run(function()
		local default = M.default_branch()
		if default then
			default = default:gsub("^refs/remotes/", "")
		end

		local items, seen = {}, {}
		if default then
			items[#items + 1] = { branch = default, is_default = true }
			seen[default] = true
		end
		for _, branch in ipairs(remote_branches()) do
			if not seen[branch] then
				seen[branch] = true
				items[#items + 1] = { branch = branch }
			end
		end

		if #items == 0 then
			vim.notify("Could not determine the base branch", vim.log.levels.WARN)
			return
		end

		vim.ui.select(items, {
			prompt = "Review base:",
			format_item = function(item)
				return item.is_default and (item.branch .. " (default)") or item.branch
			end,
		}, function(item)
			if not item then
				return
			end

			vim.async.run(function()
				local merge_base = M.merge_base(item.branch)
				if not merge_base then
					vim.notify(("Could not find merge-base with %s"):format(item.branch), vim.log.levels.WARN)
					return
				end
				cb(item.branch, merge_base)
			end)
		end)
	end)
end

-- Returns the hash of the commit that last touched `linenr`, or nil when the
-- line is uncommitted, the file is untracked, or not inside a git repository.
-- Async: must be awaited from a `vim.async` task.
M.commit_at_line = function(linenr)
	linenr = linenr or vim.fn.line(".")
	local file = vim.api.nvim_buf_get_name(0)
	if file == "" then
		return nil
	end

	local args = {
		"git",
		"-C",
		vim.fn.fnamemodify(file, ":h"),
		"blame",
		"-L",
		("%d,%d"):format(linenr, linenr),
		"--porcelain",
		"--",
		file,
	}

	local result = run_git(args)
	if not result or result.code ~= 0 or not result.stdout then
		return nil
	end

	-- All-zero hash means the line is not committed yet
	local hash = result.stdout:match("^(%x%x%x%x%x%x%x+)")
	if not hash or hash:match("^0+$") then
		return nil
	end

	return hash
end

-- True when a rebase is in progress in the repo containing cwd. Stats the
-- git dir directly (no subprocess): auto-session calls this synchronously.
M.is_rebasing = function()
	local root = vim.fs.root(vim.fn.getcwd(), ".git")
	if not root then
		return false
	end

	local git_dir = root .. "/.git"
	local stat = vim.uv.fs_stat(git_dir)
	if not stat then
		return false
	end

	if stat.type == "file" then
		-- Worktree/submodule: `.git` file holds `gitdir: <path>`
		local git_file = io.open(git_dir, "r")
		if not git_file then
			return false
		end
		local line = git_file:lines()()
		git_file:close()

		local target = line and line:match("^gitdir:%s*(.+)$")
		if not target then
			return false
		end
		if target:sub(1, 1) ~= "/" and not target:match("^%a:\\") then
			target = root .. "/" .. target
		end
		git_dir = vim.fs.normalize(target)
	end

	return vim.uv.fs_stat(git_dir .. "/rebase-merge") ~= nil or vim.uv.fs_stat(git_dir .. "/rebase-apply") ~= nil
end

-- Fenced markdown block for a patch, so agents render it as a diff.
M.patch_block = function(patch)
	return "```diff\n" .. patch:gsub("%s+$", "") .. "\n```"
end

-- Unified diff of the hunk containing `line` (1-based), worktree vs index
-- (matching gitsigns' `get_hunks`), file header included so the patch is
-- self-describing. Async: must be awaited from a `vim.async` task.
M.hunk_patch = function(line)
	local file = vim.api.nvim_buf_get_name(0)
	local root = file ~= "" and vim.fs.root(file, ".git")
	if not root then
		return
	end

	local cmd = { "git", "-C", root, "diff", "--no-color", "--", vim.fs.relpath(root, file) }
	local result = run_git(cmd, { text = true })
	if not result or result.code ~= 0 or not result.stdout then
		return
	end

	local header, hunks = {}, {}
	for _, l in ipairs(vim.split(result.stdout, "\n", { plain = true })) do
		if l:sub(1, 2) == "@@" then
			local start, count = l:match("^@@%s+%-%d+,?%d*%s+%+(%d+),?(%d*)")
			if start then
				hunks[#hunks + 1] = {
					start = tonumber(start),
					count = tonumber(count) or 1,
					header = l,
					body = {},
				}
			end
		elseif hunks[#hunks] then
			table.insert(hunks[#hunks].body, l)
		elseif l ~= "" then
			table.insert(header, l)
		end
	end

	for _, hunk in ipairs(hunks) do
		if line >= hunk.start and line < hunk.start + math.max(hunk.count, 1) then
			return table.concat(header, "\n") .. "\n" .. hunk.header .. "\n" .. table.concat(hunk.body, "\n")
		end
	end
end

return M
