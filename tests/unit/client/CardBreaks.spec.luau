--!strict
-- What a player sees at the bottom of the screen who keeps pressing something that is refused while a card is up: the
-- card comes back once at most, and the refusals are one red pill. On the real notices: see tests/uikit.

local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local none = function() end

describe("a refused button pressed again and again", function()
	local ui: any, Store: any
	local function start()
		ui = uikit.new({
			["src/shared/Assets.luau"] = {
				has = function()
					return false
				end,
			},
			["src/client/factory/Pieces.luau"] = {},
			["src/client/factory/FactoryView.luau"] = {},
			["src/client/guide/Guide.luau"] = { track = none },
			["src/client/juice/LookAt.luau"] = { skip = none },
			["src/client/play/StuckLine.luau"] = { show = none },
		})
		Store = ui.load("src/client/state/Store")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			return { ui.load("src/client/ui/hud/Notices")(), ui.load("src/client/ui/hud/MomentCard")() }
		end, gui)
	end

	-- Presses ten times, `gap` seconds apart, and returns how often each thing took the place.
	local function mash(gap: number): { [string]: number }
		local turns: { [string]: number } = {}
		local before: string? = nil
		local pill = nil
		for tick = 0, 60 * 45 do
			if tick % math.floor(gap * 60) == 0 and tick < gap * 60 * 10 then
				Store.toast("Unlock this first", "warning", "cross")
			end
			ui.run(1 / 60)
			local now = Store.noticeSlot()
			if now ~= before then
				if now and now ~= "toast" then
					turns[now] = (turns[now] or 0) + 1
				end
				before = now
			end
			for id in Store.toasts() do
				if id ~= pill then
					pill = id
					turns.pills = (turns.pills or 0) + 1
				end
			end
		end
		return turns
	end

	for _, gap in { 0.5, 1.5, 3 } do
		it(`is one red pill, and the card for a find comes back once, every {gap} s`, function()
			start()
			Store.showFind("shiny", "sunstone_bar", "Shiny Sun Bar!", "10x cash")
			ui.run(1)
			local turns = mash(gap)
			expect(turns.pills).toBe(1)
			expect(turns.summary).toBe(1)
		end)
	end

	it("never makes a card blink on and off, even when each pill has gone before the next press", function()
		start()
		Store.showFind("shiny", "sunstone_bar", "Shiny Sun Bar!", "10x cash")
		ui.run(1)
		local turns = mash(4)
		-- The second one stays up from then on.
		expect(turns.pills).toBe(2)
		expect(turns.summary).toBe(1)
	end)

	it("doesn't bring back a card that had been up for half its time", function()
		start()
		Store.showFind("shiny", "sunstone_bar", "Shiny Sun Bar!", "10x cash")
		ui.run(3.5)
		expect(Store.noticeSlot()).toBe("summary")
		expect(mash(0.5).summary).toBe(nil)
		expect(Store.summary()).toBe(nil)
	end)

	it("treats the unlock card the same", function()
		start()
		Store.celebrate("New Unlock!", "Forge", { "forge" }, "+3 Sparks", "unlock")
		ui.run(0.8)
		expect(Store.noticeSlot()).toBe("moment")
		expect(mash(4).moment).toBe(1)
		expect(Store.moment()).toBe(nil)
		-- And the next card still gets its turn.
		Store.celebrate("New Unlock!", "Splitter", { "splitter" }, nil, "unlock")
		ui.run(0.8)
		expect(Store.noticeSlot()).toBe("moment")
	end)

	it("doesn't say an unlock again in Build mode once its card has been read", function()
		start()
		Store.celebrate("New Unlock!", "Forge", { "forge" }, "+3 Sparks", "unlock")
		ui.run(2.2)
		Store.setBuildActive(true)
		ui.run(0.5)
		expect((next(Store.toasts()))).toBe(nil)
		Store.setBuildActive(false)
		ui.run(1)
		Store.celebrate("New Unlock!", "Splitter", { "splitter" }, nil, "unlock")
		ui.run(0.6)
		Store.setBuildActive(true)
		ui.run(0.5)
		expect(next(Store.toasts()) ~= nil).toBe(true)
	end)
end)

describe("a notice that can stop being true", function()
	it("goes as soon as there is cash enough, for one that says there isn't", function()
		local ui = uikit.new({
			["src/shared/Assets.luau"] = {
				has = function()
					return false
				end,
			},
			["src/client/factory/Pieces.luau"] = {},
			["src/client/factory/FactoryView.luau"] = {},
			["src/client/guide/Guide.luau"] = { track = none },
			["src/client/juice/LookAt.luau"] = { skip = none },
			["src/client/play/StuckLine.luau"] = { show = none },
		})
		local Store = ui.load("src/client/state/Store")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			return ui.load("src/client/ui/hud/Notices")()
		end, gui)
		Store.setCash(5)
		Store.toast("Not enough cash", "warning", "cross", nil, function()
			return Store.cash() < 10
		end)
		ui.run(0.5)
		expect(next(Store.toasts()) ~= nil).toBe(true)
		Store.setCash(8)
		expect(next(Store.toasts()) ~= nil).toBe(true)
		Store.setCash(12)
		expect((next(Store.toasts()))).toBe(nil)
	end)
end)
