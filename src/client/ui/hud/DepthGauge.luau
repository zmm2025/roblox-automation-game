--!strict
--# selene: allow(mixed_table)
-- Right edge, under the gear: the mine shaft, one button per layer (see LayerButton), with a button for the Top Level
-- over them and, under them, a meter of how far through the layer's Core Quests the player is, which opens the list of
-- them. Which quest it is says on the quest card itself. Once they are all done the meter says "Ready!", or "Recore
-- needed" when the next layer stays shut until a Recore. The layer the player is on has an arrow pointing at it. On a
-- phone the layers are behind one button (see LayersPanel), over the meter. HudLayout says how wide the gauge is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local LayerButton = require("./LayerButton")
local LayersPanel = require("./LayersPanel")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Wording = require("../Wording")
local Tooltip = require("../components/Tooltip")
local TouchArea = require("../components/TouchArea")

export type Props = {
	compact: boolean,
	[any]: any,
}

local COUNT = #Theme.layers

-- How the shaft is laid out is HudLayout's, as the guide's arrow keeps clear of what is in it.
local SHAFT = HudLayout.SHAFT
local REGULAR = {
	number = 24,
	gap = SHAFT.gap,
	inset = SHAFT.inset,
	lip = 4,
	arrow = SHAFT.here,
	foot = SHAFT.foot,
	footGap = SHAFT.footGap,
	footIcon = 22,
	footText = 15,
	footWords = 17,
	radius = 18,
	rim = SHAFT.rim,
	rimText = 17,
}
-- On a phone only the meter is as here: the layers are LayersPanel's.
local COMPACT = {
	number = 0,
	gap = 0,
	inset = 0,
	lip = 0,
	arrow = 0,
	foot = 50,
	footGap = 0,
	footIcon = 28,
	footText = 13,
	footWords = 13,
	radius = 12,
	rim = 0,
	rimText = 0,
}

-- How many Core Quests the deepest layer has.
local function questTotal(): number
	local quests = Content.quests[Store.deepestFloor()]
	return if quests then #quests else 0
end

return function(props: Props): any
	local layout = if props.compact then COMPACT else REGULAR
	local look = HudLayout.of(props.compact).gauge
	local width = look.width
	local cellRadius = layout.radius - layout.inset

	local cells = {}
	if not props.compact then
		for number = 1, COUNT do
			table.insert(
				cells,
				LayerButton.Layer(number, {
					size = UDim2.new(1, 0, 1 / COUNT, -layout.gap * (COUNT - 1) / COUNT),
					radius = cellRadius,
					lip = layout.lip,
					sign = layout.number * 1.5,
					lock = layout.number,
					number = math.max(layout.number * 0.72, 13),
				})
			)
		end
	end

	-- The layer's quests are all done, and what comes next: breaking through, or a Recore first.
	local function done(): boolean
		return Store.coreCharge() >= 1
	end
	local function recoreFirst(): boolean
		local order = Store.order()
		return order ~= nil and order.recore == true
	end

	-- What the foot says once the quests are done, or "" until then.
	local function footLabel(): string
		if recoreFirst() then
			-- After the finale nothing waits for it.
			local order = Store.order()
			local isNeeded = order ~= nil and order.nextLayer ~= nil
			return if isNeeded then Strings.hud.depthGauge.recoreNeeded else Strings.hud.recore
		end
		return if done() then Strings.hud.depthGauge.questsDone else ""
	end
	-- Whether that is more than one word, so two lines. The foot has no room for them and an icon, and they say more.
	local function isLong(): boolean
		return string.find(footLabel(), " ", 1, true) ~= nil
	end

	local barRoom = 8
	local charge = New("TextButton")({
		Name = "Charge",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(width, layout.foot),
		BackgroundColor3 = Theme.colors.white,
		Active = true,
		Activated = function()
			Store.openQuests(Store.deepestFloor())
		end,
		-- One tooltip, and nothing else drawn beside it.
		Tooltip.attach(function()
			local words = Strings.hud.depthGauge
			if recoreFirst() then
				local order = Store.order()
				return if order then Wording.recoreTitle(order) else ""
			end
			return Text.fill(words.questsHint, { total = questTotal() }) .. "\n" .. words.listHint
		end),
		TouchArea.mark(),
		Shape.corner(layout.radius),
		Shape.fill(function()
			if recoreFirst() then
				return Theme.fills.pink
			end
			return if done() then Theme.fills.gold else Theme.fills.panel
		end),
		Shape.outline(Theme.stroke.thick),
		Shape.bevel(layout.radius, 0.35),
		New("UIScale")({
			Motion.breathe(function()
				return done() and not recoreFirst()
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
			Icon({
				name = function()
					return if recoreFirst() then "recore" else "list"
				end,
				size = layout.footIcon,
				-- On a phone the foot has room for the icon or the words, not both.
				Visible = function()
					return not done() or not (props.compact or isLong())
				end,
				LayoutOrder = 1,
				New("UIScale")({ Motion.popWhen(Store.coreCharge, 1.2) }),
			}),
			Label({
				Text = footLabel,
				Visible = done,
				size = layout.footText,
				fit = true,
				TextWrapped = true,
				-- As tall as the one line under the icon, or all of the room with no icon.
				Size = function()
					return if props.compact or isLong()
						then UDim2.fromScale(1, 1)
						else UDim2.new(1, 0, 0, layout.footText + 2)
				end,
				LayoutOrder = 2,
				New("UITextSizeConstraint")({
					MaxTextSize = function()
						return if isLong() then layout.footWords else layout.footText
					end,
				}),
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

	if props.compact then
		-- One button for all the layers, which opens a panel of them, and the meter under it.
		return New("Frame")(Props.forward(props, {
			Name = "DepthGauge",
			BackgroundTransparency = 1,
			LayersPanel.Button({ Size = UDim2.new(1, 0, 0, look.button) }),
			charge,
		}))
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

	local rimStop = LayerButton.Rim({
		size = UDim2.new(1, 0, 0, layout.rim),
		radius = layout.rim * 0.4,
		lip = layout.lip,
		text = layout.rimText,
	})

	local shaftTop = HudLayout.shaftTop()
	return New("Frame")(Props.forward(props, {
		Name = "DepthGauge",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, width, 1, 0),

		rimStop,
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
