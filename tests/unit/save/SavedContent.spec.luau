--!strict

local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local SavedContent = require("../../savedcontent")
local SaveShape = place.load("src/server/save/SaveShape")

local RECORDED = SavedContent.RECORDED

-- What there is to do when the game has this too.
local function complaintWith(kind: string, name: string, most: number?): string
	local now = SavedContent.now()
	now[kind][name] = most :: any
	return SavedContent.complaint(RECORDED, RECORDED.version, now) or ""
end

local function has(text: string, part: string): boolean
	return string.find(text, part, 1, true) ~= nil
end

describe("what a save can hold", function()
	it("is what the version of a save says", function()
		local complaint = SavedContent.complaint(RECORDED, SaveShape.VERSION, SavedContent.now())
		if complaint then
			error(complaint, 0)
		end
	end)

	it("needs a new version when there is more of it", function()
		local laser = complaintWith("building", "laser", 3)
		expect(has(laser, "building laser (new, 3)")).toBe(true)
		expect(has(laser, `raise VERSION from {RECORDED.version} to {RECORDED.version + 1}`)).toBe(true)
		expect(has(complaintWith("building", "belt", 4), "building belt (3 to 4)")).toBe(true)
		expect(has(complaintWith("upgrade", "pickaxe_power", 9), "upgrade pickaxe_power (8 to 9)")).toBe(true)
		expect(has(complaintWith("item", "moon_ore", 1), "item moon_ore (new, 1)")).toBe(true)
		expect(has(complaintWith("number of", "buildings on a floor", 600), "buildings on a floor (500 to 600)")).toBe(
			true
		)
		expect(has(complaintWith("size of", "assembler 2 by 2", 1), "size of assembler 2 by 2 (new, 1)")).toBe(true)
		expect(has(complaintWith("ore on floor", "1 at 8,8", 1), "ore on floor 1 at 8,8 (new, 1)")).toBe(true)
		expect(has(complaintWith("quests of layer", "7", 5), "quests of layer 7 (new, 5)")).toBe(true)
	end)

	it("needs no new version when some of it goes", function()
		expect(complaintWith("building", "bridge", nil)).toBe("")
		expect(complaintWith("upgrade", "bigger_bag", 7)).toBe("")
	end)

	it("is written down again for a new version", function()
		local complaint = SavedContent.complaint(RECORDED, RECORDED.version + 1, SavedContent.now()) or ""
		expect(has(complaint, `Set its version to {RECORDED.version + 1}`)).toBe(true)
	end)

	it("can be read from a save of any version so far", function()
		for version = 1, SaveShape.VERSION do
			local data = SaveShape.read({ version = version })
			expect(data and data.version).toBe(SaveShape.VERSION)
		end
	end)
end)
