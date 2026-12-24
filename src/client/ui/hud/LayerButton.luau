--!strict
--# selene: allow(mixed_table)
-- A layer's button, and the Top Level's: tapping one rides there. An open layer is in its own colours with its sign and
-- its number, and the one the player is on is outlined in white. A layer not reached yet is grey with a lock and says
-- only "Locked": its name is for when it's reached. Once a layer's quests are all claimed the next one pulses, and
-- tapping it breaks through, or opens the Recore where it stays shut until one. DepthGauge has them down the right edge,
-- and on a phone LayersPanel has them in a panel of its own.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local LayerRule = require("../LayerRule")
local Motion = require("../Motion")
local New = require("../New")
local Pressable = require("../components/Pressable")
local Quests = require(script.Parent.Parent.Parent.play.Quests)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Travel = require(script.Parent.Parent.Parent.play.Travel)

export type Look = {
	size: UDim2,
	radius: number,
	lip: number,
	-- The size of the sign, a lock and the number in the corner.
	sign: number,
	lock: number,
	number: number,
	-- Whether the player is away from their own mine, which currentFloor doesn't say, for a button that shows it.
	isAway: (() -> boolean)?,
}

local LayerButton = {}

-- Each layer's own sign on its button: the flat layer icons drawn in assets/icon-art.
function LayerButton.signOf(number: number): string
	return `layer_{number}`
end

function LayerButton.fillOf(number: number): Theme.Fill
	local layer = Theme.layers[number]
	return { top = layer.glow, bottom = layer.wall, lip = layer.wall:Lerp(Theme.colors.ink, 0.45) }
end

function LayerButton.unlocked(number: number): boolean
	return number <= Store.deepestFloor()
end

-- The layer that stays shut until the player Recores, once the quests above it are all done, or nil.
function LayerButton.recoreLayer(): number?
	local order = Store.order()
	return if order and order.recore then order.nextLayer else nil
end

-- What tapping a layer does now. See LayerRule.
local function tapOf(number: number): LayerRule.Tap
	return LayerRule.tap(number, {
		current = Store.currentFloor(),
		deepest = Store.deepestFloor(),
		away = Travel.isAway(),
		ready = Quests.readyLayer(),
		recore = LayerButton.recoreLayer(),
	})
end

-- Whether a layer isn't locked: it is open, or the way to it is.
function LayerButton.opens(number: number): boolean
	return tapOf(number) ~= "locked"
end

-- What tapping a layer does, or that it is locked.
function LayerButton.tip(number: number): string
	local tap = tapOf(number)
	local name = Strings.layers[number].name
	if tap == "breakThrough" then
		return Text.fill(Strings.hud.depthGauge.breakThroughTip, { name = name })
	elseif tap == "recore" then
		return Text.fill(Strings.hud.depthGauge.recoreHint, { layer = number })
	elseif tap == "locked" then
		return Strings.travel.lockedFloor
	end
	return Text.fill(if tap == "here" then Strings.travel.here else Strings.travel.goTo, { name = name })
end

-- Rides to a layer, and says whether it did anything. The ride itself shows where it's going. The layer that is ready to
-- break through to breaks through, and the one that needs a Recore first opens the Recore.
function LayerButton.goTo(number: number): boolean
	local tap = tapOf(number)
	if tap == "breakThrough" then
		Quests.breakThrough()
	elseif tap == "recore" then
		Store.openScreen("recore")
	elseif tap == "go" then
		Travel.go(number)
	end
	return tap ~= "locked" and tap ~= "here"
end

function LayerButton.goToRim(): boolean
	if Travel.onRim() then
		return false
	end
	Travel.go(Travel.RIM)
	return true
end

-- `after` is called once it has been tapped, with its button and whether that did anything.
function LayerButton.Layer(number: number, look: Look, after: ((GuiObject, boolean) -> ())?): any
	local button: GuiObject
	local function isHere(): boolean
		return number == Store.currentFloor() and not (look.isAway ~= nil and look.isAway())
	end
	local function shown(): boolean
		return LayerButton.unlocked(number) or number == Quests.readyLayer()
	end
	button = Pressable({
		Name = `Layer{number}`,
		LayoutOrder = number,
		Size = look.size,
		-- A gamepad's selection on the HUD stops only on the layers it can go to.
		Selectable = function()
			return LayerButton.opens(number)
		end,
		radius = look.radius,
		lip = look.lip,
		stroke = Theme.stroke.medium,
		strokeColor = function()
			return if isHere() then Theme.colors.white else Theme.colors.ink
		end,
		fill = LayerButton.fillOf(number),
		disabled = function()
			return not LayerButton.opens(number)
		end,
		-- The layer that waits for the player to break through.
		breathe = function()
			return number == Quests.readyLayer()
		end,
		-- For the guide, which points out that these go to each layer.
		modifier = Anchors.set(`floor{number}`),
		tooltip = function()
			return LayerButton.tip(number)
		end,
		-- Refers to the button only where `after` wants it: one whose own listener does so has to be destroyed to be let go
		-- of, as LayersPanel does.
		onActivated = if after
			then function()
				after(button, LayerButton.goTo(number))
			end
			else function()
				LayerButton.goTo(number)
			end,
		onRefused = if after
			then function()
				after(button, false)
			end
			else nil,
		-- The layer's sign, held by its middle so that it stays in the middle of its button when it grows, and its
		-- number small in the corner.
		Icon({
			Name = "Sign",
			name = LayerButton.signOf(number),
			size = look.sign,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Visible = shown,
			New("UIScale")({
				Motion.animate({
					Scale = function()
						return if isHere() then 1.15 else 1
					end,
				}, Theme.motion.release),
			}),
		}),
		Label({
			Name = "Number",
			Text = tostring(number),
			size = look.number,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -2, 1, 1),
			Size = UDim2.fromOffset(look.number, look.number),
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 2,
			Visible = shown,
		}),
		Icon({
			name = "lock",
			size = look.lock,
			color = Theme.colors.muted,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Visible = function()
				return not shown()
			end,
		}),
	})
	return button
end

export type RimLook = {
	size: UDim2,
	position: UDim2?,
	radius: number,
	lip: number,
	text: number,
	onRim: (() -> boolean)?,
}

function LayerButton.Rim(look: RimLook, after: ((GuiObject, boolean) -> ())?): any
	local button: GuiObject
	button = Pressable({
		Name = "Rim",
		Position = look.position,
		Size = look.size,
		radius = look.radius,
		lip = look.lip,
		stroke = Theme.stroke.medium,
		strokeColor = function()
			local onRim = look.onRim
			if onRim then
				return if onRim() then Theme.colors.white else Theme.colors.ink
			end
			Store.currentFloor()
			return if Travel.onRim() then Theme.colors.white else Theme.colors.ink
		end,
		fill = Theme.fills.blue,
		tooltip = Strings.travel.rimTip,
		onActivated = if after
			then function()
				after(button, LayerButton.goToRim())
			end
			else function()
				LayerButton.goToRim()
			end,
		-- Two words in a narrow button: on two lines if they need them, and never past its edges.
		Label({
			Text = Strings.travel.rimShort,
			size = look.text,
			fit = true,
			TextWrapped = true,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -8, 1, -4),
			New("UITextSizeConstraint")({ MaxTextSize = look.text }),
		}),
	})
	return button
end

return LayerButton
