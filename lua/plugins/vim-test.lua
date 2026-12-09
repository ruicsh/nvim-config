-- Test runner
-- https://github.com/vim-test/vim-test

local T = require("lib")

local augroup = vim.api.nvim_create_augroup("ruicsh/plugins/vim-test", { clear = true })

-- Check if the file is an end-to-end test file
local function is_e2e_file(file)
	for _, ext in ipairs({ "js", "jsx", "mjs", "ts", "tsx" }) do
		if string.match(file, "/e2e/.*%." .. ext .. "$") then
			return true
		end
	end
end

-- Helper: check if the current project is an Angular project (cached by cwd)
local angular_cache = {}
local function is_angular_project()
	local cwd = vim.fn.getcwd()
	if angular_cache[cwd] ~= nil then
		return angular_cache[cwd]
	end
	local angular_json = vim.fn.findfile("angular.json", cwd .. ";")
	angular_cache[cwd] = angular_json ~= ""
	return angular_cache[cwd]
end

-- Clear Angular project cache on directory change
vim.api.nvim_create_autocmd("DirChanged", {
	group = augroup,
	callback = function()
		angular_cache = {}
	end,
})

-- Auto-set the runner based on current file
vim.api.nvim_create_autocmd("BufEnter", {
	group = augroup,
	pattern = { "*.js", "*.jsx", "*.mjs", "*.ts", "*.tsx" },
	callback = function()
		if is_e2e_file(vim.fn.expand("%:p")) then
			vim.g["test#javascript#runner"] = "playwright"
		elseif is_angular_project() then
			vim.g["test#javascript#runner"] = "ngtest"
		else
			vim.g["test#javascript#runner"] = "vitest"
		end
	end,
})

local test_keys = {
	{ "<leader>b%", "<cmd>TestFile<cr>", desc = "Tests: Run file" },
	{ "<leader>ba", "<cmd>TestSuite<cr>", desc = "Tests: Run all" },
	{ "<leader>bb", "<cmd>TestLast<cr>", desc = "Tests: Run last" },
	{ "<leader>bn", "<cmd>TestNearest<cr>", desc = "Tests: Run nearest" },
}

-- codediff panes bind <leader>b to toggle the explorer, so shadow the vim-test
-- prefix there. Detect by state, not name: inline panes reuse the real file
-- buffer. Panes set `w:codediff_restore`; panels use `codediff-*` filetypes.
local function is_codediff_buffer(buf)
	if vim.bo[buf].filetype:match("^codediff") then
		return true
	end
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		if vim.w[win].codediff_restore == 1 then
			return true
		end
	end
	return false
end

local function shadow_test_keys(buf)
	if not is_codediff_buffer(buf) then
		return
	end
	for _, key in ipairs(test_keys) do
		vim.keymap.set("n", key[1], "<nop>", { buf = buf })
	end
end

-- WinEnter too: the first BufEnter can fire before `codediff_restore` is set.
vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
	group = augroup,
	callback = function()
		shadow_test_keys(vim.api.nvim_get_current_buf())
	end,
})

return {
	"vim-test/vim-test",
	keys = test_keys,
	config = function()
		-- Enable JavaScript runners: Angular, Vitest, Playwright
		vim.g["test#enabled_runners"] = { "javascript#ngtest", "javascript#vitest", "javascript#playwright" }

		-- Use npx to run test runners
		vim.g["test#javascript#vitest#executable"] = "npx vitest"
		vim.g["test#javascript#ngtest#executable"] = "npx ng test --no-watch"
		vim.g["test#javascript#jest#executable"] = "npx jest"

		-- Open side panel with terminal for test output
		vim.g["test#custom_strategies"] = {
			custom = function(cmd)
				T.ui.open_side_panel()

				-- Bypass &shell by using the platform's standard shell directly
				if vim.fn.has("win32") == 1 then
					vim.fn.jobstart({ "cmd.exe", "/c", cmd }, { term = true })
				else
					vim.fn.jobstart({ "/bin/sh", "-c", cmd }, { term = true })
				end

				vim.cmd("stopinsert") -- Make sure we are not in insert mode
				vim.cmd("normal G") -- Go to the bottom of the terminal output
				vim.cmd("wincmd p") -- Go back to the previous window
			end,
		}

		-- Use custom strategy
		vim.g["test#strategy"] = "custom"
	end,
}
