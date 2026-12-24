--!strict
-- How often the guide does the searches that cost the most.

local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local DRILLS = 20

-- The guide running for a player whose Drills are all jammed: how many lines it has followed so far, and the world to
-- change under it.
local function jammed(): any
	local made = { followed = 0, floor = 1 }
	local orders = { version = 0 }
	made.orders = orders
	local preview = {
		placement = { catalog = { byId = { drill = { kind = "drill", width = 1, depth = 1 } } } },
		at = function() end,
		each = function(_, visit)
			for id = 1, DRILLS do
				visit({ id = id, typeId = "drill", floor = made.floor, x = id, z = 1, rot = 0, tier = 1 })
			end
		end,
		owned = function()
			return {}
		end,
	}
	orders.preview = function()
		return preview
	end
	orders.owed = function()
		return 0
	end
	local ui = uikit.new({
		["src/client/build/Orders.luau"] = orders,
		["src/client/build/Aim.luau"] = {
			standing = function()
				return 1, made.floor
			end,
		},
		["src/client/build/Feeds.luau"] = {
			ends = function()
				made.followed += 1
				return {}
			end,
		},
		["src/client/factory/Machines.luau"] = {
			watchOf = function()
				return { reason = "outputBlocked", held = 400, busy = 0 }
			end,
		},
		["src/client/build/BuildMode.luau"] = {
			isDragging = function()
				return false
			end,
		},
		["src/client/factory/FloorProps.luau"] = { setTreasure = function() end },
		["src/client/guide/Pointer.luau"] = { start = function() end, show = function() end },
		["src/client/play/Cues.luau"] = { play = function() end },
		["src/client/play/Reveals.luau"] = {},
		["src/client/play/Veins.luau"] = {},
	})
	made.ui = ui
	return made
end

describe("Guide", function()
	it("follows the lines of jammed Drills once a second, and at once when something is built", function()
		local made = jammed()
		local ui = made.ui
		local Store = ui.load("src/client/state/Store")
		Store.quest(5)
		ui.workspace.GetAttribute = function() end
		ui.services.Players.LocalPlayer.GetAttribute = function(_, name: string)
			return if name == "PlotIndex" then 1 else nil
		end
		ui.load("src/client/guide/Guide").start()

		ui.run(0.05)
		expect(made.followed).toBe(DRILLS)
		ui.run(10)
		local searches = made.followed / DRILLS
		expect(searches <= 11).toBe(true)
		expect(searches >= 9).toBe(true)

		made.followed = 0
		made.orders.version += 1
		ui.run(0.2)
		expect(made.followed).toBe(DRILLS)
	end)
end)
