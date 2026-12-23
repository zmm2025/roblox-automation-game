--!strict
-- The Recore screen's tiles say what a Recore does, each with a picture the game has and a word or two.

local Content = require("../../../src/shared/content/Content")
local Recore = require("../../../src/shared/rules/Recore")
local Strings = require("../../../src/shared/content/Strings")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local Atlas = place.load("src/shared/Icons")
local Icons = place.load("src/client/ui/Icons")
local RecoreTiles = place.load("src/client/ui/RecoreTiles")
local Wording = place.load("src/client/ui/Wording")

local LABELS: { [string]: string } = Strings.recore.tiles

local function find(list: { any }, id: string): any
	for _, tile in list do
		if tile.id == id then
			return tile
		end
	end
	error(`there is no tile called {id}`)
end

-- The ids on each side, sorted.
local function idsOf(list: { any }): { string }
	local ids = {}
	for _, tile in list do
		table.insert(ids, tile.id)
	end
	table.sort(ids)
	return ids
end

describe("the Recore screen's tiles", function()
	it("each have a picture and a short label, and none is there twice", function()
		local seen: { [string]: boolean } = {}
		for _, list in { RecoreTiles.keeps, RecoreTiles.resets } do
			for _, tile in list do
				expect(Atlas.has(tile.icon) or Icons.exists(tile.icon)).toBe(true)
				local lines = string.split(LABELS[tile.id], "\n")
				expect(#lines <= 2).toBe(true)
				for _, line in lines do
					expect(#line > 0 and #line <= 10).toBe(true)
				end
				expect(seen[tile.id]).toBe(nil)
				seen[tile.id] = true
			end
		end
		for id in LABELS do
			expect(seen[id]).toBe(true)
		end
	end)

	it("are each in the box they belong in", function()
		expect(idsOf(RecoreTiles.keeps)).toEqual({ "blueprints", "collection", "sparkUpgrades", "sparks", "unlocks" })
		expect(idsOf(RecoreTiles.resets)).toEqual({ "bag", "buildings", "cash", "cashUpgrades", "layer", "quests" })
	end)

	it("say what a Recore on the server does to each thing", function()
		local session = place.start({ play = true } :: any)
		local player = session:join()
		session:run(0.5)
		local function server(name: string): any
			return session.server(`src/server/{name}`)
		end
		local progressService, recoreService = server("play/ProgressService"), server("play/RecoreService")
		local mining = server("play/MiningService")
		local plot = session.plots.getPlot(player)
		local data = server("play/PlayerData").get(player)
		while progressService.completeQuest(player) do
			session:run(0.1)
		end
		expect(Recore.isAvailable(data.progress)).toBe(true)

		-- Something of everything.
		server("play/EconomyService").giveCash(player, 100_000)
		server("play/EconomyService").giveSparks(player, 50)
		progressService.discover(player, { sunstone_ore = { none = 1 } })
		local node = Content.floors[1].nodes[1]
		local built = player.client("src/client/sim/BuildClient").batch({
			{ kind = "Place", typeId = "drill", floor = 1, x = node.x, z = node.z, rot = 2 },
		})
		session:run(0.5)
		expect(built.reason).toBe("Ok")
		data.upgrades.pickaxe_power, data.upgrades.offline_vault = 3, 2
		mining.fill(player, "sunstone_ore", 7)

		-- How much there is of what each tile stands for.
		local function amounts(): { [string]: number }
			local function count(map: { [any]: any }): number
				local total = 0
				for _ in map do
					total += 1
				end
				return total
			end
			local layers = data.progress.layers
			return {
				-- The parts of the first floor that Rebuild Floor would put back, or that a Recore would save.
				blueprints = math.max(#(data.blueprints[1] or {}), #server("sim/SimService").layout(plot)),
				unlocks = count(data.progress.buildings) + count(data.progress.tiers) + count(data.progress.recipes),
				collection = count(data.codex),
				sparks = data.wallet.sparks,
				sparkUpgrades = data.upgrades.offline_vault,
				cash = data.wallet.cash,
				bag = mining.bag(player).sunstone_ore or 0,
				buildings = #server("sim/SimService").layout(plot),
				quests = layers[1].quest,
				cashUpgrades = data.upgrades.pickaxe_power,
				layer = data.progress.deepest,
			}
		end

		local before = amounts()
		for id, amount in before do
			if amount <= 0 then
				error(`the player has nothing of {id} to lose`)
			end
		end
		expect(recoreService.recore(player) ~= nil).toBe(true)
		-- At once: once the server goes on, a quest or a sale could pay something.
		local after = amounts()
		local kept, lost = {}, {}
		for id, amount in before do
			table.insert(if after[id] >= amount then kept else lost, id)
		end
		table.sort(kept)
		table.sort(lost)
		expect(kept).toEqual(idsOf(RecoreTiles.keeps))
		expect(lost).toEqual(idsOf(RecoreTiles.resets))
		expect(after.bag).toBe(0)
		expect(after.buildings).toBe(0)
		expect(after.layer).toBe(1)
	end)

	it("says what a Recore does with each upgrade: what cash buys starts over, what Sparks buy is kept", function()
		local bought = { cash = 0, sparks = 0 }
		for id, track in Content.upgrades do
			for _, level in track :: { any } do
				if level.price then
					bought[level.price.currency] += 1
					expect(Upgrades.resets(id)).toBe(level.price.currency == "cash")
				end
			end
		end
		expect(bought.cash > 0 and bought.sparks > 0).toBe(true)
		-- The two pictures are a pair: Core Boost's own coin and arrow, and the Sparks icon with the same arrow.
		local _, coreBoost = Wording.upgrade("core_boost")
		expect(find(RecoreTiles.resets, "cashUpgrades").icon).toBe(coreBoost)
		local kept = find(RecoreTiles.keeps, "sparkUpgrades")
		expect(kept.icon).toBe("sparks")
		expect(kept.boosted).toBe(true)
		expect(Icons.exists("boost_arrow")).toBe(true)
	end)

	it("share the room by what each box holds, with the same gap in both", function()
		local gap, first, second = RecoreTiles.share({ 50, 40, 50 }, { 30, 30, 40, 60 }, 400, 5)
		-- 300 of tiles and 20 of padding leave 80 for 5 gaps.
		expect(gap).toBe(16)
		expect(first).toBe(140 + 2 * 16 + 10)
		expect(second).toBe(160 + 3 * 16 + 10)
		expect(first + second).toBe(400)
	end)
end)
