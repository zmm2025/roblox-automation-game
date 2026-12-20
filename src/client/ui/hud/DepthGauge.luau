--!strict
--# selene: allow(mixed_table)
-- Right edge, under the gear: the mine shaft, one button per layer, with a button for the Top Rim over them and, under
-- them, which of the layer's Core Quests is under way. Each open layer is a button in its own colours that rides there.
-- The layer the player is on is outlined in white with an arrow pointing at it. A layer not reached yet is grey with a
-- lock and says only "Locked": its name is for when it's reached. Once a layer's quests are all claimed the next layer
-- pulses, and tapping it breaks through. HudLayout says how wide the gauge is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Atlas = require(ReplicatedStorage.Shared.Icons)
local Content = require(ReplicatedStorage.Shared.content.Content)
local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Pressable = require("../components/Pressable")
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

-- Each layer's own sign on its button: the flat layer icons once they are in the icon atlas (see assets/icon-art), and
-- until then the art of what the layer is known for.
local SIGN_BEFORE_ATLAS = { "sunstone_ore", "sporeglass_ore", "prism_ore", "ember_ore", "bolt_crystal", "pocket_star" }
local function signOf(number: number): string
	local flat = `layer_{number}`
	return if Atlas.has(flat) then flat else SIGN_BEFORE_ATLAS[number] or flat
end

local REGULAR = {
	number = 24,
	gap = 4,
	inset = 5,
	lip = 4,
	arrow = 16,
	foot = 58,
	footGap = 8,
	footIcon = 22,
	footText = 15,
	radius = 18,
	rim = 34,
	rimText = 17,
	hintWidth = 220,
	hintHeight = 58,
	hintText = 16,
}
local COMPACT = {
	number = 14,
	gap = 2,
	inset = 3,
	lip = 2,
	arrow = 11,
	foot = 30,
	footGap = 5,
	footIcon = 0,
	footText = 11,
	radius = 12,
	rim = 22,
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

-- Rides to a layer. The ride itself shows where it's going. The layer that is ready to break through to breaks through.
local function goTo(number: number)
	if number == Quests.readyLayer() then
		Quests.breakThrough()
		return
	elseif not unlocked(number) or number == Store.currentFloor() then
		return
	end
	Travel.go(number)
end

local function goToRim()
	if Travel.onRim() then
		return
	end
	Travel.go(Travel.RIM)
end

return function(props: Props): any
	local layout = if props.compact then COMPACT else REGULAR
	local width = HudLayout.of(props.compact).gauge.width
	local cellRadius = layout.radius - layout.inset

	local function isHere(number: number): boolean
		return number == Store.currentFloor()
	end

	local function cell(number: number): any
		local layer = Theme.layers[number]
		local open: Theme.Fill =
			{ top = layer.glow, bottom = layer.wall, lip = layer.wall:Lerp(Theme.colors.ink, 0.45) }
		return Pressable({
			Name = `Layer{number}`,
			LayoutOrder = number,
			Size = UDim2.new(1, 0, 1 / COUNT, -layout.gap * (COUNT - 1) / COUNT),
			Selectable = false,
			radius = cellRadius,
			lip = layout.lip,
			stroke = Theme.stroke.medium,
			strokeColor = function()
				return if isHere(number) then Theme.colors.white else Theme.colors.ink
			end,
			fill = open,
			disabled = function()
				return not unlocked(number) and number ~= Quests.readyLayer()
			end,
			-- The layer that waits for the player to break through.
			breathe = function()
				return number == Quests.readyLayer()
			end,
			-- For the guide, which points out that these go to each layer.
			modifier = Anchors.set(`floor{number}`),
			tooltip = function()
				if number == Quests.readyLayer() then
					return Text.fill(Strings.hud.depthGauge.breakThroughTip, { name = nameOf(number) })
				elseif not unlocked(number) then
					return Strings.travel.lockedFloor
				end
				local template = if isHere(number) then Strings.travel.here else Strings.travel.goTo
				return Text.fill(template, { name = nameOf(number) })
			end,
			onActivated = function()
				goTo(number)
			end,
			-- The layer's sign, held by its middle so that it stays in the middle of its button when it grows, and its
			-- number small in the corner.
			Icon({
				Name = "Sign",
				name = signOf(number),
				size = layout.number * 1.5,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Visible = function()
					return unlocked(number) or number == Quests.readyLayer()
				end,
				New("UIScale")({
					Motion.animate({
						Scale = function()
							return if isHere(number) then 1.15 else 1
						end,
					}, Theme.motion.release),
				}),
			}),
			Label({
				Name = "Number",
				Text = tostring(number),
				size = layout.number * 0.72,
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -2, 1, 1),
				Size = UDim2.fromOffset(layout.number * 0.72, layout.number * 0.72),
				TextXAlignment = Enum.TextXAlignment.Right,
				ZIndex = 2,
				Visible = function()
					return unlocked(number) or number == Quests.readyLayer()
				end,
			}),
			Icon({
				name = "lock",
				size = layout.number,
				color = Theme.colors.muted,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Visible = function()
					return not unlocked(number) and number ~= Quests.readyLayer()
				end,
			}),
		})
	end

	local cells = {}
	for number = 1, COUNT do
		table.insert(cells, cell(number))
	end

	-- A plain arrow at the shaft's edge, pointing at the layer the player is on.
	local arrow = New("Frame")({
		Name = "Here",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(layout.arrow, layout.arrow),
		Rotation = 45,
		BackgroundColor3 = Theme.colors.white,
		Motion.animate({
			Position = function()
				local y = (math.clamp(Store.currentFloor(), 1, COUNT) - 0.5) / COUNT
				return UDim2.new(0, -layout.inset - 1, y, 0)
			end,
		}, Theme.motion.travel),
		Shape.corner(3),
		Shape.outline(Theme.stroke.thin),
		New("UIScale")({ Motion.popWhen(Store.currentFloor, 1.5) }),
	})

	-- The first time the count is seen filling, and when it's tapped, a few words beside it say what it is.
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

	local barRoom = 8
	local charge = New("TextButton")({
		Name = "Charge",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(width, layout.foot),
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
		-- In a frame of their own: the bevel is a child of the foot, and a list would lay it out too.
		New("Frame")({
			Name = "Words",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(3, 0),
			Size = UDim2.new(1, -6, 1, -barRoom),
			New("UIListLayout")({
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 0),
			}),
			if layout.footIcon > 0
				then Icon({
					name = "core",
					size = layout.footIcon,
					LayoutOrder = 1,
					New("UIScale")({ Motion.popWhen(Store.coreCharge, 1.2) }),
				})
				else nil,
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
				Size = UDim2.new(1, 0, 0, layout.footText + 3),
				LayoutOrder = 2,
			}),
		}),
		-- How far through the layer's quests.
		New("Frame")({
			Name = "Bar",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, layout.radius * 0.6, 1, -5),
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
		Position = UDim2.new(1, -width - 8, 1, 0),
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

	local rimStop = Pressable({
		Name = "Rim",
		Selectable = false,
		Size = UDim2.new(1, 0, 0, layout.rim),
		radius = layout.rim * 0.4,
		lip = layout.lip,
		stroke = Theme.stroke.medium,
		strokeColor = function()
			Store.currentFloor()
			return if Travel.onRim() then Theme.colors.white else Theme.colors.ink
		end,
		fill = Theme.fills.blue,
		tooltip = Strings.travel.rimTip,
		onActivated = goToRim,
		-- Two words in a narrow button: on two lines if they need them, and never past its edges.
		Label({
			Text = Strings.travel.rimShort,
			size = layout.rimText,
			fit = true,
			TextWrapped = true,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -8, 1, -4),
			New("UITextSizeConstraint")({ MaxTextSize = layout.rimText }),
		}),
	})

	local shaftTop = layout.rim + layout.gap + 2
	return New("Frame")(Props.forward(props, {
		Name = "DepthGauge",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, width, 1, 0),

		rimStop,
		chargeHint,
		New("Frame")({
			Name = "Shaft",
			Position = UDim2.fromOffset(0, shaftTop),
			Size = UDim2.new(1, 0, 1, -layout.foot - layout.footGap - shaftTop),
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
					New("UIListLayout")({ Padding = UDim.new(0, layout.gap), SortOrder = Enum.SortOrder.LayoutOrder }),
					cells,
				}),
				arrow,
			}),
		}),
		charge,
	}))
end
