--!strict
-- Coins that fly to the cash: from the order card when an order is finished, and from wherever Store.coins says, which
-- can also send Sparks to another anchor. And ore that flies from the player into the bag as it is mined by hand. They
-- fly over the HUD and under the cards at the bottom of the screen (App puts them in that order), except while a screen
-- is open: then they fly under it, so that nothing crosses the screen's panel, and those that were already flying over
-- it aren't drawn until it closes.
-- `CoinBurst.Over` goes in the overlay's ScalingRoot and `CoinBurst.Under` in the HUD's.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Comfort = require("../../state/Comfort")
local Anchors = require("../Anchors")
local Cues = require("../../play/Cues")
local Icon = require("../components/Icon")
local New = require("../New")
local Store = require("../../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local COINS = 12
-- The most ore that flies into the bag for one swing.
local MOST_ORE = 3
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

local function fly(root: GuiObject, from: Vector2, to: Vector2, delay: number, icon: string, anchor: string)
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
			if anchor == "bag" then
				-- The pickaxe has already made its own sound.
				Store.landBag()
				return
			elseif icon == "coin" then
				Store.landCoin()
			else
				Store.landSpark()
			end
			Cues.play("Coin")
		end)
		home:Play()
	end)
end

local CoinBurst = {}

local function layer(name: string): Frame
	return New("Frame")({
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	})
end

local under: Frame? = nil

-- The layer under the screens. Goes in the HUD's ScalingRoot.
function CoinBurst.Under(): any
	local made = layer("CoinsUnder")
	under = made
	return made
end

-- Where the player's character is on the screen, in the pixels that AbsolutePosition counts in.
local function characterOnScreen(): Vector2?
	local character = Players.LocalPlayer.Character
	local camera = workspace.CurrentCamera
	local root = if character then character.PrimaryPart else nil
	if root == nil or camera == nil then
		return nil
	end
	local point, visible = camera:WorldToScreenPoint(root.Position)
	return if visible then Vector2.new(point.X, point.Y) else nil
end

function CoinBurst.Over(): any
	local over = layer("Coins")
	-- Coins already in the air when a screen opens would cross its panel: they are hidden, and still land.
	Vide.effect(function()
		over.Visible = Store.screen() == nil
	end)

	local function throw(from: Vector2, count: number, icon: string?, anchor: string?)
		local to = Anchors.get(anchor or "cash")
		if to == nil or Comfort.still() then
			return
		end
		Vide.untrack(function()
			local root = if Store.screen() ~= nil and under then under else over
			local start, finish = inside(root, from), inside(root, centre(to))
			for index = 1, count do
				fly(root, start, finish, index * 0.03, icon or "coin", anchor or "cash")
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

	-- Ore into the bag, each time it gets fuller.
	local carried = Vide.untrack(Store.backpack).count
	Vide.effect(function()
		local count = Store.backpack().count
		local gained = count - carried
		carried = count
		if gained <= 0 then
			return
		end
		local from = characterOnScreen()
		if from then
			throw(from, math.min(gained, MOST_ORE), "ore", "bag")
		else
			Store.landBag()
		end
	end)

	return over
end

return CoinBurst
