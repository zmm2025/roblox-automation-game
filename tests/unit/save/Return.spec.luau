--!strict
-- Players who leave and come back, and what they find.

local Content = require("../../../src/shared/content/Content")
local Prices = require("../../../src/shared/rules/Prices")
local Showcase = require("../../../src/client/factory/Showcase")
local harness = require("../../harness")
local savekit = require("../../savekit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local start, join, dataOf, layoutOf = savekit.start, savekit.join, savekit.dataOf, savekit.layoutOf

type Table = { [string]: any }

local KEY = savekit.KEY
local NODE = Content.floors[1].nodes[1]

local function pass(session: any, seconds: number)
	savekit.playerData(session).skipTime(seconds)
end

-- A saved building. The type checker wants a list's items to be alike.
local function built(...: any): { any }
	return { ... }
end

describe("coming back", function()
	it("finds a quest that was met still waiting to be claimed", function()
		local session = start()
		local player = join(session)
		local progressService = session.server("src/server/play/ProgressService")
		expect(progressService.meetQuest(player)).toBe(true)
		session:leave(player)
		session:run(1)

		local again = join(session, 1)
		local layer = dataOf(session, again).progress.layers[1]
		expect(layer.quest).toBe(1)
		expect(layer.met).toBe(true)
		expect(progressService.claimQuest(again)).toBe(true)
		expect(dataOf(session, again).progress.layers[1].quest).toBe(2)
	end)

	it("finds the next layer still ready, and the floor still shut", function()
		local session = start()
		local player = join(session)
		local progressService = session.server("src/server/play/ProgressService")
		for _ = 1, #Content.quests[1] do
			progressService.meetQuest(player)
			progressService.claimQuest(player)
		end
		session:leave(player)
		session:run(1)

		local again = join(session, 1)
		local progress = dataOf(session, again).progress
		expect(progress.deepest).toBe(1)
		expect(session.plots.getUnlocked(session.plots.getPlot(again))).toBe(1)
		expect(progressService.breakThrough(again)).toBe(true)
		expect(dataOf(session, again).progress.deepest).toBe(2)
		session:run(0.5)
		expect(session.plots.getUnlocked(session.plots.getPlot(again))).toBe(2)
	end)

	it("brings back the whole factory, running", function()
		local session = start()
		local player = join(session)
		savekit.buildShowcase(session, player)
		local before = savekit.sorted(layoutOf(session, player))
		expect(#before).toBe(#Showcase.layout())
		session:leave(player)
		expect(dataOf(session, player)).toBe(nil)
		session:run(5)

		local again, heard = join(session, 1)
		expect(savekit.sorted(layoutOf(session, again))).toEqual(before)
		local plotIndex = session.plots.getPlot(again)
		expect(session.plots.getUnlocked(plotIndex)).toBe(Showcase.floors)
		expect(savekit.simOf(session).world():floors(plotIndex)).toBe(Showcase.floors)
		expect(heard.refunds).toEqual({})

		-- It earns, and what their client shows is the same.
		session:run(20)
		expect(heard.wallet.cash > 0).toBe(true)
		local shown = again.client("src/client/sim/SimClient").stats().plots[plotIndex]
		expect(shown.mismatches).toBe(0)
		expect(shown.matches > 0).toBe(true)
	end)

	it("gives up the plot, for someone else to have", function()
		local session = start()
		local player = join(session)
		savekit.buildShowcase(session, player)
		session:leave(player)
		local other = join(session, 2)
		expect(session.plots.getPlot(other)).toBe(1)
		expect(layoutOf(session, other)).toEqual({})
		local again = join(session, 1)
		expect(session.plots.getPlot(again)).toBe(2)
		expect(#layoutOf(session, again)).toBe(#Showcase.layout())
		expect(layoutOf(session, other)).toEqual({})
	end)

	it("keeps the order things were built in, visit after visit", function()
		local session = start()
		local player = join(session)
		savekit.buildShowcase(session, player)
		session:leave(player)
		local again = join(session, 1)
		local once = layoutOf(session, again)
		session:leave(again)
		local third = join(session, 1)
		expect(layoutOf(session, third)).toEqual(once)
	end)

	it("keeps the settings of buildings", function()
		local session = start()
		local player = join(session)
		savekit.reach(session, player, 2)
		savekit.build(session, player, {
			{ typeId = "sorter", floor = 1, x = 2, z = 15, rot = 0, tier = 2, filter = "sunstone_bar" },
			{ typeId = "sorter", floor = 1, x = 3, z = 15, rot = 0, tier = 1, filter = "any_variant" },
			{ typeId = "lift", floor = 1, x = 4, z = 15, rot = 1, tier = 3, config = 0 },
			{ typeId = "lift", floor = 2, x = 5, z = 15, rot = 1, tier = 1, config = 1 },
		})
		local before = layoutOf(session, player)
		expect(before[1].filter).toBe("sunstone_bar")
		expect(before[2].filter).toBe("any_variant")
		expect(before[4].config).toBe(1)
		session:leave(player)
		expect(layoutOf(session, (join(session, 1)))).toEqual(before)
	end)

	it("brings back everything else", function()
		local session = start()
		local player = join(session)
		local data = dataOf(session, player)
		data.wallet = { cash = 123_456, lifetime = 999_999, sparks = 45, shards = 6, carry = 789 }
		data.progress.deepest = 2
		data.progress.layers = { { quest = 9, sold = 0 }, { quest = 3, sold = 17 } }
		data.progress.buildings = { belt = true, drill = true, forge = true }
		data.progress.tiers = { drill = 2 }
		data.progress.tracks = { pickaxe_power = 3 }
		data.progress.codexLuck = true
		data.progress.firstShiny = true
		data.upgrades.pickaxe_power = 4
		data.upgrades.offline_vault = 2
		data.codex = { sunstone_ore = { none = true, shiny = false } }
		data.settings = { music = 2, effects = 3, machines = 4, muted = true, visualFx = 2, hideOthers = true }
		data.blueprints = { {}, { built("belt", 1, 2, 3, 1) } }
		local kept = session.server("src/server/save/SaveShape").copy(data)
		session:leave(player)
		session:run(3)
		local again, heard = join(session, 1)
		local now = dataOf(session, again)
		for _, name in { "wallet", "progress", "upgrades", "codex", "settings", "blueprints" } do
			expect(now[name]).toEqual(kept[name])
		end
		expect(heard.wallet).toEqual({ cash = 123_456, cashPerSecond = 0, sparks = 45, shards = 6, lifetime = 999_999 })
	end)

	it("keeps players apart", function()
		local session = start()
		local a = join(session)
		local b = join(session)
		dataOf(session, a).wallet.cash = 10
		dataOf(session, b).wallet.cash = 20
		session:leave(a)
		session:leave(b)
		expect(dataOf(session, (join(session, 2))).wallet.cash).toBe(20)
		expect(dataOf(session, (join(session, 1))).wallet.cash).toBe(10)
	end)

	it("counts what was paid for and about to be built", function()
		local session = start()
		local player = join(session)
		local data = dataOf(session, player)
		data.progress.buildings = { belt = true, drill = true }
		data.wallet.cash = 1000
		savekit.build(session, player, { { typeId = "drill", floor = 1, x = NODE.x, z = NODE.z, rot = 2, tier = 1 } })
		-- Both wait for the next tick, and they leave before it.
		local requests = session.server("src/server/sim/SimService")
		local plotIndex = session.plots.getPlot(player)
		local wire = session.server("src/shared/net/Wire").new(Content)
		requests.request(player, {
			requestId = 1,
			plot = plotIndex,
			actions = {
				wire:pack({ kind = "Remove", id = 1 }),
				wire:pack({ kind = "Place", typeId = "belt", floor = 1, x = 2, z = 12, rot = 1 }),
			},
		})
		local cash = 1000 + Prices.place("drill", 1, 0) - Prices.place("belt", 1, 0)
		expect(data.wallet.cash).toBe(cash)
		session:leave(player)

		local again = join(session, 1)
		local layout = layoutOf(session, again)
		expect(#layout).toBe(1)
		expect(layout[1].typeId).toBe("belt")
		expect(dataOf(session, again).wallet.cash).toBe(cash)
	end)

	it("never saves over a factory that wasn't put back", function()
		local disk: Table = {}
		local session = start({ disk = disk })
		local player = join(session)
		savekit.buildShowcase(session, player)
		session:leave(player)
		local saved = #disk[KEY].data.factory[1]
		expect(saved > 50).toBe(true)

		-- There's no plot for them this time.
		local assign = session.plots.assign
		session.plots.assign = function() end
		local again = join(session, 1)
		expect(dataOf(session, again) ~= nil).toBe(true)
		session:leave(again)
		expect(#disk[KEY].data.factory[1]).toBe(saved)
		session.plots.assign = assign
		expect(#layoutOf(session, (join(session, 1)))).toBe(#Showcase.layout())
	end)

	it("pays back what no longer fits", function()
		local disk: Table = {}
		local session = start({ disk = disk, quiet = true })
		session:leave((join(session)))
		local data = disk[KEY].data
		data.wallet.cash = 100
		data.factory = {
			{
				built("drill", NODE.x, NODE.z, 2, 1),
				built("belt", 2, 12, 1, 1),
				-- On top of another, off the plot, and half on the ore.
				built("belt", 2, 12, 1, 1),
				built("forge", 40, 2, 0, 2),
				built("drill", NODE.x + 1, NODE.z, 2, 2),
				-- Nobody knows what this cost.
				built("catapult", 5, 5, 0, 1),
			},
			-- Not open.
			{ built("belt", 2, 12, 1, 1) },
		}
		local again, heard = join(session, 1)
		expect(#layoutOf(session, again)).toBe(2)
		local owed = Prices.place("belt", 1, 0)
			+ Prices.refund("forge", 1, 1, 2)
			+ Prices.refund("drill", 1, 2, 2)
			+ Prices.place("belt", 2, 0)
		expect(dataOf(session, again).wallet.cash).toBe(100 + owed)
		expect(dataOf(session, again).wallet.lifetime).toBe(0)
		expect(heard.refunds).toEqual({ { count = 5, cash = owed } })

		-- Only once.
		session:leave(again)
		local third, heardThird = join(session, 1)
		expect(dataOf(session, third).wallet.cash).toBe(100 + owed)
		expect(heardThird.refunds).toEqual({})
	end)
end)

describe("the Offline Vault", function()
	-- A player who left with $1,000 and a factory earning $100 a second.
	local function prepared(): (any, Table)
		local disk: Table = {}
		local session = start({ disk = disk })
		local player = join(session)
		dataOf(session, player).wallet.cash = 1000
		session:leave(player)
		disk[KEY].data.offlineRate = 100
		disk[KEY].data.factory = { { { "drill", 1, 3, 0, 1 } :: { any } } }
		return session, disk
	end

	it("pays for time away, once", function()
		local session = prepared()
		pass(session, 3600)
		local player, heard = join(session, 1)
		expect(heard.vaults).toEqual({ { cash = 180_000, seconds = 3600, permille = 500, capHours = 8 } })
		expect(heard.wallet.cash).toBe(1000)

		local net = player.client("build/net/Client")
		for _ = 1, 5 do
			net.ClaimVault.fire()
		end
		session:run(1)
		expect(heard.wallet.cash).toBe(181_000)
		session:leave(player)
		local _, after = join(session, 1)
		expect(after.vaults).toEqual({})
		expect(after.wallet.cash).toBe(181_000)
	end)

	it("stops at the cap", function()
		local session = prepared()
		pass(session, 100 * 3600)
		local _, heard = join(session, 1)
		expect(heard.vaults[1].cash).toBe(100 * 8 * 3600 / 2)
	end)

	it("goes by the Vault's level", function()
		local session, disk = prepared()
		disk[KEY].data.upgrades.offline_vault = 5
		pass(session, 100 * 3600)
		local _, heard = join(session, 1)
		expect(heard.vaults[1]).toEqual({ cash = 100 * 24 * 3600, seconds = 360_000, permille = 1000, capHours = 24 })
	end)

	it("keeps what isn't collected", function()
		local session = prepared()
		pass(session, 3600)
		local player = join(session, 1)
		session:leave(player)
		local again, heard = join(session, 1)
		expect(heard.vaults[1].cash).toBe(180_000)
		expect(heard.wallet.cash).toBe(1000)
		session:leave(again)
		pass(session, 3600)
		local _, heardLast = join(session, 1)
		expect(heardLast.vaults[1].cash > 350_000).toBe(true)
		expect(heardLast.vaults[1].seconds >= 7200).toBe(true)
	end)

	it("pays nothing for leaving and coming straight back", function()
		local session = prepared()
		for _ = 1, 5 do
			local player, heard = join(session, 1)
			expect(heard.vaults).toEqual({})
			expect(heard.wallet.cash).toBe(1000)
			session:leave(player)
		end
	end)

	it("isn't there for a new player, nor when they come back having built nothing", function()
		local session = start()
		local player, heard = join(session)
		expect(heard.vaults).toEqual({})
		session:run(60)
		session:leave(player)
		pass(session, 3600)
		local _, after = join(session, 1)
		expect(after.vaults).toEqual({})
	end)

	it("pays even a single dollar", function()
		local session = start()
		local player, heard = join(session)
		dataOf(session, player).vault.cash = 1
		player.client("build/net/Client").ClaimVault.fire()
		session:run(1)
		expect(heard.wallet.cash).toBe(1)
	end)

	it("pays nothing when it's empty, however often it's asked", function()
		local session = start()
		local player, heard = join(session)
		for _ = 1, 30 do
			player.client("build/net/Client").ClaimVault.fire()
		end
		session:run(1)
		expect(heard.wallet.cash).toBe(0)
	end)

	it("goes by what the factory was earning, and sells nothing", function()
		local session = start()
		local player = join(session)
		savekit.buildShowcase(session, player)
		session:run(130)
		local wallet = dataOf(session, player).wallet
		local before = wallet.lifetime
		session:run(120)
		local earning = (wallet.lifetime - before) / 120
		local sold = dataOf(session, player).progress.layers[3].sold
		session:leave(player)
		pass(session, 3600)
		local again, heard = join(session, 1)
		local vault = heard.vaults[1]
		local account = dataOf(session, again)
		expect(earning > 1).toBe(true)
		expect(account.offlineRate).toBeCloseTo(earning, earning / 5)
		expect(vault.cash).toBe(math.floor(account.offlineRate * vault.seconds / 2))
		expect(vault.seconds).toBe(3600)
		expect(account.progress.layers[3].sold).toBe(sold)
	end)
end)
