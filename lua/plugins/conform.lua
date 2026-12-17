-- Formatter
-- https://github.com/stevearc/conform.nvim

local T = require("lib")

return {
	"stevearc/conform.nvim",
	event = "BufWritePre",
	cmd = "ConformInfo",
	opts = {
		notify_on_error = false,
		formatters_by_ft = {
			astro = { "prettier" },
			css = { "prettier" },
			html = { "prettier" },
			htmlangular = { "prettier" },
			javascript = { "prettier" },
			json = { "prettier" },
			lua = { "stylua" },
			markdown = { "prettierd" },
			python = { "ruff_format" },
			rust = { "rustfmt" },
			scss = { "prettier" },
			typescript = { "prettier" },
			typescriptreact = { "prettier" },
			vue = { "prettier" },
		},
		format_on_save = function()
			-- Stop if we disabled formatting on save.
			if not T.env.get_bool("FORMAT_ON_SAVE") then
				return nil
			end

			return {
				timeout_ms = 2500,
				lsp_format = "fallback",
			}
		end,
	},
	init = function()
		-- Use conform for gq.
		vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"
	end,
}
