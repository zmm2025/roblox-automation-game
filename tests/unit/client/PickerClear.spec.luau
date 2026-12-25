--!strict
-- What the notices do while a Sorter's or a Cargo Tube's picker is open over the build bar, where they go otherwise: a
-- tip waits until it closes, and the rest go over it.

local harness = require("../../harness")
local roblox = require("@lune/roblox") :: any
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local STUBS = {
	["src/shared/Assets.luau"] = {
		has = function()
			return false
		end,
	},
	["src/client/factory/Pieces.luau"] = {},
	["src/client/factory/FactoryView.luau"] = {},
}

-- Build mode, with the building of a type picked, or none.
local function pick(Store: any, typeId: string?)
	Store.buildTarget(
		if typeId then { id = 1, typeId = typeId, tier = 1, refund = 0, config = 0, floor = 1, linked = 0 } else nil
	)
end

describe("a picker that is open", function()
	for _, typeId in { "sorter", "tube_in", "tube_out" } do
		it(`keeps a tip waiting until it closes, for a {typeId}`, function()
			local ui = uikit.new(STUBS)
			local Store = ui.load("src/client/state/Store")
			local Lane = ui.load("src/client/ui/hud/Lane")
			Store.buildActive(true)
			Store.tip({ id = "a", text = "Upgrade a Forge" })
			expect(Lane.wanted()).toBe("tip")
			pick(Store, typeId)
			expect(Lane.wanted()).toBe(nil)
			pick(Store, "forge")
			expect(Lane.wanted()).toBe("tip")
			pick(Store, typeId)
			pick(Store, nil)
			expect(Lane.wanted()).toBe("tip")
		end)

		it(`has a toast over it, for a {typeId}`, function()
			local ui = uikit.new(STUBS)
			local Store = ui.load("src/client/state/Store")
			local Lane = ui.load("src/client/ui/hud/Lane")
			local Placed = ui.load("src/client/ui/hud/Placed")
			Store.buildActive(true)
			Store.toast("Not enough cash", "warning")
			Store.noticeSlot("toast")
			local before = Lane.current()
			pick(Store, typeId)
			local now = Lane.current()
			local picker = Placed.picker()
			local tall = Lane.toastHeight(Lane.layout(), Lane.toast())
			-- It would lie over the choices where it goes otherwise.
			expect(before.toast + tall > picker.top).toBe(true)
			expect(now.hidden).toBe(false)
			expect(now.toast + tall * now.scale < picker.top).toBe(true)
			pick(Store, nil)
			expect(Lane.current().toast).toBe(before.toast)
		end)
	end
end)

-- The screens the button that builds a floor again has to be pressed on, whatever notice is up.
local SCREENS = {
	{ width = 1920, height = 1080, touch = false },
	{ width = 1366, height = 650, touch = false },
	{ width = 1280, height = 720, touch = false },
	{ width = 1024, height = 768, touch = true },
	{ width = 932, height = 430, touch = true },
	{ width = 844, height = 390, touch = true },
	{ width = 667, height = 375, touch = true },
}

describe("the button that builds a floor again", function()
	for _, screen in SCREENS do
		it(`has every notice over it, and none on it, at {screen.width} by {screen.height}`, function()
			local ui = uikit.new(STUBS)
			local Store = ui.load("src/client/state/Store")
			local Viewport = ui.load("src/client/ui/Viewport")
			local Lane = ui.load("src/client/ui/hud/Lane")
			local Placed = ui.load("src/client/ui/hud/Placed")
			Viewport.pretendTouch(screen.touch)
			Viewport.pretend(roblox.Vector2.new(screen.width, screen.height))
			Store.setOrder({ titleKey = "sell", itemId = "sunstone_bar", progress = 1, goal = 10, rewardKey = "forge" })
			Store.buildActive(true)

			-- Where each kind of notice is: its top and its bottom.
			local function where(kind: string): (number, number)
				Store.noticeSlot(kind)
				local now = Lane.current()
				expect(now.hidden).toBe(false)
				expect(now.over).toBe(false)
				local look = Lane.layout()
				local top = now[if kind == "summary" then "card" else kind]
				local tall = if kind == "toast"
					then Lane.toastHeight(look, Lane.toast())
					elseif kind == "summary" then look.card
					else look[kind]
				return top, top + tall * now.scale
			end
			Store.toast(
				"Rebuilt 105 buildings for $24, and the rest will take a good deal more cash than that",
				"success"
			)
			Store.showFind("shiny", "sunstone_ore", "Shiny Sunstone!", "10x cash")
			Store.tip({ id = "a", text = "Upgrade a Forge" })
			local usual: { [string]: number } = {}
			for _, kind in { "toast", "summary", "tip" } do
				usual[kind] = where(kind)
			end

			Store.rebuild({ floor = 1, price = 24, changes = 105, left = 3350 })
			local button = Placed.overBar()
			for _, kind in { "toast", "summary", "tip" } do
				local top, bottom = where(kind)
				-- Clear of its outline too, and not off the screen.
				expect(bottom <= button.top - 4).toBe(true)
				expect(top > 0).toBe(true)
				expect(top < usual[kind]).toBe(true)
			end
			-- And back once the floor is built.
			Store.rebuild(nil)
			expect((where("toast"))).toBe(usual.toast)
		end)
	end
end)
