--!strict
-- Which presses close a window: only those outside it. A press goes to the topmost button under it, through anything that
-- isn't a button: a Frame's `Active` only keeps input from the 3D world, as
-- https://create.roblox.com/docs/reference/engine/classes/GuiObject#Active says.

local harness = require("../../harness")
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

type Box = { left: number, top: number, width: number, height: number }

-- Where something is in what it is in, by its own Position, Size and AnchorPoint alone.
local function boxOf(object: any, within: Box): Box
	local size, at, anchor = object.Size, object.Position, object.AnchorPoint
	local width = within.width * size.X.Scale + size.X.Offset
	local height = within.height * size.Y.Scale + size.Y.Offset
	return {
		left = within.left + (if at then within.width * at.X.Scale + at.X.Offset else 0) - (if anchor
			then width * anchor.X
			else 0),
		top = within.top + (if at then within.height * at.Y.Scale + at.Y.Offset else 0) - (if anchor
			then height * anchor.Y
			else 0),
		width = width,
		height = height,
	}
end

-- The topmost button under a point of a window: of two in the same thing, the one with the higher ZIndex, and of two
-- alike the later one. What is in the window's body isn't looked at, as lists lay it out.
local function pressed(object: any, box: Box, x: number, y: number): any
	local children: { { object: any, order: number } } = {}
	for index, child in object:GetChildren() do
		if child.Size and child.Name ~= "Body" and child.Visible then
			table.insert(children, { object = child, order = (child.ZIndex or 1) * 1000 + index })
		end
	end
	table.sort(children, function(a, b)
		return a.order > b.order
	end)
	for _, child in children do
		local found = pressed(child.object, boxOf(child.object, box), x, y)
		if found then
			return found
		end
	end
	local isUnder = x >= box.left and x < box.left + box.width and y >= box.top and y < box.top + box.height
	return if isUnder and object.ClassName == "TextButton" then object else nil
end

describe("a press on a window", function()
	for _, screen in { "shop", "codex", "settings", "quests", "recore", "build" } do
		it(`closes the {screen} window only from outside it`, function()
			local ui = uikit.new(STUBS)
			local Store = ui.load("src/client/state/Store")
			local Viewport = ui.load("src/client/ui/Viewport")
			local gui = ui.newInstance("ScreenGui", true)
			ui.load("Packages/Vide").mount(ui.load("src/client/ui/screens/Screens"), gui)
			Store.screen(screen)
			ui.run(0.5)
			local modal = gui:FindFirstChild("Modal")
			local size = Viewport.size()
			local whole = { left = 0, top = 0, width = size.X, height = size.Y }
			local function press(x: number, y: number): string?
				local button = pressed(modal, whole, x, y)
				if button then
					button.Activated:Fire()
				end
				return Store.screen()
			end
			local window = boxOf(modal:FindFirstChild("Window"), whole)
			-- The title, both sides of the body, its middle and its last row.
			for _, at in { { 0.3, 0.05 }, { 0.02, 0.5 }, { 0.98, 0.5 }, { 0.5, 0.5 }, { 0.5, 0.98 } } do
				expect(press(window.left + window.width * at[1], window.top + window.height * at[2])).toBe(screen)
			end
			expect(press(window.left - 10, window.top + window.height / 2)).toBe(nil)
		end)
	end
end)
