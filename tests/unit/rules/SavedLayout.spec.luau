--!strict

local Content = require("../../../src/shared/content/Content")
local SavedLayout = require("../../../src/shared/rules/SavedLayout")
local Showcase = require("../../../src/client/factory/Showcase")
local harness = require("../../harness")
local serde = require("@lune/serde")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function building(typeId: string, floor: number, x: number, extra: { [string]: any }?): any
	local result: any = { typeId = typeId, floor = floor, x = x, z = 3, rot = 1, tier = 1 }
	for key, value in extra or {} :: { [string]: any } do
		result[key] = value
	end
	return result
end

-- As it would be after a trip to a data store.
local function saved(floors: any): any
	return serde.decode("json", serde.encode("json", floors))
end

-- A saved building. The type checker wants a list's items to be alike.
local function built(...: any): { any }
	return { ... }
end

describe("SavedLayout", function()
	it("gives back what it was given", function()
		local layout = {
			building("drill", 1, 4, { tier = 3 }),
			building("belt", 1, 8),
			building("sorter", 1, 9, { filter = "sunstone_ore" }),
			building("sorter", 1, 10, { filter = "any_variant" }),
			building("lift", 1, 11, { config = 1 }),
			building("belt", 3, 12, { tier = 2 }),
		}
		expect(SavedLayout.unpack(saved(SavedLayout.pack(layout)))).toEqual(layout)
	end)

	it("keeps the whole showcase, in order on each floor", function()
		local layout = Showcase.layout()
		local result = SavedLayout.unpack(saved(SavedLayout.pack(layout)))
		expect(#result).toBe(#layout)
		local floors: { { any } } = {}
		for floor = 1, Showcase.floors do
			floors[floor] = {}
		end
		for _, entry in layout do
			table.insert(floors[entry.floor], entry)
		end
		local at = 0
		for _, entries in floors do
			for _, entry in entries do
				at += 1
				expect(result[at].typeId).toBe(entry.typeId)
				expect(result[at].x).toBe(entry.x)
				expect(result[at].z).toBe(entry.z)
				expect(result[at].rot).toBe(entry.rot)
				expect(result[at].tier).toBe(entry.tier)
				expect(result[at].filter).toBe(entry.filter)
				if entry.filter == nil then
					expect(result[at].config or 0).toBe(entry.config or 0)
				end
			end
		end
	end)

	it("fits 500 buildings in 20 KB, and three full floors in 35 KB", function()
		expect(#serde.encode("json", SavedLayout.pack(Showcase.layout())) < 20_000).toBe(true)
		local full = {}
		for floor = 1, 3 do
			for index = 1, Content.tuning.buildingsPerFloor do
				table.insert(full, building("belt", floor, index % 24, { z = index // 24 }))
			end
		end
		expect(#serde.encode("json", SavedLayout.pack(full)) < 35_000).toBe(true)
	end)

	it("leaves out what makes no sense", function()
		local floors: any = {
			{
				built("belt", 1, 2, 3, 1),
				{},
				{ 5, 1, 2, 3, 1 },
				built("belt", "1", 2, 3, 1),
				built("belt", 1.5, 2, 3, 1),
				built("belt", 1, -2, 3, 1),
				built("belt", 1, 2, 3),
			},
		}
		expect(#SavedLayout.unpack(floors)).toBe(1)
	end)

	it("goes back to a Mk and a filter that there are", function()
		local layout =
			SavedLayout.unpack({ { built("drill", 1, 2, 3, 99), built("sorter", 1, 2, 3, 1, "kryptonite") } })
		expect(layout[1].tier).toBe(3)
		expect(layout[2].filter).toBe(nil)
	end)

	it("keeps what has left the game", function()
		expect(SavedLayout.unpack({ { built("catapult", 1, 2, 3, 1) } })[1].typeId).toBe("catapult")
	end)
end)
