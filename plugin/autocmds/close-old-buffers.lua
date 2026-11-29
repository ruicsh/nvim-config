-- Close the least recently used buffers once more than MAX are open.
-- Keeps the buffer picker short without a plugin.

local MAX = 10
-- shortcut: no pinning, so a hidden buffer can still be closed; raise MAX or add
-- a pin list if one must stay open.

local augroup = vim.api.nvim_create_augroup("ruicsh/autocmds/close-old-buffers", { clear = true })

local function close_surplus()
	local current = vim.api.nvim_get_current_buf()

	-- Unnamed and non-file buffers are cheap and are not in the picker anyway.
	local buffers = vim.tbl_filter(function(info)
		return info.name ~= "" and vim.bo[info.bufnr].buftype == ""
	end, vim.fn.getbufinfo({ buflisted = 1 }))

	if #buffers <= MAX then
		return
	end

	-- `lastused` has one-second resolution; the buffer number breaks ties so the
	-- pick stays stable within a second.
	table.sort(buffers, function(a, b)
		if a.lastused ~= b.lastused then
			return a.lastused < b.lastused
		end
		return a.bufnr < b.bufnr
	end)

	local remaining = #buffers
	for _, info in ipairs(buffers) do
		if remaining <= MAX then
			break
		end

		-- The current, visible and modified buffers are never closed.
		if info.bufnr ~= current and info.changed == 0 and #info.windows == 0 then
			-- Hidden buffers need no layout handling, so the built-in delete is
			-- enough; Snacks' bufdelete only matters for visible buffers.
			if pcall(vim.api.nvim_buf_delete, info.bufnr, {}) then
				remaining = remaining - 1
			end
		end
	end
end

-- Deferred so the close runs after the window layout settles and a delete
-- cannot re-enter this autocmd.
local pending = false

vim.api.nvim_create_autocmd("BufEnter", {
	group = augroup,
	callback = function()
		if pending then
			return
		end

		pending = true
		vim.schedule(function()
			pending = false
			close_surplus()
		end)
	end,
	desc = "Close least recently used buffers above the limit",
})
