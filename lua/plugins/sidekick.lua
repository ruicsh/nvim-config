-- AI Sidekick
-- https://github.com/folke/sidekick.nvim

local T = require("lib")

-- `{diagnostics}` / `{diagnostics_all}` are sent to the agent; keep these
-- diagnostic sources out of them. Matched case-sensitively as substrings of
-- the namespace name or the diagnostic's `source`. Everything else (LSP,
-- linting) is included as before.
local DIAGNOSTICS_TO_EXCLUDE = { "harper" }

-- `{terminal}` sends only the tail; logs and failures are at the bottom.
local TERMINAL_LINES = 200

-- A running tool is reported once per backend that finds it (a tmux pane, and
-- for opencode also its `serve` process over HTTP) plus once as the bare tool
-- entry. The duplicates stop the `auto` selection from ever firing, so keep
-- the first row sidekick sorted for each tool.
---@param states sidekick.cli.State[]
---@return sidekick.cli.State[]
local function once_per_tool(states)
	local seen, ret = {}, {}
	for _, state in ipairs(states) do
		local name = state.tool.name
		if not seen[name] then
			seen[name] = true
			ret[#ret + 1] = state
		end
	end
	return ret
end

return {
	"folke/sidekick.nvim",
	opts = function()
		local Diag = require("sidekick.cli.context.diagnostics")

		-- Returns a function listing the namespaces of `diagnostics` that do
		-- not come from any of `excluded`, matched against namespace names and
		-- each diagnostic's `source`.
		local function without(excluded)
			return function(diagnostics)
				local names_by_id = {}
				for name, id in pairs(vim.api.nvim_get_namespaces()) do
					names_by_id[id] = name
				end

				local namespaces = {}
				for _, diagnostic in ipairs(diagnostics) do
					local name = names_by_id[diagnostic.namespace] or ""
					local source = diagnostic.source or ""
					local skip = false
					for _, pattern in ipairs(excluded) do
						if name:find(pattern, 1, true) or source:find(pattern, 1, true) then
							skip = true
							break
						end
					end
					if not skip then
						namespaces[diagnostic.namespace] = true
					end
				end
				return vim.tbl_keys(namespaces)
			end
		end

		-- Diag.get only filters by namespace, so collect the namespaces that
		-- actually have diagnostics.
		local without_excluded = without(DIAGNOSTICS_TO_EXCLUDE)

		-- Most recently used terminal buffer, skipping Sidekick's own, so
		-- `{terminal}` never feeds the agent its own conversation.
		local function last_terminal()
			local best, best_used = nil, -1
			for _, info in ipairs(vim.fn.getbufinfo()) do
				-- lastused has 1s resolution; prefer a visible buffer on a tie.
				local newer = info.lastused > best_used
					or (info.lastused == best_used and vim.fn.win_findbuf(info.bufnr)[1] ~= nil)
				if
					info.loaded == 1
					and vim.bo[info.bufnr].buftype == "terminal"
					and vim.bo[info.bufnr].filetype ~= "sidekick_terminal"
					and newer
				then
					best, best_used = info.bufnr, info.lastused
				end
			end
			return best
		end

		-- Termite keeps terminals in its own stack and never names their
		-- buffers, so use the terminal's cwd as a readable label.
		local function termite_cwd(buf)
			local ok, state = pcall(require, "termite.state")
			if not ok then
				return nil
			end
			for _, term in ipairs(state.terminals) do
				if term.buf == buf then
					return term.cwd
				end
			end
		end

		local function terminal_title(buf)
			local title = vim.b[buf].term_title
			if title and title ~= "" then
				return title
			end

			local cwd = termite_cwd(buf)
			if cwd then
				local home = vim.fn.expand("~")
				return vim.startswith(cwd, home) and ("~" .. cwd:sub(#home + 1)) or cwd
			end

			local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t")
			return name ~= "" and name or nil
		end

		-- Terminal buffers contain color and cursor-movement escapes.
		local function strip_ansi(line)
			return (line:gsub("\27%[[%d;?]*%a", ""):gsub("\27%][^\7]*\7", ""))
		end

		return {
			cli = {
				context = {
					diagnostics = function(ctx)
						return Diag.get(ctx, { namespace = without_excluded(vim.diagnostic.get(ctx.buf)) })
					end,
					diagnostics_all = function(ctx)
						return Diag.get(ctx, { all = true, namespace = without_excluded(vim.diagnostic.get()) })
					end,
					terminal = function()
						local buf = last_terminal()
						if not buf then
							return false
						end

						local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
						while #lines > 0 and lines[#lines]:match("^%s*$") do
							table.remove(lines)
						end
						if #lines == 0 then
							return false
						end

						local first = math.max(1, #lines - TERMINAL_LINES + 1)
						local out = {}
						for i = first, #lines do
							out[#out + 1] = strip_ansi(lines[i])
						end

						local title = terminal_title(buf) or "terminal"
						return ("Terminal `%s` (last %d lines):\n```\n%s\n```"):format(
							title,
							#out,
							table.concat(out, "\n")
						)
					end,
				},
				win = {
					layout = "float",
					float = T.ui.side_panel_win_config(),
					keys = {
						buffers = { "<c-b>", "buffers", mode = "nt", desc = "open buffer picker" },
						files = { "<c-f>", "files", mode = "nt", desc = "open file picker" },
						hide_n = false,
						hide_ctrl_q = false,
						hide_ctrl_dot = { "<c-bslash>", "hide", mode = "nt", desc = "hide the terminal window" },
						hide_ctrl_z = { "<c-w><bslash>", "blur", mode = "nt", desc = "Focus Editor" },
						prompt = false,
						stopinsert = false,
						nav_left = false,
						nav_down = false,
						nav_up = false,
						nav_right = false,
					},
				},
				tools = {
					copilot = {
						-- drop the default `--banner` arg
						cmd = { "copilot" },
					},
				},
			},
			nes = {
				enabled = false,
			},
		}
	end,
	config = function(_, opts)
		require("sidekick").setup(opts)

		local State = require("sidekick.cli.state")
		local get = State.get
		State.get = function(filter)
			return once_per_tool(get(filter))
		end
	end,
	keys = function()
		local cli = require("sidekick.cli")
		local tool = T.env.get("AI_CODING_AGENT_TOOL")

		local a = {
			send = function(msg)
				return function()
					cli.send({ name = tool, msg = msg })
				end
			end,
			send_diagnostics = function()
				cli.send({ name = tool, msg = "{diagnostics}" })
			end,
			send_terminal = function()
				-- Sidekick's own terminal has no context worth sending, and this
				-- runs from a t-mode keymap, so it can fire there too.
				if vim.bo.filetype == "sidekick_terminal" then
					return
				end
				cli.send({ name = tool, msg = "{terminal}" })
			end,
			show = function()
				cli.show({ name = tool })
			end,
		}

		local function ai_review_branch()
			T.git.pick_review_base(function(base, merge_base)
				local msg = ("/review changes since the branch diverged from %s: `git diff %s`, including uncommitted work"):format(
					base,
					merge_base
				)
				a.send(msg)()
			end)
		end

		return {
			{ "<leader>h<c-bslash>", ai_review_branch, desc = "Git: AI review branch vs merge-base" },
			{ "<leader>d<c-bslash>", a.send_diagnostics, desc = "Send diagnostics to AI agent" },
			{ "<leader>t<c-bslash>", a.send_terminal, desc = "Send terminal output to AI agent" },
			{ "<c-bslash>", a.send("{this}"), mode = { "x" }, desc = "Sidekick: Send Visual Selection" },
			{ "<c-bslash>", a.show, mode = { "n", "i" }, desc = "Sidekick: Focus" },
			{ "<c-bslash>", a.send_terminal, mode = { "t" }, desc = "Sidekick: Send terminal output" },
		}
	end,
}
