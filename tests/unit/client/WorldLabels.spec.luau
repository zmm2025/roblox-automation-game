--!strict
-- A label that would sit under the HUD, or half off the screen, isn't drawn at all: neither its plate nor its words.

local harness = require("../../harness")
local place = require("../../place")
local roblox = require("@lune/roblox")

local describe, it, expect = harness.describe, harness.it, harness.expect

local CFrame, Vector2, Vector3 = (roblox :: any).CFrame, (roblox :: any).Vector2, (roblox :: any).Vector3
local UDim2 = (roblox :: any).UDim2

local REACH, AWAY = 110, 20

-- WorldLabels by itself, with a camera on a 1000 by 600 screen that sees every label where `scene.at` says.
local function newScene()
	local scene = { at = Vector3.new(500, 300, AWAY), labels = nil :: any, frame = nil :: any }
	local none = function() end
	local camera =
		{ CFrame = CFrame.new(), Focus = CFrame.new(), FieldOfView = 70, ViewportSize = Vector2.new(1000, 600) }
	function camera.WorldToViewportPoint()
		return scene.at
	end
	local load = place.loadWith({
		services = {
			RunService = {
				PreRender = {
					Connect = function(_, callback)
						scene.frame = callback
					end,
				},
			},
			UserInputService = { MouseEnabled = false },
		},
		workspace = { CurrentCamera = camera, GetAttribute = none },
		stubs = {
			["src/client/ui/Viewport.luau"] = {
				scale = function()
					return 1
				end,
			},
		},
	})
	scene.labels = load("src/client/ui/WorldLabels")
	-- The top strip of the screen.
	scene.labels.setKeepOut({ { left = 0, top = 0, right = 1000, bottom = 100 } })
	return scene
end

local function newGui(away: number): any
	local anchor = { WorldPosition = Vector3.new(0, 0, -away) }
	function anchor.IsA(_, class: string): boolean
		return class == "Attachment"
	end
	return {
		Parent = {},
		Enabled = true,
		Adornee = anchor,
		MaxDistance = REACH,
		Size = UDim2.fromOffset(120, 30),
		SizeOffset = Vector2.new(0, 0),
		StudsOffset = Vector3.new(0, 0, 0),
		StudsOffsetWorldSpace = Vector3.new(0, 0, 0),
	}
end

-- Roblox goes on drawing scaled words in a label of no size, so only a label out of its reach is wholly gone.
local function isDrawn(gui: any): boolean
	return gui.Enabled and gui.Adornee.WorldPosition.Magnitude <= gui.MaxDistance
end

-- Whether it was brought nearer to the camera, which is at the origin and looks at it, so that nothing is before it.
local function isInFront(gui: any): boolean
	local away = -gui.Adornee.WorldPosition.Z - gui.StudsOffset.Z
	return away < 4 and gui.StudsOffset.Z > 0
end

describe("WorldLabels", function()
	it("draws none of a label under the HUD, and all of it again once it is clear", function()
		local scene = newScene()
		local scaled, own = newGui(AWAY), newGui(AWAY)
		scene.labels.add(scaled, 6, 1.4, scene.labels.SIGN)
		scene.labels.keepClear(own)
		expect(isDrawn(scaled)).toBe(false)
		for _ = 1, 2 do
			scene.at = Vector3.new(500, 300, AWAY)
			scene.frame()
			for _, gui in { scaled, own } do
				expect(isDrawn(gui)).toBe(true)
				expect(gui.MaxDistance).toBe(REACH)
				expect(gui.Size.Y.Offset > 0).toBe(true)
			end
			scene.at = Vector3.new(500, 60, AWAY)
			scene.frame()
			expect(isDrawn(scaled)).toBe(false)
			expect(isDrawn(own)).toBe(false)
		end
	end)

	it("draws none of a label half off the bottom of the screen", function()
		local scene = newScene()
		local gui = newGui(AWAY)
		scene.labels.add(gui, 6, 1.4, scene.labels.SIGN)
		scene.at = Vector3.new(500, 598, AWAY)
		scene.frame()
		expect(isDrawn(gui)).toBe(false)
	end)

	it("draws none of a label that moves up under the HUD out of another's way", function()
		local scene = newScene()
		local first, second = newGui(AWAY), newGui(AWAY)
		scene.labels.add(first, 6, 1.4, scene.labels.BREAK)
		scene.labels.add(second, 6, 1.4, scene.labels.SIGN)
		scene.at = Vector3.new(500, 122, AWAY)
		scene.frame()
		expect(isDrawn(first)).toBe(true)
		expect(isDrawn(second)).toBe(false)
	end)

	it("keeps each label's own reach", function()
		local scene = newScene()
		local gui = newGui(REACH + 1)
		scene.labels.add(gui, 6, 1.4, scene.labels.SIGN)
		scene.frame()
		expect(isDrawn(gui)).toBe(false)
		gui.Adornee.WorldPosition = Vector3.new(0, 0, 1 - REACH)
		scene.frame()
		expect(isDrawn(gui)).toBe(true)
	end)

	it("moves a button clear of the HUD, where another label is hidden", function()
		local scene = newScene()
		local gui = newGui(AWAY)
		scene.labels.add(gui, 6, 1.4, scene.labels.SIGN)
		scene.labels.button(gui)
		local button = { left = 470, top = 280, right = 530, bottom = 340 }
		scene.labels.setKeepOut({ button })
		scene.at = Vector3.new(520, 310, AWAY)
		scene.frame()
		expect(isDrawn(gui)).toBe(true)
		expect(isInFront(gui)).toBe(true)
		local wide, high = gui.Size.X.Offset, gui.Size.Y.Offset
		-- Where Roblox draws it: a SizeOffset is in shares of its size, and up.
		local x, y = 520 + gui.SizeOffset.X * wide, 310 - gui.SizeOffset.Y * high
		expect(
			x - wide / 2 >= button.right
				or x + wide / 2 <= button.left
				or y + high / 2 <= button.top
				or y - high / 2 >= button.bottom
		).toBe(true)
		-- And back where it was once the HUD's button goes.
		scene.labels.setKeepOut({})
		scene.frame()
		expect(gui.SizeOffset.X == 0 and gui.SizeOffset.Y == 0).toBe(true)
		expect(isInFront(gui)).toBe(false)
	end)

	it("hides a button that would have to go too far", function()
		local scene = newScene()
		local gui = newGui(AWAY)
		scene.labels.add(gui, 6, 1.4, scene.labels.SIGN)
		scene.labels.button(gui)
		scene.labels.setKeepOut({ { left = 0, top = 0, right = 1000, bottom = 600 } })
		scene.frame()
		expect(isDrawn(gui)).toBe(false)
	end)

	it("moves buttons aside for what comes and goes, which hides no other label", function()
		local scene = newScene()
		local gui, sign = newGui(AWAY), newGui(AWAY)
		scene.labels.add(gui, 6, 1.4, scene.labels.SIGN)
		scene.labels.button(gui)
		scene.labels.keepClear(sign)
		scene.labels.setKeepOut({}, { { left = 470, top = 280, right = 530, bottom = 340 } })
		scene.frame()
		expect(isDrawn(sign)).toBe(true)
		expect(isDrawn(gui)).toBe(true)
		expect(gui.SizeOffset.X ~= 0 or gui.SizeOffset.Y ~= 0).toBe(true)
	end)

	it("draws each button on a pad big enough for a thumb while the player is near", function()
		for _, rows in { 1, 2 } do
			local scene = newScene()
			local gui = newGui(AWAY)
			scene.labels.add(gui, 6, 1.4 * rows, scene.labels.SIGN)
			scene.labels.setRows(gui, rows)
			scene.labels.button(gui, 45)
			-- Zoomed far out, it is still near the player.
			scene.at = Vector3.new(500, 300, 100)
			scene.frame()
			expect(gui.Size.Y.Offset >= 45 * rows).toBe(true)
			expect(isInFront(gui)).toBe(true)
			-- From far off it is as small as any label.
			gui.Adornee.WorldPosition = Vector3.new(0, 0, -100)
			scene.frame()
			expect(gui.Size.Y.Offset < 30 * rows).toBe(true)
			expect(isInFront(gui)).toBe(false)
			-- With a mouse it is no bigger than any label near by either.
			gui.Adornee.WorldPosition = Vector3.new(0, 0, -AWAY)
			scene.labels.button(gui, nil)
			scene.frame()
			expect(gui.Size.Y.Offset < 30 * rows).toBe(true)
		end
	end)
end)
