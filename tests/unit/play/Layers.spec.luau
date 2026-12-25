--!strict
-- Layers 4 to 6 on the server: quest goals, boosted recipes, settings, the Recore, blueprints and the
-- finale.

local Content = require("../../../src/shared/content/Content")
local Prices = require("../../../src/shared/rules/Prices")
local Recore = require("../../../src/shared/rules/Recore")
local Settings = require("../../../src/shared/rules/Settings")
local harness = require("../../harness")
local place = require("../../place")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Table = { [string]: any }

local NODE = Content.floors[1].nodes[1]
local DRILL = { kind = "Place", typeId = "drill", floor = 1, x = NODE.x, z = NODE.z, rot = 2 }

-- A list of anything, which a table literal of mixed types can't be.
local function pack(...: any): { any }
	return { ... }
end

local function start(): any
	return place.start({ play = true } :: any)
end

local function join(session: any): (any, Table)
	local player = session:join()
	local heard: Table = { rewards = {}, upgrades = {}, rebuilds = {}, blueprints = {} }
	local net = player.client("build/net/Client")
	for _, name in { "Wallet", "Progress", "Unlocks" } do
		net[name].on(function(message: any)
			heard[name] = message
		end)
	end
	local lists = {
		Reward = heard.rewards,
		UpgradeResult = heard.upgrades,
		RebuildResult = heard.rebuilds,
		Blueprints = heard.blueprints,
	}
	for name, list in lists :: Table do
		net[name].on(function(message: any)
			table.insert(list, message)
		end)
	end
	session:run(0.5)
	return player, heard
end

local function server(session: any, name: string): any
	return session.server(`src/server/{name}`)
end

local function dataOf(session: any, player: any): any
	return server(session, "play/PlayerData").get(player)
end

local function build(session: any, player: any, commands: { any }): string
	local request = player.client("src/client/sim/BuildClient").batch(commands)
	session:run(0.5)
	return request.reason
end

local function count(rewards: { any }, kind: string): number
	local total = 0
	for _, reward in rewards do
		if reward.kind == kind then
			total += 1
		end
	end
	return total
end

-- Finishes quests until the player is on `layer`'s quest `quest`, doing a Recore when one is needed to go on.
local function reach(session: any, player: any, layer: number, quest: number)
	local progressService = server(session, "play/ProgressService")
	local recoreService = server(session, "play/RecoreService")
	for _ = 1, 500 do
		local progress = dataOf(session, player).progress
		local at = progress.layers[progress.deepest]
		if progress.deepest == layer and at.quest >= quest then
			break
		end
		if not progressService.completeQuest(player) then
			assert(recoreService.recore(player), "stuck")
		end
	end
	session:run(0.5)
end

local function plotOf(session: any, player: any): number
	return session.plots.getPlot(player)
end

local function layoutOf(session: any, player: any): { any }
	return server(session, "sim/SimService").layout(plotOf(session, player))
end

describe("quest goals", function()
	it("count the buildings that stand on the plot, and go down when one goes", function()
		local session = start()
		local player, heard = join(session)
		local number = 0
		for index, quest in Content.quests[1] do
			if quest.goal.kind == "have" and quest.goal.id == "drill" then
				number = index
				break
			end
		end
		reach(session, player, 1, number)
		local goal = Content.quests[1][number].goal
		server(session, "play/EconomyService").giveCash(player, 1_000_000)
		local drills = {}
		for index = 1, goal.count do
			local node = Content.floors[1].nodes[index]
			table.insert(drills, { kind = "Place", typeId = "drill", floor = 1, x = node.x, z = node.z, rot = 2 })
		end
		expect(build(session, player, drills)).toBe("Ok")
		session:run(1)
		expect(heard.Progress.quest).toBe(number)
		expect(heard.Progress.sold).toBe(goal.count)
		expect(heard.Progress.met).toBe(true)
		local last = Content.floors[1].nodes[goal.count]
		local world = server(session, "sim/SimService").world()
		local drill = world:buildingAt(plotOf(session, player), 1, last.x, last.z)
		expect(build(session, player, { { kind = "Remove", id = drill.id } })).toBe("Ok")
		session:run(1)
		expect(heard.Progress.sold).toBe(goal.count - 1)
		expect(heard.Progress.met).toBe(false)
		expect(server(session, "play/ProgressService").claimQuest(player)).toBe(false)
	end)

	it("for what a belt brings don't count what the player sells by hand", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 1, 2)
		local goal = Content.quests[1][2].goal :: any
		expect(goal.by).toBe("belt")
		server(session, "play/EconomyService").sellByHand(player, { [goal.item] = { none = 10 } })
		session:run(0.5)
		expect(heard.Progress.quest).toBe(2)
		expect(heard.Progress.sold).toBe(0)
	end)
end)

describe("the Recore", function()
	it("is offered once layer 4 is done, and not before", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 4, #Content.quests[4])
		expect(heard.Unlocks.recoreReady).toBe(false)
		expect(server(session, "play/RecoreService").recore(player)).toBe(nil)
		server(session, "play/ProgressService").completeQuest(player)
		for _ = 1, 10 do
			server(session, "play/ProgressService").completeQuest(player)
		end
		session:run(0.5)
		expect(heard.Unlocks.recoreReady).toBe(true)
	end)

	it("keeps and resets the right things", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		local economy = server(session, "play/EconomyService")
		economy.giveCash(player, 100_000)
		expect(build(session, player, { DRILL })).toBe("Ok")
		local data = dataOf(session, player)
		data.upgrades.pickaxe_power = 4
		local sparks = data.wallet.sparks
		local expected = Recore.gain(data.wallet)
		expect(expected > 0).toBe(true)

		local paid = server(session, "play/RecoreService").recore(player)
		session:run(1)
		expect(paid).toBe(expected)
		data = dataOf(session, player)
		expect(data.wallet.shards).toBe(expected)
		expect(data.wallet.sparks).toBe(sparks)
		expect(data.wallet.cash).toBe(Content.tuning.startingCash)
		expect(data.progress.deepest).toBe(1)
		expect(data.progress.recores).toBe(1)
		expect(data.progress.cleared).toBe(4)
		expect(data.upgrades.pickaxe_power).toBe(1)
		-- Unlocks are kept.
		expect(data.progress.tracks.pickaxe_power ~= nil).toBe(true)
		expect(#layoutOf(session, player)).toBe(0)
		expect(session.plots.getUnlocked(plotOf(session, player))).toBe(1)
		expect(#data.blueprints[1]).toBe(1)
		expect(count(heard.rewards, "Recored")).toBe(1)
		expect(#heard.blueprints).toBe(1)
		expect(heard.Unlocks.recores).toBe(1)
		expect(heard.Wallet.shards).toBe(expected)
		-- The quests of the layers cleared before are smaller.
		expect(heard.Progress.count).toBe(
			math.ceil(Content.quests[1][1].goal.count * Content.tuning.recore.questPermille / 1000)
		)
	end)

	it("empties the backpack, and says so", function()
		local session = start()
		local player = join(session)
		local bag: any = nil
		player.client("build/net/Client").Backpack.on(function(message: any)
			bag = message
		end)
		reach(session, player, 4, #Content.quests[4] + 1)
		server(session, "play/MiningService").fill(player, "ember_ore", 5)
		session:run(0.5)
		expect(bag.count).toBe(5)
		server(session, "play/RecoreService").recore(player)
		session:run(0.5)
		expect(server(session, "play/MiningService").bag(player)).toEqual({})
		expect(bag.count).toBe(0)
	end)

	it("counts offline cash nobody has claimed, and leaves none for the new run", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		local data = dataOf(session, player)
		local without = Recore.gain(data.wallet)
		data.vault.cash = 50_000_000
		data.vault.seconds = 3600
		local lifetime = data.wallet.lifetime

		local paid = server(session, "play/RecoreService").recore(player)
		player.client("build/net/Client").ClaimVault.fire()
		session:run(1)
		expect(dataOf(session, player).wallet.cash).toBe(Content.tuning.startingCash)
		expect(heard.Wallet.cash).toBe(Content.tuning.startingCash)
		-- What a player who claimed it first gets.
		expect(dataOf(session, player).wallet.lifetime).toBe(lifetime + 50_000_000)
		expect(paid).toBe(Recore.shardsFor(lifetime + 50_000_000))
		expect(paid > without).toBe(true)
	end)

	it("lets a floor be built again from its blueprint, for a price", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		server(session, "play/EconomyService").giveCash(player, 100_000)
		expect(build(session, player, { DRILL })).toBe("Ok")
		server(session, "play/RecoreService").recore(player)
		session:run(0.5)

		local recoreService = server(session, "play/RecoreService")
		dataOf(session, player).wallet.cash = 0
		-- It says how much is missing for the Drill.
		expect(pack(recoreService.rebuild(player, 1))).toEqual(pack("CannotAfford", 0, Prices.place("drill", 1, 0)))
		server(session, "play/EconomyService").giveCash(player, 100_000)
		local net = player.client("build/net/Client")
		net.RebuildFloor.fire({ floor = 1 })
		session:run(1)
		local last = heard.rebuilds[#heard.rebuilds]
		expect(last.ok).toBe(true)
		expect(last.changes >= 1).toBe(true)
		local drills = 0
		for _, building in layoutOf(session, player) do
			if building.typeId == "drill" then
				drills += 1
			end
		end
		expect(drills).toBe(1)
		-- Nothing is left to do.
		expect((recoreService.rebuild(player, 1))).toBe("Nothing")

		-- With a second Drill about to be built, a third costs what a third does, and working that out doesn't take a copy of
		-- the plot.
		local simService = server(session, "sim/SimService")
		local plotIndex = plotOf(session, player)
		local other = Content.floors[1].nodes[2]
		local third = Content.floors[1].nodes[3]
		expect(
			simService.issue(
				plotIndex,
				{ kind = "Place", typeId = "drill", floor = 1, x = other.x, z = other.z, rot = 2 }
			)
		).toBe(true)
		local copies = 0
		local sim = session.server("src/shared/sim/Sim")
		local original = sim.new
		sim.new = function(content)
			copies += 1
			return original(content)
		end
		local saved = { { { typeId = "drill", floor = 1, x = third.x, z = third.z, rot = 2 } } }
		local plan = simService.planRebuild(plotIndex, saved, 1, dataOf(session, player).upgrades, {}, nil)
		sim.new = original
		expect(#plan.commands).toBe(1)
		expect(plan.price).toBe(Prices.place("drill", 1, 2))
		expect(copies).toBe(0)
		expect(pack(recoreService.rebuild(player, 3))).toEqual(pack("NoBlueprint", 0, 0))
	end)
end)

describe("asking for a Recore", function()
	it("does one when it can be done, and nothing when it can't", function()
		local session = start()
		local player, heard = join(session)
		local net = player.client("build/net/Client")
		reach(session, player, 2, 1)
		local cash = dataOf(session, player).wallet.cash
		net.Recore.fire()
		session:run(1)
		expect(dataOf(session, player).progress.recores).toBe(0)
		expect(dataOf(session, player).progress.deepest).toBe(2)
		expect(dataOf(session, player).wallet.cash).toBe(cash)

		reach(session, player, 4, #Content.quests[4] + 1)
		local sentHome = {}
		session.plots.sendHome = function(who: any)
			table.insert(sentHome, who)
		end
		-- One press too many starts no second one.
		net.Recore.fire()
		net.Recore.fire()
		session:run(1)
		expect(dataOf(session, player).progress.recores).toBe(1)
		expect(dataOf(session, player).progress.deepest).toBe(1)
		expect(count(heard.rewards, "Recored")).toBe(1)
		-- Off the floors that have just shut.
		expect(sentHome).toEqual({ player })
	end)

	it("keeps the boosted recipes working on the new plot", function()
		local session = start()
		local player = join(session)
		reach(session, player, 6, #Content.quests[6] + 1)
		local world = server(session, "sim/SimService").world()
		local plotIndex = plotOf(session, player)
		local before = {}
		for id in dataOf(session, player).progress.recipes do
			expect(world:hasRecipe(plotIndex, id)).toBe(true)
			table.insert(before, id)
		end
		expect(#before > 0).toBe(true)
		expect(server(session, "play/RecoreService").recore(player) ~= nil).toBe(true)
		session:run(1)
		for _, id in before do
			expect(world:hasRecipe(plotIndex, id)).toBe(true)
		end
	end)
end)

describe("asking for a floor's blueprint", function()
	-- A player just after a Recore, whose floor 1 had a Drill on it, with the cash to build it again.
	local function recored(): (any, any, Table)
		local session = start()
		local player, heard = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		server(session, "play/EconomyService").giveCash(player, 100_000)
		expect(build(session, player, { DRILL })).toBe("Ok")
		server(session, "play/RecoreService").recore(player)
		server(session, "play/EconomyService").giveCash(player, 100_000)
		session:run(1)
		return session, player, heard
	end

	it("shows on the player's own screen: the empty plot after the Recore, then what is built", function()
		local session = start()
		local player = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		server(session, "play/EconomyService").giveCash(player, 100_000)
		expect(build(session, player, { DRILL })).toBe("Ok")
		local simClient = player.client("src/client/sim/SimClient")
		local plotIndex = plotOf(session, player)
		session:run(1)
		expect(#simClient.world():layout(plotIndex)).toBe(1)
		expect(simClient.plotInfo(plotIndex).unlockedFloors).toBe(4)

		player.client("build/net/Client").Recore.fire()
		session:run(0.5)
		expect(simClient.plotInfo(plotIndex).unlockedFloors).toBe(1)
		expect(simClient.world():layout(plotIndex)).toEqual({})
		expect(simClient.world():floors(plotIndex)).toBe(1)

		server(session, "play/EconomyService").giveCash(player, 100_000)
		player.client("build/net/Client").RebuildFloor.fire({ floor = 1 })
		session:run(0.5)
		expect(#simClient.world():layout(plotIndex)).toBe(1)
		session:run(30)
		local stats = simClient.stats().plots[plotIndex]
		expect(stats.mismatches).toBe(0)
		expect(stats.matches > 0).toBe(true)
	end)

	it("starts from an empty plot, whatever was on its way when the Recore came", function()
		local session = start()
		local player = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		local simService = server(session, "sim/SimService")
		local plotIndex = plotOf(session, player)
		-- Paid for, and not built until the next tick.
		server(session, "play/EconomyService").giveCash(player, 100_000)
		expect(simService.requestFor(player, plotIndex, { DRILL })).toBe("Ok")
		server(session, "play/RecoreService").recore(player)
		-- The same place is free on the new plot, even before that tick.
		server(session, "play/EconomyService").giveCash(player, 100_000)
		expect((server(session, "play/RecoreService").rebuild(player, 1))).toBe("Ok")
		session:run(0.5)
		expect(#layoutOf(session, player)).toBe(1)

		local other = Content.floors[1].nodes[2]
		reach(session, player, 6, #Content.quests[6] + 1)
		simService.issue(plotIndex, { kind = "Place", typeId = "drill", floor = 1, x = other.x, z = other.z, rot = 2 })
		server(session, "play/RecoreService").recore(player)
		session:run(0.5)
		expect(layoutOf(session, player)).toEqual({})
	end)

	it("builds none of it, and says why, when the floor would have too many buildings", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 4, #Content.quests[4] + 1)
		local simService = server(session, "sim/SimService")
		local plotIndex = plotOf(session, player)
		local belts: { any } = {}
		for x = 0, 23 do
			for z = 0, 23 do
				table.insert(belts, { typeId = "belt", floor = 1, x = x, z = z, rot = 0, tier = 1, config = 0 })
			end
		end
		-- Places the first `most` that fit, and returns the rest.
		local function fill(most: number)
			local left = most
			while left > 0 do
				local belt = table.remove(belts, 1)
				assert(belt, "the floor is too small for this")
				if #simService.place(plotIndex, { belt }) == 0 then
					left -= 1
				end
			end
			session:run(0.5)
		end
		fill(40)
		server(session, "play/RecoreService").recore(player)
		session:run(0.5)
		fill(Content.tuning.buildingsPerFloor - 20)
		player.client("build/net/Client").RebuildFloor.fire({ floor = 1 })
		session:run(0.5)
		expect(heard.rebuilds).toEqual({ { floor = 1, ok = false, reason = "FloorFull", changes = 0, cash = 0 } })
		expect(#layoutOf(session, player)).toBe(Content.tuning.buildingsPerFloor - 20)
	end)

	it("can't be flooded", function()
		local session, player, heard = recored()
		for _ = 1, 30 do
			player.client("build/net/Client").RebuildFloor.fire({ floor = 1 })
		end
		session:run(1)
		expect(#heard.rebuilds).toBe(30)
		local built, limited = 0, 0
		for _, answer in heard.rebuilds do
			if answer.ok then
				built += 1
				expect(answer.cash).toBe(Prices.place("drill", 1, 0))
			else
				limited += if answer.reason == "RateLimited" then 1 else 0
				expect(answer.changes).toBe(0)
				expect(answer.cash).toBe(0)
			end
		end
		expect(built).toBe(1)
		expect(limited >= 20).toBe(true)
	end)
end)

describe("layer 5", function()
	it("unlocks a boosted recipe on the plot", function()
		local session = start()
		local player, heard = join(session)
		local world = server(session, "sim/SimService").world()
		reach(session, player, 5, 2)
		expect(world:hasRecipe(plotOf(session, player), "boost_volt_coil")).toBe(false)
		reach(session, player, 5, 3)
		expect(world:hasRecipe(plotOf(session, player), "boost_volt_coil")).toBe(true)
		expect(table.find(heard.Unlocks.recipes, "boost_volt_coil") ~= nil).toBe(true)
		expect(table.find(heard.Unlocks.recipes, "boost_magma_cell")).toBe(nil)
	end)

	it("checks a Sorter's filter and other settings", function()
		local session = start()
		local player = join(session)
		reach(session, player, 5, 2)
		server(session, "play/EconomyService").giveCash(player, 1_000_000)
		local sorter = { kind = "Place", typeId = "sorter", floor = 1, x = 4, z = 4, rot = 0 }
		expect(build(session, player, { DRILL, sorter })).toBe("Ok")
		local ids = {}
		for _, building in server(session, "sim/SimService").world():placement(plotOf(session, player)).grid[1] do
			if building and building.id > 0 then
				ids[building.typeId] = building.id
			end
		end
		local ember = Settings.filterConfig("ember_ore") :: number
		expect(build(session, player, { { kind = "Configure", id = ids.sorter, config = ember } })).toBe("Ok")
		expect(build(session, player, { { kind = "Configure", id = ids.sorter, config = Settings.ANY_VARIANT } })).toBe(
			"Ok"
		)
		expect(build(session, player, { { kind = "Configure", id = ids.sorter, config = 9999 } })).toBe("BadConfig")
		expect(build(session, player, { { kind = "Configure", id = ids.drill, config = 3 } })).toBe("BadConfig")
		-- Placed with a setting it can't have.
		local belt = { kind = "Place", typeId = "belt", floor = 1, x = 6, z = 6, rot = 0, config = 1 }
		expect(build(session, player, { belt })).toBe("BadConfig")
	end)
end)

describe("the finale", function()
	it("fires once, lights the Beacon, and grows it with the next Recore", function()
		local session = start()
		local player, heard = join(session)
		local progressService = server(session, "play/ProgressService")
		reach(session, player, 6, #Content.quests[6])
		local sparks = dataOf(session, player).wallet.sparks
		local tiers = {}
		progressService.beaconChanged:Connect(function(who: any, tier: number)
			table.insert(tiers, pack(who == player, tier))
		end)
		while progressService.completeQuest(player) do
			session:run(0.1)
		end
		session:run(0.5)
		local paid = Content.tuning.sparks
		expect(dataOf(session, player).wallet.sparks).toBe(sparks + paid.lastQuestOfLayer + paid.finale)
		expect(count(heard.rewards, "Finale")).toBe(1)
		expect(dataOf(session, player).progress.beacon).toBe(1)
		expect(heard.Unlocks.beacon).toBe(1)
		expect(progressService.completeQuest(player)).toBe(false)
		session:run(0.5)
		expect(count(heard.rewards, "Finale")).toBe(1)

		server(session, "play/RecoreService").recore(player)
		session:run(0.5)
		expect(dataOf(session, player).progress.beacon).toBe(2)
		expect(heard.Unlocks.beacon).toBe(2)
		-- Which everyone on the server is told of.
		expect(tiers).toEqual({ pack(true, 1), pack(true, 2) })
	end)
end)

describe("buying", function()
	it("as many levels as there is cash for", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 1, 4)
		local data = dataOf(session, player)
		local net = player.client("build/net/Client")
		local total = 0
		for level = 2, 4 do
			total += (Content.upgrades.pickaxe_power[level].price :: any).amount
		end
		server(session, "play/EconomyService").giveCash(player, total)
		data.wallet.cash = total
		net.BuyUpgrade.fire({ id = "pickaxe_power", max = true })
		session:run(0.5)
		local last = heard.upgrades[#heard.upgrades]
		expect(last.ok).toBe(true)
		expect(last.count).toBe(3)
		expect(data.upgrades.pickaxe_power).toBe(4)
		expect(data.wallet.cash).toBe(0)
	end)
end)

describe("the factories for testing layers 4 to 6", function()
	local DebugLayouts = place.load("src/server/sim/DebugLayouts")

	local function worldOf(name: string): any
		return simkit.world(Content :: any, DebugLayouts[name])
	end

	-- Runs a world, and counts what it sells.
	local function run(world: any, ticks: number): { [string]: number }
		local sold = {}
		for _ = 1, ticks do
			world:step()
			for item, variants in world:drainStats(1).soldCount do
				for _, amount in variants do
					sold[item] = (sold[item] or 0) + amount
				end
			end
		end
		return sold
	end

	it("reach the most power and stay there", function()
		local world = worldOf("power")
		run(world, 600)
		local boost, most = world:power(1)
		expect(boost).toBe(most)
		run(world, 500)
		expect((world:power(1))).toBe(most)
		expect(simkit.refusing(world)).toEqual({})
	end)

	it("sort Bolt Crystals into a Generator only while the filter says so", function()
		local world = worldOf("sorter")
		local sold = run(world, 400)
		expect((world:power(1)) > 0).toBe(true)
		expect((sold.voltite_ore or 0) > 0).toBe(true)
		local sorter = world:buildingAt(1, 5, 12, 18)
		world:apply(1, { kind = "Configure", id = sorter.id, config = Settings.filterConfig("voltite_ore") })
		sold = run(world, 1500)
		expect((world:power(1))).toBe(0)
		expect((sold.bolt_crystal or 0) > 0).toBe(true)
		expect(simkit.refusing(world)).toEqual({})
	end)

	it("send items up tubes to the floor above, each colour to its own", function()
		local world = worldOf("tubes")
		local sold = run(world, 400)
		-- Floor 5 has no way to its Core but the tubes.
		expect((sold.voltite_ore or 0) >= 10).toBe(true)
		local channels = {}
		for _, building in DebugLayouts.tubes do
			if building.typeId == "tube_out" then
				channels[building.config] = true
			end
		end
		expect(channels[3] and channels[6]).toBe(true)
	end)

	it("make Volt Coils only once the boosted recipe is unlocked", function()
		local world = worldOf("boost")
		expect(run(world, 300).volt_coil).toBe(nil)
		-- It can't use the Bolt Crystals yet.
		local crafter = world:buildingAt(1, 5, 11, 19)
		local status, _, _, _, item = world:view(1, crafter.id)
		expect(status).toBe("WrongItem")
		expect(item).toBe("bolt_crystal")
		world:apply(1, { kind = "UnlockRecipe", recipeId = "boost_volt_coil" })
		local sold = run(world, 2000)
		expect((sold.volt_coil or 0) > 50).toBe(true)
		expect((sold.voltite_ore or 0) > 0).toBe(true)
		expect(simkit.refusing(world)).toEqual({})
	end)
end)
