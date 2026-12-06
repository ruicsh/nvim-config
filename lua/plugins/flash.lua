-- Jump around with search labels
-- https://github.com/folke/flash.nvim

return {
	"folke/flash.nvim",
	keys = function()
		local f = function(method)
			return function()
				require("flash")[method]()
			end
		end

		return {
			{ "s", f("jump"), desc = "Flash: Jump" },
			{ "<leader><s-v>", f("treesitter"), desc = "Flash: Treesitter" },
		}
	end,
	opts = {
		highlight = {
			backdrop = false,
			matches = false,
		},
		label = {
			uppercase = false,
		},
		labels = "asdfqwerzxcv", -- Limit labels to left side of the keyboard
		modes = {
			char = {
				char_actions = function(motion)
					return {
						[motion] = "next",
						[motion:match("%l") and motion:upper() or motion:lower()] = "prev",
					}
				end,
				config = function(opts)
					opts.highlight.groups.label = "FlashLabelCharMode"
				end,
				highlight = {
					backdrop = false,
				},
				jump_labels = false,
				keys = { "f", "F", "t", "T" },
			},
			treesitter = {
				actions = {
					["<c-a>"] = "next", -- Increment selection
					["<c-x>"] = "prev", -- Decrement selection
				},
				labels = "", -- Disable labels for treesitter mode
			},
		},
		prompt = {
			enabled = false,
		},
	},
}
