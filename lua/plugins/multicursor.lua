-- Multiple cursors.
-- https://github.com/jake-stewart/multicursor.nvim

return {
	"jake-stewart/multicursor.nvim",
	keys = function()
		local modes = { "n", "x" }
		local f = function(method, direction)
			return function()
				local mc = require("multicursor-nvim")
				if direction then
					mc[method](direction)
				else
					mc[method]()
				end
			end
		end

		return {
			-- Add or skip cursor above/below the main cursor.
			{ "<s-up>", f("lineAddCursor", -1), desc = "MultiCursor: Add above", mode = modes },
			{ "<s-down>", f("lineAddCursor", 1), desc = "MultiCursor: Add below", mode = modes },
			{ "<leader><s-up>", f("lineSkipCursor", -1), desc = "MultiCursor: Skip above", mode = modes },
			{ "<leader><s-down>", f("lineSkipCursor", 1), desc = "MultiCursor: Skip below", mode = modes },

			{ "<c-s-down>", f("matchAddCursor", 1), desc = "MultiCursor: Add next match", mode = modes },
			{ "<c-s-up>", f("matchAddCursor", -1), desc = "MultiCursor: Add previous match", mode = modes },
			{ "<leader><c-s-down>", f("matchSkipCursor", 1), desc = "MultiCursor: Skip next match", mode = modes },
			{ "<leader><c-s-up>", f("matchSkipCursor", -1), desc = "MultiCursor: Skip previous match", mode = modes },

			{ "<leader>mm", f("toggleCursor"), desc = "MultiCursor: Toggle", mode = modes },
		}
	end,
	config = function()
		local mc = require("multicursor-nvim")
		mc.setup()

		-- Mappings defined in a keymap layer only apply when there are
		-- multiple cursors. This lets you have overlapping mappings.
		mc.addKeymapLayer(function(layerSet)
			-- Select a different cursor as the main one.
			layerSet({ "n", "x" }, "<left>", mc.prevCursor)
			layerSet({ "n", "x" }, "<right>", mc.nextCursor)

			-- Delete the main cursor.
			layerSet({ "n", "x" }, "<leader>x", mc.deleteCursor)

			-- Enable and clear cursors using escape.
			layerSet("n", "<esc>", function()
				if not mc.cursorsEnabled() then
					mc.enableCursors()
				else
					mc.clearCursors()
				end
			end)
		end)
	end,
}
