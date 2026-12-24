--!strict
--# selene: allow(mixed_table)
-- Over the build bar while a Sorter or a Cargo Tube is picked: what the Sorter sends straight ahead, or which colour the
-- tube is. Tubes of the same colour are linked.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Measure = require("../Measure")
local New = require("../New")
local Panel = require("../components/Panel")
local PickerLayout = require("./PickerLayout")
local Placed = require("./Placed")
local Pressable = require("../components/Pressable")
local Props = require("../Props")
local ScrollBox = require("../components/ScrollBox")
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local Wording = require("../Wording")

export type Props = {
	compact: boolean,
	-- Sets the picked building's config.
	onPick: (config: number) -> (),
	[any]: any,
}

local kindOf = Placed.pickerKind

local function current(): number
	local target = Store.buildTarget()
	return if target then target.config else 0
end

return function(props: Props): any
	local layout = PickerLayout.of(props.compact)
	local edge = PickerLayout.edge(props.compact)
	local bar = HudLayout.of(props.compact).bar
	local function size(): (number, number)
		return PickerLayout.size(props.compact, if kindOf() == "tube" then #Visuals.channels else nil)
	end

	-- One choice. `face` is what goes on it.
	local function choice(
		config: number,
		order: number,
		fill: Theme.Fill,
		face: any,
		tooltip: string?,
		wide: number?
	): any
		local function isOn(): boolean
			local now = current()
			-- A tube's 0 is channel 1.
			return now == config or (kindOf() == "tube" and Settings.channel(now) == config)
		end
		return Pressable({
			Name = `Choice{config}`,
			LayoutOrder = order,
			Size = UDim2.fromOffset(wide or layout.button, layout.button),
			-- Over the ones beside it, whose outlines would go over its gold rim: on a phone they stand closer together than
			-- two outlines are thick.
			ZIndex = function()
				return if isOn() then 2 else 1
			end,
			radius = layout.button * 0.24,
			lip = if props.compact then 3 else 5,
			fill = fill,
			strokeColor = function()
				return if isOn() then Theme.colors.gold else Theme.colors.ink
			end,
			stroke = Theme.stroke.thick,
			tooltip = tooltip,
			onActivated = function()
				props.onPick(config)
			end,
			face,
		})
	end

	-- A choice with a word on it, after its picture if it has one: as wide as the word needs, so that every word in the
	-- row is the same size.
	local function named(config: number, order: number, fill: Theme.Fill, text: string, picture: string?): any
		local word = math.ceil(Measure.text(text, layout.word)) + 2
		local face = New("Frame")({
			Name = "Choice",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.button * PickerLayout.BETWEEN),
			}),
			if picture
				then Icon({ name = picture, size = layout.button * PickerLayout.PICTURE, LayoutOrder = 1 })
				else nil,
			Label({
				Name = "Word",
				Text = text,
				size = layout.word,
				Size = UDim2.new(0, word, 1, 0),
				LayoutOrder = 2,
			}),
		})
		local wide = PickerLayout.choice(layout, word, picture ~= nil)
		return choice(config, order, fill, face, if picture then text else nil, wide)
	end

	local function sorterChoices(): { any }
		local list: { any } = {}
		list[1] = named(Settings.NO_FILTER, 1, Theme.fills.disabled, Strings.build.config.clear)
		list[2] = choice(
			Settings.ANY_VARIANT,
			2,
			Theme.fills.purple,
			Icon({
				name = "sparkle",
				size = layout.button * 0.62,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
			Strings.build.config.anyRare
		)
		for index, id in Settings.filterChoices(Store.deepestFloor()) do
			local config = Settings.filterConfig(id)
			if config then
				table.insert(list, named(config, index + 2, Theme.fills.panelDeep, Wording.item(id), id))
			end
		end
		return list
	end

	-- A channel's swatch: its number on a dot of its colour, on a dark disc that shows as a ring round it, as some of the
	-- colours are as bright as the light top of the button.
	local function channelFace(channel: number, hex: string): any
		return New("Frame")({
			Name = "Ring",
			BackgroundColor3 = Theme.colors.ink,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(layout.button * PickerLayout.RING, layout.button * PickerLayout.RING),
			Shape.corner(Theme.radius.round),
			Icon({
				name = "cargo_channel_dot",
				size = layout.button * PickerLayout.DOT,
				imageColor = Color3.fromHex(hex),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
			Label({
				Name = "Number",
				Text = Text.fill(Strings.build.config.channelNumber, { number = channel }),
				size = layout.button * 0.5,
				ZIndex = 3,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 1),
			}),
		})
	end

	local function tubeChoices(): { any }
		local list: { any } = {}
		for channel, hex in Visuals.channels do
			local tooltip =
				Text.fill(Strings.build.config.channelName, { number = channel, color = Strings.channels[channel] })
			table.insert(list, choice(channel, channel, Theme.fills.panelDeep, channelFace(channel, hex), tooltip))
		end
		return list
	end

	local function title(): string
		local kind = kindOf()
		if kind == "sorter" then
			local filter = Settings.filterId(current())
			local name = if filter == nil
				then Strings.build.config.nothing
				elseif current() == Settings.ANY_VARIANT then Strings.build.config.anyRare
				else Wording.item(filter)
			return Text.fill(Strings.build.config.filterTitle, { item = name })
		end
		local target = Store.buildTarget()
		return Text.fill(
			Strings.build.config.channelTitle,
			{ number = Settings.channel(current()), count = if target then target.linked else 0 }
		)
	end

	return Panel(Props.forward(props, {
		Name = "ConfigPicker",
		Visible = function()
			return kindOf() ~= nil
		end,
		padding = layout.pad,
		Size = function()
			return UDim2.fromOffset(size())
		end,
		-- Over the middle of the build bar, or as far right of it as it takes to be clear of the tools.
		AnchorPoint = Vector2.new(0.5, 1),
		Position = function()
			local shift = Placed.pickerShift(size())
			local barHeight = bar.tip + bar.tipGap + bar.slotHeight
			return UDim2.new(
				0.5,
				HudLayout.of(props.compact).centreShift + shift,
				1,
				-bar.bottom - barHeight - HudLayout.OVER_BAR
			)
		end,

		Label({
			Name = "Title",
			Text = title,
			size = layout.title,
			fit = true,
			Size = UDim2.new(1, 0, 0, layout.title + 2),
		}),
		ScrollBox.View({
			Name = "ChoicesBox",
			radius = 0,
			sideways = true,
			thickness = PickerLayout.BAR,
			pad = { left = edge, top = edge, bottom = edge },
			Position = UDim2.fromOffset(0, layout.title + PickerLayout.TITLE_GAP - edge),
			-- As far past the right side as the left's outlines go, so that a full row of Tube colours fits without
			-- scrolling.
			Size = UDim2.new(1, PickerLayout.BLEED - edge, 0, layout.button + edge * 2 + PickerLayout.BAR),
			frame = { Name = "Choices" },
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.gap),
			}),
			Vide.switch(kindOf)({
				sorter = function()
					-- Reached a new layer: the list is made again.
					Store.deepestFloor()
					return sorterChoices()
				end,
				tube = tubeChoices,
			}),
		}),
	}))
end
