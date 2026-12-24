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

-- A copy of the player's plot, as their client has it.
local function copyOf(player: place.Player): any
	local world = player.client(SIM).new(player.client(CONTENT))
	world:addPlot(1, 0)
	world:restore(1, player.client(SIM_CLIENT).world():snapshot(1))
	return world
end

-- Adds the gems that crackers made on a tick to a list, the commonest first.
local function addGems(world: any, produced: any, list: { string })
	for _, item in world.catalog.content.items do
		if item.kind == "gem" then
			for _ = 1, simkit.total(produced, item.id) do
				table.insert(list, item.id)
			end
		end
	end
end

describe("a changed client", function()
	it("can't tell which gems come next by running its copy ahead", function()
		local session, player = begin({ 3, 2, 3 })
		local simService = session.server(SIM_SERVICE)
		local came: { string } = {}
		local isCounting = false
		simService.statsDrained:Connect(function(_, stats)
			if isCounting then
				addGems(simService.world(), stats.produced, came)
			end
		end)
		local right, total = 0, 0
		for _ = 1, 20 do
			local copy = copyOf(player)
			-- Up to where the server is now.
			while copy:tick(1) < simService.world():tick(1) do
				copy:stepPlot(1)
			end
			copy:drainStats(1)
			local foreseen: { string } = {}
			table.clear(came)
			isCounting = true
			session:run(10)
			isCounting = false
			while copy:tick(1) < simService.world():tick(1) do
				copy:stepPlot(1)
				addGems(copy, copy:drainStats(1).produced, foreseen)
			end
			for i, gem in came do
				total += 1
				right += if foreseen[i] == gem then 1 else 0
			end
		end
		expect(total > 1000).toBe(true)
		-- Three in five are the commonest, so that many are right by saying so every time.
		expect(right / total).toBeCloseTo(0.45, 0.2)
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
		print(rare,total)
		expect(total >= 100).toBe(true)
		-- 15% of geodes hold one.
		expect(rare / total).toBeCloseTo(0.15, 0.09)
	end)
end)
