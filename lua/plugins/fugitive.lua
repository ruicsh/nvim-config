-- Git client
-- https://github.com/tpope/vim-fugitive

return {
	"tpope/vim-fugitive",
	keys = function()
		local function git_status()
			vim.cmd("Git ++curwin")
		end

		return {
			{ "<leader>hh", git_status, desc = "Git: Status" },
		}
	end,
}
