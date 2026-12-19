--!strict
-- The marks on a machine have to say what the simulation does, so most of this runs the simulation to find out.

local harness = require("../../harness")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Grid = place.load("src/shared/sim/Grid")
local Layout = require("../../../src/client/factory/Layout")
local Openings = place.load("src/client/factory/Openings")
local Sim = place.load("src/shared/sim/Sim")

local describe, it, expect = harness.describe, harness.it, harness.expect

local AT_X, AT_Z = 10, 10

local kinds: { [string]: string } = {}
for _, def in Content.buildings do
	kinds[def.id] = def.kind
end

-- The ways in that the marks on the building at (10, 10) draw as fed, by Layout.slot.
local function fedOf(world: any): { [string]: boolean }?
	local view: Layout.View = {
		at = function(floor, x, z)
			return world:buildingAt(1, floor, x, z)
		end,
		kinds = kinds,
		crossing = function(bridge)
			return world:crossing(1, bridge.id)
		end,
		openings = Openings.of,
	}
	return Layout.look(view, view.at(1, AT_X, AT_Z) :: any).fed
end

local function count(list: { any }, way: string, dir: number?): number
	local total = 0
	for _, opening in list do
		if opening.way == way and (dir == nil or opening.dir == dir) then
			total += 1
		end
	end
	return total
end

-- Puts a building at (10, 10), with a Drill feeding one belt into one side of one of its cells, and runs it. Returns
-- how many Sun Bars were made, how many things were sold, and which of its ways in its marks draw as fed.
local function feed(typeId: string, rot: number, opening: any): (number, number, { [string]: boolean }?)
	local dir = opening.dir
	local back = Grid.opposite(dir)
	local beltX = AT_X + opening.x + Grid.DX[dir + 1]
	local beltZ = AT_Z + opening.z + Grid.DZ[dir + 1]
	-- The Drill's front edge is against the belt's far end.
	local frontX, frontZ = beltX + Grid.DX[dir + 1], beltZ + Grid.DZ[dir + 1]
	local drillX = if dir == 3 then frontX - 1 else frontX
	local drillZ = if dir == 0 then frontZ - 1 else frontZ

	local content = table.clone(Content)
	content.floors = table.clone(Content.floors)
	content.floors[1] = table.clone(Content.floors[1])
	local node = table.clone(Content.floors[1].nodes[1])
	node.x, node.z, node.item, node.cycle = drillX, drillZ, "sunstone_ore", nil
	content.floors[1].nodes = { node }

	local world = Sim.new(content)
	world:addPlot(1, 1)
	for _, command in
		{
			{ kind = "Place", typeId = typeId, floor = 1, x = AT_X, z = AT_Z, rot = rot },
			{ kind = "Place", typeId = "belt", floor = 1, x = beltX, z = beltZ, rot = back },
			{ kind = "Place", typeId = "drill", floor = 1, x = drillX, z = drillZ, rot = back },
		} :: { any }
	do
		world:apply(1, command)
	end
	local made, sold = 0, 0
	for _ = 1, 120 do
		world:step()
		local stats = world:drainStats(1)
		for _, event in stats.events do
			if event.kind == "Rejected" then
				error(`{event.command.typeId} was refused: {event.reason}`)
			end
		end
		for _, n in stats.produced.sunstone_bar or {} do
			made += n
		end
		for _, byVariant in stats.soldCount do
			for _, n in byVariant do
				sold += n
			end
		end
	end
	return made, sold, fedOf(world)
end

describe("Openings.of", function()
	it("gives a machine a way out along its front and ways in round the rest", function()
		local forge = Openings.of("forge", 0)
		expect(count(forge, "out")).toBe(2)
		expect(count(forge, "out", 0)).toBe(2)
		expect(count(forge, "in")).toBe(6)
		expect(count(forge, "in", 0)).toBe(0)
		local crafter = Openings.of("assembler", 1)
		expect(count(crafter, "out", 1)).toBe(3)
		expect(count(crafter, "in")).toBe(9)
	end)

	it("gives a Drill only a way out, and a seller only ways in", function()
		local drill = Openings.of("drill", 2)
		expect(count(drill, "out", 2)).toBe(2)
		expect(count(drill, "in")).toBe(0)
		local portal = Openings.of("cash_portal", 3)
		expect(count(portal, "out")).toBe(0)
		expect(count(portal, "in")).toBe(8)
	end)

	it("marks nothing on belts and the rest of a line", function()
		for _, typeId in { "belt", "splitter", "sorter", "bridge", "lift", "tube_in", "tube_out" } do
			expect(#Openings.of(typeId, 0)).toBe(0)
		end
	end)

	it("says which buildings take things in and send things out", function()
		expect({ Openings.has("forge") }).toEqual({ true, true })
		expect({ Openings.has("drill") }).toEqual({ false, true })
		expect({ Openings.has("cash_portal") }).toEqual({ true, false })
		expect({ Openings.has("belt") }).toEqual({ false, false })
	end)

	it("matches what a Forge really takes, on every side and facing every way", function()
		for rot = 0, 3 do
			for _, opening in Openings.of("forge", rot) do
				local made, _, fed = feed("forge", rot, opening)
				if opening.way == "in" then
					expect(made > 0).toBe(true)
					-- Lit where the belt goes in, and nowhere else.
					expect(fed).toEqual({ [Layout.slot(opening)] = true })
				else
					expect(made).toBe(0)
					expect(fed).toBe(nil)
				end
			end
		end
	end)

	it("matches what a Cash Portal really takes, on every side", function()
		for _, opening in Openings.of("cash_portal", 0) do
			local _, sold, fed = feed("cash_portal", 0, opening)
			expect(sold > 0).toBe(true)
			expect(fed).toEqual({ [Layout.slot(opening)] = true })
		end
	end)
end)

-- Puts a building at (10, 10) and a belt beside one of its cells, going the way `beltRot` says. Returns which of its
-- ways in its marks draw as fed.
local function beside(typeId: string, rot: number, opening: any, beltRot: number): { [string]: boolean }?
	local dir = opening.dir
	local world = Sim.new(Content)
	world:addPlot(1, 1)
	local commands: { any } = { { kind = "Place", typeId = typeId, floor = 1, x = AT_X, z = AT_Z, rot = rot } }
	if beltRot >= 0 then
		table.insert(commands, {
			kind = "Place",
			typeId = "belt",
			floor = 1,
			x = AT_X + opening.x + Grid.DX[dir + 1],
			z = AT_Z + opening.z + Grid.DZ[dir + 1],
			rot = beltRot,
		})
	end
	for _, command in commands do
		world:apply(1, command)
	end
	world:step()
	for _, event in world:drainStats(1).events do
		if event.kind == "Rejected" then
			error(`{event.command.typeId} was refused: {event.reason}`)
		end
	end
	return fedOf(world)
end

describe("the marks on a way in", function()
	it("light up only where a belt goes in, on every machine facing every way", function()
		for _, typeId in { "forge", "cracker", "assembler", "generator", "cash_portal" } do
			for rot = 0, 3 do
				for _, opening in Openings.of(typeId, rot) do
					local dir = opening.dir
					-- Nothing beside it, a belt going past, and a belt going in.
					expect(beside(typeId, rot, opening, -1)).toBe(nil)
					expect(beside(typeId, rot, opening, (dir + 1) % 4)).toBe(nil)
					local fed = beside(typeId, rot, opening, Grid.opposite(dir))
					if opening.way == "in" then
						expect(fed).toEqual({ [Layout.slot(opening)] = true })
					else
						expect(fed).toBe(nil)
					end
				end
			end
		end
	end)
end)

describe("Openings.core", function()
	it("opens every side of the Core that a belt can reach", function()
		local core = Openings.core()
		expect(count(core, "out")).toBe(0)
		expect(count(core, "in", 0)).toBe(Content.core.width)
		expect(count(core, "in", 1)).toBe(Content.core.depth)
		expect(count(core, "in", 3)).toBe(Content.core.depth)
		-- Its south side is the edge of the floor.
		expect(count(core, "in", 2)).toBe(0)
	end)
end)
