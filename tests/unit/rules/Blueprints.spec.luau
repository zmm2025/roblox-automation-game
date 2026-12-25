--!strict

local Blueprints = require("../../../src/shared/rules/Blueprints")
local Content = require("../../../src/shared/content/Content")
local Prices = require("../../../src/shared/rules/Prices")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = simkit.N, simkit.E, simkit.S, simkit.W
local put, run, join = simkit.put, simkit.run, simkit.join

-- Two drills into a forge into the Core, with a sorter on the way, and a tube and a lift down to floor 2.
local FACTORY = join(
	{ put("drill", 11, 17, S, { tier = 2 }) },
	run(11, 19, S, 2),
	{
		put("forge", 6, 4, S, { tier = 3 }),
		put("sorter", 12, 10, N, { filter = "any_variant" }),
		put("tube_in", 14, 10, E, { config = 3 }),
		put("lift", 16, 10, E, { config = 0 }),
		put("forge", 6, 8, S),
	},
	run(17, 10, E, 2, 2),
	{ put("tube_out", 14, 14, E, { floor = 2, config = 3 }), put("drill", 8, 12, S, { floor = 2 }) }
)

local function plot(layout: { Types.LayoutBuilding }, floors: number?): Sim.World
	local world = Sim.new(Content)
	world:addPlot(1, 1)
	if floors ~= 1 then
		world:apply(1, { kind = "UnlockFloor", floor = floors or 2 })
	end
	for _, entry in layout do
		local command = table.clone(entry) :: any
		command.kind = "Place"
		world:apply(1, command)
	end
	world:step()
	for _, event in world:drainStats(1).events do
		expect(event.kind).toBe("Placed")
	end
	return world
end

local function rebuild(
	world: Sim.World,
	saved: Blueprints.Saved,
	floor: number,
	cash: number?,
	levels: Upgrades.Levels?
): Blueprints.Rebuild
	local owned = Prices.count(world:layout(1))
	local now = { view = world:placement(1), owned = owned, levels = levels or Upgrades.new() }
	return Blueprints.rebuild(now, saved, floor, cash)
end

-- Does what a rebuild says. Errors if any of it is refused.
local function carryOut(world: Sim.World, result: Blueprints.Rebuild)
	for _, command in result.commands do
		world:apply(1, command)
	end
	world:step()
	for _, event in world:drainStats(1).events do
		expect(event.kind == "Rejected").toBe(false)
	end
end

-- A layout in a form that doesn't depend on the order it was built in.
local function sorted(world: Sim.World): { string }
	local list = {}
	for _, entry in world:layout(1) do
		table.insert(
			list,
			`{entry.floor} {entry.x} {entry.z} {entry.typeId} {entry.rot} Mk{entry.tier} {entry.config} {entry.filter}`
		)
	end
	table.sort(list)
	return list
end

describe("capture", function()
	it("sorts a plot's buildings by floor", function()
		local saved = Blueprints.capture(plot(FACTORY):layout(1))
		expect(#saved).toBe(2)
		expect(#saved[1]).toBe(8)
		expect(#saved[2]).toBe(4)
		-- A lift is on the floor it takes items from.
		expect(saved[1][7].typeId).toBe("lift")
	end)

	it("keeps what was saved for a floor that is empty now", function()
		local first = Blueprints.capture(plot(FACTORY):layout(1))
		local second = Blueprints.capture(plot({ put("drill", 11, 17, S) }):layout(1), first)
		expect(#second[1]).toBe(1)
		expect(second[2]).toEqual(first[2])
		expect(Blueprints.capture({}, first)).toEqual(first)
	end)

	it("makes a list for every floor up to the last", function()
		expect(Blueprints.capture({ put("belt", 1, 1, N, { floor = 3 }) })).toEqual({
			{},
			{},
			{ put("belt", 1, 1, N, { floor = 3 }) },
		})
	end)
end)

describe("rebuild", function()
	it("puts a floor back as it was", function()
		local before = plot(FACTORY)
		local saved = Blueprints.capture(before:layout(1))
		local after = plot({})
		for floor = 1, 2 do
			local result = rebuild(after, saved, floor)
			expect(result.price).toBe(Prices.placeAll(saved[floor] :: { any }, {}))
			expect(result.left).toBe(0)
			expect(result.next).toBe(nil)
			carryOut(after, result)
		end
		expect(sorted(after)).toEqual(sorted(before))
	end)

	it("starts every machine running, paused before the Recore or not", function()
		local before = plot({ put("drill", 11, 17, S, { paused = true }), put("forge", 6, 4, S, { paused = true }) })
		local saved = Blueprints.capture(before:layout(1))
		-- The blueprint knows, so this is the rebuild's doing.
		expect(saved[1][1].paused).toBe(true)
		local after = plot({})
		carryOut(after, rebuild(after, saved, 1))
		expect(sorted(after)).toEqual(sorted(before))
		for _, entry in after:layout(1) do
			expect(entry.paused).toBe(nil)
		end
	end)

	it("has nothing to do once it is done", function()
		local world = plot(FACTORY)
		local saved = Blueprints.capture(world:layout(1))
		expect(rebuild(world, saved, 1)).toEqual({ commands = {}, built = 0, price = 0, left = 0 })
	end)

	it("does nothing on a floor that is locked, or was never built on", function()
		local saved = Blueprints.capture(plot(FACTORY):layout(1))
		expect(#rebuild(plot({}, 1), saved, 2).commands).toBe(0)
		expect(#rebuild(plot({}), saved, 3).commands).toBe(0)
		expect(#rebuild(plot({}), {}, 1).commands).toBe(0)
	end)

	it("spends no more than there is, and can be done again for the rest", function()
		local before = plot(FACTORY)
		local saved = Blueprints.capture(before:layout(1))
		local whole = rebuild(plot({}), saved, 1).price
		local world = plot({})
		local spent = 0
		for _, cash in { 0, 79, 500, 1e6, 2e6, 1e9 } do
			local result = rebuild(world, saved, 1, cash)
			expect(result.price <= cash).toBe(true)
			expect(spent + result.price + result.left).toBe(whole)
			if result.next then
				expect(cash - result.price < result.next).toBe(true)
				expect(cash < 1e9).toBe(true)
			end
			carryOut(world, result)
			spent += result.price
		end
		expect(spent).toBe(whole)
		carryOut(world, rebuild(world, saved, 2))
		expect(sorted(world)).toEqual(sorted(before))
	end)

	it("lays what is free first, then goes in the order things were first placed", function()
		local node = Content.floors[1].nodes[2]
		local layout = join({
			put("drill", 11, 17, S, { tier = 2 }),
			put("forge", 11, 20, S),
			put("drill", node.x, node.z, S),
			put("belt", 11, 19, S),
		}, run(node.x, node.z + 2, S, 2), run(node.x, node.z + 4, E, 11 - node.x))
		local saved = Blueprints.capture(plot(layout):layout(1))
		-- What goes down, but for Belts, which come first.
		local function kinds(cash: number): { string }
			local list = {}
			for index, command in rebuild(plot({}), saved, 1, cash).commands :: { any } do
				if command.typeId ~= "belt" then
					table.insert(list, `{command.typeId} {command.tier}`)
				elseif index <= #layout - 3 then
					expect(#list).toBe(0)
				end
			end
			return list
		end
		expect(kinds(0)).toEqual({})
		expect(rebuild(plot({}), saved, 1, 0).built).toBe(#layout - 3)
		expect(kinds(10)).toEqual({ "drill 1" })
		-- The second drill could be afforded, but the Forge comes before it.
		expect(kinds(49)).toEqual({ "drill 1" })
		expect(kinds(50)).toEqual({ "drill 1", "forge 1" })
		-- Upgrades wait until everything is down.
		expect(kinds(90)).toEqual({ "drill 1", "forge 1", "drill 1" })
		expect(kinds(91)).toEqual({ "drill 2", "forge 1", "drill 1" })
		expect(rebuild(plot({}), saved, 1, 50).next).toBe(11)
		expect(rebuild(plot({}), saved, 1, 50).left).toBe(11 + 30)
	end)

	it("upgrades what is there, and leaves anything better alone", function()
		local saved = Blueprints.capture(plot({ put("forge", 6, 4, S, { tier = 2 }) }):layout(1))
		local lower = rebuild(plot({ put("forge", 6, 4, S) }), saved, 1)
		expect(lower.commands).toEqual({ { kind = "SetTier", id = 1, tier = 2 } :: any })
		expect(lower.price).toBe(120)
		expect(lower.built).toBe(1)
		expect(#rebuild(plot({ put("forge", 6, 4, S, { tier = 3 }) }), saved, 1).commands).toBe(0)
	end)

	it("lays lanes at the tier of the player's belts, for nothing", function()
		local saved = Blueprints.capture(plot({ put("belt", 6, 4, S, { tier = 3 }) }):layout(1))
		for tier = 1, 3 do
			local result = rebuild(plot({}), saved, 1, nil, { belt_speed = tier })
			expect((result.commands[1] :: any).tier).toBe(tier)
			expect(result.price).toBe(0)
		end
		expect(#rebuild(plot({ put("belt", 6, 4, S) }), saved, 1).commands).toBe(0)
	end)

	it("removes what is in the way, and nothing else", function()
		local saved = Blueprints.capture(plot({ put("forge", 6, 4, S), put("belt", 6, 6, S) }):layout(1))
		local world = plot({ put("forge", 7, 4, S), put("belt", 6, 6, E), put("belt", 20, 20, N) })
		local result = rebuild(world, saved, 1)
		-- The price of the Forge that goes down, less the one that comes up.
		expect(result.price).toBe(0)
		-- The Forge and the Belt that go down, and not the two that were in the way.
		expect(#result.commands).toBe(4)
		expect(result.built).toBe(2)
		carryOut(world, result)
		expect(sorted(world)).toEqual(sorted(plot(join(saved[1], { put("belt", 20, 20, N) }))))
	end)

	it("costs nothing to turn Drills round, however many there are", function()
		local drills, turned = {}, {}
		for index, node in { Content.floors[1].nodes[1], Content.floors[1].nodes[2], Content.floors[1].nodes[3] } do
			drills[index] = put("drill", node.x, node.z, S)
			turned[index] = put("drill", node.x, node.z, E)
		end
		local saved = Blueprints.capture(plot(drills):layout(1))
		local world = plot(turned)
		local result = rebuild(world, saved, 1, 0)
		expect(result.price).toBe(0)
		expect(result.next).toBe(nil)
		carryOut(world, result)
		expect(sorted(world)).toEqual(sorted(plot(drills)))
	end)

	it("clears the floor a lift goes to as well, where it comes out", function()
		local layout = { put("lift", 6, 5, E, { config = 0 }) }
		local saved = Blueprints.capture(plot(layout):layout(1))
		local kept = put("belt", 9, 5, E, { floor = 2 })
		local world = plot({ put("forge", 6, 5, S, { floor = 2 }), kept })
		carryOut(world, rebuild(world, saved, 1))
		expect(sorted(world)).toEqual(sorted(plot(join(layout, { kept }))))
	end)

	it("leaves a lift that already goes the right way, and turns one that doesn't", function()
		for _, config in { 0, 1 } do
			local floor = if config == 0 then 1 else 2
			local layout = { put("lift", 6, 5, E, { floor = floor, config = config }) }
			local saved = Blueprints.capture(plot(layout):layout(1))
			expect(#rebuild(plot(layout), saved, floor).commands).toBe(0)
		end
		local down = { put("lift", 6, 5, E, { floor = 2, config = 0 }) }
		local up = { put("lift", 6, 5, E, { floor = 2, config = 1 }) }
		local world = plot(down, 3)
		carryOut(world, rebuild(world, Blueprints.capture(plot(up, 3):layout(1)), 2))
		expect(sorted(world)).toEqual(sorted(plot(up, 3)))
	end)

	it("spends what it gets back", function()
		local saved = Blueprints.capture(plot({ put("forge", 6, 4, S) }):layout(1))
		local result = rebuild(plot({ put("forge", 7, 4, S) }), saved, 1, 0)
		expect(result.price).toBe(0)
		expect(result.next).toBe(nil)
	end)

	it("sets filters and channels again", function()
		local saved = Blueprints.capture(
			plot({ put("sorter", 6, 4, S, { filter = "gem_rare" }), put("tube_in", 8, 4, S, { config = 4 }) }):layout(1)
		)
		local world = plot({ put("sorter", 6, 4, S), put("tube_in", 8, 4, S) })
		local result = rebuild(world, saved, 1)
		-- Neither is built: only their settings differ.
		expect(#result.commands).toBe(2)
		expect(result.built).toBe(0)
		carryOut(world, result)
		expect(sorted(world)).toEqual(sorted(plot(saved[1])))
	end)

	it("counts each building it puts down or upgrades once, whatever else it does", function()
		local saved = Blueprints.capture(plot({
			put("forge", 6, 4, S, { tier = 3 }),
			put("forge", 10, 4, S, { tier = 2 }),
			put("sorter", 14, 4, S, { filter = "gem_rare" }),
		}):layout(1))
		-- One Forge has another in its way, one is a Level short, and the Sorter lets everything by.
		local world = plot({ put("forge", 7, 4, S), put("forge", 10, 4, S), put("sorter", 14, 4, S) })
		local result = rebuild(world, saved, 1)
		expect(#result.commands).toBe(4)
		expect(result.built).toBe(2)
		carryOut(world, result)
		expect(sorted(world)).toEqual(sorted(plot(saved[1])))
	end)

	-- The first line of the game: a Drill, a Belt and a Forge up against the Core.
	local FIRST = { put("drill", 11, 17, S), put("belt", 11, 19, S), put("forge", 11, 20, S) }
	local THROUGH = { put("belt", 11, 20, S), put("belt", 11, 21, S) }

	it("runs belts through the place of a machine that can't be paid for, until it can", function()
		local saved = Blueprints.capture(plot(FIRST):layout(1))
		local world = plot({})
		local first = rebuild(world, saved, 1, 10)
		expect(first.price).toBe(10)
		expect(first.next).toBe(40)
		-- The Belts in the Forge's place count, as they go down too.
		expect(first.built).toBe(4)
		carryOut(world, first)
		expect(sorted(world)).toEqual(sorted(plot(join({ FIRST[1], FIRST[2] }, THROUGH))))
		for _ = 1, 600 do
			world:step()
		end
		expect(world:drainStats(1).soldValue > 0).toBe(true)
		-- There is nothing more to do until the Forge can be paid for.
		local wait = rebuild(world, saved, 1, 39)
		expect(#wait.commands).toBe(0)
		expect(wait.next).toBe(40)

		local second = rebuild(world, saved, 1, 40)
		expect(second.price).toBe(40)
		expect(second.built).toBe(1)
		expect(second.left).toBe(0)
		carryOut(world, second)
		expect(sorted(world)).toEqual(sorted(plot(FIRST)))
	end)

	it("lays no belts there while nothing would go along them", function()
		local saved = Blueprints.capture(plot(FIRST):layout(1))
		local result = rebuild(plot({}), saved, 1, 0)
		expect(result.built).toBe(1)
		expect((result.commands[1] :: any).x).toBe(11)
		expect((result.commands[1] :: any).z).toBe(19)
	end)

	it("clears nothing for what can't be paid for yet", function()
		local saved = Blueprints.capture(plot(FIRST):layout(1))
		-- What a player lays by hand after a Recore: Belts all the way.
		local world = plot(join({ FIRST[1], FIRST[2] }, THROUGH))
		local result = rebuild(world, saved, 1, 39)
		expect(#result.commands).toBe(0)
		expect(result.built).toBe(0)
		expect(result.next).toBe(40)
		expect(result.left).toBe(40)
	end)

	it("lays no belts over what the player has put there", function()
		local saved = Blueprints.capture(plot(FIRST):layout(1))
		local world = plot({ FIRST[1], FIRST[2], put("belt", 11, 20, W) })
		expect(#rebuild(world, saved, 1, 39).commands).toBe(0)
	end)

	it("waits with a lift until the floor below can take what it brings", function()
		-- Another Drill, whose ore goes down to be sold there. On this floor, Belts from there still lead to the Core too.
		local layout = join(FIRST, { put("drill", 6, 16, S), put("lift", 6, 18, S, { config = 0 }) })
		for floor = 1, 2 do
			layout = join(layout, run(6, 19, S, 1, floor), run(6, 20, E, 5, floor))
		end
		layout = join(layout, run(11, 20, S, 2, 2))
		local before = plot(layout)
		local saved = Blueprints.capture(before:layout(1))
		local world = plot({})
		local above = rebuild(world, saved, 1)
		expect(above.waitsFor).toBe(2)
		expect(above.next).toBe(nil)
		expect(above.left > 0).toBe(true)
		carryOut(world, above)
		expect((world:buildingAt(1, 1, 6, 18) :: any).typeId).toBe("belt")
		expect(#rebuild(world, saved, 1).commands).toBe(0)
		carryOut(world, rebuild(world, saved, 2))
		carryOut(world, rebuild(world, saved, 1))
		expect(rebuild(world, saved, 1)).toEqual({ commands = {}, built = 0, price = 0, left = 0 })
		expect(sorted(world)).toEqual(sorted(before))
	end)

	it("lays a belt where a lift goes to a floor that is still locked", function()
		local layout = { put("lift", 6, 5, E, { config = 0 }) }
		local saved = Blueprints.capture(plot(layout):layout(1))
		local world = plot({}, 1)
		carryOut(world, rebuild(world, saved, 1))
		expect((world:buildingAt(1, 1, 6, 5) :: any).typeId).toBe("belt")
		expect(#rebuild(world, saved, 1).commands).toBe(0)
		world:apply(1, { kind = "UnlockFloor", floor = 2 })
		world:step()
		world:drainStats(1)
		carryOut(world, rebuild(world, saved, 1))
		expect(sorted(world)).toEqual(sorted(plot(layout)))
	end)
end)

describe("share", function()
	it("counts what costs cash, and not the Belts", function()
		local saved = { join({ put("drill", 11, 17, S), put("forge", 6, 4, S) }, run(11, 19, S, 2)) }
		expect(Blueprints.share(plot({}):placement(1), saved, 1)).toBe(0)
		expect(Blueprints.share(plot(run(11, 19, S, 2)):placement(1), saved, 1)).toBe(0)
		expect(Blueprints.share(plot({ put("drill", 11, 17, S) }):placement(1), saved, 1)).toBe(0.5)
		expect(Blueprints.share(plot(saved[1]):placement(1), saved, 1)).toBe(1)
		-- A floor with nothing to pay for has nothing to wait for.
		expect(Blueprints.share(plot({}):placement(1), saved, 2)).toBe(1)
	end)
end)
