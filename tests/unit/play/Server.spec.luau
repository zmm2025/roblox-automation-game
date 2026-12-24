--!strict
-- The game's rules running on the server, with players who mine, sell, build and finish quests.

local Content = require("../../../src/shared/content/Content")
local Prices = require("../../../src/shared/rules/Prices")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local NODE = Content.floors[1].nodes[1]
local DRILL = { kind = "Place", typeId = "drill", floor = 1, x = NODE.x, z = NODE.z, rot = 2 }

type Table = { [string]: any }

local function start(options: place.Options?): any
	local settings: any = table.clone(options or {} :: any)
	settings.play = true
	return place.start(settings)
end

-- Puts a player somewhere on their floor 1, in cells.
local function stand(session: any, player: any, x: number, z: number)
	local plotIndex = session.plots.getPlot(player)
	local worldX, worldY, worldZ = WorldConfig.plotToWorldXYZ(plotIndex, x * 4, 3, z * 4)
	player.Character = { PrimaryPart = { Position = { X = worldX, Y = worldY, Z = worldZ } } }
end

-- Joins, and keeps what the server tells the player.
local function join(session: any): (any, Table)
	local player = session:join()
	local heard: Table = { rewards = {}, hits = {}, sold = {}, upgrades = {} }
	local net = player.client("build/net/Client")
	for _, name in { "Wallet", "Backpack", "Progress", "Unlocks", "FriendBoost" } do
		net[name].on(function(message: any)
			heard[name] = message
		end)
	end
	local lists =
		{ Reward = heard.rewards, MineResult = heard.hits, BagSold = heard.sold, UpgradeResult = heard.upgrades }
	for name, list in lists :: Table do
		net[name].on(function(message: any)
			table.insert(list, message)
		end)
	end
	stand(session, player, 2, 2)
	session:run(0.5)
	return player, heard
end

local function dataOf(session: any, player: any): any
	return session.server("src/server/play/PlayerData").get(player)
end

local function economy(session: any): any
	return session.server("src/server/play/EconomyService")
end

-- Swings a pickaxe at a node of floor 1 this many times.
local function mine(session: any, player: any, count: number, node: number?, floor: number?)
	local net = player.client("build/net/Client")
	for _ = 1, count do
		net.MineHit.fire({ floor = floor or 1, node = node or 1 })
		session:run(0.42)
	end
end

local function build(session: any, player: any, commands: { any }): string
	local request = player.client("src/client/sim/BuildClient").batch(commands)
	session:run(0.5)
	return request.reason
end

-- Mines and sells until the first quest is done, and claims it, which leaves exactly the price of a drill.
local function firstQuest(session: any, player: any)
	stand(session, player, NODE.x - 1, NODE.z + 1)
	mine(session, player, Content.quests[1][1].goal.count)
	stand(session, player, 12, 21)
	session:run(0.6)
	player.client("build/net/Client").ClaimQuest.fire()
	session:run(0.3)
end

-- A Drill on floor 1 with belts to the Core, put there without paying for it.
local function giveLine(session: any, player: any)
	local buildings: { any } =
		{ { typeId = "drill", floor = 1, x = NODE.x, z = NODE.z, rot = 2, tier = 1, config = 0 } }
	for z = NODE.z + 2, 21 do
		table.insert(buildings, { typeId = "belt", floor = 1, x = NODE.x + 1, z = z, rot = 2, tier = 1, config = 0 })
	end
	local refused = session.server("src/server/sim/SimService").place(session.plots.getPlot(player), buildings)
	assert(#refused == 0, "the line doesn't fit")
end

local function levelOf(heard: Table, id: string): number?
	for _, upgrade in heard.Unlocks.upgrades do
		if upgrade.id == id then
			return upgrade.level
		end
	end
	return nil
end

local function kinds(rewards: { any }): { [string]: number }
	local counts = {}
	for _, reward in rewards do
		counts[reward.kind] = (counts[reward.kind] or 0) + 1
	end
	return counts
end

describe("a new player", function()
	it("starts with nothing", function()
		local session = start()
		local _, heard = join(session)
		expect(heard.Wallet).toEqual({ cash = 0, cashPerSecond = 0, sparks = 0, shards = 0, lifetime = 0 })
		expect(heard.Backpack).toEqual({ count = 0, capacity = 10 })
		expect(heard.Progress.layer).toBe(1)
		expect(heard.Progress.quest).toBe(1)
		expect(heard.Progress.sold).toBe(0)
		expect(heard.Unlocks.buildings).toEqual({})
	end)

	it("isn't told anything again while nothing changes", function()
		local session = start()
		local player = join(session)
		session:run(1)
		local told = {}
		local net = player.client("build/net/Client")
		for _, name in { "Wallet", "Backpack", "Progress", "Unlocks", "Codex" } do
			net[name].on(function()
				table.insert(told, name)
			end)
		end
		-- What came before anything listened.
		table.clear(told)
		session:run(5)
		expect(told).toEqual({})
	end)

	it("mines, sells and finishes the first quest", function()
		local session = start()
		local player, heard = join(session)
		local goal = Content.quests[1][1].goal.count
		stand(session, player, NODE.x - 1, NODE.z + 1)
		mine(session, player, goal)
		expect(#heard.hits).toBe(goal)
		expect(heard.hits[1]).toEqual({ floor = 1, node = 1, hit = { kind = "Ore", item = "sunstone_ore", count = 1 } })
		expect(heard.Backpack.count).toBe(goal)
		expect(heard.Wallet.cash).toBe(0)

		stand(session, player, 12, 21)
		session:run(0.6)
		local price = Prices.place("drill", 1, 0)
		expect(heard.Wallet.cash).toBe(price)
		expect(heard.Backpack.count).toBe(0)
		expect(#heard.sold).toBe(1)
		expect(heard.sold[1].cash).toBe(price)
		expect(heard.sold[1].items).toEqual({ { item = "sunstone_ore", count = goal } })
		-- Met, and waiting for the player.
		expect(kinds(heard.rewards)).toEqual({ Discovery = 1, QuestMet = 1 })
		expect(heard.Progress.quest).toBe(1)
		expect(heard.Progress.met).toBe(true)
		expect(heard.Unlocks.buildings).toEqual({})

		player.client("build/net/Client").ClaimQuest.fire()
		session:run(0.5)
		expect(kinds(heard.rewards)).toEqual({ Discovery = 1, QuestMet = 1, Quest = 1 })
		expect(heard.Progress.quest).toBe(2)
		expect(heard.Progress.met).toBe(false)
		expect(heard.Wallet.sparks).toBe(Content.tuning.sparks.quest)
		table.sort(heard.Unlocks.buildings)
		expect(heard.Unlocks.buildings).toEqual({ "belt", "drill" })
	end)
end)

describe("the pickaxe", function()
	it("can't hit what it can't reach", function()
		local session = start()
		local player, heard = join(session)
		mine(session, player, 2)
		player.Character = nil
		mine(session, player, 2)
		stand(session, player, NODE.x, NODE.z)
		mine(session, player, 1, 99)
		mine(session, player, 1, 1, 2)
		mine(session, player, 1, 1, 99)
		mine(session, player, 1, 0, 0)
		expect(#heard.hits).toBe(0)
		mine(session, player, 1)
		expect(#heard.hits).toBe(1)
	end)

	it("can't mine a floor that isn't open yet", function()
		local session = start()
		local player, heard = join(session)
		local plotIndex = session.plots.getPlot(player)
		for floor = 2, #Content.floors do
			local node = Content.floors[floor].nodes[1]
			local x, y, z = WorldConfig.cellToWorldXYZ(plotIndex, floor, node.x, node.z)
			player.Character = { PrimaryPart = { Position = { X = x, Y = y + 3, Z = z } } }
			mine(session, player, 1, 1, floor)
		end
		expect(heard.hits).toEqual({})
		expect(heard.Backpack.count).toBe(0)
	end)

	it("can't hit another plot's nodes", function()
		local session = start()
		local a, heardA = join(session)
		local b, heardB = join(session)
		stand(session, a, NODE.x, NODE.z)
		b.Character = a.Character
		mine(session, b, 2)
		expect(#heardA.hits + #heardB.hits).toBe(0)
	end)

	it("swings no faster than it should", function()
		local session = start()
		local player, heard = join(session)
		stand(session, player, NODE.x, NODE.z)
		local net = player.client("build/net/Client")
		local startedAt = session.now
		for _ = 1, 100 do
			net.MineHit.fire({ floor = 1, node = 1 })
			session:run(0.02)
		end
		session:run(0.2)
		expect(#heard.hits <= (session.now - startedAt) / 0.35 + 1).toBe(true)
		expect(#heard.hits >= 3).toBe(true)
	end)

	it("shows everyone each swing that lands", function()
		local session = start()
		local player = join(session)
		local swings = {}
		player.SetAttribute = function(_, name: string, value: any)
			if name == "PickaxeSwings" then
				table.insert(swings, value)
			end
		end
		stand(session, player, NODE.x - 1, NODE.z + 1)
		mine(session, player, 2)
		-- Out of reach.
		stand(session, player, 2, 2)
		mine(session, player, 1)
		stand(session, player, NODE.x - 1, NODE.z + 1)
		mine(session, player, 1)
		expect(swings).toEqual({ 1, 2, 3 })
	end)

	it("says when the backpack is full", function()
		local session = start()
		local player, heard = join(session)
		stand(session, player, NODE.x, NODE.z)
		mine(session, player, 12)
		expect(heard.Backpack).toEqual({ count = 10, capacity = 10 })
		expect(heard.hits[#heard.hits].hit.kind).toBe("BagFull")
	end)
end)

describe("building", function()
	it("costs what it should, and pays back", function()
		local session = start()
		local player, heard = join(session)
		expect(build(session, player, { DRILL })).toBe("NotUnlocked")
		firstQuest(session, player)
		expect(build(session, player, { DRILL })).toBe("Ok")
		expect(heard.Wallet.cash).toBe(0)

		local second = table.clone(DRILL)
		second.x, second.z = Content.floors[1].nodes[2].x, Content.floors[1].nodes[2].z
		economy(session).giveCash(player, Prices.place("drill", 1, 1) - 1)
		expect(build(session, player, { second })).toBe("CannotAfford")
		expect(heard.Wallet.cash).toBe(0 + Prices.place("drill", 1, 1) - 1)
		economy(session).giveCash(player, 1)
		expect(build(session, player, { second })).toBe("Ok")
		expect(heard.Wallet.cash).toBe(0)

		expect(build(session, player, { { kind = "Remove", id = 1 } })).toBe("Ok")
		expect(heard.Wallet.cash).toBe(Prices.place("drill", 1, 1))
		expect(dataOf(session, player).wallet.lifetime).toBe(Prices.place("drill", 1, 0) + Prices.place("drill", 1, 1))
	end)

	it("charges for upgrades", function()
		local session = start()
		local player, heard = join(session)
		firstQuest(session, player)
		build(session, player, { DRILL })
		local upgrade = Prices.upgrade("drill", 1, 2)
		economy(session).giveCash(player, upgrade + 5)
		expect(build(session, player, { { kind = "SetTier", id = 1, tier = 2 } })).toBe("NotUnlocked")
		dataOf(session, player).progress.tiers.drill = 2
		expect(build(session, player, { { kind = "SetTier", id = 1, tier = 2 } })).toBe("Ok")
		expect(heard.Wallet.cash).toBe(5)
		build(session, player, { { kind = "Remove", id = 1 } })
		expect(heard.Wallet.cash).toBe(5 + upgrade + Prices.place("drill", 1, 0))
	end)

	it("charges for moving to a dearer floor", function()
		local session = start()
		local player, heard = join(session)
		firstQuest(session, player)
		build(session, player, { DRILL })
		session.plots.unlockFloor(session.plots.getPlot(player), 2)
		session:run(0.3)
		local node = Content.floors[2].nodes[1]
		local move = { kind = "Move", id = 1, floor = 2, x = node.x, z = node.z, rot = 2 }
		expect(build(session, player, { move })).toBe("CannotAfford")
		local price = Prices.place("drill", 2, 0) - Prices.place("drill", 1, 0)
		economy(session).giveCash(player, price)
		expect(build(session, player, { move })).toBe("Ok")
		expect(heard.Wallet.cash).toBe(0)
		local within = table.clone(move)
		within.x, within.z = Content.floors[2].nodes[2].x, Content.floors[2].nodes[2].z
		expect(build(session, player, { within })).toBe("Ok")
		expect(heard.Wallet.cash).toBe(0)
	end)
end)

describe("a factory", function()
	it("earns by itself and counts towards quests", function()
		local session = start()
		local player, heard = join(session)
		firstQuest(session, player)
		build(session, player, { DRILL })
		build(session, player, {
			{ kind = "Place", typeId = "belt", floor = 1, x = NODE.x + 1, z = 19, rot = 2 },
			{ kind = "Place", typeId = "belt", floor = 1, x = NODE.x + 1, z = 20, rot = 2 },
			{ kind = "Place", typeId = "belt", floor = 1, x = NODE.x + 1, z = 21, rot = 2 },
		})
		stand(session, player, 2, 2)
		-- Before it finishes the second quest.
		session:run(5)
		expect(heard.Wallet.cash > 0).toBe(true)
		expect(heard.Progress.sold * 2).toBe(heard.Wallet.cash)
		session:run(25)
		expect(heard.Wallet.cash > 20).toBe(true)
		expect(heard.Wallet.cashPerSecond).toBeCloseTo(1, 0.25)
	end)

	it("sells for as much as its owner does by hand: with friends, and Core Boost", function()
		local session = start({ friends = true })
		local player, heard = join(session)
		join(session)
		dataOf(session, player).upgrades.core_boost = 3
		giveLine(session, player)
		local sold = 0
		economy(session).sold:Connect(function(_, counts: any, byHand: boolean)
			expect(byHand).toBe(false)
			sold += counts.sunstone_ore.none
		end)
		session:run(60)
		expect(sold > 20).toBe(true)
		local each = 2
			* (1000 + Content.tuning.friendBoostPermille)
			/ 1000
			* (Content.upgrades.core_boost[3].salePermille :: number)
			/ 1000
		expect(heard.Wallet.cash).toBeCloseTo(sold * each, each + 1)
		expect(heard.Wallet.lifetime).toBe(heard.Wallet.cash)
	end)

	it("only claims a quest whose target is met", function()
		local session = start()
		local player, heard = join(session)
		local net = player.client("build/net/Client")
		net.ClaimQuest.fire()
		session:run(0.3)
		expect(heard.Progress.quest).toBe(1)
		expect(kinds(heard.rewards).Quest).toBe(nil)
		economy(session).sellByHand(player, { sunstone_ore = { none = Content.quests[1][1].goal.count - 1 } })
		net.ClaimQuest.fire()
		session:run(0.3)
		expect(heard.Progress.quest).toBe(1)
		expect(heard.Progress.met).toBe(false)
		economy(session).sellByHand(player, { sunstone_ore = { none = 1 } })
		net.ClaimQuest.fire()
		net.ClaimQuest.fire()
		session:run(0.3)
		expect(heard.Progress.quest).toBe(2)
		expect(kinds(heard.rewards).Quest).toBe(1)
	end)

	it("opens the next floor after a layer's last quest, when the player chooses to break through", function()
		local session = start()
		local player, heard = join(session)
		local progress = session.server("src/server/play/ProgressService")
		for _ = 1, #Content.quests[1] do
			expect(progress.meetQuest(player)).toBe(true)
			expect(progress.claimQuest(player)).toBe(true)
		end
		session:run(0.5)
		local plotIndex = session.plots.getPlot(player)
		-- Ready, but nothing has moved.
		expect(session.plots.getUnlocked(plotIndex)).toBe(1)
		expect(heard.Progress.layer).toBe(1)
		expect(heard.Progress.ready).toBe(2)
		expect(kinds(heard.rewards).Breakthrough).toBe(nil)
		local cashBefore = heard.Wallet.cash
		session:run(5)
		expect(session.plots.getUnlocked(plotIndex)).toBe(1)

		player.client("build/net/Client").BreakThrough.fire()
		session:run(0.5)
		expect(heard.Progress.ready).toBe(0)
		expect(heard.Wallet.cash >= cashBefore + Content.tuning.breakthroughCash[2]).toBe(true)
		expect(session.plots.getUnlocked(plotIndex)).toBe(2)
		expect(session.server("src/server/sim/SimService").world():floors(plotIndex)).toBe(2)
		expect(heard.Progress.layer).toBe(2)
		expect(heard.Progress.quest).toBe(1)
		local counts = kinds(heard.rewards)
		expect(counts.Quest).toBe(#Content.quests[1])
		expect(counts.Breakthrough).toBe(1)
		expect(heard.Wallet.cash >= Content.tuning.breakthroughCash[2]).toBe(true)
	end)

	it("makes the first Shiny on time", function()
		local session = start()
		local player, heard = join(session)
		local first = Content.tuning.firstShiny
		local progress = session.server("src/server/play/ProgressService")
		for _ = 1, first.quest - 1 do
			progress.completeQuest(player)
		end
		economy(session).giveCash(player, 1000)
		session:run(0.3)
		expect(build(session, player, {
			DRILL,
			{ kind = "Place", typeId = "belt", floor = 1, x = NODE.x + 1, z = 19, rot = 2 },
			{ kind = "Place", typeId = "belt", floor = 1, x = NODE.x + 1, z = 20, rot = 2 },
			{ kind = "Place", typeId = "belt", floor = 1, x = NODE.x + 1, z = 21, rot = 2 },
		})).toBe("Ok")
		session:run(4)
		expect(kinds(heard.rewards).Variant).toBe(nil)
		economy(session).sellByHand(player, { sunstone_bar = { none = first.sold } })
		session:run(12)
		local variants = {}
		for _, reward in heard.rewards do
			if reward.kind == "Variant" then
				table.insert(variants, reward.variant)
			end
		end
		expect(variants[1]).toBe(first.variant)
		expect(dataOf(session, player).codex.sunstone_ore[first.variant]).toBe(false)
	end)
end)

describe("rare variants", function()
	-- How many come in some minutes.
	local function variantsIn(session: any, heard: Table, minutes: number): number
		local before = kinds(heard.rewards).Variant or 0
		session:run(minutes * 60)
		return (kinds(heard.rewards).Variant or 0) - before
	end

	it("come about every minute and a half, once the first Shiny has", function()
		local session = start()
		local player, heard = join(session)
		giveLine(session, player)
		-- Not a single one before.
		expect(variantsIn(session, heard, 5)).toBe(0)
		local progress = session.server("src/server/play/ProgressService")
		for _ = 1, Content.tuning.firstShiny.quest do
			progress.completeQuest(player)
		end
		session:run(1)
		local seconds = Content.variants[2].meanSeconds :: number
		local count = variantsIn(session, heard, 15)
		expect(count > 15 * 60 / seconds / 3).toBe(true)
		expect(count < 15 * 60 / seconds * 3).toBe(true)
	end)

	it("wait for a Drill when none is digging", function()
		local session = start()
		local player, heard = join(session)
		expect(session.server("src/server/play/LuckService").force(player, "golden")).toBe(true)
		session:run(5)
		expect(kinds(heard.rewards).Variant).toBe(nil)
		giveLine(session, player)
		session:run(5)
		expect(kinds(heard.rewards).Variant).toBe(1)
	end)
end)

describe("upgrades", function()
	it("are bought with cash", function()
		local session = start()
		local player, heard = join(session)
		local net = player.client("build/net/Client")
		local price = Content.upgrades.pickaxe_power[2].price :: any
		net.BuyUpgrade.fire({ id = "pickaxe_power", max = false })
		session:run(0.5)
		dataOf(session, player).progress.tracks.pickaxe_power = 5
		net.BuyUpgrade.fire({ id = "pickaxe_power", max = false })
		session:run(0.5)
		economy(session).giveCash(player, price.amount)
		net.BuyUpgrade.fire({ id = "pickaxe_power", max = false })
		session:run(1)
		net.BuyUpgrade.fire({ id = "bigger_bag", max = false })
		net.BuyUpgrade.fire({ id = "nonsense", max = false })
		session:run(1)
		expect(heard.upgrades).toEqual({
			{ id = "pickaxe_power", ok = false, reason = "NotUnlocked", count = 0 },
			{ id = "pickaxe_power", ok = false, reason = "CannotAfford", count = 0 },
			{ id = "pickaxe_power", ok = true, reason = "Ok", count = 1 },
			{ id = "bigger_bag", ok = false, reason = "NotUnlocked", count = 0 },
			{ id = "nonsense", ok = false, reason = "NotUnlocked", count = 0 },
		})
		expect(heard.Wallet.cash).toBe(0)
		expect(levelOf(heard, "pickaxe_power")).toBe(2)
		expect(levelOf(heard, "bigger_bag")).toBe(1)
		stand(session, player, NODE.x, NODE.z)
		mine(session, player, 1)
		expect(heard.Backpack.count).toBe(Content.upgrades.pickaxe_power[2].orePerHit)
	end)

	it("say so when there are no more levels", function()
		local session = start()
		local player, heard = join(session)
		dataOf(session, player).upgrades.pickaxe_power = #Content.upgrades.pickaxe_power
		economy(session).giveCash(player, 1e9)
		player.client("build/net/Client").BuyUpgrade.fire({ id = "pickaxe_power", max = false })
		session:run(0.3)
		expect(heard.upgrades[1]).toEqual({ id = "pickaxe_power", ok = false, reason = "MaxedOut", count = 0 })
	end)

	it("of Belt Speed raise every lane, and can't be sold back", function()
		local session = start()
		local player, heard = join(session)
		local data = dataOf(session, player)
		local net = player.client("build/net/Client")
		data.progress.buildings.belt = true
		data.progress.buildings.lift = true
		data.progress.tracks.belt_speed = 3
		session.plots.unlockFloor(session.plots.getPlot(player), 2)
		economy(session).giveCash(player, 1_000_000)
		session:run(0.3)
		local function belt(x: number, tier: number?): any
			return { kind = "Place", typeId = "belt", floor = 1, x = x, z = 2, rot = 1, tier = tier }
		end
		local lift = { kind = "Place", typeId = "lift", floor = 1, x = 8, z = 20, rot = 1, config = 0 }
		expect(build(session, player, { belt(2), belt(3, 3) })).toBe("Ok")
		expect(build(session, player, { { kind = "SetTier", id = 1, tier = 2 } })).toBe("NotUnlocked")
		local afterBelts = heard.Wallet.cash
		expect(build(session, player, { lift })).toBe("Ok")
		expect(heard.Wallet.cash).toBe(afterBelts - Prices.place("lift", 1, 0))

		local request = player.client("src/client/sim/BuildClient").batch({ belt(4) })
		net.BuyUpgrade.fire({ id = "belt_speed", max = false })
		session:run(1.5)
		expect(request.reason).toBe("Ok")
		expect(build(session, player, { belt(5) })).toBe("Ok")
		local plotIndex = session.plots.getPlot(player)
		local lanes = 0
		session.server("src/server/sim/SimService").world():forEachBuilding(plotIndex, function(building: any)
			if building.typeId == "belt" or building.typeId == "lift" then
				lanes += 1
				expect(building.tier).toBe(2)
			end
		end)
		expect(lanes).toBe(5)

		local before = heard.Wallet.cash
		for id = 1, 5 do
			build(session, player, { { kind = "Remove", id = id } })
		end
		expect(heard.Wallet.cash).toBe(before + Prices.place("lift", 1, 0))
	end)

	it("of Core Boost make everything sell for more", function()
		local session = start()
		local player, heard = join(session)
		dataOf(session, player).upgrades.core_boost = 3
		economy(session).sellByHand(player, { sunstone_ore = { none = 100 } })
		session:run(0.5)
		expect(heard.Wallet.cash).toBe(200 * (Content.upgrades.core_boost[3].salePermille :: number) / 1000)
	end)

	it("can't be flooded", function()
		local session = start()
		local player, heard = join(session)
		local net = player.client("build/net/Client")
		for _ = 1, 30 do
			net.BuyUpgrade.fire({ id = "pickaxe_power", max = false })
		end
		session:run(0.5)
		local limited = 0
		for _, result in heard.upgrades do
			if result.reason == "RateLimited" then
				limited += 1
			end
		end
		expect(limited >= 20).toBe(true)
	end)

	it("from quests make the backpack bigger", function()
		local session = start()
		local player, heard = join(session)
		local progress = session.server("src/server/play/ProgressService")
		while dataOf(session, player).upgrades.bigger_bag == 1 do
			expect(progress.completeQuest(player)).toBe(true)
		end
		session:run(0.5)
		expect(heard.Backpack.capacity).toBe(Content.upgrades.bigger_bag[2].slots)
	end)
end)

describe("the Codex", function()
	it("pays Sparks once for each find", function()
		local session = start()
		local player, heard = join(session)
		stand(session, player, NODE.x, NODE.z)
		mine(session, player, 2)
		local net = player.client("build/net/Client")
		for _ = 1, 3 do
			net.ClaimReward.fire({ item = "sunstone_ore", variant = "none" })
		end
		net.ClaimReward.fire({ item = "sunstone_ore", variant = "voidheart" })
		session:run(0.5)
		expect(heard.Wallet.sparks).toBe(Content.tuning.sparks.firstOfItem)
		expect(kinds(heard.rewards)).toEqual({ Discovery = 1, Claimed = 1 })
		expect(heard.Unlocks.codexFound).toBe(1)
	end)

	it("tells the owner what has been found and claimed", function()
		local session = start()
		local player, heard = join(session)
		local net = player.client("build/net/Client")
		local book: any = nil
		net.Codex.on(function(message: any)
			book = message.items
		end)
		stand(session, player, NODE.x, NODE.z)
		mine(session, player, 1)
		session:run(0.5)
		expect(book).toEqual({ { item = "sunstone_ore", found = 1, claimed = 0 } })
		expect(heard.Unlocks.codexFound).toBe(1)
		net.ClaimReward.fire({ item = "sunstone_ore", variant = "none" })
		session:run(0.5)
		expect(book).toEqual({ { item = "sunstone_ore", found = 1, claimed = 1 } })
	end)

	it("claims everything found at once", function()
		local session = start()
		local player, heard = join(session)
		local progress = session.server("src/server/play/ProgressService")
		progress.discover(player, { sunstone_ore = { none = 1, golden = 1 }, sunstone_bar = { shiny = 1 } })
		session:run(0.5)
		local net = player.client("build/net/Client")
		local book: any = nil
		net.Codex.on(function(message: any)
			book = message.items
		end)
		net.ClaimAllRewards.fire()
		net.ClaimAllRewards.fire()
		session:run(0.5)
		expect(#book).toBe(2)
		for _, entry in book do
			expect(entry.claimed).toBe(entry.found)
		end
		local sparks = Content.tuning.sparks
		local all = sparks.firstOfItem + sparks.firstOfVariant.golden + sparks.firstOfVariant.shiny
		expect(heard.Wallet.sparks).toBe(all)
		expect(kinds(heard.rewards).Claimed).toBe(1)
		expect({ session.server("src/shared/rules/Codex").count(dataOf(session, player).codex) }).toEqual({ 3, 3 })
	end)

	it("can be given a variant to find, for testing", function()
		local session = start()
		local player, heard = join(session)
		local progress = session.server("src/server/play/ProgressService")
		progress.completeQuest(player)
		economy(session).giveCash(player, 1000)
		session:run(0.3)
		expect(build(session, player, {
			DRILL,
			{ kind = "Place", typeId = "belt", floor = 1, x = NODE.x + 1, z = 19, rot = 2 },
			{ kind = "Place", typeId = "belt", floor = 1, x = NODE.x + 1, z = 20, rot = 2 },
			{ kind = "Place", typeId = "belt", floor = 1, x = NODE.x + 1, z = 21, rot = 2 },
		})).toBe("Ok")
		local luck = session.server("src/server/play/LuckService")
		expect(luck.force(player, "none")).toBe(false)
		expect(luck.force(player, "nonsense")).toBe(false)
		expect(luck.force(player, "golden", "sunstone_ore")).toBe(true)
		session:run(10)
		local variants = {}
		for _, reward in heard.rewards do
			if reward.kind == "Variant" then
				table.insert(variants, reward.variant)
			end
		end
		expect(variants).toEqual({ "golden" })
		expect(dataOf(session, player).codex.sunstone_ore.golden).toBe(false)
	end)
end)

describe("several players", function()
	it("keep their money apart", function()
		local session = start()
		local a, heardA = join(session)
		local b, heardB = join(session)
		firstQuest(session, a)
		expect(heardA.Wallet.cash).toBe(Prices.place("drill", 1, 0))
		expect(heardB.Wallet.cash).toBe(0)
		expect(heardB.Progress.sold).toBe(0)
		expect(build(session, b, { DRILL })).toBe("NotUnlocked")
		expect(build(session, a, { DRILL })).toBe("Ok")
		expect(heardA.Wallet.cash).toBe(0)
		economy(session).giveCash(b, 70)
		session:run(0.5)
		expect(heardA.Wallet.cash).toBe(0)
		expect(heardB.Wallet.cash).toBe(70)

		session:leave(a)
		session:run(1)
		expect(dataOf(session, a)).toBe(nil)
		expect(heardB.Wallet.cash).toBe(70)
		local c, heardC = join(session)
		expect(heardC.Wallet.cash).toBe(0)
		expect(session.plots.getPlot(c)).toBe(1)
	end)

	it("count friends who were here before the server's scripts had started", function()
		local session = start({ friends = true, early = { 1 } })
		session:run(0.5)
		local friends = session.server("src/server/play/Friends")
		local early, later = session.players[1], session:join()
		session:run(0.5)
		expect(dataOf(session, early) ~= nil).toBe(true)
		expect(friends.count(early)).toBe(1)
		expect(friends.count(later)).toBe(1)
	end)

	it("earn more with friends", function()
		local session = start({ friends = true })
		local a, heard = join(session)
		join(session)
		economy(session).sellByHand(a, { sunstone_ore = { none = 100 } })
		session:run(0.5)
		expect(heard.Wallet.cash).toBe(200 * (1000 + Content.tuning.friendBoostPermille) / 1000)
	end)

	it("are told the Friend Boost they are paid, with any number of friends, by hand and by belt", function()
		local session = start()
		local friends = session.server("src/server/play/Friends")
		local player, heard = join(session)
		local names = { "Nova", "Pip", "Rook", "Juno", "Bix" }
		expect(heard.FriendBoost).toEqual({ permille = 0 })
		giveLine(session, player)
		local counts = { sunstone_ore = { none = 100 } }
		local sold = 0
		economy(session).sold:Connect(function(_, items: any, byHand: boolean)
			sold += if byHand then 0 else items.sunstone_ore.none
		end)
		for many = 0, #names do
			friends.pretend(player, table.move(names, 1, many, 1, {}))
			session:run(0.5)
			local told = heard.FriendBoost.permille
			expect(told).toBe(math.min(many, 3) * 100)
			expect(economy(session).sellByHand(player, counts)).toBe(200 * (1000 + told) / 1000)
			-- And what the belts sell meanwhile, to the last fraction carried over.
			local wallet = dataOf(session, player).wallet
			local before, carry = wallet.cash, wallet.carry
			sold = 0
			session:run(20)
			expect(sold > 5).toBe(true)
			expect((wallet.cash - before) * 1000 + wallet.carry - carry).toBe(sold * 2 * (1000 + told))
		end
	end)

	it("are told who came when Friend Boost goes up for one friend, and only when it changes", function()
		local session = start({ friends = true })
		local a = join(session)
		local told: { any } = {}
		a.client("build/net/Client").FriendBoost.on(function(message: any)
			table.insert(told, message)
		end)
		session:run(2)
		-- The first was before this listened, or is the only one so far.
		table.clear(told)
		local b = join(session)
		session:run(2)
		expect(told).toEqual({ { permille = 100, friend = b.Name } })
		session:leave(b)
		session:run(2)
		expect(told[2]).toEqual({ permille = 0 })
		expect(#told).toBe(2)
	end)
end)
