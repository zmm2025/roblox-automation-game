--!strict
-- What selling buildings does to the rate that time away is paid at.

local Content = require("../../../src/shared/content/Content")
local harness = require("../../harness")
local savekit = require("../../savekit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local start, join, dataOf, layoutOf = savekit.start, savekit.join, savekit.dataOf, savekit.layoutOf

type Table = { [string]: any }

local PORTAL = "cash_portal"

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

-- Saves of someone whose last visit earned $100 a second, with this many Cash Portals, which all cost the same.
local function savedPortals(count: number): any
	local disk: Table = {}
	local session = start({ disk = disk })
	local player = join(session)
	local portals = {}
	for i = 1, count do
		table.insert(portals, { typeId = PORTAL, floor = 1, x = i * 2, z = 12, rot = 0, tier = 1 })
	end
	savekit.build(session, player, portals)
	session:leave(player)
	local data = disk[savekit.KEY].data
	data.offlineRate = 100
	data.progress.buildings = { [PORTAL] = true }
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
		expect(rateOf(session, player)).toBeCloseTo(before / 2, 0.01)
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
		removeAll(session, player)
		session:run(1)
		expect(rateOf(session, player)).toBe(0)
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
