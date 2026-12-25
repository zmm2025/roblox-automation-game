--!strict
-- What the client keeps as things that happen again and again go on for hours.

local harness = require("../../harness")
local uikit = require("../../uikit")
local roblox = require("@lune/roblox") :: any

local describe, it, expect = harness.describe, harness.it, harness.expect

local TIMES = 100

describe("Items", function()
	it("doesn't keep the plots that spare items were last on", function()
		local offset = roblox.CFrame.new()
		local function part(): any
			return {
				Color = roblox.Color3.new(),
				Clone = part,
			}
		end
		local ui = uikit.new({
			["src/client/factory/Pieces.luau"] = {
				of = function()
					return { { part = part(), role = "Body", offset = offset, size = roblox.Vector3.one } }
				end,
			},
			["src/client/factory/ItemMover.luau"] = {
				bulk = function()
					return { move = function() end }
				end,
			},
			["src/client/factory/Variants.luau"] = {},
			["src/client/factory/Layout.luau"] = {
				endsInside = function()
					return false
				end,
				startsInside = function()
					return false
				end,
				route = function() end,
			},
			["src/client/factory/Lanes.luau"] = {
				path = function()
					return { rate = 0, steps = 1, frames = { offset, offset } }
				end,
			},
		})
		local Items = ui.load("src/client/factory/Items")
		local Eye = ui.load("src/client/factory/Eye")
		local WorldConfig = ui.load("src/shared/WorldConfig")
		Eye.position = WorldConfig.cellToWorld(1, 1, 5, 5).Position
		Items.start(ui.newInstance("Folder", true))

		local ref = { floor = 1, exitFloor = 1, x = 5, z = 5, dir = 0, length = 256, typeId = "belt", buildingId = 1 }
		local items = 0
		local world = {
			floors = function()
				return 1
			end,
			forEachItem = function(_, _, _, visit)
				for uid = 1, items do
					visit(ref, 100, 1, 1, uid, 0)
				end
			end,
			itemId = function()
				return "sunstone_ore"
			end,
			variantId = function()
				return "none"
			end,
		}
		local layouts: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
		-- The plot is sent again and again, with fewer items on it each time.
		for turn = TIMES // 2, 1, -1 do
			local layout = { kinds = {}, at = function() end }
			layouts[layout] = true
			Items.add(1, layout)
			items = turn
			Items.tick(1, world)
		end
		expect((Items.stats())).toBe(1)
		ui.collect()
		local kept = 0
		for _ in layouts do
			kept += 1
		end
		expect(kept).toBe(1)
	end)
end)

describe("LookAt", function()
	it("stops listening for the character's end once a push is over", function()
		local none = function() end
		local ui = uikit.new({
			["src/client/camera/SeeThrough.luau"] = { aim = none },
			["src/client/camera/Clearing.luau"] = {
				nearParts = function()
					return {}
				end,
				count = function()
					return 0
				end,
			},
		})
		local died = ui.newSignal()
		ui.services.Players.LocalPlayer.Character = {
			FindFirstChildOfClass = function()
				return { Died = died }
			end,
			GetDescendants = function()
				return {}
			end,
		}
		local camera = ui.newInstance("Camera", true)
		camera.CFrame = roblox.CFrame.new(0, 10, 10)
		camera.FieldOfView = 70
		camera.ViewportSize = roblox.Vector2.new(1920, 1080)
		ui.workspace.CurrentCamera = camera
		local step: ((number) -> ())? = nil
		ui.services.RunService.BindToRenderStep = function(_, _, _, handler)
			step = handler
		end
		ui.services.RunService.UnbindFromRenderStep = function()
			step = nil
		end
		local LookAt = ui.load("src/client/juice/LookAt")
		for _ = 1, TIMES do
			LookAt.play(function()
				return roblox.Vector3.zero
			end, 1)
			expect(LookAt.isPlaying()).toBe(true)
			while step do
				ui.run(0.1)
				step(0.1)
			end
		end
		expect(LookAt.isPlaying()).toBe(false)
		expect(died.count()).toBe(0)
	end)
end)

describe("Measure", function()
	it("doesn't remember every line it has ever measured", function()
		local ui = uikit.new()
		local measured = 0
		local getTextSize = ui.services.TextService.GetTextSize
		ui.services.TextService.GetTextSize = function(...)
			measured += 1
			return getTextSize(...)
		end
		local Measure = ui.load("src/client/ui/Measure")
		Measure.text("$1", 20)
		Measure.text("$1", 20)
		expect(measured).toBe(1)
		-- An hour or so of cash going up.
		for cash = 2, 5000 do
			Measure.text(`${cash}`, 20)
		end
		measured = 0
		Measure.text("$1", 20)
		expect(measured).toBe(1)
	end)
end)
