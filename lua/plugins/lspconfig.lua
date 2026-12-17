-- Native LSP configuration
-- https://github.com/neovim/nvim-lspconfig

-- Tailwind CSS
local function tailwindcss_opts()
	local tailwind_config = vim.lsp.config.tailwindcss
	local tailwind_root_dir = tailwind_config.root_dir

	return {
		filetypes = vim.tbl_filter(function(filetype)
			-- Ignore markdown and mdx
			return filetype ~= "markdown" and filetype ~= "mdx"
		end, tailwind_config.filetypes),
		root_dir = function(bufnr, on_dir)
			tailwind_root_dir(bufnr, function(root_dir)
				if root_dir then
					root_dir = vim.fs.normalize(vim.fn.fnamemodify(root_dir, ":p"))
				end

				on_dir(root_dir)
			end)
		end,
		settings = {
			tailwindCSS = {
				classFunctions = { "cva", "cx", "tv" },
			},
		},
		on_init = function(client)
			-- Disable LSP document color highlighting (inline color swatches)
			vim.lsp.document_color.enable(false, { client_id = client.id })
		end,
	}
end

-- Harper (grammar/spell checker)
local function harper_ls_opts()
	return {
		settings = {
			["harper-ls"] = {
				linters = {
					ExpandConfiguration = false,
					LongSentences = false,
					SentenceCapitalization = false,
					SplitWords = false,
					UseTitleCase = false,
				},
			},
		},
	}
end

-- EmmyLua (Lua, with Neovim runtime types)
local function emmylua_ls_opts()
	return {
		on_init = function(client)
			-- If the workspace has its own emmylua_ls/lua_ls config file, defer to it.
			if client.workspace_folders then
				local path = client.workspace_folders[1].name
				if
					path ~= vim.fn.stdpath("config")
					and (vim.uv.fs_stat(path .. "/.emmyrc.json") or vim.uv.fs_stat(path .. "/.luarc.json"))
				then
					client.config.settings = {}
				end
			end
		end,
		settings = {
			emmylua = {
				runtime = { version = "LuaJIT" },
				diagnostics = { globals = { "vim" } },
				workspace = { library = { vim.env.VIMRUNTIME } },
			},
		},
	}
end

return {
	"neovim/nvim-lspconfig",
	event = { "BufReadPre", "BufNewFile" },
	cond = not os.getenv("NVIM_GIT_DIFF"),
	opts = function()
		return {
			servers = {
				emmylua_ls = emmylua_ls_opts(),
				harper_ls = harper_ls_opts(),
				tailwindcss = tailwindcss_opts(),
			},
		}
	end,
	config = function(_, opts)
		for server, server_opts in pairs(opts.servers) do
			vim.lsp.config(server, server_opts)
		end
	end,
}
