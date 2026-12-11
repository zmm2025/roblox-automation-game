--!strict
-- Coins that fly from the order card to the cash when an order is finished. Goes in a ScalingRoot.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Anchors = require("../Anchors")
local Icon = require("../components/Icon")
local New = require("../New")
local Store = require("../../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local COINS = 12
local SIZE = 36
local OUT = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local HOME = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

-- The middle of an anchor, in design pixels inside `root`.
local function centre(anchor: GuiObject, root: GuiObject): Vector2
	local position = anchor.AbsolutePosition + anchor.AbsoluteSize / 2
	return (position - root.AbsolutePosition) / Viewport.scale()
end

local function fly(root: GuiObject, from: Vector2, to: Vector2, delay: number)
	local coin = Icon({
		name = "coin",
		size = SIZE,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(from.X, from.Y),
		Parent = root,
	})
	local angle = math.random() * 2 * math.pi
	local out = from + Vector2.new(math.cos(angle), math.sin(angle)) * (50 + math.random() * 60)

	TweenService:Create(coin, OUT, { Position = UDim2.fromOffset(out.X, out.Y) }):Play()
	task.delay(OUT.Time + delay, function()
		local home = TweenService:Create(coin, HOME, { Position = UDim2.fromOffset(to.X, to.Y) })
		home.Completed:Once(function()
			coin:Destroy()
		end)
		home:Play()
	end)
end

return function(): any
	local root: Frame = New("Frame")({
		Name = "Coins",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	})

	local completed = Store.ordersCompleted()
	Vide.effect(function()
		local count = Store.ordersCompleted()
		if count == completed then
			return
		end
		completed = count
		local from, to = Anchors.get("order"), Anchors.get("cash")
		if from == nil or to == nil or GuiService.ReducedMotionEnabled then
			return
		end
		Vide.untrack(function()
			local start, finish = centre(from, root), centre(to, root)
			for index = 1, COINS do
				fly(root, start, finish, index * 0.03)
			end
			return nil
		end)
	end)

	return root
end
