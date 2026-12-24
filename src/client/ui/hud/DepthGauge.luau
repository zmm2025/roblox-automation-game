--!strict
--# selene: allow(mixed_table)
-- Right edge, under the gear: the mine shaft, one button per layer, with a button for the Top Level over them and,
-- under them, a meter of how far through the layer's Core Quests the player is, which opens the list of them. Which
-- quest it is says on the quest card itself. Once they are all done the meter says "Ready!", or "Recore needed" when
-- the next layer stays shut until a Recore. Each open layer is a button in its own colours that rides there. The layer
-- the player is on is outlined in white with an arrow pointing at it. A layer not reached yet is grey with a lock and
-- says only "Locked": its name is for when it's reached. Once a layer's quests are all claimed the next layer pulses,
-- and tapping it breaks through. HudLayout says how wide the gauge is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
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
local Wording = require("../Wording")
local Tooltip = require("../components/Tooltip")
local Travel = require(script.Parent.Parent.Parent.play.Travel)

export type Props = {
	compact: boolean,
	[any]: any,
}

local COUNT = #Theme.layers

-- Each layer's own sign on its button: the flat layer icons drawn in assets/icon-art.
local function signOf(number: number): string
	return `layer_{number}`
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
	footText = 13,
	radius = 12,
	-- "Top Level" on two lines, so it reads on a phone.
	rim = 30,
	rimText = 13,
	hintWidth = 190,
	hintHeight = 40,
	hintText = 12,
}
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

-- The layer that stays shut until the player Recores, once the quests above it are all done, or nil.
local function recoreLayer(): number?
	local order = Store.order()
	return if order and order.recore then order.nextLayer else nil
end

-- Rides to a layer. The ride itself shows where it's going. The layer that is ready to break through to breaks through,
-- and the one that needs a Recore first opens the Recore.
local function goTo(number: number)
	if number == Quests.readyLayer() then
		Quests.breakThrough()
		return
	elseif number == recoreLayer() then
		Store.openScreen("recore")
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
			-- A gamepad's selection on the HUD stops only on the layers it can go to.
			Selectable = function()
				return unlocked(number) or number == Quests.readyLayer() or number == recoreLayer()
			end,
			radius = cellRadius,
			lip = layout.lip,
			stroke = Theme.stroke.medium,
			strokeColor = function()
				return if isHere(number) then Theme.colors.white else Theme.colors.ink
			end,
			fill = open,
			disabled = function()
				return not unlocked(number) and number ~= Quests.readyLayer() and number ~= recoreLayer()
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
				elseif number == recoreLayer() then
					return Text.fill(Strings.hud.depthGauge.recoreHint, { layer = number })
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
				size = math.max(layout.number * 0.72, 13),
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -2, 1, 1),
				Size = UDim2.fromOffset(math.max(layout.number * 0.72, 13), math.max(layout.number * 0.72, 13)),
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

	-- The layer's quests are all done, and what comes next: breaking through, or a Recore first.
	local function done(): boolean
		return Store.coreCharge() >= 1
	end
	local function recoreFirst(): boolean
		local order = Store.order()
		return order ~= nil and order.recore == true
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
				size = if layout.footIcon > 0 then layout.footIcon else layout.footText + 2,
				-- On a phone the foot has room for the icon or the words, not both.
				Visible = function()
					return layout.footIcon > 0 or not done()
				end,
				LayoutOrder = 1,
				New("UIScale")({ Motion.popWhen(Store.coreCharge, 1.2) }),
			}),
			Label({
				Text = function()
					if recoreFirst() then
						-- After the finale nothing waits for it.
						local order = Store.order()
						local isNeeded = order ~= nil and order.nextLayer ~= nil
						return if isNeeded then Strings.hud.depthGauge.recoreNeeded else Strings.hud.recore
					end
					return if done() then Strings.hud.depthGauge.questsDone else ""
				end,
				Visible = done,
				size = layout.footText,
				fit = true,
				TextWrapped = true,
				Size = if layout.footIcon > 0
					then UDim2.new(1, 0, 0, layout.footText * 2 + 2)
					else UDim2.fromScale(1, 1),
				LayoutOrder = 2,
				New("UITextSizeConstraint")({ MaxTextSize = layout.footText }),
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

	local rimStop = Pressable({
		Name = "Rim",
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
