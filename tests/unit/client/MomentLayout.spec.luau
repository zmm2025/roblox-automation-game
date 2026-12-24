--!strict
-- The unlock card's words end above the reward pill that hangs over its bottom edge.

local MomentLayout = require("../../../src/client/ui/hud/MomentLayout")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("the unlock card", function()
	it("keeps the pill, outline and all, below the line the name is on", function()
		local nameEnds = MomentLayout.TOP + MomentLayout.TITLE.height + MomentLayout.NAME.height
		local note = MomentLayout.NOTE
		local pillStarts = MomentLayout.PLATE + note.below - note.height / 2 - note.outline
		expect(nameEnds < pillStarts).toBe(true)
	end)

	it("has a line tall enough for the tail of a letter and its outline, at the largest the name is drawn", function()
		local name = MomentLayout.NAME
		-- The font's line is as tall as its size, tails included, and the outline is at most 4.5 on each side.
		expect(name.size + 4.5 <= name.height).toBe(true)
	end)

	it("keeps the pictures over the words", function()
		local tallest = 124
		local iconsEnd = MomentLayout.ICONS_AT + tallest / 2
		expect(iconsEnd <= MomentLayout.ABOVE + MomentLayout.TOP).toBe(true)
	end)
end)
