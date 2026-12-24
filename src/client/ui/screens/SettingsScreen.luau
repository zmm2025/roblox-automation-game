--!strict
--# selene: allow(mixed_table)
-- How loud music, sound effects and machines are, a step at a time, and one button to mute everything; how much the
-- screen shakes, flashes and bursts (Visual FX); and whether other players' items are drawn. Changes take effect at once
-- and are saved with the player's progress.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Label = require("../components/Label")
local Mixer = require("../../juice/Mixer")
local Motion = require("../Motion")
local New = require("../New")
local Pressable = require("../components/Pressable")
local ScrollBox = require("../components/ScrollBox")
local Shape = require("../components/Shape")
local SoundPlayer = require("../../juice/SoundPlayer")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local VisualFx = require(ReplicatedStorage.Shared.rules.VisualFx)
local Volumes = require(ReplicatedStorage.Shared.rules.Volumes)

local REGULAR = { row = 84, gap = 14, name = 28, width = 640, label = 190, button = 64, pip = 22, mute = 72, pad = 20 }
-- On a phone the rows keep this size and scroll, so the words stay readable and every button a thumb's width.
local COMPACT = { row = 58, gap = 8, name = 19, width = 470, label = 120, button = 50, pip = 13, mute = 52, pad = 10 }

local ROWS: { { group: Volumes.Group, label: string, preview: string? } } = {
	{ group = "music", label = Strings.settings.music },
	-- Something to hear at the new volume.
	{ group = "effects", label = Strings.settings.effects, preview = "Sale" },
	{ group = "machines", label = Strings.settings.machines, preview = "MachinesPreview" },
}

-- Changes one of the settings that aren't volumes.
local function choose(key: "visualFx" | "hideOthers", value: any)
	local volumes: any = table.clone(Vide.untrack(Mixer.volumes))
	volumes[key] = value
	Mixer.set(volumes)
end

local function nudge(group: Volumes.Group, by: number, preview: string?)
	local volumes = Vide.untrack(Mixer.volumes)
	local changed = Volumes.nudge(volumes, group, by)
	changed.muted = false
	Mixer.set(changed)
	if preview then
		SoundPlayer.play(preview)
	end
end

local function StepButton(
	text: string,
	size: number,
	order: number,
	onActivated: () -> (),
	disabled: () -> boolean
): any
	return Pressable({
		Name = if order == 1 then "Quieter" else "Louder",
		LayoutOrder = order,
		Size = UDim2.fromOffset(size, size),
		radius = size * 0.27,
		lip = math.floor(size * 0.09 + 0.5),
		fill = function()
			return if disabled() then Theme.fills.disabled else Theme.fills.blue
		end,
		onActivated = onActivated,
		Label({
			Text = text,
			size = size * 0.62,
			Size = UDim2.fromScale(1, 1),
		}),
	})
end

local function Row(row: typeof(ROWS[1]), order: number, layout: typeof(REGULAR)): any
	local function level(): number
		return (Mixer.volumes() :: any)[row.group]
	end
	local function muted(): boolean
		return Mixer.volumes().muted
	end

	local pips: { any } = {}
	for index = 1, Volumes.STEPS do
		table.insert(
			pips,
			New("Frame")({
				Name = `Pip{index}`,
				LayoutOrder = index,
				Size = UDim2.fromOffset(layout.pip * 0.62, layout.pip),
				BackgroundColor3 = function()
					if level() < index then
						return Theme.colors.track
					end
					return if muted() then Theme.colors.muted else Theme.colors.gold
				end,
				Shape.corner(Theme.radius.round),
				New("UIScale")({
					Motion.popWhen(function()
						return level() >= index
					end, 1.6),
				}),
			})
		)
	end

	return New("Frame")({
		Name = row.group,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, layout.row),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(layout.row * 0.22),
		Shape.fill(Theme.fills.panelDeep),
		New("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme.colors.ink,
			Thickness = Theme.stroke.medium,
		}),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, layout.pad),
			PaddingRight = UDim.new(0, layout.pad * 0.6),
		}),
		Label({
			Text = row.label,
			size = layout.name,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(0, layout.label, 1, 0),
		}),
		New("Frame")({
			Name = "Steps",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.new(1, -layout.label, 1, 0),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.pad * 0.5),
			}),
			StepButton(Strings.settings.quieter, layout.button, 1, function()
				nudge(row.group, -1, row.preview)
			end, function()
				return level() <= 0
			end),
			New("Frame")({
				Name = "Level",
				LayoutOrder = 2,
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, layout.pip),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, math.max(layout.pip * 0.2, 2)),
				}),
				pips,
			}),
			StepButton(Strings.settings.louder, layout.button, 3, function()
				nudge(row.group, 1, row.preview)
			end, function()
				return level() >= Volumes.STEPS
			end),
			Label({
				Name = "Value",
				LayoutOrder = 4,
				Text = function()
					return Text.fill(Strings.settings.level, { count = level(), target = Volumes.STEPS })
				end,
				size = math.max(layout.name * 0.7, 15),
				font = "bodyHeavy",
				color = Theme.colors.muted,
				Size = UDim2.fromOffset(layout.name * 2, layout.row),
			}),
		}),
	})
end

-- A row of buttons to pick one of: `options` are labels, and `chosen` says which one is picked, from 1.
local function ChoiceRow(
	label: string,
	options: { string },
	chosen: () -> number,
	onPick: (index: number) -> (),
	order: number,
	layout: typeof(REGULAR)
): any
	local buttons: { any } = {}
	local width = (layout.width - layout.label - layout.pad * 2) / #options - layout.pad * 0.5
	for index, option in options do
		table.insert(
			buttons,
			Pressable({
				Name = option,
				LayoutOrder = index,
				Size = UDim2.fromOffset(width, layout.button),
				radius = layout.button * 0.27,
				lip = math.floor(layout.button * 0.09 + 0.5),
				fill = function()
					return if chosen() == index then Theme.fills.green else Theme.fills.disabled
				end,
				strokeColor = function()
					return if chosen() == index then Theme.colors.gold else Theme.colors.ink
				end,
				onActivated = function()
					onPick(index)
				end,
				-- Clear of the button's edges with its outline, and no bigger than the rest, so that a short word such as
				-- "Full" isn't drawn bigger than "Minimal" beside it.
				Label({
					Text = option,
					size = layout.name * 0.75,
					fit = true,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.76, 0.52),
					New("UITextSizeConstraint")({ MaxTextSize = layout.name * 0.75 }),
				}),
			})
		)
	end
	return New("Frame")({
		Name = label,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, layout.row),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(layout.row * 0.22),
		Shape.fill(Theme.fills.panelDeep),
		New("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme.colors.ink,
			Thickness = Theme.stroke.medium,
		}),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, layout.pad),
			PaddingRight = UDim.new(0, layout.pad * 0.6),
		}),
		-- On two lines when it's long, such as "Hide other players' items", rather than tiny on one.
		Label({
			Text = label,
			size = layout.name,
			fit = true,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(0, layout.label - layout.pad * 0.5, 0.85, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			New("UITextSizeConstraint")({ MaxTextSize = layout.name }),
		}),
		New("Frame")({
			Name = "Options",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.new(1, -layout.label, 1, 0),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.pad * 0.5),
			}),
			buttons,
		}),
	})
end

return function(): any
	local compact = Vide.untrack(Viewport.compact)
	local layout = if compact then COMPACT else REGULAR
	local rows: { any } = {}
	for index, row in ROWS do
		table.insert(rows, Row(row, index, layout))
	end
	local fxNames: { string } = {}
	for _, name in VisualFx.NAMES do
		table.insert(fxNames, (Strings.settings.effectsLevel :: any)[name])
	end
	table.insert(
		rows,
		ChoiceRow(Strings.settings.effectsLevel.label, fxNames, function()
			return Mixer.volumes().visualFx
		end, function(index)
			choose("visualFx", index)
		end, #ROWS + 2, layout)
	)
	table.insert(
		rows,
		ChoiceRow(Strings.settings.hideOtherItems, { Strings.settings.off, Strings.settings.on }, function()
			return if Mixer.volumes().hideOthers then 2 else 1
		end, function(index)
			choose("hideOthers", index == 2)
		end, #ROWS + 3, layout)
	)
	local rowCount = #rows
	local function muted(): boolean
		return Mixer.volumes().muted
	end

	-- Shrinks it to fit a short window. Both heights are as they are on the screen, so the window's own scale doesn't
	-- matter.
	local height = rowCount * layout.row + layout.mute + rowCount * layout.gap
	local room = Vide.source(1)
	local wanted: Frame = New("Frame")({
		Name = "Wanted",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, height + layout.pad * 2),
	})

	local muteAll = Pressable({
		Name = "MuteAll",
		LayoutOrder = #ROWS + 1,
		Size = UDim2.fromOffset(layout.width * 0.5, layout.mute),
		radius = layout.mute * 0.27,
		lip = math.floor(layout.mute * 0.09 + 0.5),
		fill = function()
			return if muted() then Theme.fills.green else Theme.fills.red
		end,
		onActivated = function()
			local volumes = table.clone(Vide.untrack(Mixer.volumes))
			volumes.muted = not volumes.muted
			Mixer.set(volumes)
		end,
		Label({
			Text = function()
				return if muted() then Strings.settings.unmuteAll else Strings.settings.muteAll
			end,
			size = layout.name,
			Size = UDim2.fromScale(1, 1),
		}),
	})

	if compact then
		-- A phone: the rows at their own size in a list that scrolls, not shrunk to fit the short window.
		local inset = ScrollBox.inset(layout.pad * 2)
		return ScrollBox.View({
			Name = "Settings",
			radius = layout.pad * 2,
			thickness = 6,
			barColor = Theme.colors.gold,
			fade = {
				top = Theme.fills.panel.top:Lerp(Theme.fills.panel.bottom, 0.15),
				bottom = Theme.fills.panel.bottom:Lerp(Theme.fills.panel.top, 0.05),
			},
			Position = UDim2.fromOffset(layout.pad * 2 - inset, 0),
			Size = UDim2.new(1, -(layout.pad * 2 - inset) * 2, 1, -layout.pad * 0.5),
			frame = { Name = "Sound" },
			New("UIPadding")({
				PaddingTop = UDim.new(0, layout.pad),
				PaddingBottom = UDim.new(0, layout.pad),
			}),
			New("UIListLayout")({
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, layout.gap),
			}),
			New("Frame")({
				Name = "Rows",
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(layout.width, height),
				New("UIListLayout")({
					SortOrder = Enum.SortOrder.LayoutOrder,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, layout.gap),
				}),
				rows,
				muteAll,
			}),
		})
	end

	local window: Frame = New("Frame")({
		Name = "Settings",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		wanted,
		New("Frame")({
			Name = "Sound",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(layout.width, height),
			New("UIScale")({ Scale = room }),
			New("UIListLayout")({
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, layout.gap),
			}),
			rows,
			muteAll,
		}),
	})

	local function measure()
		local want = wanted.AbsoluteSize.Y
		room(if want > 0 then math.min(window.AbsoluteSize.Y / want, 1) else 1)
	end
	window:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	wanted:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	measure()
	return window
end
