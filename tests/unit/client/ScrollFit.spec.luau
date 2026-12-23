--!strict

local ScrollFit = require("../../../src/client/ui/ScrollFit")
local SelectionOutline = require("../../../src/client/ui/SelectionOutline")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local SIDES = { "left", "top", "right", "bottom" }

describe("where a scrolling list is clipped", function()
	it("always leaves the rows room for what they draw outside themselves", function()
		for _, radius in { 0, 10, 21, 26 } do
			for _, asked in { 0, 4, 20 } do
				for _, filled in { false, true } do
					for _, sideways in { false, true } do
						local pad = { left = asked, top = asked, right = asked, bottom = asked }
						local fit =
							ScrollFit.place({ radius = radius, pad = pad, filled = filled, sideways = sideways })
						for _, side in SIDES do
							expect((fit.pad :: any)[side] >= ScrollFit.BLEED).toBe(true)
						end
					end
				end
			end
		end
	end)

	it("covers the thickest outline there is, on a button swollen by the pointer", function()
		-- Theme.stroke.thick, Pressable's HOVERED with its spring past it, and the Build Menu's tile, 150 tall.
		expect(ScrollFit.BLEED >= (4 + 150 / 2) * 1.06 - 150 / 2).toBe(true)
		-- The outline of a button a gamepad has selected.
		expect(ScrollFit.BLEED >= SelectionOutline.GAP + SelectionOutline.THICKNESS).toBe(true)
	end)

	it("leaves the rows where they were, moving the clip out instead", function()
		-- The Shop: rows flush with the box's inset on the left, 4 from the scroll bar.
		local fit = ScrollFit.place({ radius = 18, pad = { top = 6, right = 4, bottom = 10 }, bleed = { right = 5 } })
		expect(fit.clip.left + fit.pad.left).toBe(6)
		expect(fit.clip.top + fit.pad.top).toBe(6 + 6)
		expect(fit.clip.right + fit.pad.right).toBe(6 + 4)
		-- The end of the list keeps its clip, clear of the window's rounded corners.
		expect(fit.clip.bottom).toBe(6)
	end)

	it("keeps a filled box's clip and scroll bar inside its rounded corners", function()
		local radius = 21
		local fit = ScrollFit.place({ radius = radius, filled = true })
		local inset = ScrollFit.inset(radius)
		expect(2 * (radius - inset) ^ 2 <= radius ^ 2).toBe(true)
		expect(fit.clip.top).toBe(inset)
		expect(fit.clip.right).toBe(inset)
		expect(fit.clip.bottom).toBe(inset)
		expect(fit.clip.left).toBe(0)
	end)

	it("puts the end and the scroll bar on the other sides when it scrolls sideways", function()
		local fit = ScrollFit.place({ radius = 0, pad = { left = 4, top = 4, bottom = 4 }, sideways = true })
		expect(fit.clip.left + fit.pad.left).toBe(4)
		expect(fit.clip.top + fit.pad.top).toBe(4)
		expect(fit.clip.bottom + fit.pad.bottom).toBe(4)
		expect(fit.clip.right).toBe(0)
		expect(fit.pad.right).toBe(ScrollFit.BLEED)
	end)
end)
