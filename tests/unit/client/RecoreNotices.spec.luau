--!strict
-- What the notices say after a Recore: that the Core Drill grew, once, and where the blueprints are, for long enough to
-- read. The real scene, cards and notices, with nothing drawn in the world: see tests/uikit.

local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local none = function() end
local FRAME = 1 / 30

-- Stands in for something that only draws or plays a sound.
local function quiet(own: { [string]: any }?): any
	return setmetatable(own or {}, {
		__index = function()
			return none
		end,
	})
end

describe("the notices after a Recore", function()
	it("say once that the Core Drill grew, and leave the one about the blueprints up for 5 seconds", function()
		local stubs: { [string]: any } = {
			["src/shared/Assets.luau"] = {
				has = function()
					return false
				end,
			},
			["src/client/sim/SimClient.luau"] = quiet({
				localPlot = function()
					return 1
				end,
			}),
			["src/client/world/CoreTier.luau"] = quiet({
				isPending = function()
					return true
				end,
			}),
			["src/client/ui/WorldLabels.luau"] = quiet(),
			["src/client/guide/Guide.luau"] = { track = none },
		}
		for _, name in
			{
				"camera/CameraHold",
				"factory/Effects",
				"factory/FactoryView",
				"factory/Kinds",
				"factory/Layout",
				"factory/Pieces",
				"juice/CoreGlow",
				"juice/SceneClock",
				"juice/ScenePads",
				"juice/ShaftPath",
				"juice/Shake",
				"play/Cues",
				"play/StuckLine",
				"world/StarBeacons",
			}
		do
			stubs[`src/client/{name}.luau`] = quiet()
		end
		local ui = uikit.new(stubs)
		-- The scene itself needs a camera: without motion everything is said just the same.
		ui.load("src/client/state/Comfort").still = function()
			return true
		end
		local Store = ui.load("src/client/state/Store")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			return { ui.load("src/client/ui/hud/Notices")(), ui.load("src/client/ui/hud/MomentCard")() }
		end, gui)
		Store.setLoaded()
		ui.load("src/client/juice/Finale").recored(12, 1)

		local said: { string } = {}
		local up = 0
		local isBusy = false
		local last: string? = nil
		for tick = 0, 30 / FRAME do
			-- Two more things to say come while it is up, as after a rebuild: it stays as long all the same.
			if up > 1 and not isBusy then
				isBusy = true
				Store.toast("Rebuilt 105 buildings for $24", "success")
				Store.toast("Sold", "success")
			end
			local text: string? = nil
			for _, toast in Store.toasts() do
				text = toast.text
			end
			if text ~= last and text then
				table.insert(said, text)
			end
			last = text
			-- Only while it can be seen.
			up += if text == Strings.recore.blueprintsReady and Store.noticeSlot() == "toast" then FRAME else 0
			local moment = Store.moment()
			if moment and moment.note and table.find(said, moment.note) == nil then
				table.insert(said, moment.note)
			end
			ui.run(FRAME)
		end
		local grew = 0
		for _, text in said do
			grew += if string.find(text, "grew", 1, true) then 1 else 0
		end
		expect(grew).toBe(1)
		expect(math.abs(up - 5) < 0.3).toBe(true)
		-- And what waited behind it still came.
		expect(table.find(said, "Sold") ~= nil).toBe(true)
	end)
end)
