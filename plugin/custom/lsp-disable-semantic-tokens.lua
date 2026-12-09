-- Disable semantic tokens for all LSP clients, TreeSitter is sufficient

local T = require("lib")

local augroup = vim.api.nvim_create_augroup("ruicsh/custom/disable-semantic-tokens", { clear = true })

vim.api.nvim_create_autocmd("LspAttach", {
	group = augroup,
	callback = function(args)
		if T.fn.is_fugitive(args.buf) then
			return
		end

		local client = vim.lsp.get_clients({ id = args.data.client_id })[1]
		if not client then
			return
		end

		-- See `:h vim.lsp.semantic_tokens.enable()`
		client.server_capabilities.semanticTokensProvider = nil
	end,
})
