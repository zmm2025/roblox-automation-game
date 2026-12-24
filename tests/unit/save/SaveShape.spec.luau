--!strict

local harness = require("../../harness")
local place = require("../../place")
local serde = require("@lune/serde")

local describe, it, expect = harness.describe, harness.it, harness.expect

local Content = require("../../../src/shared/content/Content")
local Progress = require("../../../src/shared/rules/Progress")
local SavedLayout = require("../../../src/shared/rules/SavedLayout")
local SaveShape = place.load("src/server/save/SaveShape")

type Table = { [string]: any }

-- As it would be after a trip to a data store.
local function trip(value: any): any
	return serde.decode("json", serde.encode("json", value))
end

-- A saved building. The type checker wants a list's items to be alike.
local function built(...: any): { any }
	return { ... }
end

describe("SaveShape", function()
	it("starts a new player off", function()
		local data, reason = SaveShape.read({})
		expect(reason).toBe(nil)
		expect(data).toEqual(SaveShape.blank())
		expect(data.version).toBe(SaveShape.VERSION)
	end)

	it("reads what it wrote", function()
		local data = SaveShape.blank()
		data.wallet.cash = 1_234_567_890_123
		data.wallet.carry = 999
		data.progress.deepest = 3
		data.progress.layers[2] = { quest = 4, sold = 12 }
		data.progress.layers[3] = { quest = 1, sold = 7, part = 2 }
		data.codex.sunstone_ore = { none = true, shiny = false }
		data.factory = { { built("belt", 1, 2, 3, 1) } }
		data.settings.music = 0.5
		data.vault = { cash = 10, seconds = 100 }
		expect((SaveShape.read(trip(data)))).toEqual(data)
	end)

	it("fills in what is new, at every depth", function()
		local saved: Table = { version = 2, wallet = { cash = 55 }, progress = { deepest = 2, layers = { {}, {} } } }
		local data = SaveShape.read(saved)
		expect(data.wallet.cash).toBe(55)
		expect(data.wallet.sparks).toBe(0)
		expect(data.progress.deepest).toBe(2)
		expect(data.progress.buildings).toEqual({})
		-- A list isn't filled in.
		expect(data.progress.layers).toEqual({ {}, {} })
		expect(data.vault).toEqual({ cash = 0, seconds = 0 })
	end)

	-- A save from before layers 4 to 6 were played: no Core Shards, Recores, Star Beacon, recipes or blueprints.
	it("gives an old save what layers 4 to 6 need", function()
		local saved: Table = {
			version = 2,
			wallet = { cash = 900, sparks = 12, carry = 0 },
			progress = {
				deepest = 3,
				layers = { { quest = 8, sold = 0 }, { quest = 8, sold = 0 }, { quest = 2, sold = 5 } },
			},
			upgrades = { pickaxe_power = 3 },
			factory = { { built("sorter", 1, 2, 0, 1, "ember_ore"), built("tube_in", 3, 4, 1, 1, 6) } },
		}
		local data = SaveShape.read(trip(saved))
		local blank = SaveShape.blank()
		expect(data.wallet.shards).toBe(0)
		expect(data.wallet.lifetime).toBe(0)
		expect(data.progress.recores).toBe(0)
		expect(data.progress.cleared).toBe(blank.progress.cleared)
		expect(data.progress.beacon).toBe(0)
		expect(data.progress.recipes).toEqual(blank.progress.recipes)
		expect(data.blueprints).toEqual({})
		-- What was there is kept, settings and all.
		expect(data.wallet.cash).toBe(900)
		expect(data.progress.layers[3]).toEqual({ quest = 2, sold = 5 })
		expect(data.factory).toEqual(saved.factory)
	end)

	it("keeps blueprints, Recores and the Star Beacon", function()
		local data = SaveShape.blank()
		data.wallet.shards = 15
		data.wallet.lifetime = 16_000_000
		data.progress.recores = 2
		data.progress.cleared = 6
		data.progress.beacon = 2
		data.progress.recipes = { boost_volt_coil = true }
		data.blueprints = { { built("sorter", 1, 2, 0, 1, "any_variant") }, { built("tube_out", 3, 4, 2, 1, 8) } }
		expect((SaveShape.read(trip(data)))).toEqual(data)
	end)

	it("gives saves from before sound settings the usual volumes, and keeps chosen ones", function()
		local defaults = { music = 6, effects = 8, machines = 6, muted = false, visualFx = 1, hideOthers = false }
		expect(SaveShape.blank().settings).toEqual(defaults)
		expect(SaveShape.read({ version = 1 }).settings).toEqual(defaults)
		expect(SaveShape.read({ version = 1, settings = {} }).settings).toEqual(defaults)
		local chosen = SaveShape.read(trip({ version = 1, settings = { music = 0, muted = true, visualFx = 3 } }))
		expect(chosen.settings).toEqual({
			music = 0,
			effects = 8,
			machines = 6,
			muted = true,
			visualFx = 3,
			hideOthers = false,
		})
	end)

	-- A save from before the Build bar, the notes and tips had and the last floor were kept.
	it("gives an old save nothing remembered, and keeps what was", function()
		local old = trip({ version = 2, wallet = { cash = 12 }, settings = { music = 3 } })
		local data = SaveShape.read(old)
		expect(data.remembered).toEqual({ hotbar = {}, told = {}, floor = 0 })
		expect(data.wallet.cash).toBe(12)
		expect(data.settings.music).toBe(3)

		local kept = SaveShape.blank()
		kept.remembered = { hotbar = { "drill", "belt", "splitter" }, told = { "travel", "first_vein" }, floor = 4 }
		expect((SaveShape.read(trip(kept)))).toEqual(kept)
	end)

	it("doesn't change what it reads", function()
		local saved: Table = { version = 1, wallet = { cash = 55 } }
		local data = SaveShape.read(saved)
		data.wallet.cash = 1
		expect(saved).toEqual({ version = 1, wallet = { cash = 55 } })
	end)

	it("runs each migration that a save has missed, in order", function()
		local migrations = {
			function(data: any)
				data.wallet.cash = data.money
				data.money = nil
			end,
			function(data: any)
				data.wallet.cash *= 2
			end,
		}
		local old = { version = 1, money = 10, wallet = {} }
		local data = SaveShape.read(old, 3, migrations)
		expect(data.version).toBe(3)
		expect(data.wallet.cash).toBe(20)
		expect(data.money).toBe(nil)
		expect(old).toEqual({ version = 1, money = 10, wallet = {} })
		expect(SaveShape.read({ version = 2, wallet = { cash = 4 } }, 3, migrations).wallet.cash).toBe(8)
		expect(SaveShape.read({ version = 3, wallet = { cash = 4 } }, 3, migrations).wallet.cash).toBe(4)
	end)

	it("has a migration for every version there has been", function()
		local data, reason = SaveShape.read({ version = 1 })
		expect(reason).toBe(nil)
		expect(data.version).toBe(SaveShape.VERSION)
	end)

	-- A save from when each layer had seven quests, some with several goals.
	it("keeps an old save's quest numbers and unlocks", function()
		local saved: Table = {
			version = 1,
			progress = {
				deepest = 2,
				layers = { { quest = 8, sold = 0 }, { quest = 3, sold = 6, part = 2, met = true } },
				buildings = { drill = true, belt = true, forge = true, bridge = true, sorter = true },
				tiers = { forge = 2 },
			},
		}
		local data = assert(SaveShape.read(trip(saved)))
		local layers = data.progress.layers
		expect(Progress.isLayerDone(data.progress, 1)).toBe(true)
		expect(layers[2]).toEqual({ quest = 3, sold = 0 })
		-- What layer 1's quests unlock now, and what layer 2's first two do.
		expect(data.progress.buildings.splitter).toBe(true)
		expect(data.progress.buildings.cracker).toBe(true)
		expect(data.progress.tiers.drill).toBe(2)
		expect(data.upgrades.bigger_bag).toBe(2)
		-- Nothing is taken away.
		expect(data.progress.buildings.sorter).toBe(true)
		expect(data.progress.tiers.forge).toBe(2)
	end)

	it("keeps every layer that an old save had done", function()
		local layers = {}
		for layer in Content.floors do
			layers[layer] = { quest = 8, sold = 0 }
		end
		local saved: Table = { version = 1, progress = { deepest = #layers, layers = layers } }
		local data = assert(SaveShape.read(trip(saved)))
		for layer in Content.floors do
			expect(Progress.isLayerDone(data.progress, layer)).toBe(true)
		end
	end)

	-- A data store keeps 4,194,304 characters for each key.
	it("fits in a data store many times over, with every floor full and a full set of blueprints", function()
		local function longest(list: { any }): string
			local id = ""
			for _, def in list do
				id = if #def.id > #id then def.id else id
			end
			return id
		end
		local typeId, filter = longest(Content.buildings), longest(Content.items)
		local layout = {}
		for floor = 1, #Content.floors do
			for _ = 1, Content.tuning.buildingsPerFloor do
				table.insert(layout, {
					typeId = typeId,
					floor = floor,
					x = 23,
					z = 23,
					rot = 3,
					tier = 3,
					filter = filter,
					paused = true,
				})
			end
		end
		local data = SaveShape.blank()
		data.factory = SavedLayout.pack(layout)
		data.blueprints = SavedLayout.pack(layout)
		for _, item in Content.items do
			data.codex[item.id] = {}
			for _, variant in Content.variants do
				data.codex[item.id][variant.id] = false
			end
		end
		expect(#serde.encode("json", data) < 400_000).toBe(true)
	end)

	it("refuses what it can't understand", function()
		local function reasonFor(saved: any): string?
			local data, reason = SaveShape.read(saved)
			expect(data).toBe(nil)
			return reason
		end
		expect(reasonFor({ version = SaveShape.VERSION + 1 })).toBe("TooNew")
		expect(reasonFor({ wallet = {} })).toBe("Broken")
		expect(reasonFor({ version = "1" })).toBe("Broken")
		expect(reasonFor({ version = 0 })).toBe("Broken")
		expect(reasonFor({ version = 1, wallet = 5 })).toBe("Broken")
		local data, reason = SaveShape.read({ version = 1 }, 2, {
			function()
				error("no")
			end,
		})
		expect(data).toBe(nil)
		expect(reason).toBe("Broken")
	end)

	it("copes with upgrades that have changed", function()
		local data = SaveShape.read({ version = 1, upgrades = { pickaxe_power = 99, belt_speed = 2, jetpack = 3 } })
		expect(data.upgrades.pickaxe_power).toBe(8)
		expect(data.upgrades.belt_speed).toBe(2)
		expect(data.upgrades.jetpack).toBe(nil)
		expect(data.upgrades.offline_vault).toBe(1)
	end)
end)
