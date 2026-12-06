-- Replace and exchange actions.
-- https://github.com/gbprod/substitute.nvim

return {
	"gbprod/substitute.nvim",
	keys = function()
		local function s(method)
			return function()
				require("substitute")[method]()
			end
		end

		local function x(method)
			return function()
				require("substitute.exchange")[method]()
			end
		end

		return {
			-- Substitute
			{ "<leader>r", s("operator"), desc = "Substitute: Operator" },
			{ "<leader>rr", s("line"), desc = "Substitute: Line" },
			{ "<leader>R", s("eol"), desc = "Substitute: End of line" },
			{ "<leader>r", s("visual"), desc = "Substitute: Selection", mode = "x" },
			-- Exchange
			{ "<leader>x", x("operator"), desc = "Exchange: Operator" },
			{ "<leader>xx", x("line"), desc = "Exchange: Line" },
			{ "<leader>x", x("visual"), desc = "Exchange: Selection", mode = "x" },
			{ "<leader>xc", x("cancel"), desc = "Exchange: Cancel" },
		}
	end,
	opts = {
		exchange = {},
		highlight_substituted_text = {
			timer = 200,
		},
	},
}
