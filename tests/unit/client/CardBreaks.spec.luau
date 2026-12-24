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

	-- How long the card with these words is seen over `seconds`, doing `at[tick]` at each tenth of a second.
	local function seenFor(title: string, seconds: number, at: { [number]: () -> () }): number
		local seen = 0
		for tick = 0, seconds * 10 do
			if at[tick] then
				at[tick]()
			end
			ui.run(0.1)
			local up = Store.summary()
			if up and up.title == title and Store.noticeSlot() == "summary" and Store.here() then
				seen += 0.1
			end
		end
		return seen
	end

	it("keeps a reward that came while the player was away whole, whatever took its place meanwhile", function()
		start()
		Store.here(false)
		Store.showSummary("Rush Quest done!", "gift", {})
		local seen = seenFor("Rush Quest done!", 40, {
			-- A New item card, which is an interruption.
			[20] = function()
				Store.setDiscovery("sunstone_bar", "none", 0)
			end,
			[45] = function()
				Store.setDiscovery(nil)
			end,
			[60] = function()
				Store.here(true)
			end,
			-- A little into its time.
			[70] = function()
				expect(Store.summary().title).toBe("Rush Quest done!")
				Store.toast("Unlock this first", "warning", "cross")
			end,
		})
		expect(seen > 6.5).toBe(true)
	end)

	it("gives a reward all its time, however many rare finds go ahead of it", function()
		start()
		Store.showSummary("Rush Quest done!", "gift", {})
		local function golden()
			Store.showFind("golden", "sunstone_bar", "Golden Sun Bar!", "50x cash")
		end
		local seen = seenFor("Rush Quest done!", 60, { [5] = golden, [70] = golden, [140] = golden })
		expect(seen > 6.5).toBe(true)
	end)

	it("keeps a refusal said again up for its whole time when something else comes, which waits", function()
		start()
		local function refuse()
			Store.toast("Unlock this first", "warning", "cross")
		end
		for _ = 1, 6 do
			refuse()
			ui.run(0.5)
		end
		refuse()
		local pill = next(Store.toasts())
		Store.toast("Mia is here!", "success", "heart")
		ui.run(4.3)
		expect((next(Store.toasts()))).toBe(pill)
		ui.run(1)
		local now = select(2, next(Store.toasts())) :: any
		expect(now and now.text).toBe("Mia is here!")
	end)

	it("makes way at once for another refusal", function()
		start()
		for _ = 1, 4 do
			Store.toast("Unlock this first", "warning", "cross")
			ui.run(0.5)
		end
		Store.toast("Not enough cash", "warning", "cross")
		ui.run(0.8)
		local now = select(2, next(Store.toasts())) :: any
		expect(now and now.text).toBe("Not enough cash")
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
