local T = require("lib")

-- https://mason-registry.dev/registry/list
local PACKAGES = {
	-- LSP
	"angular-language-server",
	"ansiblels",
	"astro-language-server",
	"css_variables",
	"cssls",
	"cssmodules_ls",
	"dockerls",
	"emmylua_ls",
	"eslint",
	"harper_ls",
	"html",
	"jsonls",
	"pyright",
	"tailwindcss",
	"ts_query_ls",
	"ts_ls",
	"yamlls",
	-- Format
	"ruff",
	"prettierd",
	"stylua",
	-- Lint
	"flake8",
	"pylint",
}

return {
	{
		-- Install LSP servers and 3rd-party tools
		-- https://github.com/mason-org/mason.nvim
		"mason-org/mason.nvim",
		cmd = "Mason",
		cond = not os.getenv("NVIM_GIT_DIFF"),
		init = function()
			-- Do not crowd home directory with NPM cache folder
			vim.env.npm_config_cache = vim.env.HOME .. "/.cache/npm"
		end,
		opts = {
			-- Prefer globally installed tools over Mason's copies
			PATH = "append",
			ui = {
				border = "rounded",
				height = 0.85,
				width = 0.8,
			},
		},
	},
	{
		-- Bridge between mason.nvim and lspconfig
		-- https://github.com/mason-org/mason-lspconfig.nvim
		"mason-org/mason-lspconfig.nvim",
		event = { "BufReadPre", "BufNewFile" },
		cond = not os.getenv("NVIM_GIT_DIFF"),
		opts = function()
			return {
				-- Servers listed in LSP_DISABLED_SERVERS are installed but not started.
				automatic_enable = {
					exclude = T.env.get_list("LSP_DISABLED_SERVERS"),
				},
			}
		end,

		dependencies = {
			"mason-org/mason.nvim",
			"neovim/nvim-lspconfig",
		},
	},
	{
		-- Install and upgrade 3rd-party tools managed by mason.nvim
		-- https://github.com/WhoIsSethDaniel/mason-tool-installer.nvim
		"WhoIsSethDaniel/mason-tool-installer.nvim",
		cmd = {
			"MasonToolsInstall",
			"MasonToolsInstallSync",
			"MasonToolsUpdate",
			"MasonToolsUpdateSync",
			"MasonToolsClean",
		},
		cond = not os.getenv("NVIM_GIT_DIFF"),
		opts = function()
			local packages = vim.tbl_deep_extend("force", {}, PACKAGES)

			local disabled_packages = T.env.get_list("MASON_DISABLED_PACKAGES")
			local disabled_servers = T.env.get_list("MASON_DISABLED_SERVERS")
			local disabled = vim.list_extend(vim.list_slice(disabled_packages), disabled_servers)

			-- Filter out disabled packages and servers
			packages = vim.tbl_filter(function(pkg)
				return not vim.tbl_contains(disabled, pkg)
			end, packages)

			return {
				ensure_installed = packages,
				-- Install/check tools on demand (`:Mason` or `:MasonToolsInstall`)
				-- instead of on every launch.
				run_on_start = false,
				integrations = {
					["mason-lspconfig"] = true,
					["mason-null-ls"] = false,
					["mason-nvim-dap"] = false,
				},
			}
		end,

		dependencies = {
			"mason-org/mason.nvim",
			"mason-org/mason-lspconfig.nvim",
		},
	},
}
