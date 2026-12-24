--!strict
-- The notices that can stop being true, said by the scripts that say them: each one goes when what it says is over, and
-- not before. On the real notices: see tests/uikit.

local Content = require("../../../src/shared/content/Content")
local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local none = function() end
-- Stands in for something that only draws or plays a sound.
local function quiet(own: { [string]: any }?): any
	return setmetatable(own or {}, {
		__index = function()
			return none
		end,
	})
end

describe("a notice", function()
	local ui: any, Store: any
	local heard: { [string]: (any) -> () }
	-- Where the rare find is, or nil once it has sold.
	local find: any
	local items: any

	local function start()
		heard, find = {}, nil
		items = quiet({
			findRare = function(): (number?, any)
				if find then
					return 1, find
				end
				return nil, nil
			end,
		})
		local stubs: { [string]: any } = {
			["build/net/Client.luau"] = setmetatable({}, {
				__index = function(_, name: string)
					return {
						on = function(handler)
							heard[name] = handler
						end,
						fire = none,
					}
				end,
			}),
			["src/shared/Assets.luau"] = {
				has = function()
					return false
				end,
			},
			["src/client/factory/Items.luau"] = items,
			["src/client/factory/SoftGlow.luau"] = {
				new = function()
					return { part = {}, fade = none, tint = none }
				end,
			},
			["src/client/guide/Guide.luau"] = { track = none },
			["src/client/juice/LookAt.luau"] = quiet(),
			["src/client/sim/SimClient.luau"] = quiet({
				localPlot = function()
					return 1
				end,
			}),
			["src/client/ui/WorldLabels.luau"] = quiet(),
		}
		for _, name in
			{
				"factory/Belts",
				"factory/Effects",
				"factory/FactoryView",
				"factory/Kinds",
				"factory/Machines",
				"factory/Pieces",
				"input/Input",
				"juice/Shake",
				"juice/SlowMo",
				"play/Cues",
				"play/GeodePips",
				"play/ItemFlight",
				"play/Marks",
				"play/PickaxeModel",
				"play/Popups",
				"play/PowerWatch",
				"play/StuckLine",
				"world/StarBeacons",
			}
		do
			stubs[`src/client/{name}.luau`] = quiet()
		end
		ui = uikit.new(stubs)
		ui.services.UserInputService.WindowFocusReleased = ui.newSignal()
		ui.services.Players.LocalPlayer = quiet({
			GetAttributeChangedSignal = function()
				return ui.newSignal()
			end,
		})
		ui.workspace.GetServerTimeNow = function()
			return 1000
		end
		Store = ui.load("src/client/state/Store")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			return ui.load("src/client/ui/hud/Notices")()
		end, gui)
		Store.setLoaded()
	end

	local function said(): string?
		for _, toast in Store.toasts() do
			return toast.text
		end
		return nil
	end

	it("about a Hyper Vein goes when the vein does", function()
		start()
		local Veins = ui.load("src/client/play/Veins")
		Veins.hear({ kind = "Vein", plot = 1, floor = 1, node = 1, endsAt = 1030, hits = 0 })
		ui.run(1)
		expect(said()).toBe(Strings.pickaxe.richVein.spawn)
		Veins.hear({ kind = "VeinEnded", plot = 1 })
		ui.run(0.2)
		expect(said()).toBe(nil)
	end)

	it("about a small meteor goes when the meteor does", function()
		start()
		local Meteors = ui.load("src/client/play/Meteors")
		local wired = {
			id = 7,
			plot = 1,
			floor = 1,
			x = 0,
			y = 0,
			z = 0,
			size = 4,
			item = "sunstone_ore",
			left = 5,
			needed = 5,
			endsAt = 1090,
			mini = true,
		}
		Meteors.hear({ kind = "Strikes", all = false, strikes = { wired } })
		ui.run(1)
		expect(said()).toBe(Strings.events.miniMeteor)
		Meteors.hear({ kind = "StrikeGone", id = 7, mined = false })
		ui.run(0.2)
		expect(said()).toBe(nil)
	end)

	it("about Overdrive charging goes once it has charged, even if it came up late", function()
		start()
		ui.load("src/client/play/EventWatch").start()
		local seconds = Content.events.overdrive.chargeSeconds
		-- One that comes first, so that it still has time of its own left as the charge ends.
		Store.toast("Saved", "info")
		heard.WorldEvent({ kind = "Schedule", event = "overdrive", startedAt = 1000, endsAt = 1060, nextAt = 1200 })
		ui.run(seconds - 0.2)
		expect(said()).toBe(Strings.events.charging)
		ui.run(0.4)
		expect(said()).toBe(nil)
	end)

	it("about a full bag goes once the bag is sold or a bigger one is bought", function()
		for _, change in { "sold", "bigger" } do
			start()
			Store.setBackpack(10, 10)
			ui.run(3)
			ui.load("src/client/play/Pickaxe").start()
			heard.MineResult({ floor = 1, node = 1, hit = { kind = "BagFull" } })
			ui.run(0.5)
			expect(said()).toBe(Strings.pickaxe.backpackFull)
			if change == "sold" then
				Store.setBackpack(0, 10)
			else
				Store.setBackpack(10, 20)
			end
			ui.run(0.1)
			expect(said()).toBe(nil)
		end
	end)

	it("that offers to look at a find goes a moment after the find has sold", function()
		start()
		local Vector3 = require("@lune/roblox").Vector3 :: any
		find = Vector3.new(4, 0, 4)
		local Reveals = ui.load("src/client/play/Reveals")
		Reveals.start()
		-- The camera doesn't go by itself in Build mode.
		Store.setBuildActive(true)
		Reveals.announce("golden", false, "sunstone_ore")
		items.rare(1, 1, "sunstone_ore", "golden", { Position = find })
		ui.run(6)
		expect(Store.look() ~= nil).toBe(true)
		expect(Store.noticeSlot()).toBe("look")
		find = nil
		ui.run(3.5)
		expect(Store.look()).toBe(nil)
	end)
end)
