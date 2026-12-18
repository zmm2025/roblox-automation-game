--!strict
--# selene: allow(mixed_table)
-- Right edge: the mine shaft, one cell per layer, with a stop for the Top Rim over it. A pin marks the player's floor,
-- and the Core Drill bores down as the layer's Core Quests are done. Layers below it are dark. Tapping an open layer, or
-- the Rim, rides there. Under it, which of the layer's quests is under way. Once they are all claimed the next layer
-- pulses, and tapping it breaks through.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Content = require(ReplicatedStorage.Shared.content.Content)
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Quests = require(script.Parent.Parent.Parent.play.Quests)
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Tooltip = require("../components/Tooltip")
local Travel = require(script.Parent.Parent.Parent.play.Travel)
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	compact: boolean,
	[any]: any,
}

local COUNT = #Theme.layers

local REGULAR = {
	width = 124,
	shaft = 64,
	beam = 14,
	drill = 38,
	number = 26,
	gap = 5,
	inset = 6,
	pinWidth = 52,
	pinHeight = 34,
	pinText = 21,
	foot = 62,
	footGap = 14,
	footText = 24,
	caption = 14,
	radius = 20,
	rim = 30,
	rimText = 16,
	hintWidth = 220,
	hintHeight = 62,
	hintText = 16,
}
local COMPACT = {
	width = 78,
	shaft = 38,
	beam = 9,
	drill = 22,
	number = 14,
	gap = 3,
	inset = 4,
	pinWidth = 34,
	pinHeight = 22,
	pinText = 14,
	foot = 26,
	footGap = 8,
	footText = 15,
	caption = 0,
	radius = 13,
	rim = 20,
	rimText = 11,
	hintWidth = 190,
	hintHeight = 40,
	hintText = 12,
}
-- How long the quest count says what it is: the first time it's seen filling, and when it's tapped.
local HINT_SECONDS = 8
local hinted = false

-- How many Core Quests the deepest layer has.
local function questTotal(): number
	local quests = Content.quests[Store.deepestFloor()]
	return if quests then #quests else 0
end

local function unlocked(number: number): boolean
	return number <= Store.deepestFloor()
end

local function nameOf(number: number): string
	return Strings.layers[number].name
end

-- Rides to a layer, saying so. The layer that is ready to break through to breaks through.
local function goTo(number: number)
	if number == Quests.readyLayer() then
		Quests.breakThrough()
		return
	elseif not unlocked(number) or number == Store.currentFloor() then
		return
	end
	Store.toast(Text.fill(Strings.travel.going, { name = nameOf(number) }), "info", "travel")
	Travel.go(number)
end

local function goToRim()
	if Travel.onRim() then
		return
	end
	Store.toast(Strings.travel.goingRim, "info", "travel")
	Travel.go(Travel.RIM)
end

return function(props: Props): any
	local layout = if props.compact then COMPACT else REGULAR
	local cellRadius = layout.radius - layout.inset
	local beamSpace = layout.beam + 2
	local pinRadius = layout.pinHeight * 0.36

	-- How far down the shaft the drill is, 0 to 1.
	local function depth(): number
		return (Store.deepestFloor() - 1 + Store.coreCharge()) / COUNT
	end

	local function floorColor(): Color3
		return Theme.layers[math.clamp(Store.currentFloor(), 1, COUNT)].accent
	end

	local function cell(number: number): any
		local layer = Theme.layers[number]
		local open: Theme.Fill = { top = layer.glow, bottom = layer.wall, lip = layer.wall }
		local shut: Theme.Fill = {
			top = layer.wall:Lerp(Theme.colors.ink, 0.5),
			bottom = layer.wall:Lerp(Theme.colors.ink, 0.78),
			lip = layer.wall,
		}
		return New("TextButton")({
			Name = `Layer{number}`,
			Text = "",
			AutoButtonColor = false,
			Selectable = false,
			LayoutOrder = number,
			Size = UDim2.new(1, 0, 1 / COUNT, -layout.gap * (COUNT - 1) / COUNT),
			BackgroundColor3 = Theme.colors.white,
			Active = true,
			Activated = function()
				goTo(number)
			end,
			-- For the guide, which points out that these go to each layer.
			Anchors.set(`floor{number}`),
			Tooltip.attach(function()
				if number == Quests.readyLayer() then
					return Text.fill(Strings.hud.depthGauge.breakThroughTip, { name = nameOf(number) })
				elseif not unlocked(number) then
					return nameOf(number)
				end
				local template = if number == Store.currentFloor() then Strings.travel.here else Strings.travel.goTo
				return Text.fill(template, { name = nameOf(number) })
			end),
			Shape.corner(cellRadius),
			Shape.fill(function()
				return if unlocked(number) or number == Quests.readyLayer() then open else shut
			end),
			Shape.bevel(cellRadius, 0.5),
			-- The layer that waits for the player to break through.
			New("UIScale")({
				Motion.breathe(function()
					return number == Quests.readyLayer()
				end, 1.12),
			}),
			Label({
				Text = tostring(number),
				size = layout.number,
				Position = UDim2.fromOffset(beamSpace, 0),
				Size = UDim2.new(1, -beamSpace, 1, 0),
				Visible = function()
					return unlocked(number)
				end,
			}),
			Icon({
				name = "lock",
				size = layout.number,
				color = Theme.colors.muted,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, beamSpace / 2, 0.5, 0),
				Visible = function()
					return not unlocked(number)
				end,
			}),
		})
	end

	local cells = {}
	for number = 1, COUNT do
		table.insert(cells, cell(number))
	end

	local drill = {
		New("Frame")({
			Name = "Beam",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(beamSpace / 2, 0),
			BackgroundColor3 = Theme.colors.white,
			ZIndex = 2,
			Motion.animate({
				Size = function()
					return UDim2.new(0, layout.beam, depth(), 0)
				end,
			}, Theme.motion.travel),
			Shape.corner(Theme.radius.round),
			Shape.fill(Theme.fills.white),
			Shape.outline(Theme.stroke.thin),
		}),
		New("Frame")({
			Name = "Drill",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(layout.drill, layout.drill),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Motion.animate({
				Position = function()
					return UDim2.new(0, beamSpace / 2, depth(), 0)
				end,
			}, Theme.motion.travel),
			Icon({
				name = "core",
				size = layout.drill,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				New("UIScale")({ Motion.popWhen(Store.coreCharge, 1.2) }),
			}),
		}),
	}

	-- The player's floor. It points at the shaft from outside it.
	local pin = New("Frame")({
		Name = "Pin",
		AnchorPoint = Vector2.new(1, 0.5),
		Size = UDim2.fromOffset(layout.pinWidth, layout.pinHeight),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Motion.animate({
			Position = function()
				local y = (Store.currentFloor() - 0.5) / COUNT
				return UDim2.new(0, -layout.inset - layout.pinHeight * 0.3, y, 0)
			end,
		}, Theme.motion.travel),
		New("UIScale")({ Motion.popWhen(Store.currentFloor, 1.3) }),
		New("Frame")({
			Name = "Arrow",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -layout.pinHeight * 0.06, 0.5, 0),
			Size = UDim2.fromOffset(layout.pinHeight * 0.55, layout.pinHeight * 0.55),
			Rotation = 45,
			BackgroundColor3 = floorColor,
			Shape.corner(3),
			Shape.outline(Theme.stroke.medium),
		}),
		New("Frame")({
			Name = "Body",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = floorColor,
			ZIndex = 2,
			Shape.corner(pinRadius),
			Shape.outline(Theme.stroke.medium),
			Shape.gloss(pinRadius),
		}),
		-- Covers the outline between the body and the arrow.
		New("Frame")({
			Name = "Join",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, layout.pinHeight * 0.12, 0.5, 0),
			Size = UDim2.fromOffset(layout.pinHeight * 0.3, layout.pinHeight * 0.4),
			BackgroundColor3 = floorColor,
			BorderSizePixel = 0,
			ZIndex = 3,
		}),
		Label({
			Text = function()
				return Text.fill(Strings.hud.depthGauge.short, { layer = Store.currentFloor() })
			end,
			size = layout.pinText,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 4,
		}),
	})

	-- The first time the bar is seen filling, and when it's tapped, a few words beside it say what it is.
	local hint = Vide.source(false)
	local hintTurn = 0
	local function showHint()
		hintTurn += 1
		local turn = hintTurn
		hint(true)
		task.delay(HINT_SECONDS, function()
			if hintTurn == turn then
				hint(false)
			end
		end)
	end

	local charge = New("TextButton")({
		Name = "Charge",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(layout.width, layout.foot),
		BackgroundColor3 = Theme.colors.white,
		Active = true,
		Activated = showHint,
		Tooltip.attach(function()
			return Text.fill(Strings.hud.depthGauge.questsHint, { total = questTotal() })
		end),
		Shape.corner(layout.radius),
		Shape.fill(function()
			return if Store.coreCharge() >= 1 then Theme.fills.gold else Theme.fills.panel
		end),
		Shape.outline(Theme.stroke.thick),
		Shape.bevel(layout.radius, 0.35),
		New("UIScale")({
			Motion.breathe(function()
				return Store.coreCharge() >= 1
			end, 1.07),
		}),
		if layout.caption > 0
			then Label({
				Text = function()
					return Text.fill(Strings.hud.depthGauge.quests, { layer = Store.deepestFloor() })
				end,
				size = layout.caption,
				font = "bodyHeavy",
				color = Theme.colors.muted,
				fit = true,
				Position = UDim2.fromOffset(4, 6),
				Size = UDim2.new(1, -8, 0, layout.caption + 2),
			})
			else nil,
		New("Frame")({
			Name = "Row",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(4, if layout.caption > 0 then layout.caption + 6 else 0),
			Size = UDim2.new(1, -8, 1, if layout.caption > 0 then -layout.caption - 12 else -5),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
			}),
			if layout.caption > 0 then Icon({ name = "core", size = layout.footText * 1.1, LayoutOrder = 1 }) else nil,
			Label({
				Text = function()
					local total = questTotal()
					if Store.coreCharge() >= 1 then
						return Strings.hud.depthGauge.questsDone
					end
					local count = math.clamp(Store.quest(), 1, math.max(total, 1))
					return Text.fill(Strings.hud.depthGauge.questCount, { count = count, total = total })
				end,
				size = layout.footText,
				fit = true,
				Size = UDim2.new(1, if layout.caption > 0 then -layout.footText * 1.1 - 4 else 0, 1, 0),
				LayoutOrder = 2,
			}),
		}),
		-- How far through the layer's quests: the same share as the drill down the shaft.
		New("Frame")({
			Name = "Bar",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, layout.radius * 0.6, 1, -4),
			Size = UDim2.new(1, -layout.radius * 1.2, 0, 4),
			BackgroundColor3 = Theme.colors.ink,
			BackgroundTransparency = 0.4,
			BorderSizePixel = 0,
			Shape.corner(Theme.radius.round),
			New("Frame")({
				Name = "Fill",
				BackgroundColor3 = Theme.colors.mint,
				BorderSizePixel = 0,
				Motion.animate({
					Size = function()
						return UDim2.fromScale(Store.coreCharge(), 1)
					end,
				}, Theme.motion.travel),
				Shape.corner(Theme.radius.round),
			}),
		}),
	})

	Vide.effect(function()
		if not hinted and Store.coreCharge() > 0 then
			hinted = true
			Vide.untrack(showHint)
		end
	end)
	local chargeHint = New("Frame")({
		Name = "ChargeHint",
		-- Level with the bottom of the bar's foot, and taller than it if the words need two lines.
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -layout.width - 8, 1, 0),
		Size = UDim2.fromOffset(layout.hintWidth, layout.hintHeight),
		BackgroundColor3 = Theme.colors.white,
		Visible = hint,
		Shape.corner(layout.radius),
		Shape.fill(Theme.fills.panel),
		Shape.outline(Theme.stroke.medium),
		Label({
			Text = function()
				return Text.fill(Strings.hud.depthGauge.questsHint, { total = questTotal() })
			end,
			size = layout.hintText,
			fit = true,
			TextWrapped = true,
			Position = UDim2.fromOffset(8, 2),
			Size = UDim2.new(1, -16, 1, -4),
		}),
	})

	local rimStop = New("TextButton")({
		Name = "Rim",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(layout.shaft, layout.rim),
		BackgroundColor3 = Theme.colors.white,
		Activated = goToRim,
		Tooltip.attach(Strings.travel.rimTip),
		Shape.corner(layout.radius * 0.7),
		Shape.fill(Theme.fills.blue),
		Shape.outline(Theme.stroke.medium),
		Label({
			Text = Strings.travel.rimShort,
			size = layout.rimText,
			Size = UDim2.fromScale(1, 1),
		}),
	})

	return New("Frame")(Props.forward(props, {
		Name = "DepthGauge",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, layout.width, 1, 0),

		rimStop,
		chargeHint,
		New("Frame")({
			Name = "Shaft",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, layout.rim + layout.gap),
			Size = UDim2.new(0, layout.shaft, 1, -layout.foot - layout.footGap - layout.rim - layout.gap),
			BackgroundColor3 = Theme.colors.white,
			Shape.corner(layout.radius),
			Shape.fill(Theme.fills.panelDeep),
			Shape.outline(Theme.stroke.thick),

			New("Frame")({
				Name = "Inside",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(layout.inset, layout.inset),
				Size = UDim2.new(1, -2 * layout.inset, 1, -2 * layout.inset),
				New("Frame")({
					Name = "Layers",
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					New("UIListLayout")({ Padding = UDim.new(0, layout.gap) }),
					cells,
				}),
				drill,
				pin,
			}),
		}),
		charge,
	}))
end
