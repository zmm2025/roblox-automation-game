--!strict
-- The layer button that the guide means is the brightest on the rail: a gold ring at its edge, under its sign and words,
-- with nothing over them, and dark round it, as layer 1's face is gold too. The real gauge and guide are run.

local HudLayout = require("../../../src/client/ui/HudLayout")
local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function newStage(compact: boolean): any
	local ui = uikit.new({
		["src/shared/Assets.luau"] = {
			has = function()
				return false
			end,
		},
		["src/client/factory/Pieces.luau"] = {},
		["src/client/factory/FactoryView.luau"] = {},
	})
	ui.workspace.CurrentCamera = nil
	local Store = ui.load("src/client/state/Store")
	ui.load("src/client/ui/Viewport").compact(compact)
	Store.currentFloor(2)
	local Vector2 = (require("@lune/roblox") :: any).Vector2
	local gui = ui.newInstance("ScreenGui", true)
	ui.load("Packages/Vide").mount(function()
		return {
			ui.load("src/client/ui/hud/DepthGauge")({ compact = compact }),
			ui.load("src/client/ui/hud/GuideView")(),
		}
	end, gui)
	local stage = { ui = ui, Store = Store, Theme = ui.load("src/client/ui/Theme"), gap = HudLayout.SHAFT.gap }
	function stage.find(name: string): { any }
		local found = {}
		for _, one in ui.inside(gui) do
			if one.Name == name then
				table.insert(found, one)
			end
		end
		return found
	end
	stage.find("Finger")[1].AbsoluteSize = Vector2.new(1280, 720)
	local button = stage.find(if compact then "LayersButton" else "Layer4")[1]
	button.AbsolutePosition, button.AbsoluteSize = Vector2.new(1200, 300), Vector2.new(50, 56)
	-- The outline of the button on a phone that opens the panel of layers.
	function stage.outline(): any
		return stage
			.find("LayersButton")[1]
			:FindFirstChild("Body")
			:FindFirstChild("Breathing")
			:FindFirstChild("Lip")
			:FindFirstChildOfClass("UIStroke")
	end
	return stage
end

describe("the layer button that the guide means", function()
	it("has a gold ring under its sign and words, and nothing over them", function()
		for _, compact in { false, true } do
			local stage = newStage(compact)
			stage.Store.guideAnchor("floor4")
			stage.ui.run(0.5)
			local glows = stage.find("GuideGlow")
			expect(#glows).toBe(1)
			local glow = glows[1]
			local face = glow.Parent
			expect(face.Name).toBe("Face")
			local button = face.Parent.Parent.Parent
			expect(button.Name).toBe(if compact then "LayersButton" else "Layer4")
			local content = face:FindFirstChild("Content")
			expect(glow.ZIndex < content.ZIndex).toBe(true)
			-- On the face, gold with a dark line within it, as layer 1's own face is gold.
			local parts = glow:GetChildren()
			local ring = parts[1]:FindFirstChildOfClass("UIStroke")
			local line = parts[2]:FindFirstChildOfClass("UIStroke")
			expect(line.Color).toBe(stage.Theme.colors.ink)
			expect(ring.Thickness >= 4).toBe(true)
			expect(parts[2].Size.X.Offset).toBe(-2 * ring.Thickness)
			for _, one in parts do
				expect(one.BackgroundTransparency).toBe(1)
			end
			-- Behind the face, no further out than halfway to the button beside it.
			local rim = stage.find("GuideRim")[1]
			expect(rim.Parent).toBe(face.Parent)
			expect((rim.ZIndex or 1) < face.ZIndex).toBe(true)
			expect(rim:FindFirstChildOfClass("UIStroke").Thickness <= stage.gap / 2).toBe(true)
		end
	end)

	it("has a ring that beats from gold to a little deeper, all of it together, and is always solid", function()
		local stage = newStage(false)
		stage.Store.guideAnchor("floor4")
		local gold = stage.Theme.colors.gold
		local least, most = math.huge, -math.huge
		for _ = 1, 60 do
			stage.ui.run(0.03)
			local ring = stage.find("Ring")[1]:FindFirstChildOfClass("UIStroke")
			local rim = stage.find("GuideRim")[1]
			local off = gold.G - ring.Color.G
			least, most = math.min(least, off), math.max(most, off)
			expect(rim.BackgroundColor3).toBe(ring.Color)
			expect(rim:FindFirstChildOfClass("UIStroke").Color).toBe(ring.Color)
			expect(rim.BackgroundTransparency).toBe(0)
		end
		expect(least < 0.02).toBe(true)
		expect(most > 0.1 and most < 0.2).toBe(true)
	end)

	it("has the ring in place of the white outline on a phone, and only while the guide means it", function()
		local stage = newStage(true)
		stage.ui.run(0.2)
		expect(stage.outline().Color).toBe(stage.Theme.colors.white)
		stage.Store.guideAnchor("floor4")
		stage.ui.run(0.2)
		expect(stage.outline().Color).toBe(stage.Theme.colors.ink)
		expect(#stage.find("GuideRim")).toBe(1)
		stage.Store.guideAnchor(nil)
		stage.ui.run(0.2)
		expect(stage.outline().Color).toBe(stage.Theme.colors.white)
		expect(#stage.find("GuideGlow")).toBe(0)
		expect(#stage.find("GuideRim")).toBe(0)
	end)
end)
