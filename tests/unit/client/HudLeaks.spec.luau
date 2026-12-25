--!strict
-- The whole HUD, through everything that comes and goes on it: nothing may add up. See tests/uikit.

local harness = require("../../harness")
local uikit = require("../../uikit")
local roblox = require("@lune/roblox") :: any

local describe, it, expect = harness.describe, harness.it, harness.expect

local none = function() end
local STUBS = {
	["src/shared/Assets.luau"] = {
		has = function()
			return false
		end,
	},
	["src/client/factory/Pieces.luau"] = {},
	["src/client/factory/FactoryView.luau"] = {},
	["src/client/build/BuildMode.luau"] = { configure = none, rebuild = none },
	["src/client/guide/Guide.luau"] = { track = none },
	["src/client/juice/LookAt.luau"] = { skip = none },
	["src/client/play/StuckLine.luau"] = { show = none },
	["src/client/ui/WorldLabels.luau"] = { setKeepOut = none },
}
local VIEWS = {
	"hud/Hud",
	"screens/VaultScreen",
	"hud/LoadingNote",
	"hud/RevealView",
	"hud/BreakthroughView",
	"hud/FinaleView",
	"hud/MomentCard",
	"hud/DiscoveryCard",
	"hud/Ticker",
	"hud/GuideView",
	"hud/Banner",
	"hud/Notices",
}

describe("HUD", function()
	local ui: any, Store: any, Viewport: any
	local function start()
		ui = uikit.new(STUBS)
		Store = ui.load("src/client/state/Store")
		Viewport = ui.load("src/client/ui/Viewport")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			local made = {}
			for _, view in VIEWS do
				table.insert(made, ui.load(`src/client/ui/{view}`)())
			end
			table.insert(made, ui.load("src/client/ui/hud/CoinBurst").Over())
			table.insert(made, ui.load("src/client/ui/components/Tooltip").View())
			return made
		end, gui)
		Store.setLoaded()
	end

	local THINGS: { [string]: () -> () } = {
		quests = function()
			for _, item in { "sunstone_ore", "sunstone_bar" } do
				Store.setOrder({ titleKey = "sell", itemId = item, progress = 0, goal = 5, number = 1, total = 4 })
				Store.setOrderProgress(3)
				ui.run(0.5)
				Store.completeOrder()
				ui.run(0.5)
			end
			Store.setOrder(nil)
		end,
		rushes = function()
			local rush =
				{ item = "sunstone_bar", count = 5, sold = 0, secondsLeft = 60, seconds = 60, cash = 5, sparks = 1 }
			Store.rush(rush)
			ui.run(0.5)
			rush = table.clone(rush)
			rush.won, rush.paidCash, rush.paidSparks = true, 5, 1
			Store.rush(rush)
			ui.run(0.5)
			Store.rush(nil)
		end,
		toasts = function()
			for _, tone in { "info", "success", "rare", "warning" } do
				Store.toast(tone, tone, "coin")
				ui.run(5)
			end
		end,
		finds = function()
			Store.setReveal("golden", "sunstone_ore")
			ui.run(1)
			Store.setReveal(nil)
			Store.setDiscovery("sunstone_ore", "golden")
			ui.run(1)
			Store.setDiscovery(nil)
			Store.here(false)
			for _ = 1, 3 do
				Store.showFind("golden", "sunstone_ore", "Golden Sunstone!", "50x cash")
				ui.run(1)
			end
			Store.here(true)
			Store.dismissSummary()
			ui.run(1)
			Store.celebrate("New", "Splitter", { "splitter" })
			ui.run(5)
			Store.tick("Somebody found something", "star")
			Store.showBanner("Event", "Now", "star", "gold")
			ui.run(8)
		end,
		events = function()
			Store.setEvent({ kind = "meteors", secondsLeft = 60 })
			Store.vein({ hits = 1, needed = 5, secondsLeft = 9 })
			Store.overcharge({ floor = 1, secondsLeft = 9 })
			Store.setPower({ boost = 0, max = 500 })
			ui.run(0.5)
			Store.setPower({ boost = 500, max = 500 })
			Store.earnInEvent("meteors", 5, 5)
			ui.run(0.5)
			Store.setEvent(nil)
			Store.vein(nil)
			Store.overcharge(nil)
			Store.setPower(nil)
		end,
		building = function()
			Store.setBuildActive(true)
			Store.parts({ { buildingId = "belt", cost = 1, unlocked = true } })
			Store.hotbar({ { buildingId = "belt", cost = 1, unlocked = true } })
			ui.run(0.5)
			Store.buildTip({ price = 5, text = "No", ok = false })
			ui.run(0.5)
			Store.buildTip(nil)
			Store.parts({ { buildingId = "drill", cost = 1, unlocked = false } })
			Store.hotbar({ { buildingId = "drill", cost = 1, unlocked = false } })
			ui.run(0.5)
			Store.setBuildActive(false)
		end,
		guide = function()
			for _, line in { { text = "Press {key}", action = "ToggleBuild" }, { text = "Go" } } :: { any } do
				Store.setGuide(line)
				ui.run(0.5)
			end
			Store.setGuide(nil)
		end,
		cash = function()
			for _ = 1, 5 do
				Store.setCash(Store.cash() + 5)
				Store.setCurrencies(Store.sparks() + 1, 0)
				Store.throwCoins(roblox.Vector2.zero, 5)
				ui.run(1)
			end
			Store.setCash(0)
		end,
		friends = function()
			Store.friendBoost(100)
			Store.setCash(Store.cash() + 5)
			ui.run(0.5)
			Store.friendBoost(0)
			Store.setCash(0)
			Store.toast("Nova is here!", "success", "friends")
			ui.run(5)
		end,
		vault = function()
			Store.setVault({ cash = 5, seconds = 60, cap = 120 })
			ui.run(5)
			Store.setVault(nil)
		end,
		sizes = function()
			Viewport.compact(true)
			ui.run(0.5)
			Viewport.compact(false)
		end,
	}

	-- What is made once and only changes from then on, so that nothing is made as it comes and goes.
	local STEADY: { [string]: boolean } = { guide = true }

	for name, thing in THINGS do
		it(`adds nothing up: {name}`, function()
			start()
			local function go()
				thing()
				ui.run(1.5)
			end
			go()
			local made = ui.made()
			go()
			-- Otherwise there was nothing that could have been left behind.
			expect(ui.made() > made).toBe(not STEADY[name])
			local before, listeners = ui.count(), ui.listeners()
			for _ = 1, 5 do
				go()
			end
			expect(ui.count() - before).toBe(0)
			expect(ui.listeners() - listeners).toBe(0)
		end)
	end
end)
