-- Detect and set the proper file type for Angular Template files.

local group = vim.api.nvim_create_augroup("ruicsh/ftdetect/htmlangular", { clear = true })

vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
	group = group,
	pattern = "*.component.html",
	callback = function(args)
		-- Detection runs first; keep very large templates on the bigfile guard.
		if vim.bo[args.buf].filetype == "bigfile" then
			return
		end
		vim.bo[args.buf].filetype = "htmlangular"
	end,
})
