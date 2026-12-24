--!strict
-- The rest of build mode's planning: which way buildings face, where they fit, what they cost and how they're undone.

local harness = require("../../harness")
local kit = require("./kit")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Feeds = place.load("src/client/build/Feeds")
local History = place.load("src/client/build/History")
local Orient = place.load("src/client/build/Orient")
local Placement = place.load("src/shared/sim/Placement")
local Preview = place.load("src/client/build/Preview")
local Prices = place.load("src/shared/rules/Prices")
local Quote = place.load("src/client/build/Quote")
local Reasons = place.load("src/client/build/Reasons")
local Spot = place.load("src/client/build/Spot")
local Strings = place.load("src/shared/content/Strings")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = kit.N, kit.E, kit.S, kit.W

describe("Preview", function()
	it("shows what commands will do, without doing it", function()
		local world = kit.world({ { "belt", 4, 4, E }, { "belt", 5, 4, E } })
		local id = world:buildingAt(1, 1, 5, 4).id
		local preview = Preview.new(world, 1)
		preview:run({ kind = "Place", typeId = "forge", floor = 1, x = 7, z = 4, rot = S })
		preview:run({ kind = "Move", id = id, floor = 1, x = 5, z = 9, rot = N })
		preview:run({ kind = "SetTier", id = id, tier = 2 })

		expect(preview:at(1, 8, 5).typeId).toBe("forge")
		expect(preview:at(1, 5, 4)).toBe(nil)
		expect(preview:at(1, 5, 9).tier).toBe(2)
		expect(preview:owned()).toEqual({ belt = { 2 }, forge = { 1 } })
		expect(Placement.canPlace(preview.placement, "belt", 1, 8, 5, 0)).toBe(false)
		expect(Placement.canPlace(preview.placement, "belt", 1, 5, 4, 0)).toBe(true)

		expect(world:buildingAt(1, 1, 7, 4)).toBe(nil)
		expect(world:buildingAt(1, 1, 5, 4).rot).toBe(E)
		expect(world:buildingAt(1, 1, 5, 4).tier).toBe(1)
	end)

	it("covers both floors of a lift", function()
		local preview = kit.preview({})
		preview:run({ kind = "Place", typeId = "lift", floor = 1, x = 7, z = 4, rot = S, config = 0 })
		expect(preview:at(2, 7, 4).typeId).toBe("lift")
		expect(preview:at(3, 7, 4)).toBe(nil)
	end)

	it("takes things away", function()
		local preview = kit.preview({ { "drill", 11, 17, S } })
		preview:run({ kind = "Remove", id = preview:at(1, 11, 17).id })
		expect(preview:at(1, 12, 18)).toBe(nil)
		expect(preview:owned()).toEqual({})
	end)
end)

describe("Orient", function()
	it("carries a belt on from what feeds it", function()
		local preview = kit.preview({ { "belt", 5, 5, E }, { "drill", 11, 17, S } })
		expect(Orient.best(preview, "belt", 1, 6, 5, N)).toBe(E)
		expect(Orient.best(preview, "splitter", 1, 6, 5, N)).toBe(E)
		expect(Orient.best(preview, "belt", 1, 12, 19, W)).toBe(S)
		expect(Orient.best(preview, "belt", 1, 2, 2, W)).toBe(W)
	end)

	it("turns a drill to the Core, or a belt that's nearer", function()
		local empty = kit.preview({})
		for _, node in { { 11, 17, S }, { 11, 5, S }, { 16, 16, S } } do
			expect(Orient.best(empty, "drill", 1, node[1], node[2], N)).toBe(node[3])
		end
		local beside = kit.preview({ { "belt", 14, 17, S }, { "belt", 14, 18, S } })
		expect(Orient.best(beside, "drill", 1, 11, 17, S)).toBe(E)
		local touching = kit.preview({ { "belt", 10, 17, N }, { "belt", 10, 16, N } })
		expect(Orient.best(touching, "drill", 1, 11, 17, S)).toBe(W)
	end)

	it("doesn't join a drill to a line that ends at a machine that can't use its ore", function()
		local toForge = kit.preview({ { "belt", 10, 17, N }, { "belt", 10, 16, N }, { "forge", 9, 14, N } })
		expect(Orient.best(toForge, "drill", 1, 11, 17, S)).toBe(W)
		local toCracker = kit.preview({ { "belt", 10, 17, N }, { "belt", 10, 16, N }, { "cracker", 9, 14, N } })
		expect(Orient.best(toCracker, "drill", 1, 11, 17, S)).never.toBe(W)
	end)

	it("turns a machine's front away from the belt that feeds it", function()
		for rot, feeder in { [E] = { 9, 10, E }, [W] = { 12, 10, W }, [S] = { 10, 9, S }, [N] = { 10, 12, N } } do
			local preview = kit.preview({ { "belt", feeder[1], feeder[2], feeder[3] } })
			for current = 0, 3 do
				expect(Orient.best(preview, "forge", 1, 10, 10, current)).toBe(rot)
			end
		end
	end)

	it("turns a machine's front to a belt that leads away", function()
		local preview = kit.preview({ { "belt", 12, 13, S }, { "belt", 9, 13, E } })
		expect(Orient.best(preview, "forge", 1, 10, 13, N)).toBe(E)
		expect(Orient.best(kit.preview({ { "belt", 10, 15, S } }), "forge", 1, 10, 13, N)).toBe(S)
	end)

	it("leaves it alone with nothing to go by", function()
		for rot = 0, 3 do
			expect(Orient.best(kit.preview({}), "forge", 1, 8, 12, rot)).toBe(rot)
		end
	end)
end)

describe("Feeds", function()
	it("knows what each machine and the Generator take", function()
		expect(Feeds.takes("forge", "sunstone_ore")).toBe(true)
		expect(Feeds.takes("forge", "geode")).toBe(false)
		expect(Feeds.takes("cracker", "geode")).toBe(true)
		expect(Feeds.takes("generator", "magma_cell")).toBe(true)
		expect(Feeds.takes("generator", "sunstone_ore")).toBe(false)
		expect(Feeds.takes("cash_portal", "geode")).toBe(true)
	end)

	it("counts what goes to a machine that can't use it, following items through the machines on the way", function()
		expect(Feeds.clashes(kit.preview({ { "drill", 11, 17, S }, { "forge", 11, 19, S } }), 1)).toBe(0)
		expect(Feeds.clashes(kit.preview({ { "drill", 11, 17, S }, { "cracker", 11, 19, S } }), 1) > 0).toBe(true)
		local barsToCracker = kit.preview({ { "drill", 16, 16, S }, { "forge", 16, 18, S }, { "cracker", 16, 20, S } })
		expect(Feeds.clashes(barsToCracker, 1) > 0).toBe(true)
	end)
end)

describe("Spot", function()
	it("gives the reasons of the rules", function()
		local preview = kit.preview({ { "forge", 5, 5, N } })
		local function reason(...): string
			return select(2, Spot.check(preview, ...))
		end
		expect(reason("forge", 1, 8, 8, 0)).toBe("Ok")
		expect(reason("forge", 1, 6, 6, 0)).toBe("Occupied")
		expect(reason("forge", 1, 12, 18, 0)).toBe("OnNode")
		expect(reason("drill", 1, 8, 8, 0)).toBe("NotOnNode")
		expect(reason("drill", 1, 11, 17, 0)).toBe("Ok")
		expect(reason("belt", 1, 0, 23, 0)).toBe("Blocked")
		expect(reason("belt", 4, 5, 5, 0)).toBe("FloorLocked")
		expect(reason("forge", 1, 23, 5, 0)).toBe("OutOfBounds")
		expect(reason("forge", 1, 5, 5, 1, 0, preview:at(1, 5, 5).id)).toBe("Ok")
	end)

	it("puts machines on top of belts, and drills and belts not", function()
		local preview = kit.preview({ { "belt", 5, 5, E }, { "belt", 6, 5, E } })
		local ok, _, replaced = Spot.check(preview, "forge", 1, 5, 4, E)
		expect(ok).toBe(true)
		expect(#replaced).toBe(2)
		expect(#select(3, Spot.check(preview, "splitter", 1, 5, 5, E))).toBe(1)
		expect((Spot.check(preview, "belt", 1, 5, 5, N))).toBe(false)
		-- They are still there afterwards.
		expect(preview:at(1, 5, 5).typeId).toBe("belt")
	end)

	it("leaves belts alone when the machine wouldn't fit anyway", function()
		local preview = kit.preview({ { "belt", 5, 5, E }, { "splitter", 6, 5, E } })
		local ok, reason, replaced = Spot.check(preview, "forge", 1, 5, 4, E)
		expect(ok).toBe(false)
		expect(reason).toBe("Occupied")
		expect(replaced).toEqual({})
	end)

	it("snaps drills to a node nearby", function()
		local preview = kit.preview({ { "drill", 11, 17, S } })
		local function under(x: number, z: number): { number }
			return { Spot.under(preview, "drill", 1, x, z, 0) }
		end
		expect(under(7.2, 18.9)).toEqual({ 6, 16 })
		expect(under(4.1, 14.5)).toEqual({ 6, 16 })
		-- A taken one, with no free one nearby.
		expect(under(12.3, 19.2)).toEqual({ 11, 17 })
		expect(under(1.5, 2.5)).toEqual({ 1, 2 })
	end)

	it("centres a building on the pointer, inside the floor", function()
		local preview = kit.preview({})
		expect({ Spot.under(preview, "belt", 1, 5.9, 5.1, 0) }).toEqual({ 5, 5 })
		expect({ Spot.under(preview, "forge", 1, 5.9, 5.1, 0) }).toEqual({ 5, 4 })
		expect({ Spot.under(preview, "assembler", 1, 5.9, 5.1, 0) }).toEqual({ 4, 4 })
		expect({ Spot.under(preview, "assembler", 1, 23.9, 0.1, 0) }).toEqual({ 21, 0 })
	end)

	it("finds what is in a box, once each", function()
		local preview = kit.preview({ { "forge", 5, 5, N }, { "belt", 8, 5, N }, { "belt", 9, 9, N } })
		expect(#Spot.inside(preview, 1, 8, 6, 6, 4)).toBe(2)
		expect(#Spot.inside(preview, 1, 9, 23, 14, 20)).toBe(0)
	end)
end)

describe("Quote", function()
	it("adds up like the rules do", function()
		local preview = kit.preview({ { "drill", 11, 17, S } })
		local drill = { kind = "Place", typeId = "drill", floor = 1, x = 6, z = 16, rot = S }
		local another = table.clone(drill)
		another.x = 16
		local expected = Prices.placeAll({ drill, another }, { drill = { 1 } })
		expect(Quote.run(preview, { drill, another })).toBe(expected)
	end)

	it("pays back what removing pays back", function()
		local preview = kit.preview({ { "drill", 11, 17, S }, { "drill", 6, 16, E, 2 }, { "forge", 5, 5, N } })
		local commands = {}
		local buildings = {}
		for _, at in { { 11, 17 }, { 6, 16 }, { 5, 5 } } do
			local building = preview:at(1, at[1], at[2])
			table.insert(buildings, building)
			table.insert(commands, { kind = "Remove", id = building.id })
		end
		local expected = Prices.refundAll(buildings, { drill = { 2 }, forge = { 1 } })
		expect(Quote.run(preview, commands)).toBe(-expected)
	end)

	it("charges for upgrades, and nothing for moving within a floor", function()
		local preview = kit.preview({ { "forge", 5, 5, N } })
		local id = preview:at(1, 5, 5).id
		expect(Quote.upgrade(preview:building(id))).toBe(Prices.upgrade("forge", 1, 2))
		expect(Quote.run(preview, { { kind = "SetTier", id = id, tier = 2 } })).toBe(Prices.upgrade("forge", 1, 2))
		expect(Quote.run(preview, { { kind = "Move", id = id, floor = 1, x = 8, z = 8, rot = N } })).toBe(0)
	end)

	it("charges the difference for moving to another floor", function()
		local preview = kit.preview({ { "drill", 11, 17, S } })
		local id = preview:at(1, 11, 17).id
		local expected = Prices.move({ typeId = "drill", floor = 1 }, 2, { drill = { 1 } })
		expect(Quote.run(preview, { { kind = "Move", id = id, floor = 2, x = 11, z = 16, rot = S } })).toBe(expected)
	end)

	it("knows what isn't for sale", function()
		expect(Quote.place("drill", 3, {})).toBe(Prices.place("drill", 3, 0))
		expect(Quote.place("drill", 6, {})).toBe(Prices.place("drill", 6, 0))
		expect(Quote.place("drill", 7, {})).toBe(nil)
		expect(Quote.place("core", 1, {})).toBe(nil)
	end)

	it("offers everything that has a price and a model, in the order it's unlocked", function()
		local offered: { [string]: boolean } = {}
		for _, id in Quote.parts do
			offered[id] = true
		end
		for _, def in Content.buildings do
			expect(offered[def.id] == true).toBe(def.outline ~= true)
		end
		expect(Quote.parts[1]).toBe("drill")
		expect(Quote.parts[2]).toBe("belt")
		expect(Quote.parts[3]).toBe("forge")
	end)

	it("fills the hotbar with what is unlocked, then what is next", function()
		local pins = Quote.pins({ buildings = { drill = true, belt = true }, tiers = {}, levels = {} })
		expect(#pins).toBe(Quote.PINS)
		expect(pins[1]).toBe("drill")
		expect(pins[3]).toBe("forge")
	end)

	-- Unlocks one building at a time, in the order the quests give them, with the hotbar carried over from each unlock
	-- to the next as the game does. Reads the order from the quests, so it holds whatever order they unlock in.
	it("keeps every building in the slot it got, and sends later unlocks to More once the row is full", function()
		local order: { string } = {}
		for _, quests in Content.quests do
			for _, quest in quests do
				for _, unlock in quest.unlocks do
					if
						unlock.kind == "building"
						and table.find(Quote.parts, unlock.id)
						and not table.find(order, unlock.id)
					then
						table.insert(order, unlock.id)
					end
				end
			end
		end
		expect(#order > Quote.PINS).toBe(true)
		local buildings: { [string]: boolean } = {}
		local slots: { [string]: number } = {}
		local pins = Quote.pins({ buildings = buildings, tiers = {}, levels = {} })
		local filled = 0
		for _, id in order do
			buildings[id] = true
			pins = Quote.pins({ buildings = buildings, tiers = {}, levels = {} }, pins)
			for had, slot in slots do
				expect(pins[slot]).toBe(had)
			end
			if filled < Quote.PINS then
				filled += 1
				local at = table.find(pins, id)
				expect(at ~= nil).toBe(true)
				slots[id] = at :: number
			else
				-- In More, not on the row.
				expect(table.find(pins, id)).toBe(nil)
			end
		end
	end)

	it("never moves a building already on the row for one unlocked out of order", function()
		local unlocks: any = { buildings = {}, tiers = {}, levels = {} }
		for i = 1, Quote.PINS do
			unlocks.buildings[Quote.parts[i]] = true
		end
		local before = Quote.pins(unlocks)
		unlocks.buildings[Quote.parts[Quote.PINS + 1]] = true
		local after = Quote.pins(unlocks, before)
		expect(after).toEqual(before)
		-- Taking one away frees its slot for the next, and leaves the rest where they were.
		unlocks.buildings[Quote.parts[2]] = nil
		local freed = Quote.pins(unlocks, after)
		expect(freed[2]).toBe(Quote.parts[Quote.PINS + 1])
		expect(freed[1]).toBe(before[1])
		expect(freed[3]).toBe(before[3])
	end)

	-- A building unlocked out of turn took a slot of its own; after rejoining the row comes back the same.
	it("lays the row out as it was last visit", function()
		local unlocks: any = { buildings = {}, tiers = {}, levels = {} }
		for i = 1, 3 do
			unlocks.buildings[Quote.parts[i]] = true
		end
		local outOfTurn = Quote.parts[6]
		local row = Quote.pins(unlocks)
		unlocks.buildings[outOfTurn] = true
		row = Quote.pins(unlocks, row)
		unlocks.buildings[Quote.parts[4]] = true
		row = Quote.pins(unlocks, row)
		-- A fresh visit with the same unlocks lays them out in unlock order.
		local fresh = Quote.pins(unlocks)
		expect(fresh).never.toEqual(row)
		-- With last visit's row, it's the same row.
		expect(Quote.pins(unlocks, nil, row)).toEqual(row)
		-- What has a slot this visit keeps it over last visit's row.
		expect(Quote.pins(unlocks, fresh, row)).toEqual(fresh)
		-- A building locked again leaves its old slot to the next one, as in a visit.
		unlocks.buildings[outOfTurn] = nil
		local after = Quote.pins(unlocks, nil, row)
		expect(table.find(after, outOfTurn) == nil or table.find(after, outOfTurn) > 4).toBe(true)
		expect(after[1]).toBe(row[1])
	end)

	it("places belts, and what goes with them, at the Mk that Belt Speed gives", function()
		local unlocks: any = { buildings = {}, tiers = {}, levels = { belt_speed = 2 } }
		expect(Quote.tierFor(unlocks, "belt")).toBe(2)
		expect(Quote.tierFor(unlocks, "lift")).toBe(2)
		expect(Quote.tierFor(unlocks, "forge")).toBe(1)
		unlocks.levels = {}
		expect(Quote.tierFor(unlocks, "belt")).toBe(1)
	end)

	it("only upgrades belts in the shop", function()
		expect(Quote.upgrade({ typeId = "belt", floor = 1, tier = 1 })).toBe(nil)
		expect(Quote.upgrade({ typeId = "drill", floor = 1, tier = 1 })).toBe(Prices.upgrade("drill", 1, 2))
		expect(Quote.upgrade({ typeId = "drill", floor = 1, tier = 3 })).toBe(nil)
	end)

	it("goes by the belt's Mks for what shares them", function()
		local unlocks =
			{ buildings = { belt = true, splitter = true, forge = true }, tiers = { belt = 2 }, levels = {} }
		expect(Quote.isUnlocked(unlocks, "belt", 2)).toBe(true)
		expect(Quote.isUnlocked(unlocks, "splitter", 2)).toBe(true)
		expect(Quote.isUnlocked(unlocks, "splitter", 3)).toBe(false)
		expect(Quote.isUnlocked(unlocks, "bridge", 1)).toBe(false)
		expect(Quote.isUnlocked(unlocks, "forge", 2)).toBe(false)
	end)
end)

describe("Reasons", function()
	it("has its own words for everything a player can run into", function()
		for _, reason in
			{
				"Occupied",
				"Blocked",
				"OutOfBounds",
				"OnNode",
				"NotOnNode",
				"FloorLocked",
				"FloorFull",
				"NotUnlocked",
				"CannotAfford",
				"BridgeLocked",
				"OutputSide",
				"BeltSpeed",
				"UnknownBuilding",
				"RateLimited",
			}
		do
			expect(Reasons.text(reason)).never.toBe(Strings.errors.generic)
		end
		expect(Reasons.text("NotOnNode")).toBe("Needs an ore rock")
		expect(Reasons.text("CannotAfford")).toBe("Not enough cash")
		expect(Reasons.text("Something new")).toBe(Strings.errors.generic)
	end)
end)

describe("History", function()
	-- Does something, undoes it, and checks that the plot is back as it was.
	local function roundTrip(entries: kit.Entries, make: (world: any) -> { any })
		local world = kit.world(entries)
		local before = kit.built(world)
		local commands = make(world)
		local step = History.run(Preview.new(world, 1), commands)
		kit.apply(world, commands)
		expect(kit.built(world)).never.toEqual(before)
		kit.apply(world, History.undo(step, Preview.new(world, 1)))
		expect(kit.built(world)).toEqual(before)
	end
	local function idAt(world: any, x: number, z: number): number
		return world:buildingAt(1, 1, x, z).id
	end

	it("undoes placing", function()
		roundTrip({}, function()
			return {
				{ kind = "Place", typeId = "belt", floor = 1, x = 4, z = 4, rot = E },
				{ kind = "Place", typeId = "forge", floor = 1, x = 5, z = 4, rot = E },
			}
		end)
	end)

	it("undoes removing, with the Mk", function()
		roundTrip({ { "forge", 5, 5, W, 2 }, { "belt", 8, 8, N } }, function(world)
			return { { kind = "Remove", id = idAt(world, 5, 5) }, { kind = "Remove", id = idAt(world, 8, 8) } }
		end)
	end)

	it("undoes moving and turning", function()
		roundTrip({ { "forge", 5, 5, W, 2 } }, function(world)
			return { { kind = "Move", id = idAt(world, 5, 5), floor = 2, x = 8, z = 8, rot = N } }
		end)
		roundTrip({ { "belt", 5, 5, W } }, function(world)
			return { { kind = "Move", id = idAt(world, 5, 5), floor = 1, x = 5, z = 5, rot = N } }
		end)
	end)

	it("undoes upgrading", function()
		roundTrip({ { "forge", 5, 5, W } }, function(world)
			return { { kind = "SetTier", id = idAt(world, 5, 5), tier = 2 } }
		end)
	end)

	it("puts a paused machine back paused, with its Level", function()
		local world = kit.world({ { "forge", 5, 5, W, 2 }, { "forge", 8, 5, W } })
		kit.apply(world, { { kind = "Pause", id = idAt(world, 5, 5), paused = true } })
		local commands = { { kind = "Remove", id = idAt(world, 5, 5) } }
		local step = History.run(Preview.new(world, 1), commands)
		kit.apply(world, commands)
		kit.apply(world, History.undo(step, Preview.new(world, 1)))
		local back = world:buildingAt(1, 1, 5, 5)
		expect(back.paused).toBe(true)
		expect(back.tier).toBe(2)
		expect(world:buildingAt(1, 1, 8, 5).paused).toBe(false)
	end)

	it("puts back a run that was dragged away with only the paused ones paused", function()
		local world = kit.world({
			{ "drill", 11, 17, S, 2 },
			{ "belt", 12, 19, S },
			{ "forge", 11, 20, S },
			{ "forge", 5, 5, W },
		})
		kit.apply(world, {
			{ kind = "Pause", id = idAt(world, 11, 17), paused = true },
			{ kind = "Pause", id = idAt(world, 5, 5), paused = true },
		})
		local before = world:layout(1)
		local commands = {}
		for _, at in { { 11, 17 }, { 12, 19 }, { 11, 20 }, { 5, 5 } } do
			table.insert(commands, { kind = "Remove", id = idAt(world, at[1], at[2]) })
		end
		local step = History.run(Preview.new(world, 1), commands)
		kit.apply(world, commands)
		expect(#world:layout(1)).toBe(0)
		kit.apply(world, History.undo(step, Preview.new(world, 1)))
		local function byPlace(a: any, b: any): boolean
			return a.z * 100 + a.x < b.z * 100 + b.x
		end
		local after = world:layout(1)
		table.sort(before, byPlace)
		table.sort(after, byPlace)
		expect(after).toEqual(before)
	end)

	it("keeps a pause that is still on its way to the server when the machine is removed", function()
		local world = kit.world({ { "forge", 5, 5, W } })
		local id = idAt(world, 5, 5)
		local preview = Preview.new(world, 1)
		preview:run({ kind = "Pause", id = id, paused = true })
		local step = History.run(preview, { { kind = "Remove", id = id } })
		kit.apply(world, { { kind = "Pause", id = id, paused = true }, { kind = "Remove", id = id } })
		kit.apply(world, History.undo(step, Preview.new(world, 1)))
		expect(world:buildingAt(1, 1, 5, 5).paused).toBe(true)
	end)

	it("puts a machine back paused when it is removed with its upgrade or its own undo still on the way", function()
		local world = kit.world({ { "forge", 5, 5, W } })
		local id = idAt(world, 5, 5)
		kit.apply(world, { { kind = "Pause", id = id, paused = true } })
		local upgraded = Preview.new(world, 1)
		upgraded:run({ kind = "SetTier", id = id, tier = 2 })
		local step = History.run(upgraded, { { kind = "Remove", id = id } })
		local back = History.undo(step, upgraded)
		expect(back[1].tier).toBe(2)
		expect(back[1].paused).toBe(true)

		local placed = Preview.new(world, 1)
		local forge = placed:run({ kind = "Place", typeId = "forge", floor = 1, x = 8, z = 5, rot = W, paused = true })
		step = History.run(placed, { { kind = "Remove", id = forge.id } })
		expect(History.undo(step, placed)[1].paused).toBe(true)
	end)

	it("undoes an upgrade without changing whether the machine is paused now", function()
		for _, paused in { true, false } do
			local world = kit.world({ { "forge", 5, 5, W } })
			kit.apply(world, { { kind = "Pause", id = idAt(world, 5, 5), paused = not paused } })
			local commands = { { kind = "SetTier", id = idAt(world, 5, 5), tier = 2 } }
			local step = History.run(Preview.new(world, 1), commands)
			kit.apply(world, commands)
			kit.apply(world, { { kind = "Pause", id = idAt(world, 5, 5), paused = paused } })
			kit.apply(world, History.undo(step, Preview.new(world, 1)))
			expect(world:buildingAt(1, 1, 5, 5).tier).toBe(1)
			expect(world:buildingAt(1, 1, 5, 5).paused).toBe(paused)
		end
	end)

	it("puts back a belt that a bridge took the place of", function()
		roundTrip({ { "belt", 5, 5, E, 2 } }, function(world)
			return {
				{ kind = "Place", typeId = "belt", floor = 1, x = 5, z = 4, rot = S },
				{ kind = "Remove", id = idAt(world, 5, 5) },
				{ kind = "Place", typeId = "bridge", floor = 1, x = 5, z = 5, rot = E, tier = 2 },
			}
		end)
	end)

	it("undoes step by step after things have been put back with new ids", function()
		local world = kit.world({})
		local history = History.new(20)
		local function run(commands: { any })
			history:push(History.run(Preview.new(world, 1), commands))
			kit.apply(world, commands)
		end
		local function undo()
			kit.apply(world, History.undo(history:pop(), Preview.new(world, 1)))
		end
		run({ { kind = "Place", typeId = "forge", floor = 1, x = 5, z = 5, rot = E } })
		run({ { kind = "Move", id = idAt(world, 5, 5), floor = 1, x = 8, z = 8, rot = E } })
		run({ { kind = "Remove", id = idAt(world, 8, 8) } })
		undo()
		expect(kit.built(world)).toEqual({ "forge 1 8 8 1 1" })
		undo()
		expect(kit.built(world)).toEqual({ "forge 1 5 5 1 1" })
		undo()
		expect(kit.built(world)).toEqual({})
		expect(history:pop()).toBe(nil)
	end)

	it("leaves out what has changed since", function()
		local world = kit.world({})
		local commands = {
			{ kind = "Place", typeId = "belt", floor = 1, x = 4, z = 4, rot = E },
			{ kind = "Place", typeId = "belt", floor = 1, x = 5, z = 4, rot = E },
		}
		local step = History.run(Preview.new(world, 1), commands)
		kit.apply(world, commands)
		kit.apply(world, { { kind = "Remove", id = idAt(world, 4, 4) } })
		kit.apply(world, { { kind = "Place", typeId = "forge", floor = 1, x = 3, z = 3, rot = E } })
		expect(#History.undo(step, Preview.new(world, 1))).toBe(1)
	end)

	it("forgets the oldest past its limit", function()
		local history = History.new(3)
		for _ = 1, 5 do
			history:push({})
		end
		expect(history:count()).toBe(3)
	end)
end)
