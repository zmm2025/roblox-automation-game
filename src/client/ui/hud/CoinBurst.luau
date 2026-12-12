--!strict
-- Coins that fly to the cash: from the order card when an order is finished, and from wherever Store.coins says, which
-- can also send Sparks to another anchor. Goes in a ScalingRoot.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Anchors = require("../Anchors")
local Cues = require("../../play/Cues")
local Icon = require("../components/Icon")
local New = require("../New")
local Store = require("../../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local COINS = 12
-- The most in the air at once.
local MOST = 44
local SIZE = 36
local OUT = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local HOME = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

-- A point on the screen, in design pixels inside `root`.
local function inside(root: GuiObject, position: Vector2): Vector2
	return (position - root.AbsolutePosition) / Viewport.scale()
end

-- The middle of an anchor, in pixels.
local function centre(anchor: GuiObject): Vector2
	return anchor.AbsolutePosition + anchor.AbsoluteSize / 2
end

local flying = 0

local function fly(root: GuiObject, from: Vector2, to: Vector2, delay: number, icon: string)
	if flying >= MOST then
		return
	end
	flying += 1
	local coin = Icon({
		name = icon,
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
			flying -= 1
			coin:Destroy()
			if icon == "coin" then
				Store.landCoin()
			else
				Store.landSpark()
			end
			Cues.play("Coin")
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

	local function throw(from: Vector2, count: number, icon: string?, anchor: string?)
		local to = Anchors.get(anchor or "cash")
		if to == nil or GuiService.ReducedMotionEnabled then
			return
		end
		Vide.untrack(function()
			local start, finish = inside(root, from), inside(root, centre(to))
			for index = 1, count do
				fly(root, start, finish, index * 0.03, icon or "coin")
			end
			return nil
		end)
	end

	local completed = Store.ordersCompleted()
	Vide.effect(function()
		local count = Store.ordersCompleted()
		if count == completed then
			return
		end
		completed = count
		local from = Anchors.get("order")
		if from then
			throw(centre(from), COINS)
		end
	end)
	Vide.effect(function()
		local coins = Store.coins()
		if coins then
			throw(coins.from, coins.count, coins.icon, coins.to)
		end
	end)

	return root
end
