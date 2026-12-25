--!strict
-- Words floating in the world keep off every button of the HUD. It puts up the whole HUD, finds each button in it, and
-- looks for the button's place in HudLayout.keepOut. A button in something new on the HUD fails here until its place is
-- in there, and its name in PLACES.

local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local none = function() end

-- Where the buttons in each part of the HUD are in the list, by the part's name in the layout's frame.
local PLACES: { [string]: string } = {
	Settings = "gear",
	RailSlide = "rail",
	ToolsSlide = "tools",
	Chips = "chip1",
	RushSlide = "rush",
	RushSlimSlide = "rush",
	OrderSlide = "order",
	OrderSlimSlide = "order",
	GaugeSlide = "gauge",
	LayersPanel = "layers",
	BuildSlide = "bar",
	ConfigPicker = "overBar",
	Rebuild = "overBar",
	BuildButton = "hammer",
	Place = "Place",
	Cancel = "Cancel",
	Rotate = "Rotate",
}

local function newHud(compact: boolean, touch: boolean)
	local hud = { out = {} :: { [string]: any }, areas = {} :: { any }, also = {} :: { any }, told = 0 }
	local ui = uikit.new({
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
		["src/client/ui/WorldLabels.luau"] = {
			setKeepOut = function(areas, also)
				hud.areas, hud.also = areas, also
				hud.told += 1
			end,
		},
	})
	local Vector2 = (require("@lune/roblox") :: any).Vector2
	local Store = ui.load("src/client/state/Store")
	local Viewport = ui.load("src/client/ui/Viewport")
	local HudLayout = ui.load("src/client/ui/HudLayout")
	local keepOut = HudLayout.keepOut
	HudLayout.keepOut = function(...)
		hud.out = keepOut(...)
		return hud.out
	end
	Viewport.compact(compact)
	Viewport.size(if compact then Vector2.new(741, 416) else Vector2.new(1528, 720))
	Store.setInputMode(if touch then "touch" else "mouse")
	if touch then
		Viewport.jumpButton({ left = 640, top = 310, width = 78, height = 78 })
	end
	local gui = ui.newInstance("ScreenGui", true)
	ui.load("Packages/Vide").mount(function()
		return { ui.load("src/client/ui/hud/Hud")() }
	end, gui)
	Store.setLoaded()
	hud.ui, hud.Store, hud.gui = ui, Store, gui
	return hud
end

-- The part of the HUD that each button shown is in.
local function partsWithButtons(hud: any): { [string]: boolean }
	local found: { [string]: boolean } = {}
	for _, button in hud.ui.inside(hud.gui) do
		if button.ClassName ~= "TextButton" and button.ClassName ~= "ImageButton" then
			continue
		end
		local at, part = button, "nothing"
		while at and at.Name ~= "Compact" and at.Name ~= "Regular" do
			if at.Visible == false then
				part = nil :: any
				break
			end
			at, part = at.Parent, at.Name
		end
		if part then
			found[part] = true
		end
	end
	return found
end

-- What to put up, one after another, so that every button there is has been on the HUD.
local STAGES: { [string]: (Store: any) -> () } = {
	plain = none,
	quests = function(Store)
		Store.setOrder({ titleKey = "sell", itemId = "sunstone_ore", progress = 5, goal = 5, number = 1, total = 4 })
		Store.rush({
			item = "sunstone_bar",
			count = 5,
			sold = 0,
			secondsLeft = 60,
			seconds = 60,
			cash = 5,
			sparks = 1,
		})
	end,
	event = function(Store)
		Store.setEvent({ kind = "giantGeode", secondsLeft = 60 })
	end,
	layers = function(Store)
		Store.layersOpen(true)
	end,
	building = function(Store)
		Store.setOrder({ titleKey = "sell", itemId = "sunstone_ore", progress = 1, goal = 5, number = 1, total = 4 })
		Store.rush({
			item = "sunstone_bar",
			count = 5,
			sold = 0,
			secondsLeft = 60,
			seconds = 60,
			cash = 5,
			sparks = 1,
		})
		Store.setBuildActive(true)
		Store.hotbar({ { buildingId = "belt", cost = 1, unlocked = true } })
		Store.buildPart("belt")
	end,
	rebuild = function(Store)
		Store.setBuildActive(true)
		Store.rebuild({ floor = 1, price = 5, changes = 1, left = 0 })
	end,
	sorter = function(Store)
		Store.setBuildActive(true)
		Store.buildTarget({
			id = 1,
			typeId = "sorter",
			tier = 1,
			refund = 0,
			config = 0,
			floor = 1,
			linked = 0,
		})
	end,
}

describe("the HUD's buttons", function()
	local seen: { [string]: boolean } = {}
	for _, compact in { false, true } do
		for name, stage in STAGES do
			it(`are all kept clear of by words in the world: {name}{if compact then ", on a phone" else ""}`, function()
				local hud = newHud(compact, compact)
				stage(hud.Store)
				hud.ui.run(1)
				local count = 0
				for part in partsWithButtons(hud) do
					count += 1
					seen[part] = true
					local place = PLACES[part]
					if place == nil then
						error(`"{part}" has a button: put where it is in HudLayout.keepOut, and its name in PLACES`)
					end
					if hud.out[place] == nil then
						error(`the button in "{part}" shows, and "{place}" is not in HudLayout.keepOut`)
					end
				end
				expect(count > 2).toBe(true)
				-- And WorldLabels is told of all of them.
				local listed = 0
				for _ in hud.out do
					listed += 1
				end
				expect(#hud.areas).toBe(listed)
			end)
		end
	end

	-- On a phone the arrow at Build lay over "Up to Layer 1", on a player who stood on the Lift's pad.
	it("and the guide's arrow at one are kept clear of by a Lift pad's buttons, told only when it moves", function()
		local hud = newHud(true, true)
		hud.ui.run(1)
		local Placed = hud.ui.load("src/client/ui/hud/Placed")
		local function has(left: number): boolean
			for _, area in hud.also do
				if area.left == left then
					return true
				end
			end
			return false
		end
		local function box(left: number): any
			return { left = left, top = 200, right = left + 50, bottom = 276 }
		end
		expect(has(600)).toBe(false)
		Placed.setArrow(box(600))
		hud.ui.run(0.1)
		expect(has(600)).toBe(true)
		local told = hud.told
		for _ = 1, 30 do
			Placed.setArrow(box(600.3))
			hud.ui.run(0.02)
		end
		expect(hud.told).toBe(told)
		Placed.setArrow(nil)
		hud.ui.run(0.1)
		expect(has(600)).toBe(false)
	end)

	it("were all put up by this test", function()
		local missed = {}
		for part in PLACES do
			if not seen[part] then
				table.insert(missed, part)
			end
		end
		table.sort(missed)
		expect(missed).toEqual({})
	end)
end)
