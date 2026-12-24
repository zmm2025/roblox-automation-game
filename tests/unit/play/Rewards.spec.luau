--!strict
-- What a player is promised, they get: what a quest's card says it gives, a find they were told of, a meteor of their own.

local Content = require("../../../src/shared/content/Content")
local Grid = require("../../../src/shared/sim/Grid")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Table = { [string]: any }

local FIRST = Content.tuning.firstShiny

local function start(): any
	return place.start({ play = true, quiet = true })
end

local function server(session: any, name: string): any
	return session.server(`src/server/play/{name}`)
end

local function simOf(session: any): any
	return session.server("src/server/sim/SimService")
end

local function dataOf(session: any, player: any): any
	return server(session, "PlayerData").get(player)
end

-- Joins, and keeps what the server tells the player.
local function join(session: any, userId: number?): (any, Table)
	local player = session:join(userId)
	local heard: Table = { rewards = {}, world = {} }
	local net = player.client("build/net/Client")
	for _, name in { "Progress", "Unlocks" } do
		net[name].on(function(message: any)
			heard[name] = message
		end)
	end
	local lists: { [string]: { any } } = { Reward = heard.rewards, WorldEvent = heard.world }
	for name, list in lists do
		net[name].on(function(message: any)
			table.insert(list, message)
		end)
	end
	session:run(0.5)
	return player, heard
end

-- Finishes quests until the player is on a layer's quest, with a Recore where one is needed to go on.
local function reach(session: any, player: any, layer: number, quest: number)
	local progressService = server(session, "ProgressService")
	for _ = 1, 500 do
		local progress = dataOf(session, player).progress
		if progress.deepest == layer and progress.layers[layer].quest >= quest then
			break
		end
		if not progressService.completeQuest(player) then
			assert(server(session, "RecoreService").recore(player), "stuck")
		end
	end
	session:run(0.5)
end

-- Puts Drills on this many of floor 1's plain rocks, each with a belt to the Core: a line that never stops.
local function dig(session: any, player: any, count: number)
	local layout = {}
	for index = 1, count do
		local node = Content.floors[1].nodes[index]
		table.insert(layout, { typeId = "drill", floor = 1, x = node.x, z = node.z, rot = 2 })
	end
	local first = Content.floors[1].nodes[1]
	for z = first.z + 2, 21 do
		table.insert(layout, { typeId = "belt", floor = 1, x = first.x + 1, z = z, rot = 2 })
	end
	local refused = simOf(session).place(session.plots.getPlot(player), layout)
	assert(#refused == 0, `{#refused} of the buildings don't fit`)
	session:run(0.5)
end

local function variantsTold(heard: Table): { string }
	local told = {}
	for _, reward in heard.rewards do
		if reward.kind == "Variant" then
			table.insert(told, reward.variant)
		end
	end
	return told
end

local function foundIn(data: any, variant: string): boolean
	for _, variants in data.codex do
		if variants[variant] ~= nil then
			return true
		end
	end
	return false
end

describe("the quest card", function()
	it("says what claiming the quest gives, for every quest, before a Recore and after", function()
		local session = start()
		local player, heard = join(session)
		local Orders = player.client("src/client/state/Orders")
		local Wording = player.client("src/client/ui/Wording")
		local Progress = session.server("src/shared/rules/Progress")
		local progressService = server(session, "ProgressService")
		local wrong = {}
		for _ = 1, 500 do
			local active = Progress.active(dataOf(session, player).progress)
			if active == nil then
				if dataOf(session, player).progress.beacon > 0 then
					break
				end
				assert(server(session, "RecoreService").recore(player), "stuck")
			else
				local gives = {}
				for _, unlock in active.unlocks do
					table.insert(gives, Wording.rewardKey(unlock))
				end
				local order = Orders.of(heard.Progress, heard.Unlocks.recores)
				local says = table.concat(order.rewardKeys, " and ")
				if says ~= table.concat(gives, " and ") then
					table.insert(
						wrong,
						`layer {active.layer} quest {active.number} after {heard.Unlocks.recores} Recores says it `
							.. `unlocks {says}, and gives {table.concat(gives, " and ")}`
					)
				end
				progressService.completeQuest(player)
			end
			session:run(0.3)
		end
		expect(wrong).toEqual({})
	end)
end)

describe("the list of a layer's quests", function()
	it("can say what each asks for after a Recore, as the quest will", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		server(session, "RecoreService").recore(player)
		session:run(0.5)
		local Progress = player.client("src/shared/rules/Progress")
		local progressService = server(session, "ProgressService")
		expect(heard.Unlocks.cleared).toBe(4)
		for layer = 1, 5 do
			for number in Content.quests[layer] do
				expect(heard.Progress.layer).toBe(layer)
				expect(heard.Progress.quest).toBe(number)
				expect(Progress.goalOf(layer, number, heard.Unlocks.cleared).count).toBe(heard.Progress.count)
				progressService.completeQuest(player)
				session:run(0.3)
			end
		end
	end)
end)

describe("the first Shiny", function()
	it("still comes to a player who left before a Drill dug it", function()
		local session = start()
		local player = join(session)
		reach(session, player, FIRST.layer, FIRST.quest)
		-- Nothing is digging as the quest's fifth is sold.
		server(session, "EconomyService").sellByHand(player, { sunstone_bar = { none = FIRST.sold } })
		session:run(2)
		expect(dataOf(session, player).progress.firstShiny).toBe(true)
		session:leave(player)
		session:run(1)

		local again, heard = join(session, player.UserId)
		dig(session, again, 1)
		again.client("build/net/Client").Arrived.fire()
		session:run(10)
		expect(variantsTold(heard)[1]).toBe(FIRST.variant)
		expect(foundIn(dataOf(session, again), FIRST.variant)).toBe(true)
	end)

	it("waits until a returning player is past the title", function()
		local session = start()
		local player = join(session)
		reach(session, player, FIRST.layer, FIRST.quest)
		dig(session, player, 1)
		-- They leave as it is given, with a Drill running.
		dataOf(session, player).progress.firstShiny = true
		session:leave(player)
		session:run(1)

		local again, heard = join(session, player.UserId)
		session:run(10)
		expect(variantsTold(heard)).toEqual({})
		expect(foundIn(dataOf(session, again), FIRST.variant)).toBe(false)
		again.client("build/net/Client").Arrived.fire()
		session:run(5)
		expect(variantsTold(heard)).toEqual({ FIRST.variant })
		expect(foundIn(dataOf(session, again), FIRST.variant)).toBe(true)
	end)

	it("comes only once to a player who found it", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, FIRST.layer, FIRST.quest)
		dig(session, player, 1)
		server(session, "EconomyService").sellByHand(player, { sunstone_bar = { none = FIRST.sold } })
		session:run(10)
		expect(variantsTold(heard)).toEqual({ FIRST.variant })
		session:leave(player)
		session:run(1)
		local _, after = join(session, player.UserId)
		session:run(5)
		expect(variantsTold(after)).toEqual({})
	end)
end)

describe("rare finds", function()
	it("all come, when several are due at once and one Drill digs", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 1, 4)
		local luck = server(session, "LuckService")
		-- As after a long stop, when every one that came due was held for a Drill.
		luck.force(player, "shiny")
		luck.force(player, "golden")
		luck.force(player, "prismatic")
		dig(session, player, 1)
		session:run(30)
		local told = variantsTold(heard)
		for _, variant in { "shiny", "golden", "prismatic" } do
			expect(`{variant} told {table.find(told, variant) ~= nil}`).toBe(`{variant} told true`)
			expect(`{variant} found {foundIn(dataOf(session, player), variant)}`).toBe(`{variant} found true`)
		end
	end)
end)

describe("a rare find that has been announced", function()
	-- Waits for a find to be announced, and stops before its Drill digs it.
	local function announce(session: any, player: any, heard: Table, variant: string)
		server(session, "LuckService").force(player, variant)
		for _ = 1, 100 do
			session:run(0.1)
			if table.find(variantsTold(heard), variant) then
				break
			end
		end
		expect(table.find(variantsTold(heard), variant) ~= nil).toBe(true)
		expect(foundIn(dataOf(session, player), variant)).toBe(false)
	end

	local function countOf(list: { string }, wanted: string): number
		local count = 0
		for _, value in list do
			count += if value == wanted then 1 else 0
		end
		return count
	end

	it("still comes when its Drill is removed first, and isn't announced again", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 1, 4)
		dig(session, player, 1)
		announce(session, player, heard, "golden")
		local plotIndex = session.plots.getPlot(player)
		local node = Content.floors[1].nodes[1]
		local sim = simOf(session)
		sim.issue(plotIndex, { kind = "Remove", id = sim.world():buildingAt(plotIndex, 1, node.x, node.z).id })
		session:run(3)
		expect(foundIn(dataOf(session, player), "golden")).toBe(false)
		sim.place(plotIndex, { { typeId = "drill", floor = 1, x = node.x, z = node.z, rot = 2 } })
		session:run(20)
		expect(foundIn(dataOf(session, player), "golden")).toBe(true)
		expect(countOf(variantsTold(heard), "golden")).toBe(1)
	end)

	it("comes only once when its Drill digs it", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 1, 4)
		dig(session, player, 1)
		local found = 0
		simOf(session).statsDrained:Connect(function(_, stats)
			local ore = stats.produced.sunstone_ore
			found += if ore then ore.golden or 0 else 0
		end)
		announce(session, player, heard, "golden")
		session:run(20)
		expect(found).toBe(1)
		expect(countOf(variantsTold(heard), "golden")).toBe(1)
	end)

	it("goes with the run at a Recore, but for a first Shiny still owed", function()
		local session = start()
		local player, heard = join(session)
		-- No Drill has run, so the first Shiny is waiting for one.
		reach(session, player, 4, #Content.quests[4] + 1)
		server(session, "LuckService").force(player, "golden")
		expect(server(session, "RecoreService").recore(player) ~= nil).toBe(true)
		session:run(1)
		dig(session, player, 1)
		session:run(15)
		expect(variantsTold(heard)).toEqual({ FIRST.variant })
		expect(foundIn(dataOf(session, player), FIRST.variant)).toBe(true)
		expect(foundIn(dataOf(session, player), "golden")).toBe(false)
	end)

	it("isn't announced again when a Recore comes before a first Shiny is dug", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		dig(session, player, 1)
		for _ = 1, 100 do
			if #variantsTold(heard) > 0 then
				break
			end
			session:run(0.1)
		end
		expect(foundIn(dataOf(session, player), FIRST.variant)).toBe(false)
		server(session, "RecoreService").recore(player)
		session:run(1)
		dig(session, player, 1)
		session:run(15)
		expect(variantsTold(heard)).toEqual({ FIRST.variant })
		expect(foundIn(dataOf(session, player), FIRST.variant)).toBe(true)
	end)
end)

describe("a new player's own meteor", function()
	it("finds the only room there is, however small", function()
		local session = start()
		local player = join(session)
		local sim = simOf(session)
		local plotIndex = session.plots.getPlot(player)
		reach(session, player, 1, 5)
		local layout = {}
		for x = 0, Grid.SIZE - 1, 2 do
			for z = 0, Grid.SIZE - 1, 2 do
				table.insert(layout, { typeId = "belt", floor = 1, x = x, z = z, rot = 2 })
			end
		end
		sim.place(plotIndex, layout)
		session:run(0.5)
		local events = server(session, "EventService")
		expect(events.force("miniMeteor", player)).toBe(false)
		-- One Belt goes, well away from any rock, which leaves four places that a meteor fits. If the first look finds
		-- one, the Belt goes back and another goes instead: what counts is a place that the first look misses.
		local missed, landed = false, false
		for _, belt in layout do
			local clear = belt.x >= 2 and belt.x <= 20 and belt.z >= 2 and belt.z <= 14
			for _, node in Content.floors[1].nodes do
				if math.abs(node.x - belt.x) <= 3 and math.abs(node.z - belt.z) <= 3 then
					clear = false
				end
			end
			local at = if clear then sim.world():buildingAt(plotIndex, 1, belt.x, belt.z) else nil
			if at then
				sim.issue(plotIndex, { kind = "Remove", id = at.id })
				session:run(0.5)
				missed = not events.force("miniMeteor", player)
				if missed then
					break
				end
				sim.place(plotIndex, { belt })
				session:run(0.5)
			end
		end
		expect(missed).toBe(true)
		for _ = 1, 200 do
			landed = landed or events.force("miniMeteor", player)
		end
		expect(landed).toBe(true)
	end)

	it("waits for a place to land rather than being used up", function()
		local session = start()
		local player, heard = join(session)
		local sim = simOf(session)
		local plotIndex = session.plots.getPlot(player)
		reach(session, player, 1, 5)
		-- Belts two cells apart each way, so there's no room for a meteor, which is two cells wide.
		local layout = {}
		for x = 0, Grid.SIZE - 1, 2 do
			for z = 0, Grid.SIZE - 1, 2 do
				table.insert(layout, { typeId = "belt", floor = 1, x = x, z = z, rot = 2 })
			end
		end
		sim.place(plotIndex, layout)
		session:run(0.5)
		local events = server(session, "EventService")
		expect(events.force("miniMeteor", player)).toBe(false)
		expect(dataOf(session, player).progress.miniMeteor).toBe(false)

		-- Room again.
		for _, building in sim.world():layout(plotIndex) do
			local at = sim.world():buildingAt(plotIndex, 1, building.x, building.z)
			sim.issue(plotIndex, { kind = "Remove", id = at.id })
		end
		session:run(1)
		expect(events.force("miniMeteor", player)).toBe(true)
		expect(dataOf(session, player).progress.miniMeteor).toBe(true)
		local strikes = 0
		session:run(0.5)
		for _, message in heard.world do
			strikes += if message.kind == "Strikes" then #message.strikes else 0
		end
		expect(strikes >= 1).toBe(true)
	end)
end)

describe("an event that a new player wasn't told of", function()
	it("pays them without a notice", function()
		local session = start()
		local player, heard = join(session)
		local sparks = dataOf(session, player).wallet.sparks
		-- They never come the same twice in a row, so one that pays everyone comes within a few.
		for _ = 1, 100 do
			session:run(60)
			if dataOf(session, player).wallet.sparks > sparks then
				break
			end
		end
		session:run(1)
		expect(dataOf(session, player).wallet.sparks).toBe(sparks + Content.tuning.sparks.serverEvent)
		for _, message in heard.world do
			expect(message.kind == "Schedule" and message.event ~= nil).toBe(false)
			expect(message.kind == "Thanks").toBe(false)
		end
	end)
end)

describe("an overcharge", function()
	it("ends with the floor it was on, at a Recore", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		local plotIndex = session.plots.getPlot(player)
		local function standOn(floor: number, x: number, z: number)
			local wx, wy, wz = WorldConfig.cellToWorldXYZ(plotIndex, floor, x, z)
			player.Character = { PrimaryPart = { Position = { X = wx, Y = wy + 3, Z = wz } } }
		end
		standOn(1, 2, 2)
		local veins = server(session, "VeinService")
		expect(veins.begin(player)).toBe(true)
		expect(veins.state(player).vein.floor).toBe(1)
		for _ = 1, Content.handTools.hyperVein.hitsToOvercharge do
			veins.hit(plotIndex, player)
		end
		session:run(0.5)
		expect(veins.state(player).overcharge.floor).toBe(1)

		server(session, "RecoreService").recore(player)
		session:run(1)
		expect(veins.state(player).overcharge).toBe(nil)
		local last = nil
		for _, message in heard.world do
			last = if message.kind == "Overcharge" then message else last
		end
		-- 0 tells every client that it's over.
		expect(last.endsAt).toBe(0)
	end)
end)
