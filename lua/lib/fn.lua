local M = {}

-- Check if it's running on Windows
M.is_windows = function()
	return vim.fn.has("win32") == 1
end

-- True for fugitive's virtual buffers (`fugitive://…`).
---@param bufnr? number
---@return boolean
M.is_fugitive = function(bufnr)
	return vim.api.nvim_buf_get_name(bufnr or 0):match("^fugitive://") ~= nil
end

M.urlencode = function(str)
	return (str:gsub("[^%w%-_%.~]", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end

-- Returns a list of { key, count } for non-zero diagnostic severities in the given buffer.
-- key is one of "error", "warning", "information", "hint".
local DIAGNOSTIC_SEVERITIES = {
	{ key = "error", severity = vim.diagnostic.severity.ERROR },
	{ key = "warning", severity = vim.diagnostic.severity.WARN },
	{ key = "information", severity = vim.diagnostic.severity.INFO },
	{ key = "hint", severity = vim.diagnostic.severity.HINT },
}

M.diagnostic_counts = function(bufnr)
	-- One pass over the buffer's diagnostics, instead of one per severity
	local counts = vim.diagnostic.count(bufnr)
	local results = {}
	for _, entry in ipairs(DIAGNOSTIC_SEVERITIES) do
		local count = counts[entry.severity]
		if count and count > 0 then
			table.insert(results, { key = entry.key, count = count })
		end
	end
	return results
end

--- Get a buffer-local variable, or nil when unset or empty.
---@param name string
---@param bufnr? number defaults to the current buffer
---@return any
M.get_buf_var = function(name, bufnr)
	local ok, val = pcall(vim.api.nvim_buf_get_var, bufnr or 0, name)
	if ok and val and val ~= "" then
		return val
	end
	return nil
end

return M
