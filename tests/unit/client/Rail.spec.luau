--!strict
--# selene: allow(mixed_table)
-- The menu buttons' badges stand over the edge of their button. See tests/uikit.

local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("the menu buttons", function()
	for _, compact in { false, true } do
		it(
			`draws no button over the badge of the one before it, {if compact then "in a row" else "in a column"}`,
			function()
				local ui = uikit.new({})
				local Rail = ui.load("src/client/ui/hud/Rail")
				local gui = ui.newInstance("ScreenGui", true)
				ui.load("Packages/Vide").mount(function()
					return Rail.View({ compact = compact })
				end, gui)
				local order: { any } = {}
				for _, button in ui.inside(gui) do
					if button.Name == "shop" or button.Name == "codex" or button.Name == "recore" then
						order[button.LayoutOrder] = button
					end
				end
				expect(#order).toBe(3)
				expect(order[1].ZIndex > order[2].ZIndex).toBe(true)
				expect(order[2].ZIndex > order[3].ZIndex).toBe(true)
			end
		)
	end
end)
