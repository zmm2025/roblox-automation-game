--!strict
--# selene: allow(mixed_table)
-- Over the build bar while a Sorter or a Cargo Tube is picked: what the Sorter sends straight ahead, or which colour the
-- tube is. Tubes of the same colour are linked.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Measure = require("../Measure")
local New = require("../New")
local Panel = require("../components/Panel")
local Pressable = require("../components/Pressable")
local Props = require("../Props")
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WordFit = require("../WordFit")
local Wording = require("../Wording")

export type Props = {
	compact: boolean,
	-- Sets the picked building's config.
	onPick: (config: number) -> (),
	[any]: any,
}

local REGULAR = { button = 58, gap = 8, title = 22, pad = 12, most = 9 }
local COMPACT = { button = 38, gap = 5, title = 15, pad = 7, most = 8 }
-- How wide an item's choice is, with its name, as a share of a plain one.
local NAMED_WIDTH = 2

-- How tall an item's name may be, as a share of its button's height: the label's share of the face, less the lip.
local NAME_TALL = 0.76

local function kindOf(): string?
	local target = Store.buildTarget()
	if target == nil or not Store.buildActive() or not Settings.isConfigurable(target.typeId) then
		return nil
	end
	return if target.typeId == "sorter" then "sorter" else "tube"
end

local function current(): number
	local target = Store.buildTarget()
	return if target then target.config else 0
end

return function(props: Props): any
	local layout = if props.compact then COMPACT else REGULAR

	-- One choice. `face` is what goes on it.
	local function choice(
		config: number,
		order: number,
		fill: Theme.Fill,
		face: any,
		tooltip: string?,
		wide: boolean?
	): any
		local function isOn(): boolean
			local now = current()
			-- A tube's 0 is channel 1.
			return now == config or (kindOf() == "tube" and Settings.channel(now) == config)
		end
		return Pressable({
			Name = `Choice{config}`,
			LayoutOrder = order,
			Size = UDim2.fromOffset(if wide then layout.button * NAMED_WIDTH else layout.button, layout.button),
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
			New("UIScale")({
				Scale = function()
					return if isOn() then 1.12 else 1
				end,
			}),
		})
	end

	local function sorterChoices(): { any }
		local list: { any } = {}
		list[1] = choice(
			Settings.NO_FILTER,
			1,
			Theme.fills.disabled,
			Label({
				Text = Strings.build.config.clear,
				size = layout.title * 0.7,
				fit = true,
				-- Clear of the rim the chosen one gets.
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.84, 0.84),
			})
		)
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
				local words = Wording.item(id)
				local beside = layout.button * 0.86
				local name: TextLabel = Label({
					Text = words,
					size = layout.title * 0.7,
					TextWrapped = true,
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -layout.button * 0.08, 0.5, 0),
					Size = UDim2.new(1, -beside, 0.86, 0),
				})
				local button: TextButton = choice(
					config,
					index + 2,
					Theme.fills.panelDeep,
					-- The item's icon, with its name beside it.
					{
						Icon({
							name = id,
							size = layout.button * 0.7,
							AnchorPoint = Vector2.new(0, 0.5),
							Position = UDim2.new(0, layout.button * 0.08, 0.5, 0),
						}),
						name,
					},
					words,
					true
				)
				-- As big as fits with every word whole, from how wide the button came out.
				name.TextSize =
					WordFit.size(words, button.Size.X.Offset - beside, layout.button * NAME_TALL, Measure.text)
				table.insert(list, button)
			end
		end
		return list
	end

	-- A channel's swatch: its number on a dot of its colour.
	local function channelFace(channel: number, hex: string): any
		return Icon({
			name = "cargo_channel_dot",
			size = layout.button * 0.82,
			imageColor = Color3.fromHex(hex),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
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

	local rowWidth = layout.most * layout.button + (layout.most - 1) * layout.gap
	return Panel(Props.forward(props, {
		Name = "ConfigPicker",
		Visible = function()
			return kindOf() ~= nil
		end,
		padding = layout.pad,
		Size = UDim2.fromOffset(rowWidth + layout.pad * 2 + 10, layout.title + layout.button + layout.pad * 2 + 14),

		Label({
			Name = "Title",
			Text = title,
			size = layout.title,
			fit = true,
			Size = UDim2.new(1, 0, 0, layout.title + 2),
		}),
		New("ScrollingFrame")({
			Name = "Choices",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, layout.title + 8),
			Size = UDim2.new(1, 0, 0, layout.button + 8),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.X,
			ScrollingDirection = Enum.ScrollingDirection.X,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = Theme.colors.muted,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.gap),
			}),
			New("UIPadding")({ PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 4) }),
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
