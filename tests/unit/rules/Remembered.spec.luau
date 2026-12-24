--!strict

local Content = require("../../../src/shared/content/Content")
local Remembered = require("../../../src/shared/rules/Remembered")
local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("Remembered", function()
	it("starts with nothing remembered", function()
		expect(Remembered.new()).toEqual({ hotbar = {}, told = {}, floor = 0 })
		expect(Remembered.clean(nil)).toEqual(Remembered.new())
		expect(Remembered.clean("lots")).toEqual(Remembered.new())
	end)

	it("keeps buildings, notes, tips and the floor", function()
		local state = Remembered.clean({
			hotbar = { "drill", "belt", "forge" },
			told = { "travel", "first_shiny", "belt_backed_up" },
			floor = 3,
		})
		expect(state).toEqual({
			hotbar = { "drill", "belt", "forge" },
			told = { "travel", "first_shiny", "belt_backed_up" },
			floor = 3,
		})
		expect(Remembered.isTold(state, "travel")).toBe(true)
		expect(Remembered.isTold(state, "first_vein")).toBe(false)
		expect(Remembered.isSayable("travel")).toBe(true)
		expect(Remembered.isSayable("boost_recipe_double_crown")).toBe(false)
	end)

	it("keeps only ids from the content tables, once each, and a floor there is", function()
		-- What a client might send. The type checker wants a list's items to be alike.
		local sent: any = {
			hotbar = { "drill", "rocket", 7, "drill", "belt" } :: { any },
			told = { "travel", "say hello", false, "travel" } :: { any },
			floor = 99,
		}
		local state = Remembered.clean(sent)
		expect(state.hotbar).toEqual({ "drill", "belt" })
		expect(state.told).toEqual({ "travel" })
		expect(state.floor).toBe(#Content.floors)
		expect(Remembered.clean({ floor = -2 }).floor).toBe(0)
		expect(Remembered.clean({ floor = 0 / 0 }).floor).toBe(0)
		expect(Remembered.clean({ floor = 2.7 }).floor).toBe(2)
		expect(Remembered.clean({ floor = "2" }).floor).toBe(0)
	end)

	it("keeps no step of the guide's, which is never said once and for all", function()
		for id in Strings.tutorial do
			expect(`{id} {Remembered.isSayable(id) and (Strings.tips :: any)[id] == nil}`).toBe(`{id} false`)
		end
	end)

	it("keeps it small", function()
		local many: { string } = {}
		for _ = 1, 500 do
			table.insert(many, "drill")
		end
		local tips: { string } = {}
		for _ = 1, 500 do
			table.insert(tips, "travel")
		end
		local state = Remembered.clean({ hotbar = many, told = tips })
		expect(#state.hotbar).toBe(1)
		expect(#state.told).toBe(1)
		local ids: { string } = {}
		for _, def in Content.buildings do
			table.insert(ids, def.id)
		end
		expect(#Remembered.clean({ hotbar = ids }).hotbar <= Remembered.MOST_SLOTS).toBe(true)
	end)

	it("writes into the saved table it lives in", function()
		local saved = Remembered.new()
		Remembered.write(saved, { hotbar = { "belt", "nope" }, told = { "travel" }, floor = 2 })
		expect(saved).toEqual({ hotbar = { "belt" }, told = { "travel" }, floor = 2 })
	end)

	-- network.blink sends each id as string(..32), the told list as [..64] and the Build bar as [..16]: one id too long
	-- and nothing is saved, and a full told list would let a first-time note come back.
	it("has room for every note, tip and building id, and sends each whole", function()
		local count = 0
		for _, words in { Strings.notes, Strings.tips } :: { any } do
			for id in words do
				count += 1
				expect(Remembered.isSayable(id)).toBe(true)
				expect(#id <= 32).toBe(true)
			end
		end
		expect(count <= Remembered.MOST_TOLD).toBe(true)
		expect(Remembered.MOST_TOLD <= 64).toBe(true)
		expect(Remembered.MOST_SLOTS <= 16).toBe(true)
		for _, def in Content.buildings do
			expect(#def.id <= 32).toBe(true)
		end
	end)
end)
