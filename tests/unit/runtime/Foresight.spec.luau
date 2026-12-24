--!strict
-- A changed client that tries to know what the server is going to roll. It has everything the server sends it, the whole
-- game's code, and as much time as it likes.

local harness = require("../../harness")
local place = require("../../place")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local S = simkit.S
local put = simkit.put

local SIM_SERVICE = "src/server/sim/SimService"
local SIM_CLIENT = "src/client/sim/SimClient"
local BUILD_CLIENT = "src/client/sim/BuildClient"
local SIM = "src/shared/sim/Sim"
local CONTENT = "src/shared/content/Content"

-- Three lines on floor 2, each a drill on a geode rock that feeds a cracker that feeds a portal.
local COLUMNS = { { 16, 1 }, { 10, 1 }, { 6, 3 } }

local function line(at: { number }, tier: number): { any }
	local x, z = at[1], at[2]
	return {
		put("drill", x, z, S, { floor = 2, tier = 3 }),
		put("cracker", x, z + 2, S, { floor = 2, tier = tier }),
		put("cash_portal", x, z + 4, S, { floor = 2 }),
	}
end

-- A server with one player, whose plot has the lines on it.
local function begin(tiers: { number }, seed: number?): (place.Session, place.Player)
	local session = place.start({ quiet = true, seed = seed })
	local player = session:join()
	session:run(0.5)
	local simService = session.server(SIM_SERVICE)
	simService.unlockFloor(1, 2)
	-- The gems that a layer 3 quest unlocks too, so that some are very rare.
	simService.issue(1, { kind = "UnlockRecipe", recipeId = "crack_geode_rare" })
	local layout: { any } = {}
	for i, tier in tiers do
		for _, building in line(COLUMNS[i], tier) do
			table.insert(layout, building)
		end
	end
	expect(simService.place(1, layout)).toEqual({})
	session:run(1)
	return session, player
end

-- A copy of the player's plot, as their client has it. It isn't live, so it rolls with what it has.
local function copyOf(player: place.Player): any
	local world = player.client(SIM).new(player.client(CONTENT))
	world:addPlot(1, 0)
	world:restore(1, player.client(SIM_CLIENT).world():snapshot(1))
	return world
end

-- Adds the gems that were sold on a tick to a list, in the order that the plot's portals sold them. Portals go in the same
-- order in every copy.
local function addGems(events: { any }, list: { string })
	for _, event in events do
		if event.kind == "Sold" then
			table.insert(list, event.item)
		end
	end
end

-- Keeps the last luck a player was sent.
local function listen(player: place.Player): { luck: number? }
	local heard: { luck: number? } = { luck = nil }
	local net = player.client("build/net/Client")
	if net.TickLuck then
		net.TickLuck.on(function(message: any)
			heard.luck = message.luck
		end)
	end
	return heard
end

-- How many gems a changed client calls right, out of 1. It runs its copy ahead with only the seed, or with the last luck
-- that it was sent too.
local function callGems(usesLuck: boolean): number
	local session, player = begin({ 3, 2, 3 })
	local heard = listen(player)
	local simService = session.server(SIM_SERVICE)
	local came: { string } = {}
	local isCounting = false
	simService.statsDrained:Connect(function(_, stats)
		if isCounting then
			addGems(stats.events, came)
		end
	end)
	local right, total = 0, 0
	for _ = 1, 30 do
		local copy = copyOf(player)
		-- Up to where the server is now.
		local luck = if usesLuck then heard.luck else nil
		while copy:tick(1) < simService.world():tick(1) do
			copy:stepPlot(1, luck)
		end
		copy:drainStats(1)
		local foreseen: { string } = {}
		table.clear(came)
		isCounting = true
		session:run(10)
		isCounting = false
		while copy:tick(1) < simService.world():tick(1) do
			copy:stepPlot(1, luck)
			addGems(copy:drainStats(1).events, foreseen)
		end
		-- All but the ones whose crafts had started, which the server had rolled by then.
		for i = 7, #came do
			total += 1
			right += if foreseen[i] == came[i] then 1 else 0
		end
	end
	expect(total > 1000).toBe(true)
	return right / total
end

describe("a changed client", function()
	it("can't tell which gems come next by running its copy ahead", function()
		-- One that calls gems as often as they come is right 43% of the time: 0.6^2 + 0.25^2 + 0.1^2 and so on.
		expect(callGems(false)).toBeCloseTo(0.43, 0.05)
		expect(callGems(true)).toBeCloseTo(0.43, 0.05)
	end)

	it("is sent the same whatever is about to be rolled", function()
		-- Two servers that differ only in their secret, and everything they send up to when the first craft starts.
		local function sent(secret: number): (string, string)
			local session = place.start({ quiet = true, secret = secret })
			local before, after = {}, {}
			local hasRolled = false
			session.tap = function(_, data)
				table.insert(if hasRolled then after else before, buffer.tostring(data))
			end
			session:join()
			session:run(0.5)
			local simService = session.server(SIM_SERVICE)
			simService.unlockFloor(1, 2)
			simService.place(1, line(COLUMNS[1], 3))
			simService.statsDrained:Connect(function()
				hasRolled = hasRolled or simService.world().plots[1].rolls > 0
			end)
			session:run(20)
			expect(hasRolled).toBe(true)
			return table.concat(before), table.concat(after)
		end
		local before, after = sent(1)
		local otherBefore, otherAfter = sent(2)
		expect(#before > 100).toBe(true)
		expect(before == otherBefore).toBe(true)
		expect(after == otherAfter).toBe(false)
	end)

	it("is sent the luck of a tick only once the tick has run", function()
		local session = place.start({ quiet = true })
		local rolledWith: { [string]: boolean } = {}
		local sent: { string } = {}
		session.tap = function(_, data)
			table.insert(sent, buffer.tostring(data))
		end
		local player = session:join()
		session:run(0.5)
		local simService = session.server(SIM_SERVICE)
		simService.unlockFloor(1, 2)
		simService.place(1, line(COLUMNS[1], 3))
		local world = simService.world()
		local step = world.step
		local early = 0
		world.step = function(self, luck: number)
			local bytes = string.pack("<I4", luck)
			for _, message in sent do
				if string.find(message, bytes, 1, true) then
					early += 1
				end
			end
			rolledWith[bytes] = true
			return step(self, luck)
		end
		local heard = 0
		player.client("build/net/Client").TickLuck.on(function(message: any)
			heard += 1
			expect(rolledWith[string.pack("<I4", message.luck)]).toBe(true)
		end)
		session:run(60)
		expect(heard > 50).toBe(true)
		expect(early).toBe(0)
	end)

	it("can't keep a geode back until a rare gem is next", function()
		-- One cracker uses up what comes. The other is paused, so that its drill holds on to its geode, and is let go for
		-- just long enough to take one when the copy says that it will be rare.
		local session, player = begin({ 3, 3 })
		local simService, buildClient = session.server(SIM_SERVICE), player.client(BUILD_CLIENT)
		local world = simService.world()
		local held = world:buildingAt(1, 2, COLUMNS[2][1], COLUMNS[2][2] + 2).id
		local portal = world:buildingAt(1, 2, COLUMNS[2][1], COLUMNS[2][2] + 4).id
		local common = { gem_common = true, gem_uncommon = true }
		local function pause(paused: boolean)
			buildClient.batch({ { kind = "Pause", id = held, paused = paused } })
		end
		-- Whether the next geode it lets go holds a rare gem, as far as its copy knows.
		local function isRareNext(): boolean
			local copy = copyOf(player)
			while copy:tick(1) < world:tick(1) do
				copy:stepPlot(1)
			end
			copy:apply(1, { kind = "Pause", id = held, paused = false })
			copy:stepPlot(1)
			copy:stepPlot(1)
			copy:apply(1, { kind = "Pause", id = held, paused = true })
			copy:drainStats(1)
			for _ = 1, 12 do
				copy:stepPlot(1)
				for _, event in copy:drainStats(1).events do
					if event.kind == "Sold" and event.seller == portal then
						return not common[event.item]
					end
				end
			end
			return false
		end

		pause(true)
		session:run(3)
		local rare, total = 0, 0
		simService.statsDrained:Connect(function(_, stats)
			for _, event in stats.events do
				if event.kind == "Sold" and event.seller == portal then
					total += 1
					rare += if common[event.item] then 0 else 1
				end
			end
		end)
		for _ = 1, 4000 do
			if total >= 100 then
				break
			end
			if isRareNext() then
				pause(false)
				session:run(0.2)
				pause(true)
				session:run(1.3)
			else
				session:run(0.1)
			end
		end
		expect(total >= 100).toBe(true)
		-- 15% of geodes hold one.
		expect(rare / total).toBeCloseTo(0.15, 0.09)
	end)

	it("can't tell when a rare variant comes, even with the number the server's luck began with", function()
		-- That number has 32 bits. Every one can be tried on a PC in a minute, and only one fits a few waits.
		local session = place.start({ play = true, quiet = true })
		local Luck = session.server("src/shared/rules/Luck")
		local new, clock = Luck.new, nil :: any
		Luck.new = function(...)
			clock = new(...)
			return clock
		end
		session:join()
		session:run(0.5)
		local index = Luck.indexOf("shiny")
		local shiny
		for _, countdown in clock.countdowns do
			if countdown.variant == "shiny" then
				shiny = countdown
			end
		end
		local called = 0
		for _ = 1, 20 do
			local foreseen = Luck.draw(clock.seed, index, shiny.draws + 1, shiny.mean)
			Luck.step(clock, 10_000, 1_000, true)
			called += if math.abs(shiny.left - foreseen) < 1 then 1 else 0
		end
		expect(called <= 2).toBe(true)
	end)

	it("can't tell which gem it mines next, even with the number its pickaxe's luck began with", function()
		local session = place.start({ play = true, quiet = true })
		local player = session:join()
		session:run(0.5)
		local Mining = session.server("src/shared/rules/Mining")
		local tools = session.server("src/server/play/MiningService").toolsOf(player)
		local copy = Mining.new(tools.seed)
		copy.gems = tools.gems
		local called = 0
		for _ = 1, 400 do
			called += if Mining.gem(copy).item == Mining.gem(tools).item then 1 else 0
		end
		-- One that calls gems as often as they come is right 48% of the time.
		expect(called / 400).toBeCloseTo(0.48, 0.1)
	end)
end)
