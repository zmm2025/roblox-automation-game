--!strict

local IconAtlas = require("../../src/shared/content/IconAtlas")
local harness = require("../harness")

local it, expect = harness.it, harness.expect

local SHEET_PX = 1024

it("gives every icon its own place on a sheet", function()
	local taken: { [string]: string } = {}
	local count = 0
	for name, entry in IconAtlas do
		expect(string.match(entry.image, "^rbxassetid://%d+$")).toBe(entry.image)
		for _, axis in { "x", "y" } do
			local offset, size = (entry.rectOffset :: any)[axis], (entry.rectSize :: any)[axis]
			expect(size > 0 and offset >= 0 and offset + size <= SHEET_PX).toBe(true)
			expect(offset % size).toBe(0)
		end
		local place = `{entry.image} {entry.rectOffset.x} {entry.rectOffset.y}`
		expect(taken[place]).toBe(nil)
		taken[place] = name
		count += 1
	end
	expect(count > 0).toBe(true)
end)

it("includes the object art and every rock used on a build floor", function()
	local visuals = require("../../src/shared/content/Visuals")
	for _, name in visuals.nodes do
		expect(IconAtlas[name] ~= nil).toBe(true)
	end
	for _, name in { "meteor", "crown", "coin", "codex", "backpack", "clock", "broom" } do
		expect(IconAtlas[name] ~= nil).toBe(true)
	end
end)

it("records where on its square each icon's drawing is, so it can be centred", function()
	for _, entry in IconAtlas do
		local content = entry.content
		expect(content.width > 0 and content.height > 0).toBe(true)
		expect(content.x >= 0 and content.x + content.width <= entry.rectSize.x).toBe(true)
		expect(content.y >= 0 and content.y + content.height <= entry.rectSize.y).toBe(true)
	end
end)
