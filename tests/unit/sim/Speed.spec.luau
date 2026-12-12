--!strict
-- Overdrive and Hyper Vein overcharges change how fast a factory runs. The server sends them as commands, so every
-- client that mirrors the plot has to stay exactly in step with it, and a client that arrives midway has to as well.

local Content = require("../../../src/shared/content/Content")
local Mining = require("../../../src/shared/rules/Mining")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local Wire = require("../../../src/shared/net/Wire")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local wire = Wire.new(Content)
local OVERDRIVE = Content.events.overdrive.speedPermille

-- What the clients get: the command as the network carries it.
local function sent(command: Types.Command): Types.Command
	return wire:unpack(assert(wire:pack(command))) :: Types.Command
end

-- The game's first line, with a Forge: a Drill into a Forge, and a belt to the Core.
local function starter(world: Sim.World)
	local south = 2
	for _, building in
		{
			{ typeId = "drill", x = 11, z = 17 },
			{ typeId = "forge", x = 11, z = 19 },
			{ typeId = "belt", x = 12, z = 21 },
			{ typeId = "belt", x = 11, z = 21 },
		}
	do
		world:apply(
			1,
			{ kind = "Place", typeId = building.typeId, floor = 1, x = building.x, z = building.z, rot = south }
		)
	end
end

local function buildings(world: Sim.World): { Types.BuildingInfo }
	local list: { Types.BuildingInfo } = {}
	world:forEachBuilding(1, function(building)
		table.insert(list, building)
	end)
	return list
end

describe("speeding a factory up", function()
	it("keeps a mirror in step through Overdrive and an overcharge, tick by tick", function()
		local server, mirror = Sim.new(Content), Sim.new(Content)
		server:addPlot(1, 42)
		mirror:addPlot(1, 42)
		starter(server)
		starter(mirror)
		local late: Sim.World? = nil
		for tick = 1, 3000 do
			local commands: { Types.Command } = {}
			if tick == 400 then
				table.insert(commands, { kind = "SetSpeed", permille = OVERDRIVE })
			elseif tick == 900 then
				table.insert(commands, Mining.overcharge(buildings(server), 1, server:tick(1)))
			elseif tick == 1600 then
				table.insert(commands, { kind = "SetSpeed", permille = 1000 })
			end
			for _, command in commands do
				server:apply(1, command)
				mirror:apply(1, sent(command))
				if late then
					late:apply(1, sent(command))
				end
			end
			server:step()
			mirror:step()
			if late then
				late:step()
				expect(late:hash(1)).toBe(server:hash(1))
			end
			expect(mirror:hash(1)).toBe(server:hash(1))
			-- A client that arrives during Overdrive starts from a snapshot.
			if tick == 1000 then
				local joined = Sim.new(Content)
				joined:addPlot(1, 0)
				joined:restore(1, server:snapshot(1))
				expect(joined:speed(1)).toBe(OVERDRIVE)
				late = joined
			end
		end
		expect(server:speed(1)).toBe(1000)
	end)

	it("doubles what the drills and machines make, and leaves the belts alone", function()
		local function soldIn(speed: number): number
			local world = Sim.new(Content)
			world:addPlot(1, 1)
			starter(world)
			world:apply(1, { kind = "SetSpeed", permille = speed })
			for _ = 1, 600 do
				world:step()
			end
			world:drainStats(1)
			local sold = 0
			for _ = 1, 1200 do
				world:step()
				for _, variants in world:drainStats(1).soldCount do
					for _, count in variants do
						sold += count
					end
				end
			end
			return sold
		end
		local normal, fast = soldIn(1000), soldIn(OVERDRIVE)
		expect(normal > 0).toBe(true)
		expect(fast / normal > 1.8).toBe(true)
	end)
end)
