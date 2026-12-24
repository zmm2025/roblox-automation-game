--!strict
-- How the choices of a Sorter's and a Cargo Tube's picker look: words of one size, colours with a ring round them, and
-- the chosen one's rim over the buttons beside it.

local PickerLayout = require("../../../src/client/ui/hud/PickerLayout")
local Scaling = require("../../../src/client/ui/Scaling")
local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local STUBS = {
	["src/shared/Assets.luau"] = {
		has = function()
			return false
		end,
	},
	["src/client/factory/Pieces.luau"] = {},
	["src/client/factory/FactoryView.luau"] = {},
}

-- The first thing of a name inside another, however deep.
local function find(inside: any, name: string): any
	for _, child in inside:GetChildren() do
		local found = if child.Name == name then child else find(child, name)
		if found then
			return found
		end
	end
	return nil
end

-- The choices of a picked building, in order, on the deepest layer, where there are the most.
local function choicesOf(compact: boolean, typeId: string, config: number): ({ any }, any, any)
	local ui = uikit.new(STUBS)
	local Store = ui.load("src/client/state/Store")
	local ConfigPicker = ui.load("src/client/ui/hud/ConfigPicker")
	local gui = ui.newInstance("ScreenGui", true)
	ui.load("Packages/Vide").mount(function()
		return ConfigPicker({ compact = compact, onPick = function() end })
	end, gui)
	Store.deepestFloor(6)
	Store.buildActive(true)
	Store.buildTarget({ id = 1, typeId = typeId, tier = 1, refund = 0, config = config, floor = 1, linked = 0 })
	ui.run(0.5)
	local choices = {}
	for _, child in find(gui, "Choices"):GetChildren() do
		if string.match(child.Name, "^Choice%d+$") then
			table.insert(choices, child)
		end
	end
	table.sort(choices, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	return choices, ui, gui
end

describe("a picker's choices", function()
	for _, compact in { false, true } do
		local where = if compact then "a phone" else "a computer"
		local look = PickerLayout.of(compact)

		it(`have words of one size, each on a button wide enough for it, on {where}`, function()
			local choices, ui = choicesOf(compact, "sorter", 0)
			local Measure = ui.load("src/client/ui/Measure")
			local words = 0
			for _, choice in choices do
				local word = find(choice, "Word")
				if word then
					words += 1
					expect(word.TextSize).toBe(look.word)
					expect(word.TextScaled).toBe(false)
					local wide = Measure.text(word.Text, look.word)
					expect(word.Size.X.Offset >= wide).toBe(true)
					local picture = find(choice, "Icon")
					local taken = wide + (if picture then picture.Size.X.Offset else 0)
					-- With room for the word's outline at each side.
					expect(choice.Size.X.Offset >= taken + 8).toBe(true)
				end
			end
			-- "Clear" and the items: all but "Rare finds", which is a picture.
			expect(words > 10).toBe(true)
			expect(words).toBe(#choices - 1)
		end)

		it(`have a dark ring round each colour, inside its button, on {where}`, function()
			local choices, ui = choicesOf(compact, "tube_in", 1)
			local Theme = ui.load("src/client/ui/Theme")
			expect(#choices).toBe(8)
			for _, choice in choices do
				local ring = find(choice, "Ring")
				local picture = find(ring, "Picture")
				expect(ring.BackgroundColor3).toBe(Theme.colors.ink)
				-- The art's dot is 206 of its 256 pixels wide.
				local dot = find(ring, "Icon").Size.X.Offset * picture.Size.X.Scale * 206 / 256
				expect((ring.Size.X.Offset - dot) / 2 >= 2).toBe(true)
				-- The face is less tall than the button by its lip, and has a light edge 2 pixels wide.
				local face = look.button + find(choice, "Face").Size.Y.Offset
				expect(ring.Size.Y.Offset <= face - 4).toBe(true)
			end
		end)

		it(`stand in the middle of a Cargo Tube's panel, with no empty place beside them, on {where}`, function()
			local choices, _, gui = choicesOf(compact, "tube_in", 1)
			local row = (#choices - 1) * look.gap
			for _, choice in choices do
				row += choice.Size.X.Offset
			end
			local left = look.pad + PickerLayout.edge(compact)
			local right = find(gui, "ConfigPicker").Size.X.Offset - left - row
			-- But for the little there is to spare.
			expect(right >= left and right - left <= 2).toBe(true)
		end)

		it(`have the chosen one, and no other, over those beside it, on {where}`, function()
			for _, typeId in { "sorter", "tube_out" } do
				local plain = choicesOf(compact, typeId, 0)
				for _, index in { 1, #plain // 2, #plain } do
					local config = tonumber(string.match(plain[index].Name, "%d+")) :: number
					for at, choice in (choicesOf(compact, typeId, config)) do
						expect(choice.ZIndex).toBe(if at == index then 2 else 1)
					end
				end
			end
		end)
	end

	it("have words that can be read on the smallest phone", function()
		expect(PickerLayout.COMPACT.word * Scaling.COMPACT.min >= 11).toBe(true)
	end)
end)
