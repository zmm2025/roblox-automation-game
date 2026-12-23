--!strict
-- The edges of small client helpers with no Roblox in them: what building costs, undo, footprints, lifts and bridges,
-- a few words, and the tools' grid.

local Content = require("../../../src/shared/content/Content")
local HudLayout = require("../../../src/client/ui/HudLayout")
local NoticeQueue = require("../../../src/client/state/NoticeQueue")
local Placement = require("../../../src/shared/sim/Placement")
local Prices = require("../../../src/shared/rules/Prices")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local History = place.load("src/client/build/History")
local Kinds = place.load("src/client/factory/Kinds")
local Layout = place.load("src/client/factory/Layout")
local Quote = place.load("src/client/build/Quote")
local Wording = place.load("src/client/ui/Wording")

local function pack(...: any): { any }
	return { ... }
end

describe("Quote", function()
	describe("isSold", function()
		it("sells every building on every layer", function()
			for _, def in Content.buildings do
				for floor = 1, #Content.floors do
					expect(Quote.isSold(def.id, floor)).toBe(true)
				end
			end
		end)

		it("doesn't sell a building priced by layer below the first layer or past the last", function()
			expect(Quote.isSold("drill", 0)).toBe(false)
			expect(Quote.isSold("drill", #Content.floors + 1)).toBe(false)
			expect(Quote.isSold("belt", #Content.floors + 1)).toBe(true)
		end)

		it("doesn't sell what isn't in the game, or the Core", function()
			expect(Quote.isSold("nothing", 1)).toBe(false)
			expect(Quote.isSold("core", 1)).toBe(false)
		end)

		it("prices nothing it doesn't sell", function()
			expect(Quote.place("drill", 0, {})).toBe(nil)
		end)
	end)

	describe("refund", function()
		it("pays back what Prices says, for the last of them", function()
			local owned = { drill = { [1] = 3 } }
			expect(Quote.refund({ typeId = "drill", floor = 1, tier = 2 }, owned)).toBe(Prices.refund("drill", 1, 3, 2))
		end)

		it("pays nothing back for what isn't sold there", function()
			expect(Quote.refund({ typeId = "drill", floor = 0, tier = 1 }, {})).toBe(0)
			expect(Quote.refund({ typeId = "nothing", floor = 1, tier = 1 }, {})).toBe(0)
		end)
	end)

	describe("group", function()
		it("puts every building in one of the Build bar's groups", function()
			local groups = {}
			for _, def in Content.buildings do
				groups[def.id] = Quote.group(def.id)
			end
			expect(groups.drill).toBe("production")
			expect(groups.forge).toBe("production")
			expect(groups.cash_portal).toBe("special")
			expect(groups.generator).toBe("special")
			for _, id in { "belt", "bridge", "splitter", "sorter", "lift", "tube_in", "tube_out" } do
				expect(groups[id]).toBe("logistics")
			end
		end)

		it("calls what it doesn't know logistics", function()
			expect(Quote.group("nothing")).toBe("logistics")
		end)
	end)
end)

describe("History", function()
	local function step(name: string): any
		return { { kind = "Place", after = { id = 0, typeId = name } } }
	end

	it("starts empty, and pops nothing then", function()
		local history = History.new(3)
		expect(history:count()).toBe(0)
		expect(history:pop()).toBe(nil)
		expect(history:count()).toBe(0)
	end)

	it("gives back the last step first", function()
		local history = History.new(3)
		history:push(step("a"))
		history:push(step("b"))
		expect(history:pop()[1].after.typeId).toBe("b")
		expect(history:pop()[1].after.typeId).toBe("a")
	end)

	it("keeps exactly as many as it may, and forgets the oldest past that", function()
		local history = History.new(3)
		for _, name in { "a", "b", "c" } do
			history:push(step(name))
		end
		expect(history:count()).toBe(3)
		history:push(step("d"))
		expect(history:count()).toBe(3)
		local left = {}
		while history:count() > 0 do
			table.insert(left, history:pop()[1].after.typeId)
		end
		expect(left).toEqual({ "d", "c", "b" })
	end)

	it("keeps only the newest when it may keep one", function()
		local history = History.new(1)
		history:push(step("a"))
		history:push(step("b"))
		expect(history:count()).toBe(1)
		expect(history:pop()[1].after.typeId).toBe("b")
	end)
end)

describe("Kinds.size", function()
	it("turns a footprint with the building", function()
		expect(pack(Kinds.size("assembler", 1))).toEqual({ 3, 3 })
		expect(pack(Kinds.size("belt", 3))).toEqual({ 1, 1 })
	end)

	it("is the Core's for anything that isn't a building", function()
		expect(pack(Kinds.size("core", 0))).toEqual({ Content.core.width, Content.core.depth })
		expect(pack(Kinds.size("nothing", 1))).toEqual({ Content.core.width, Content.core.depth })
	end)
end)

describe("Layout", function()
	it("puts a lift's other end on the same floor the simulation does", function()
		for config = 0, 3 do
			local lift = { typeId = "lift", floor = 3, x = 0, z = 0, rot = 0, tier = 1, config = config }
			expect(Layout.liftFloor(lift)).toBe(Placement.liftFloor(3, config))
		end
	end)

	it("crosses a bridge to the right of its belt until the simulation says otherwise", function()
		local bridge = { typeId = "bridge", floor = 1, x = 4, z = 4, rot = 3, tier = 1, config = 0 }
		local unknown = {
			crossing = function()
				return nil
			end,
		}
		expect(Layout.crossing(unknown, bridge)).toBe(0)
		local known = {
			crossing = function()
				return 2
			end,
		}
		expect(Layout.crossing(known, bridge)).toBe(2)
	end)
end)

describe("Wording", function()
	it("says one Spark, and Sparks for any other count", function()
		expect(Wording.sparks(1)).toBe("+1 Spark")
		expect(Wording.sparks(0)).toBe("+0 Sparks")
		expect(Wording.sparks(2)).toBe("+2 Sparks")
	end)

	it("names a layer by its number", function()
		expect(Wording.layer(1)).toBe("Layer 1")
		expect(Wording.layer(#Content.floors)).toBe(`Layer {#Content.floors}`)
	end)
end)

describe("NoticeQueue.urgent", function()
	it("is urgent only for a warning", function()
		expect(NoticeQueue.urgent({ tone = "warning" })).toBe(true)
		for _, tone in { "info", "success", "reward", "" } do
			expect(NoticeQueue.urgent({ tone = tone })).toBe(false)
		end
	end)
end)

describe("HudLayout's tools", function()
	it("go on the left by touch or on a phone, and in the corner otherwise", function()
		expect(HudLayout.toolsLeft(false, false)).toBe(false)
		expect(HudLayout.toolsLeft(true, false)).toBe(true)
		expect(HudLayout.toolsLeft(false, true)).toBe(true)
		expect(HudLayout.toolsLeft(true, true)).toBe(true)
	end)

	it("have a grid with room for every tool and no empty row", function()
		for _, compact in { false, true } do
			for _, touch in { false, true } do
				local count = if touch then HudLayout.TOOLS.touch else HudLayout.TOOLS.mouse
				local columns = HudLayout.toolColumns(compact, touch)
				local rows = math.ceil(count / columns)
				expect(columns * rows >= count and columns * (rows - 1) < count).toBe(true)
				local width, height = HudLayout.toolsSize(compact, touch)
				local bar = HudLayout.of(compact).bar
				expect(width).toBe(bar.tool * columns + bar.toolGap * (columns - 1))
				expect(height).toBe((bar.tool + bar.keyRoom) * rows)
			end
		end
	end)
end)
