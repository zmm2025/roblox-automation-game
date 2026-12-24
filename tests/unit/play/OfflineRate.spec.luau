--!strict
-- What selling buildings does to the rate that time away is paid at.

local Catalog = require("../../../src/shared/sim/Catalog")
local Content = require("../../../src/shared/content/Content")
local Placement = require("../../../src/shared/sim/Placement")
local harness = require("../../harness")
local savekit = require("../../savekit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local start, join, dataOf, layoutOf = savekit.start, savekit.join, savekit.dataOf, savekit.layoutOf

type Table = { [string]: any }

local PORTAL = "cash_portal"
-- An ore vein on floor 1, by its back left corner.
local NODE = { x = 1, z = 3 }
-- Where a long line of belts from there turns down in each row, from the Drill's front to the Core, around the other veins.
local TURNS = { 11, 0, 18, 0, 23, 5, 23, 0, 23, 0, 23, 23, 23, 23, 0, 23, 10 }

local function plotOf(session: any, player: any): number
	return session.plots.getPlot(player)
end

-- The rate they would be paid at if they left now.
local function rateOf(session: any, player: any): number
	savekit.playerData(session).save(player)
	return dataOf(session, player).offlineRate
end

-- As if they had asked for it: charged, and done on the next tick.
local function request(session: any, player: any, commands: { any })
	local reason = savekit.simOf(session).requestFor(player, plotOf(session, player), commands)
	assert(reason == "Ok", reason)
end

-- The ids of what is built that passes `choose`.
local function find(session: any, player: any, choose: (any) -> boolean): { any }
	local found = {}
	savekit.simOf(session).world():forEachBuilding(plotOf(session, player), function(building: any)
		if choose(building) then
			table.insert(found, building)
		end
	end)
	return found
end

local function remove(session: any, player: any, buildings: { any })
	local commands = {}
	for _, building in buildings do
		table.insert(commands, { kind = "Remove", id = building.id })
	end
	request(session, player, commands)
end

local function removeAll(session: any, player: any)
	remove(
		session,
		player,
		find(session, player, function()
			return true
		end)
	)
end

local function placing(typeId: string, x: number, z: number): any
	return { kind = "Place", typeId = typeId, floor = 1, x = x, z = z, rot = 0, tier = 1 }
end

-- Saves of someone whose last visit earned $100 a second, with a Drill, which costs next to nothing, and this many Cash
-- Portals, which all cost the same.
local function savedPortals(count: number, withoutDrill: boolean?): any
	local disk: Table = {}
	local session = start({ disk = disk })
	local player = join(session)
	local portals = {}
	if not withoutDrill then
		table.insert(portals, { typeId = "drill", floor = 1, x = NODE.x, z = NODE.z, rot = 0, tier = 1 })
	end
	for i = 1, count do
		table.insert(portals, { typeId = PORTAL, floor = 1, x = i * 2, z = 12, rot = 0, tier = 1 })
	end
	savekit.build(session, player, portals)
	session:leave(player)
	local data = disk[savekit.KEY].data
	data.offlineRate = 100
	data.progress.buildings = { drill = true, [PORTAL] = true }
	data.wallet.cash = 1_000_000
	return start({ disk = disk })
end

local function withPortals(count: number): (any, any)
	local session = savedPortals(count)
	return session, (join(session, 1))
end

local function portalsOf(session: any, player: any): { any }
	return find(session, player, function(building)
		return building.typeId == PORTAL
	end)
end

-- Every belt on the plot, so that a sale can leave them.
local function isBelt(building: any): boolean
	return building.typeId == "belt"
end

-- Someone with one Drill on floor 1, of the highest Mk, whose belts wind over the whole floor on their way to the Core.
-- They have earned a steady rate.
local function withLongLine(seconds: number): (any, any)
	local session = start()
	local player = join(session)
	local buildings: { any } = { { typeId = "drill", floor = 1, x = NODE.x, z = NODE.z, rot = 2, tier = 3 } }
	local out = Placement.outputs(Catalog.of(Content).byId.drill, NODE.x, NODE.z, 2)[1]
	local x = out.x
	for row, turn in TURNS do
		local z = out.z + row
		local along = if turn > x then 1 else -1
		for step = 0, math.abs(turn - x) do
			local rot = if x + step * along == turn then 2 else 2 - along
			table.insert(buildings, { typeId = "belt", floor = 1, x = x + step * along, z = z, rot = rot, tier = 1 })
		end
		x = turn
	end
	savekit.build(session, player, buildings)
	dataOf(session, player).progress.buildings.drill = true
	-- They come back to it, as it wasn't paid for.
	session:leave(player)
	player = join(session, 1)
	session:run(seconds)
	return session, player
end

-- Someone with the showcase's factory, which has run for long enough to earn a steady rate, and plenty of cash.
local function withFactory(seconds: number): (any, any)
	local session = start()
	local player = join(session)
	savekit.buildShowcase(session, player)
	local progress = dataOf(session, player).progress
	for _, def in Content.buildings do
		progress.buildings[def.id] = true
		progress.tiers[def.id] = #def.tiers
	end
	-- They come back to it, as it wasn't paid for.
	session:leave(player)
	player = join(session, 1)
	dataOf(session, player).wallet.cash = 1e12
	session:run(seconds)
	return session, player
end

-- Puts buildings back as they were, in one request, as an undo or a rebuild does.
local function putBack(session: any, player: any, layout: { any })
	local commands = {}
	for _, building in layout do
		local command = table.clone(building)
		command.kind = "Place"
		table.insert(commands, command)
	end
	request(session, player, commands)
end

describe("the offline rate, when something runs the factory fast", function()
	it("leaves out the extra goods still on the belts when it ends", function()
		local session, player = withFactory(200)
		local economy = session.server("src/server/play/EconomyService")
		local plotIndex = plotOf(session, player)
		local before = rateOf(session, player)
		savekit.simOf(session).issue(plotIndex, {
			kind = "SetSpeed",
			permille = Content.events.overdrive.speedPermille,
		})
		economy.markBoosted(player, 60)
		local endsAt = economy.boostedUntil(player)
		session:run(60)
		savekit.simOf(session).issue(plotIndex, { kind = "SetSpeed", permille = 1000 })
		local fastest, most = 0, 0
		for _ = 1, 24 do
			session:run(5)
			fastest = math.max(fastest, economy.cashPerSecond(player))
			most = math.max(most, rateOf(session, player))
		end
		-- They do sell, just after.
		expect(fastest > before * 1.2).toBe(true)
		expect(most <= before * 1.05).toBe(true)
		-- What waits for the factory to run as usual doesn't wait longer.
		expect(economy.boostedUntil(player)).toBe(endsAt)
	end)
end)

describe("the offline rate, when buildings are sold", function()
	it("is nothing once everything is sold, on this visit and the next ones", function()
		local session, player = withFactory(130)
		expect(rateOf(session, player) > 500).toBe(true)
		removeAll(session, player)
		session:run(1)
		expect(rateOf(session, player)).toBe(0)
		for _ = 1, 3 do
			session:leave(player)
			savekit.playerData(session).skipTime(3600)
			local heard
			player, heard = join(session, 1)
			expect(#layoutOf(session, player)).toBe(0)
			expect(heard.vaults).toEqual({})
			session:run(20)
			expect(rateOf(session, player)).toBe(0)
		end
	end)

	it("is nothing for the goods left on a long line of free belts, which still pay", function()
		local session, player = withLongLine(600)
		local economy = session.server("src/server/play/EconomyService")
		local before = rateOf(session, player)
		expect(before > 3).toBe(true)
		expect(#find(session, player, isBelt) > 250).toBe(true)
		remove(
			session,
			player,
			find(session, player, function(building)
				return building.typeId == "drill"
			end)
		)
		for _ = 1, 12 do
			session:run(10)
			expect(rateOf(session, player)).toBe(0)
			-- The HUD shows what comes in.
			expect(economy.cashPerSecond(player)).toBeCloseTo(before, before / 5)
		end
		session:leave(player)
		savekit.playerData(session).skipTime(8 * 3600)
		local _, heard = join(session, 1)
		expect(heard.vaults).toEqual({})
	end)

	it("counts only what is made after a sale, with a cheap Drill left running", function()
		local session, player = withLongLine(600)
		local before = rateOf(session, player)
		-- One that earns nothing much takes the place of the good one.
		local drill = find(session, player, function(building)
			return building.typeId == "drill"
		end)[1]
		request(session, player, {
			{ kind = "Remove", id = drill.id },
			{ kind = "Place", typeId = "drill", floor = 1, x = NODE.x, z = NODE.z, rot = 2, tier = 1 },
		})
		session:run(120)
		expect(session.server("src/server/play/EconomyService").cashPerSecond(player)).toBeCloseTo(before, before / 5)
		local now = rateOf(session, player)
		expect(now > 0 and now <= before / 2).toBe(true)
	end)

	it("is nothing for a save with a rate and nothing standing that could earn it", function()
		for _, portals in { 0, 3 } do
			local session = savedPortals(portals, true)
			savekit.playerData(session).skipTime(3600)
			local player, heard = join(session, 1)
			expect(rateOf(session, player)).toBe(0)
			expect(#portalsOf(session, player)).toBe(portals)
			expect(heard.vaults).toEqual({})
			-- Building doesn't bring the old rate back.
			request(session, player, { placing("drill", NODE.x, NODE.z), placing(PORTAL, 12, 6) })
			session:run(1)
			expect(rateOf(session, player)).toBe(0)
		end
	end)

	it("is nothing for someone who leaves before the next tick", function()
		local session, player = withPortals(2)
		local data = dataOf(session, player)
		removeAll(session, player)
		session:leave(player)
		expect(data.offlineRate).toBe(0)
	end)

	it("is half once half of it by value is sold", function()
		local session, player = withPortals(4)
		local before = rateOf(session, player)
		local portals = portalsOf(session, player)
		remove(session, player, { portals[1], portals[2] })
		expect(rateOf(session, player)).toBeCloseTo(before / 2, 0.1)
		-- Only once.
		session:run(0.1)
		expect(rateOf(session, player)).toBeCloseTo(before / 2, 0.1)
	end)

	it("is what is left of it when it's sold one by one", function()
		local session, player = withPortals(10)
		local before = rateOf(session, player)
		for i, portal in portalsOf(session, player) do
			if i <= 9 then
				remove(session, player, { portal })
				session:run(0.1)
			end
		end
		expect(rateOf(session, player)).toBeCloseTo(before / 10, before / 1000)
	end)

	it("hardly changes for one small part of a big factory", function()
		local session, player = withFactory(130)
		local before = rateOf(session, player)
		for _, typeId in { "belt", "drill" } do
			remove(session, player, {
				find(session, player, function(building)
					return building.typeId == typeId and building.floor == 1
				end)[1],
			})
			expect(rateOf(session, player)).toBeCloseTo(before, before / 100)
		end
	end)

	it("stays when something is put back within a tick, or moved", function()
		local session, player = withPortals(2)
		local before = rateOf(session, player)
		local portal = portalsOf(session, player)[1]
		-- In one request.
		request(session, player, { { kind = "Remove", id = portal.id }, placing(PORTAL, portal.x, portal.z) })
		expect(rateOf(session, player)).toBe(before)
		session:run(0.1)
		-- In two that come within one tick.
		portal = portalsOf(session, player)[1]
		local data = dataOf(session, player)
		remove(session, player, { portal })
		request(session, player, { placing(PORTAL, portal.x, portal.z) })
		session:run(0.1)
		expect(rateOf(session, player)).toBeCloseTo(before, before / 100)
		-- To another place on the floor.
		portal = portalsOf(session, player)[1]
		local cash = data.wallet.cash
		request(session, player, { { kind = "Move", id = portal.id, floor = 1, x = 12, z = 6, rot = 0 } })
		session:run(0.1)
		expect(data.wallet.cash).toBe(cash)
		expect(rateOf(session, player)).toBeCloseTo(before, before / 100)
	end)

	it("is as it was once a removed floor is put back", function()
		local session, player = withFactory(130)
		local before = rateOf(session, player)
		local floor = {}
		for _, building in layoutOf(session, player) do
			if building.floor == 6 then
				table.insert(floor, building)
			end
		end
		remove(
			session,
			player,
			find(session, player, function(building)
				return building.floor == 6
			end)
		)
		session:run(1)
		expect(rateOf(session, player) < before / 2).toBe(true)
		-- An undo comes in a later tick, once the removal has been done.
		putBack(session, player, floor)
		session:run(0.1)
		expect(rateOf(session, player)).toBeCloseTo(before, before / 50)
	end)

	it("comes back when a factory is laid out again", function()
		local session, player = withFactory(130)
		local before = rateOf(session, player)
		local layout = layoutOf(session, player)
		removeAll(session, player)
		session:run(1)
		expect(rateOf(session, player)).toBe(0)
		putBack(session, player, layout)
		session:run(1)
		expect(rateOf(session, player)).toBeCloseTo(before, before / 20)
	end)

	it("hardly changes when something dear is bought and sold again", function()
		local session, player = withPortals(1)
		local before = rateOf(session, player)
		local dear = {}
		for i = 2, 10 do
			table.insert(dear, placing(PORTAL, i * 2, 12))
		end
		request(session, player, dear)
		session:run(1)
		expect(rateOf(session, player)).toBeCloseTo(before, before / 10)
		local portals = portalsOf(session, player)
		table.remove(portals, 1)
		remove(session, player, portals)
		session:run(0.1)
		expect(rateOf(session, player)).toBeCloseTo(before, before / 10)
	end)

	it("runs out when a sold factory is swapped for dear buildings that earn nothing", function()
		local session, player = withPortals(4)
		local before = rateOf(session, player)
		-- All but the Drill, which earns nothing here.
		remove(session, player, portalsOf(session, player))
		session:run(1)
		expect(rateOf(session, player) < before / 100).toBe(true)
		local idle = {}
		for i = 1, 8 do
			table.insert(idle, placing(PORTAL, i * 2, 6))
		end
		request(session, player, idle)
		session:run(1)
		-- Twice as much stands, and it's no more than was earned.
		local swapped = rateOf(session, player)
		expect(swapped <= before and swapped > before * 0.9).toBe(true)
		session:run(300)
		expect(rateOf(session, player)).toBeCloseTo(before / 2, before / 50)
		session:run(300)
		expect(rateOf(session, player)).toBe(0)
	end)

	it("is nothing when they are left without a Drill, however dear they are", function()
		local session, player = withPortals(4)
		expect(rateOf(session, player) > 90).toBe(true)
		removeAll(session, player)
		session:run(0.1)
		local idle = {}
		for i = 1, 8 do
			table.insert(idle, placing(PORTAL, i * 2, 6))
		end
		request(session, player, idle)
		session:run(1)
		expect(rateOf(session, player)).toBe(0)
		-- What was earned before counts again once there is one.
		request(session, player, { placing("drill", NODE.x, NODE.z) })
		session:run(1)
		expect(rateOf(session, player) > 90).toBe(true)
	end)

	it("goes by what stood as they arrived, whatever they buy at once", function()
		local session = savedPortals(1)
		-- Before the first tick, so nothing has been measured.
		savekit.simOf(session).plotAdded:Connect(function(_, player)
			request(session, player, { placing(PORTAL, 4, 6), placing(PORTAL, 8, 6), placing(PORTAL, 12, 6) })
		end)
		local player = join(session, 1)
		local portals = portalsOf(session, player)
		expect(#portals).toBe(4)
		remove(session, player, { portals[2], portals[3], portals[4] })
		session:run(0.1)
		expect(rateOf(session, player)).toBeCloseTo(100, 5)
	end)

	it("starts again at a Recore, whatever was sold just before", function()
		local session, player = withPortals(2)
		remove(session, player, { portalsOf(session, player)[1] })
		session.server("src/server/play/EconomyService").restart(player)
		session:run(1)
		expect(rateOf(session, player)).toBe(0)
	end)
end)
