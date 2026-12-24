--!strict
-- The button under the layers, which opens the quest list: whatever it says, what is on it has room there.

local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The room for the bar at the bottom of the button.
local BAR = 8

type Look = { icon: boolean, words: string?, room: number, needs: number, textSize: number }

local function look(compact: boolean, charge: number, order: any): Look
	local ui = uikit.new({
		["src/shared/Assets.luau"] = {
			has = function()
				return false
			end,
		},
	})
	local Store = ui.load("src/client/state/Store")
	Store.setCoreCharge(charge)
	Store.order(order)
	local gui = ui.newInstance("ScreenGui", true)
	ui.load("Packages/Vide").mount(function()
		return ui.load("src/client/ui/hud/DepthGauge")({ compact = compact })
	end, gui)
	local button: any = nil
	for _, instance in ui.inside(gui) do
		if instance.Name == "Charge" then
			button = instance
		end
	end
	local room = button.Size.Y.Offset - BAR
	local found: Look = { icon = false, words = nil, room = room, needs = 0, textSize = 0 }
	for _, child in button:FindFirstChild("Words"):GetChildren() do
		if child.ClassName == "Frame" and child.Visible then
			found.icon = true
			found.needs += child.Size.Y.Offset
		elseif child.ClassName == "TextLabel" and child.Visible then
			found.words = child.Text
			found.needs += child.Size.Y.Offset + child.Size.Y.Scale * room
			for _, inside in child:GetChildren() do
				if inside.ClassName == "UITextSizeConstraint" then
					found.textSize = inside.MaxTextSize
				end
			end
		end
	end
	return found
end

local RECORE = { recore = true, nextLayer = 5 }
local AFTER_FINALE = { recore = true }

describe("the button under the layers", function()
	it("has room for what is on it, whatever it says, on a computer and on a phone", function()
		for _, compact in { false, true } do
			local states: { { charge: number, order: any } } = {
				{ charge = 0.4, order = nil },
				{ charge = 1, order = nil },
				{ charge = 1, order = RECORE },
				{ charge = 1, order = AFTER_FINALE },
			}
			for _, state in states do
				local seen = look(compact, state.charge, state.order)
				expect(seen.needs <= seen.room).toBe(true)
				expect(seen.icon or seen.words ~= nil).toBe(true)
			end
		end
	end)

	it("shows two lines of words on their own, and bigger on a computer", function()
		local seen = look(false, 1, RECORE)
		expect(seen.words).toBe("Recore needed")
		expect(seen.icon).toBe(false)
		expect(2 * seen.textSize <= seen.room - 8).toBe(true)
		expect(seen.textSize > look(false, 1, nil).textSize).toBe(true)
	end)

	it("keeps the icon over one word on a computer, and has the list's icon alone until then", function()
		expect(look(false, 1, nil).icon).toBe(true)
		expect(look(false, 1, nil).words).toBe("Ready!")
		expect(look(false, 1, AFTER_FINALE).icon).toBe(true)
		for _, compact in { false, true } do
			expect(look(compact, 0.4, nil).icon).toBe(true)
			expect(look(compact, 0.4, nil).words).toBe(nil)
		end
	end)
end)
