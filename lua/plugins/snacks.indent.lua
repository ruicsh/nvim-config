-- Indent guides.
-- https://github.com/folke/snacks.nvim/blob/main/docs/indent.md

return {
	"folke/snacks.nvim",
	-- Load before the first buffer is read so indent guides attach to it.
	event = "BufReadPre",
	opts = {
		indent = {
			animate = {
				enabled = false,
			},
			scope = {
				only_current = true,
			},
		},
	},
}
