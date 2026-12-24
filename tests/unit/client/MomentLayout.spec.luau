--!strict
-- The unlock card's words end above the reward pill that hangs over its bottom edge, on the card as it is built.

local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local none = function() end
-- The most an outline adds round a word, on each side.
local OUTLINE = 4.5

describe("the unlock card", function()
	local parts: { [string]: any } = {}
	-- The card's own frame, plate, words, pill and pictures, by name.
	local function build()
		local ui = uikit.new({
			["src/shared/Assets.luau"] = {
				has = function()
					return false
				end,
			},
			["src/client/factory/Pieces.luau"] = {},
			["src/client/factory/FactoryView.luau"] = {},
			["src/client/guide/Guide.luau"] = { track = none },
			["src/client/juice/LookAt.luau"] = { skip = none },
			["src/client/play/StuckLine.luau"] = { show = none },
		})
		local Store = ui.load("src/client/state/Store")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			return { ui.load("src/client/ui/hud/Notices")(), ui.load("src/client/ui/hud/MomentCard")() }
		end, gui)
		Store.celebrate("New Unlock!", "Forge", { "forge" }, "+3 Sparks", "unlock")
		ui.run(1)
		parts = {}
		local plate: any
		for _, one in ui.inside(gui) do
			if one.Name == "Plate" then
				plate = one
			elseif one.Name == "Moment" or one.Name == "Icons" then
				parts[one.Name] = one
			end
		end
		parts.Plate = plate
		for _, one in ui.inside(plate) do
			if one.Name == "Title" or one.Name == "Name" or one.Name == "Note" then
				parts[one.Name] = one
			elseif one.ClassName == "UIPadding" and one.PaddingTop then
				parts.Padding = one
			end
		end
	end

	it("keeps the pill, outline and all, below the line the name is on", function()
		build()
		expect(parts.Name.Text).toBe("Forge")
		local nameEnds = parts.Padding.PaddingTop.Offset + parts.Title.Size.Y.Offset + parts.Name.Size.Y.Offset
		local note = parts.Note
		local stroke = note:FindFirstChildOfClass("UIStroke")
		local pillStarts = parts.Plate.Size.Y.Offset
			+ note.Position.Y.Offset
			- note.Size.Y.Offset / 2
			- stroke.Thickness
		expect(note.Position.Y.Scale).toBe(1)
		expect(nameEnds < pillStarts).toBe(true)
	end)

	it("has a line tall enough for the tail of a letter and its outline, at the largest the name is drawn", function()
		-- The font's line is as tall as its size, tails included.
		expect(parts.Name.TextSize + OUTLINE <= parts.Name.Size.Y.Offset).toBe(true)
	end)

	it("keeps the pictures over the words", function()
		local icons = parts.Icons
		local iconsEnd = icons.Position.Y.Offset + icons.Size.Y.Offset / 2
		local wordsStart = parts.Moment.Size.Y.Offset - parts.Plate.Size.Y.Offset + parts.Padding.PaddingTop.Offset
		expect(iconsEnd <= wordsStart).toBe(true)
	end)
end)
