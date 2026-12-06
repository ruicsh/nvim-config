local T = require("lib")

local augroup = vim.api.nvim_create_augroup("ruicsh/custom/lsp-python-set-venv", { clear = true })

-- Cache: root_dir -> venv table
local venv_cache = {}

-- Current venv applied by this module, so it can be cleared when a buffer has none
local current_venv = nil

-- Interpreter path inside the venv
local VENV_PYTHON = vim.fn.has("win32") == 1 and "Scripts/python.exe" or "bin/python"

-- Find .venv directory by searching up from buf's path
local function find_venv(bufnr)
	local bufname = vim.api.nvim_buf_get_name(bufnr)
	if bufname == "" then
		return nil
	end

	local buf_dir = vim.fs.dirname(bufname)
	local root = vim.fs.root(buf_dir, ".venv")

	if not root then
		return nil
	end

	if venv_cache[root] then
		return venv_cache[root]
	end

	local venv = {
		name = vim.fn.fnamemodify(root, ":t") .. "/.venv",
		path = root .. "/.venv",
		source = "venv",
	}

	venv_cache[root] = venv
	return venv
end

-- Apply `venv` to pyright and the environment. `venv` may be nil to clear the
-- venv this module set earlier.
local function set_venv(client, venv)
	if venv then
		vim.fn.setenv("VIRTUAL_ENV", venv.path)
		current_venv = venv
	elseif current_venv then
		vim.uv.os_unsetenv("VIRTUAL_ENV")
		current_venv = nil
	end

	-- Reset pythonPath when the buffer has no venv.
	client.settings = client.settings or {}
	client.settings.python = client.settings.python or {}
	client.settings.python.pythonPath = venv and (venv.path .. "/" .. VENV_PYTHON) or nil

	-- Re-read client.settings on the server side
	client:notify("workspace/didChangeConfiguration", { settings = nil })
end

vim.api.nvim_create_autocmd("LspAttach", {
	group = augroup,
	callback = function(args)
		if T.fn.is_fugitive(args.buf) then
			return
		end

		local client = vim.lsp.get_client_by_id(args.data.client_id)
		if client and client.name == "pyright" then
			vim.schedule(function()
				if not client:is_stopped() then
					set_venv(client, find_venv(args.buf))
				end
			end)
		end
	end,
})
