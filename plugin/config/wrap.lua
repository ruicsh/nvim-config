-- Toggle soft-wrap on the current window (or the editing window behind a
-- floating panel / sidekick terminal).

vim.api.nvim_create_user_command("Wrap", function()
	require("lib").ui.toggle_wrap()
end, { desc = "Toggle soft-wrap" })
