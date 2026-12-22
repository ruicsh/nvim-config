-- AI Sidekick
-- https://github.com/folke/sidekick.nvim

local T = require("lib")

-- `{diagnostics}` / `{diagnostics_all}` are sent to the agent; keep these
-- diagnostic sources out of them. Matched case-sensitively as substrings of
-- the namespace name or the diagnostic's `source`. Everything else (LSP,
-- linting) is included as before.
local DIAGNOSTICS_TO_EXCLUDE = { "harper" }

-- A running tool is reported once per backend that finds it (a tmux pane, and
-- for opencode also its `serve` process over HTTP) plus once as the bare tool
-- entry. The duplicates stop the `auto` selection from ever firing, so keep
-- the first row sidekick sorted for each tool.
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

		return {
			cli = {
				context = {
					diagnostics = function(ctx)
						local Diag = require("sidekick.cli.context.diagnostics")
						return Diag.get(ctx, { namespace = without_excluded(vim.diagnostic.get(ctx.buf)) })
					end,
					diagnostics_all = function(ctx)
						local Diag = require("sidekick.cli.context.diagnostics")
						return Diag.get(ctx, { all = true, namespace = without_excluded(vim.diagnostic.get()) })
					end,
				},
				win = {
					-- Default docked split: a real split shrinks the editor
					-- window, so line ends stay visible instead of hiding under
					-- the panel (no wrap/spacer workaround needed). Inside
					-- codediff tabs this becomes a float instead — see
					-- lib/ai.lua `prepare_sidekick_layout`.
					layout = "right",
					float = T.ui.side_panel_win_config(),
					split = { width = 0.5 },
					keys = {
						buffers = { "<c-b>", "buffers", mode = "nt", desc = "open buffer picker" },
						files = { "<c-f>", "files", mode = "nt", desc = "open file picker" },
						hide_n = false,
						hide_ctrl_q = false,
						hide_ctrl_dot = { "<c-w><c-bslash>", "hide", mode = "nt", desc = "hide the terminal window" },
						hide_ctrl_z = { "<c-bslash>", "blur", mode = "nt", desc = "Focus Editor" },
						hide_ctrl_z_alt = false,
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
		local a = {
			send = function(msg)
				return function()
					T.ai.send(msg)
				end
			end,
			send_diagnostics = function()
				T.ai.send("{diagnostics}")
			end,
			show = function()
				T.ai.show()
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
			{ "<c-bslash>", a.send("{this} "), mode = { "x" }, desc = "Sidekick: Send Visual Selection" },
			{ "<c-bslash>", a.show, mode = { "n", "i" }, desc = "Sidekick: Focus" },
		}
	end,
}
