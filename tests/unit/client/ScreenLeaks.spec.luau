--!strict
--# selene: allow(mixed_table)
-- What opening and closing things leaves behind. See tests/uikit for what Roblox keeps.

local harness = require("../../harness")
local uikit = require("../../uikit")
local roblox = require("@lune/roblox") :: any

local describe, it, expect = harness.describe, harness.it, harness.expect

local TIMES = 100

-- Parts of the game that the UI refers to but doesn't need here.
local STUBS = {
	["src/shared/Assets.luau"] = {
		has = function()
			return false
		end,
	},
	["src/client/factory/Pieces.luau"] = {},
	["src/client/factory/FactoryView.luau"] = {},
}

-- Runs a component in a ScreenGui.
local function mount(ui: any, component: () -> any): any
	local gui = ui.newInstance("ScreenGui", true)
	ui.load("Packages/Vide").mount(component, gui)
	return gui
end

-- How many more Instances, and functions listening to every frame or to input, there are after doing something many times
-- than after doing it once.
local function growth(ui: any, times: number, action: () -> ()): { instances: number, listeners: number }
	action()
	local instances, listeners = ui.count(), ui.listeners()
	for _ = 1, times do
		action()
	end
	return { instances = ui.count() - instances, listeners = ui.listeners() - listeners }
end

local NOTHING = { instances = 0, listeners = 0 }

describe("screens leave nothing behind when closed", function()
	-- Opened fewer times, as they are big. One left behind each time shows as well after ten as after a hundred.
	local screens: { [string]: number } = { shop = 10, codex = 3, settings = 10, quests = 10, recore = 10, build = 10 }
	for screen, times in screens do
		it(`{screen}`, function()
			local ui = uikit.new(STUBS)
			local Store = ui.load("src/client/state/Store")
			local gui = mount(ui, ui.load("src/client/ui/screens/Screens"))
			local drawn = 0
			expect(growth(ui, times, function()
				Store.screen(screen)
				ui.run(0.1)
				drawn = #ui.inside(gui)
				Store.screen(nil)
				ui.run(0.5)
			end)).toEqual(NOTHING)
			-- It was there while it was open, and it isn't now.
			expect(drawn > 50).toBe(true)
			expect(#ui.inside(gui)).toBe(0)
		end)
	end

	it("codex, going from item to item", function()
		local ui = uikit.new(STUBS)
		local Store = ui.load("src/client/state/Store")
		mount(ui, ui.load("src/client/ui/screens/Screens"))
		Store.screen("codex")
		ui.run(0.5)
		expect(growth(ui, 10, function()
			for _, item in { "sunstone_ore", "sunstone_bar" } do
				Store.codexFocus(item)
				ui.run(0.05)
			end
		end)).toEqual(NOTHING)
	end)
end)

describe("build mode", function()
	it("leaves nothing of the filter picker behind when another building is picked", function()
		local ui = uikit.new(STUBS)
		local Store = ui.load("src/client/state/Store")
		local ConfigPicker = ui.load("src/client/ui/hud/ConfigPicker")
		mount(ui, function()
			return ConfigPicker({ compact = false, onPick = function() end })
		end)
		Store.buildActive(true)
		local function pick(typeId: string?)
			Store.buildTarget(
				if typeId
					then { id = 1, typeId = typeId, tier = 1, refund = 0, config = 0, floor = 1, linked = 0 }
					else nil
			)
			ui.run(0.5)
		end
		expect(growth(ui, TIMES, function()
			pick("sorter")
			pick(nil)
		end)).toEqual(NOTHING)
	end)
end)

describe("Sorter tags", function()
	it("hold one icon each, however often it changes", function()
		local Vector3 = (require("@lune/roblox") :: any).Vector3
		local CFrame = (require("@lune/roblox") :: any).CFrame
		local Settings = require("../../place").load("src/shared/rules/Settings")
		local sorter = {
			kind = "sorter",
			floor = 1,
			config = 0,
			centre = Vector3.zero,
			drawn = { origin = CFrame.new(), height = 2 },
		}
		local stubs: { [string]: any } = table.clone(STUBS) :: any
		stubs["src/client/factory/Eye.luau"] = { floor = 1, position = Vector3.zero }
		stubs["src/client/factory/FactoryView.luau"] = {
			view = function()
				return { buildings = { sorter } }
			end,
		}
		stubs["src/client/sim/SimClient.luau"] = {
			localPlot = function()
				return 1
			end,
		}
		local ui = uikit.new(stubs)
		ui.services.Players.LocalPlayer.Character = { PrimaryPart = { Position = Vector3.zero } }
		local SorterTags = ui.load("src/client/play/SorterTags")
		SorterTags.start()
		local filters = {}
		for config = 1, 1000 do
			if Settings.filterId(config) then
				table.insert(filters, config)
			end
		end
		expect(#filters >= 2).toBe(true)
		local function icons(): number
			local folder = ui.workspace:FindFirstChild("SorterTags")
			local count = 0
			for _, child in folder:FindFirstChild("SorterTag"):FindFirstChild("Backing"):GetChildren() do
				if child.Name == "Icon" then
					count += 1
				end
			end
			return count
		end
		for turn = 1, TIMES do
			sorter.config = filters[turn % 2 + 1]
			ui.run(0.25)
		end
		expect(SorterTags.count()).toBe(1)
		expect(icons()).toBe(1)
	end)
end)

describe("touch areas", function()
	it("go with their buttons", function()
		local ui = uikit.new(STUBS)
		local Store = ui.load("src/client/state/Store")
		local TouchArea = ui.load("src/client/ui/components/TouchArea")
		local Vide = ui.load("Packages/Vide")
		local New = ui.load("src/client/ui/New")
		local gui = ui.newInstance("ScreenGui", true)
		gui.AbsoluteSize = roblox.Vector2.new(667, 375)
		local isOpen = Vide.source(false)
		Vide.mount(function()
			TouchArea.start()
			return Vide.show(isOpen, function()
				return New("TextButton")({
					Name = "Small",
					Size = roblox.UDim2.fromOffset(30, 20),
					AbsolutePosition = roblox.Vector2.new(300, 200),
					AbsoluteSize = roblox.Vector2.new(30, 20),
					TouchArea.attach({ onActivated = function() end }),
				})
			end)
		end, gui)
		Store.setInputMode("touch")
		local function go()
			isOpen(true)
			ui.run(1)
			local button = gui:FindFirstChild("Small")
			expect(button ~= nil and button:FindFirstChild("TouchArea") ~= nil).toBe(true)
			isOpen(false)
			ui.run(1)
		end
		go()
		local before, listeners = ui.count(), ui.listeners()
		for _ = 1, 5 do
			go()
		end
		-- The first look can hold on to one thing for a while longer.
		expect(ui.count() <= before).toBe(true)
		expect(ui.listeners() - listeners).toBe(0)
	end)
end)
