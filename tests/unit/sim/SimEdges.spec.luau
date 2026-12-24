--!strict
-- The edges of the simulation: grid geometry, where things may go, compiling content, the commands a client can send
-- with anything in them, and snapshots.

local Catalog = require("../../../src/shared/sim/Catalog")
local Grid = require("../../../src/shared/sim/Grid")
local Model = require("../../../src/shared/sim/Model")
local Placement = require("../../../src/shared/sim/Placement")
local Sim = require("../../../src/shared/sim/Sim")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local N, E, S = simkit.N, simkit.E, simkit.S
local put = simkit.put
local NODES = { { x = 2, z = 9, item = "ore" } }

local function pack(...: any): { any }
	return { ... }
end

-- A list of anything, which a table literal of mixed types can't be.
local function list(...: any): { any }
	return { ... }
end

describe("Grid", function()
	it("gives every cell its own key, from 1 to the last, and back", function()
		local seen: { [number]: boolean } = {}
		for z = 0, Grid.SIZE - 1 do
			for x = 0, Grid.SIZE - 1 do
				local key = Grid.cell(x, z)
				expect(key >= 1 and key <= Grid.CELLS).toBe(true)
				expect(seen[key]).toBe(nil)
				seen[key] = true
				expect(pack(Grid.at(key))).toEqual({ x, z })
			end
		end
		expect(Grid.cell(0, 0)).toBe(1)
		expect(Grid.cell(Grid.SIZE - 1, Grid.SIZE - 1)).toBe(Grid.CELLS)
	end)

	it("is in bounds at every corner, and out one past each edge", function()
		local last = Grid.SIZE - 1
		for _, cell in { { 0, 0 }, { last, 0 }, { 0, last }, { last, last } } do
			expect(Grid.inBounds(cell[1], cell[2])).toBe(true)
		end
		for _, cell in { { -1, 0 }, { 0, -1 }, { Grid.SIZE, 0 }, { 0, Grid.SIZE } } do
			expect(Grid.inBounds(cell[1], cell[2])).toBe(false)
		end
	end)

	it("turns each direction to face the other way", function()
		expect({ Grid.opposite(0), Grid.opposite(1), Grid.opposite(2), Grid.opposite(3) }).toEqual({ 2, 3, 0, 1 })
	end)

	it("swaps a footprint's sides when it is turned a quarter", function()
		expect(pack(Grid.size(3, 2, 0))).toEqual({ 3, 2 })
		expect(pack(Grid.size(3, 2, 1))).toEqual({ 2, 3 })
		expect(pack(Grid.size(3, 2, 2))).toEqual({ 3, 2 })
		expect(pack(Grid.size(3, 2, 3))).toEqual({ 2, 3 })
	end)

	it("keeps every cell of a turned footprint inside it, once each", function()
		for rot = 0, 3 do
			local width, depth = Grid.size(3, 2, rot)
			local seen: { [string]: boolean } = {}
			for z = 0, 1 do
				for x = 0, 2 do
					local rx, rz = Grid.rotate(3, 2, x, z, rot)
					expect(rx >= 0 and rx < width and rz >= 0 and rz < depth).toBe(true)
					expect(seen[`{rx},{rz}`]).toBe(nil)
					seen[`{rx},{rz}`] = true
				end
			end
		end
	end)

	it("leaves a cell where it is unturned, and moves the corner as a clock's hand goes", function()
		expect(pack(Grid.rotate(2, 2, 0, 0, 0))).toEqual({ 0, 0 })
		expect(pack(Grid.rotate(2, 2, 0, 0, 1))).toEqual({ 1, 0 })
		expect(pack(Grid.rotate(2, 2, 0, 0, 2))).toEqual({ 1, 1 })
		expect(pack(Grid.rotate(2, 2, 0, 0, 3))).toEqual({ 0, 1 })
	end)
end)

describe("Placement", function()
	local function view(floors: number?): Placement.View
		local world = simkit.world(simkit.content(NODES, 3), { put("belt", 5, 5, N) })
		local placement = world:placement(1)
		if floors then
			placement = table.clone(placement)
			placement.floors = floors
		end
		return placement
	end

	describe("at", function()
		it("finds what is on a cell, and nothing on an empty one", function()
			local placement = view()
			expect(Placement.at(placement, 1, 5, 5) ~= nil).toBe(true)
			expect(Placement.at(placement, 1, 6, 5)).toBe(nil)
		end)

		it("finds nothing off the grid or on a floor that isn't there", function()
			local placement = view()
			expect(Placement.at(placement, 1, -1, 5)).toBe(nil)
			expect(Placement.at(placement, 1, Grid.SIZE, 5)).toBe(nil)
			expect(Placement.at(placement, 0, 5, 5)).toBe(nil)
			expect(Placement.at(placement, 99, 5, 5)).toBe(nil)
		end)
	end)

	describe("liftFloor", function()
		it("goes down for an even config and up for an odd one", function()
			expect(Placement.liftFloor(2, nil)).toBe(3)
			expect(Placement.liftFloor(2, 0)).toBe(3)
			expect(Placement.liftFloor(2, 1)).toBe(1)
			expect(Placement.liftFloor(2, 2)).toBe(3)
			expect(Placement.liftFloor(2, 3)).toBe(1)
		end)
	end)

	describe("canPlace", function()
		it("refuses a floor that isn't a whole number, or is below the first", function()
			local placement = view()
			expect(pack(Placement.canPlace(placement, "belt", 0 / 0, 1, 1, N))).toEqual(list(false, "FloorLocked"))
			expect(pack(Placement.canPlace(placement, "belt", 1.5, 1, 1, N))).toEqual(list(false, "FloorLocked"))
			expect(pack(Placement.canPlace(placement, "belt", 0, 1, 1, N))).toEqual(list(false, "FloorLocked"))
		end)

		it("refuses a place or a turn that isn't a whole number", function()
			local placement = view()
			expect(pack(Placement.canPlace(placement, "belt", 1, 0.5, 1, N))).toEqual(list(false, "OutOfBounds"))
			expect(pack(Placement.canPlace(placement, "belt", 1, 1, math.huge, N))).toEqual(list(false, "OutOfBounds"))
			expect(pack(Placement.canPlace(placement, "belt", 1, 1, 1, 1.5))).toEqual(list(false, "BadRotation"))
			expect(pack(Placement.canPlace(placement, "belt", 1, 1, 1, 4))).toEqual(list(false, "BadRotation"))
			expect(pack(Placement.canPlace(placement, "belt", 1, 1, 1, -1))).toEqual(list(false, "BadRotation"))
		end)

		it("fits a footprint against the far edge, and not one cell over it", function()
			local placement = view()
			expect(pack(Placement.canPlace(placement, "forge", 1, Grid.SIZE - 2, 0, N))).toEqual(list(true, "Ok"))
			expect(pack(Placement.canPlace(placement, "forge", 1, Grid.SIZE - 1, 0, N))).toEqual(
				list(false, "OutOfBounds")
			)
			-- A 3 x 3 Crafter, turned, is still 3 x 3.
			expect(pack(Placement.canPlace(placement, "assembler", 1, Grid.SIZE - 3, 0, E))).toEqual(list(true, "Ok"))
		end)

		it("refuses a lift that would go above the first floor or below the last open one", function()
			local placement = view(2)
			expect(pack(Placement.canPlace(placement, "lift", 1, 3, 3, N, 1))).toEqual(list(false, "FloorLocked"))
			expect(pack(Placement.canPlace(placement, "lift", 2, 3, 3, N, 0))).toEqual(list(false, "FloorLocked"))
			expect(pack(Placement.canPlace(placement, "lift", 2, 3, 3, N, 1))).toEqual(list(true, "Ok"))
		end)

		it("refuses a lift whose other end is taken", function()
			local world = simkit.world(simkit.content(NODES, 2), { put("belt", 5, 5, N, { floor = 2 }) })
			expect(pack(Placement.canPlace(world:placement(1), "lift", 1, 5, 5, N, 0))).toEqual(list(false, "Occupied"))
		end)

		it("refuses a drill whose corner isn't the node's, even when it covers some of it", function()
			local placement = view()
			expect(pack(Placement.canPlace(placement, "drill", 1, 2, 9, N))).toEqual(list(true, "Ok"))
			expect(pack(Placement.canPlace(placement, "drill", 1, 3, 9, N))).toEqual(list(false, "NotOnNode"))
			expect(pack(Placement.canPlace(placement, "drill", 1, 1, 8, N))).toEqual(list(false, "NotOnNode"))
		end)
	end)

	describe("outputs", function()
		it("turns the front edge with the building", function()
			local forge = Catalog.of(simkit.content()).byId.forge
			expect(Placement.outputs(forge, 4, 4, N)).toEqual({ { x = 4, z = 4 }, { x = 5, z = 4 } })
			expect(Placement.outputs(forge, 4, 4, S)).toEqual({ { x = 5, z = 5 }, { x = 4, z = 5 } })
		end)
	end)
end)

describe("Catalog", function()
	local function broken(change: (content: any) -> ()): () -> ()
		return function()
			local content: any = simkit.content()
			change(content)
			Catalog.of(content)
		end
	end

	it("compiles each content table once", function()
		local content = simkit.content()
		expect(Catalog.of(content)).toBe(Catalog.of(content))
		expect(Catalog.of(simkit.content()) ~= Catalog.of(content)).toBe(true)
	end)

	it("refuses two items with one id", function()
		expect(broken(function(content)
			table.insert(content.items, { id = "ore", layer = 1, kind = "ore", value = 1 })
		end)).toThrow("two items are called ore")
	end)

	it("refuses a recipe for an item or a machine that isn't there", function()
		expect(broken(function(content)
			content.recipes[1].inputs[1].item = "nothing"
		end)).toThrow("no item is called nothing")
		expect(broken(function(content)
			content.recipes[1].machine = "nothing"
		end)).toThrow("no building is called nothing")
	end)

	it("refuses fuel that isn't an item", function()
		expect(broken(function(content)
			content.fuels.nothing = 5
		end)).toThrow("no item is called nothing")
	end)

	it("refuses a building with no tiers or more than four", function()
		expect(broken(function(content)
			content.buildings[1].tiers = {}
		end)).toThrow("needs 1 to 4 tiers")
		expect(broken(function(content)
			content.buildings[1].tiers = { {}, {}, {}, {}, {} }
		end)).toThrow("needs 1 to 4 tiers")
	end)

	it("refuses more than fifteen floors", function()
		expect(broken(function(content)
			for _ = 1, 13 do
				table.insert(content.floors, { nodes = {}, blocked = {} })
			end
		end)).toThrow("at most 15 floors")
	end)
end)

describe("commands", function()
	-- The reason a command was refused, or "Ok", and whether it changed a building.
	local function outcome(world: Sim.World, command: any): (string, boolean)
		world:drainStats(1)
		world:apply(1, command)
		world:step()
		local reason, changed = "Ok", false
		for _, event in world:drainStats(1).events do
			if event.kind == "Rejected" then
				reason = event.reason
			elseif event.kind == "Changed" then
				changed = true
			end
		end
		return reason, changed
	end

	local function world(): (Sim.World, { [string]: number })
		local made = simkit.world(simkit.content(NODES, 2), {
			put("belt", 5, 5, N),
			put("drill", 2, 9, S),
			put("forge", 8, 8, N),
			put("portal", 14, 14, N),
			put("tube_in", 6, 1, N),
			put("lift", 18, 3, N),
		})
		return made,
			{
				belt = simkit.id(made, 5, 5),
				drill = simkit.id(made, 2, 9),
				forge = simkit.id(made, 8, 8),
				portal = simkit.id(made, 14, 14),
				tube = simkit.id(made, 6, 1),
				lift = simkit.id(made, 18, 3),
			}
	end

	it("refuse what a client can send with anything in it, and change nothing", function()
		local made, id = world()
		local before = made:layout(1)
		for _, case in
			{
				{ "UnknownType", { kind = "Place", typeId = 5, floor = 1, x = 1, z = 1, rot = 0 } },
				{ "OutOfBounds", { kind = "Place", typeId = "belt", floor = 1, x = 1.5, z = 1, rot = 0 } },
				{ "BadRotation", { kind = "Move", id = id.belt, floor = 1, x = 1, z = 1, rot = 5 } },
				{ "FloorLocked", { kind = "Move", id = id.belt, floor = 0, x = 1, z = 1, rot = 0 } },
				{ "UnknownBuilding", { kind = "Remove", id = "1" } },
				{ "UnknownBuilding", { kind = "Remove", id = 0 } },
				{ "UnknownBuilding", { kind = "Configure", id = 99, config = 0 } },
				{ "BadConfig", { kind = "Configure", id = id.tube, config = 9 } },
				{ "BadConfig", { kind = "Configure", id = id.tube, filter = "ore" } },
				{ "BadConfig", { kind = "Place", typeId = "tube_out", floor = 1, x = 1, z = 1, rot = 0, config = 9 } },
				{ "BadCommand", { kind = "Pause", id = id.forge, paused = "yes" } },
				{ "UnknownBuilding", { kind = "Pause", id = id.portal, paused = true } },
				{ "UnknownBuilding", { kind = "Pause", id = id.belt, paused = true } },
				{ "UnknownBuilding", { kind = "Pause", id = 99, paused = true } },
				{ "BadCommand", { kind = "ClearBelt", id = id.belt, whole = 1 } },
				{ "UnknownBuilding", { kind = "ClearBelt", id = id.forge, whole = true } },
				{ "UnknownBuilding", { kind = "ClearBelt", id = 99, whole = false } },
				{ "BadCommand", { kind = "Boost", buildingIds = id.drill, permille = 2000, untilTick = 5 } },
				{ "BadCommand", { kind = "Boost", buildingIds = { id.drill }, permille = 2000, untilTick = -1 } },
				{ "BadCommand", { kind = "SetSpeed", permille = 1_000_001 } },
				{ "UnknownFloor", { kind = "UnlockFloor", floor = 0 } },
				{ "UnknownFloor", { kind = "UnlockFloor", floor = 1.5 } },
				{ "BadCommand", { kind = "LoadLayout", buildings = "all" } },
				{
					"BadCommand",
					{ kind = "LoadLayout", buildings = { { typeId = "belt", floor = 1, x = 1, z = 1, rot = 4 } } },
				},
				{
					"BadCommand",
					{ kind = "LoadLayout", buildings = { { typeId = "belt", floor = 1, x = 25, z = 1, rot = 0 } } },
				},
			} :: { { any } }
		do
			local got = (outcome(made, case[2]))
			if got ~= case[1] then
				error(`{case[2].kind} gave {got}, not {case[1]}`)
			end
		end
		expect(made:layout(1)).toEqual(before)
	end)

	it(
		"let a whole layout through when every entry fits the grid, and report each that doesn't fit the plot",
		function()
			local made = simkit.world(simkit.content(NODES, 2), { put("belt", 5, 5, N) })
			made:drainStats(1)
			made:apply(1, {
				kind = "LoadLayout",
				buildings = { put("belt", 5, 5, N), put("belt", 6, 5, N), put("belt", Grid.SIZE, 5, N) },
			})
			made:step()
			local reasons = {}
			for _, event in made:drainStats(1).events do
				if event.kind == "Rejected" then
					table.insert(reasons, event.reason)
				end
			end
			table.sort(reasons)
			expect(reasons).toEqual({ "Occupied", "OutOfBounds" })
			expect(#made:layout(1)).toBe(2)
		end
	)

	it("accept a move to where the building already is, without changing it", function()
		local made, id = world()
		expect(pack(outcome(made, { kind = "Move", id = id.belt, floor = 1, x = 5, z = 5, rot = N }))).toEqual(
			list("Ok", false)
		)
	end)

	it("let a tier skip straight to the last", function()
		local made, id = world()
		expect((outcome(made, { kind = "SetTier", id = id.forge, tier = 3 }))).toBe("Ok")
		expect((made:building(1, id.forge) :: any).tier).toBe(3)
	end)

	it("pause and go again without a change when nothing changes", function()
		local made, id = world()
		expect(pack(outcome(made, { kind = "Pause", id = id.forge, paused = false }))).toEqual(list("Ok", false))
		expect(pack(outcome(made, { kind = "Pause", id = id.forge, paused = true }))).toEqual(list("Ok", true))
		expect(pack(outcome(made, { kind = "Pause", id = id.forge, paused = true }))).toEqual(list("Ok", false))
		local paused = false
		for _, entry in made:layout(1) do
			if entry.typeId == "forge" then
				paused = entry.paused == true
			end
		end
		expect(paused).toBe(true)
	end)

	it("show how far a paused machine has got with what it is finishing, then nothing", function()
		local made = simkit.world(simkit.content(NODES), {
			put("drill", 2, 9, E),
			put("forge", 4, 9, E),
			put("belt", 6, 10, E),
		})
		local forge = simkit.id(made, 4, 9)
		local function look(): (string, number)
			local status, progress = made:view(1, forge)
			return status, progress
		end
		while select(2, look()) < 400 do
			made:step()
		end
		local _, before = look()
		made:apply(1, { kind = "Pause", id = forge, paused = true })
		simkit.steps(made, 2)
		local status, after = look()
		expect(status).toBe("Paused")
		expect(after > before).toBe(true)
		simkit.steps(made, 30)
		expect(pack(look())).toEqual(list("Paused", 0))
	end)

	it("free the floor that a lift no longer goes to when it turns round, and take the one it goes to now", function()
		local made = simkit.world(simkit.content(), { put("lift", 5, 5, E, { floor = 2, config = 0 }) })
		local lift = simkit.id(made, 5, 5, 2)
		local function fits(floor: number): boolean
			return (Placement.canPlace(made:placement(1), "belt", floor, 5, 5, N, 0))
		end
		expect({ fits(1), fits(2), fits(3) }).toEqual({ true, false, false })
		expect((outcome(made, { kind = "Configure", id = lift, config = 1 }))).toBe("Ok")
		expect({ fits(1), fits(2), fits(3) }).toEqual({ false, false, true })
	end)

	it("keep a lift where it is when it can't turn round", function()
		local made, id = world()
		-- Floor 1 has no floor above it.
		expect((outcome(made, { kind = "Configure", id = id.lift, config = 1 }))).toBe("FloorLocked")
		expect((made:building(1, id.lift) :: any).config).toBe(0)
	end)

	it("never lower a drill's next variant", function()
		local made, id = world()
		expect((outcome(made, { kind = "SetNextVariant", drillId = id.drill, variant = "golden" }))).toBe("Ok")
		expect((outcome(made, { kind = "SetNextVariant", drillId = id.drill, variant = "shiny" }))).toBe("Ok")
		local station = (made.plots[1].byId[id.drill] :: any).station
		expect(station.nextVariant).toBe(3)
	end)
end)

describe("a machine that is always behind", function()
	it("sends out just what it made, kind for kind", function()
		-- A quick Cracker onto a slow belt, so that gems of both kinds wait in it.
		local world = simkit.world(simkit.content({ { x = 11, z = 8, item = "geode", rich = true } }), {
			put("drill", 11, 8, S, { tier = 3 }),
			put("cracker", 11, 10, S, { tier = 3 }),
			put("belt", 11, 12, S),
			put("belt", 11, 13, S),
			put("portal", 11, 14, S),
		})
		simkit.steps(world, 2000)
		local stats = world:drainStats(1)
		for _, gem in { "gem_a", "gem_b" } do
			local made = simkit.total(stats.produced, gem)
			expect(made > 20).toBe(true)
			local out = simkit.total(stats.soldCount, gem) + simkit.riding(world, gem)
			expect(out + simkit.held(world, gem).leaving).toBe(made)
		end
	end)
end)

describe("an item on the move", function()
	-- What the player looks at on a belt is found again by this number, a tick later.
	local function known(world: any): { [number]: string }
		local found: { [number]: string } = {}
		world:forEachItem(1, nil, function(_lane, _pos, item, _variant, uid)
			expect(type(uid)).toBe("number")
			expect(found[uid]).toBe(nil)
			found[uid] = world:itemId(item)
		end)
		return found
	end

	it("keeps a number of its own, whatever carries it", function()
		local nodes = { { x = 11, z = 8, item = "ore" }, { x = 14, z = 8, item = "coal" } }
		local world = simkit.world(simkit.content(nodes), {
			put("drill", 11, 8, S, { tier = 2 }),
			put("drill", 14, 8, S, { tier = 2 }),
			put("belt", 12, 10, S),
			put("belt", 14, 10, simkit.W),
			put("belt", 13, 10, simkit.W),
			put("belt", 12, 11, S),
			put("splitter", 12, 12, S),
			put("belt", 11, 12, S),
			put("belt", 12, 13, S),
			put("tube_in", 12, 14, S, { config = 1 }),
			put("tube_out", 12, 20, S, { config = 1 }),
			put("belt", 12, 21, S),
		})
		local ever: { [number]: string } = {}
		local kinds: { [string]: boolean } = {}
		local before = known(world)
		for step = 1, 600 do
			if step == 300 then
				-- A longer throw, with items already in the tube.
				world:apply(1, { kind = "SetTier", id = simkit.id(world, 12, 14), tier = 2 })
			end
			world:step()
			local now = known(world)
			for uid, item in now do
				-- A number once used up never comes back.
				expect(before[uid] ~= nil or ever[uid] == nil).toBe(true)
				ever[uid] = ever[uid] or item
				expect(ever[uid]).toBe(item)
				kinds[item] = true
			end
			before = now
		end
		expect(kinds).toEqual({ ore = true, coal = true })
	end)

	it("keeps its number when its lane turns round", function()
		local world = simkit.world(simkit.content({ { x = 11, z = 8, item = "ore" } }), {
			put("drill", 11, 8, S, { tier = 3 }),
			put("belt", 12, 10, S),
		})
		simkit.steps(world, 60)
		local lane = (world.plots[1].byId[simkit.id(world, 12, 10)] :: any).lanes[1]
		expect(lane.n > 1).toBe(true)
		local flipped = Model.reversed(lane)
		for k = 1, lane.n do
			expect(flipped.uid[k]).toBe(lane.uid[lane.n + 1 - k])
		end
	end)
end)

describe("a new setting", function()
	it("is noted, so that the building is drawn again and other players are told", function()
		local world = simkit.world(simkit.content(), {
			put("sorter", 5, 5, S),
			put("lift", 8, 5, S, { floor = 2, config = 0 }),
			put("tube_out", 11, 5, S, { config = 1 }),
		})
		local sorter, lift, tube = simkit.id(world, 5, 5), simkit.id(world, 8, 5, 2), simkit.id(world, 11, 5)
		world:apply(1, { kind = "Configure", id = sorter, filter = "ore" })
		world:apply(1, { kind = "Configure", id = lift, config = 1 })
		world:apply(1, { kind = "Configure", id = tube, config = 2 })
		world:step()
		local noted = {}
		for _, event in world:drainStats(1).events do
			table.insert(noted, { event.kind, (event :: any).id } :: any)
		end
		expect(noted).toEqual({ list("Changed", sorter), list("Changed", lift), list("Changed", tube) })
	end)
end)

describe("a splitter", function()
	it("with nowhere to send an item says so at every machine that has no use for it", function()
		local world = simkit.world(simkit.content({ { x = 2, z = 9, item = "coal" } }), {
			put("drill", 2, 9, E),
			put("belt", 4, 10, E),
			put("splitter", 5, 10, E),
			put("forge", 6, 9, E),
			put("forge", 4, 8, N),
			put("forge", 5, 11, S),
		})
		simkit.steps(world, 100)
		expect(simkit.refusing(world)).toEqual({
			"forge on 1 at 4, 8 can't use coal",
			"forge on 1 at 5, 11 can't use coal",
			"forge on 1 at 6, 9 can't use coal",
		})
	end)
end)

describe("snapshots", function()
	it("refuse one that has been cut short", function()
		local made = simkit.world(simkit.content(NODES, 2), { put("belt", 5, 5, N), put("drill", 2, 9, S) })
		simkit.steps(made, 30)
		local snapshot = made:snapshot(1)
		local short = buffer.create(buffer.len(snapshot) - 3)
		buffer.copy(short, 0, snapshot, 0, buffer.len(short))
		expect(function()
			made:restore(2, short)
		end).toThrow()
	end)

	it("give back an empty plot as it was", function()
		local made = Sim.new(simkit.content())
		made:addPlot(1, 7)
		made:step()
		local copy = Sim.new(simkit.content())
		copy:addPlot(1, 0)
		copy:restore(1, made:snapshot(1))
		expect(copy:hash(1)).toBe(made:hash(1))
		expect(copy:layout(1)).toEqual({})
	end)

	it("hash the same plot the same, and a changed one differently", function()
		local a = simkit.world(simkit.content(), { put("belt", 5, 5, N) })
		local b = simkit.world(simkit.content(), { put("belt", 5, 5, N) })
		expect(a:hash(1)).toBe(b:hash(1))
		b:apply(1, { kind = "Move", id = simkit.id(b, 5, 5), floor = 1, x = 5, z = 5, rot = E })
		b:step()
		a:step()
		expect(a:hash(1) ~= b:hash(1)).toBe(true)
	end)
end)
