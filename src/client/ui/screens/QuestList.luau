--!strict
--# selene: allow(mixed_table)
-- A layer's Core Quests, in the order they come: each as a row of icons and numbers, not sentences. Those done are
-- ticked, the one under way is lit with how far along it is, and those to come show what they ask for and what they
-- unlock that is new, or else their Sparks. Arrows at the top go to the other layers that are open. Opened from the count on the Core Quest card and from
-- the meter under the layer buttons (Store.openQuests).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Had = require("../../state/Had")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local ProgressBar = require("../components/ProgressBar")
local ScrollBox = require("../components/ScrollBox")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local Wording = require("../Wording")

local REGULAR = {
	row = 56,
	gap = 6,
	icon = 40,
	text = 22,
	small = 17,
	badge = 34,
	arrow = 44,
	head = 48,
	reward = 34,
	pad = 18,
	top = 8,
}
local COMPACT = {
	row = 36,
	gap = 4,
	icon = 26,
	text = 15,
	small = 13,
	badge = 22,
	arrow = 30,
	head = 32,
	reward = 22,
	pad = 10,
	top = 6,
}

type State = "done" | "now" | "later"

-- What a goal asks for: its item's icon, a gem for any gem, or the building a `have` goal counts.
local function goalIcon(goal: any): string
	return goal.item or goal.id or (if goal.tag == "gem" then "gem" else goal.tag)
end

-- How many a goal asks for, and at what Level for a `have` goal that says one.
local function goalCount(goal: any): string
	local count = NumberFormat.commas(goal.count)
	local tier = if goal.tier then (Strings.tiers :: any)[goal.tier] else nil
	local words = Strings.questList
	return if tier
		then Text.fill(words.countTier, { count = count, tier = tier })
		else Text.fill(words.count, { count = count })
end

-- The icons of what a quest unlocks that is new: the layer under, or the Recore while that layer stays shut. One that is
-- done has what it unlocked the last time it was done, which after a Recore is only what the Recore had taken back.
local function rewardIcons(layer: number, quest: any, state: State): { string }
	local recore = Store.recore()
	local unlocks: { any }
	if state ~= "done" then
		unlocks = Progress.newUnlocks(quest, recore.count, Had())
	elseif layer > recore.cleared then
		unlocks = Progress.unlocksOf(quest, recore.count)
	else
		local before = Had()
		before.upgrades = {}
		unlocks = Progress.newUnlocks(quest, recore.count, before)
	end
	local icons = {}
	for _, unlock in unlocks do
		local _, icon = Wording.reward(Wording.rewardKey(unlock))
		table.insert(icons, icon)
	end
	return icons
end

-- Whether each quest of a layer is done, under way or to come.
local function stateOf(layer: number, number: number): State
	local deepest = Store.deepestFloor()
	if layer < deepest then
		return "done"
	end
	local current = Store.quest()
	if number < current then
		return "done"
	end
	return if number == current then "now" else "later"
end

return function(): any
	local layout = if Vide.untrack(Viewport.compact) then COMPACT else REGULAR

	local function step(by: number)
		local layer = math.clamp(Store.questsLayer() + by, 1, Store.deepestFloor())
		Store.questsLayer(layer)
	end

	local function arrow(name: string, by: number, rotation: number): any
		return Pressable({
			Name = name,
			Size = UDim2.fromOffset(layout.arrow, layout.arrow),
			fill = Theme.fills.blue,
			radius = layout.arrow * 0.3,
			lip = 4,
			disabled = function()
				local layer = Store.questsLayer() + by
				return layer < 1 or layer > Store.deepestFloor()
			end,
			onActivated = function()
				step(by)
			end,
			LayoutOrder = if by < 0 then 1 else 3,
			Icon({
				name = "next",
				size = layout.arrow * 0.7,
				Rotation = rotation,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
		})
	end

	local function row(layer: number, number: number, quest: any): any
		local state: State = stateOf(layer, number)
		local order = Store.order()
		-- One goal a quest. It asks for less on a layer cleared before a Recore.
		local goals = { Progress.goalOf(layer, number, Store.recore().cleared) }
		local fill = if state == "now"
			then Theme.fills.gold
			elseif state == "done" then Theme.fills.panelDeep
			else Theme.fills.panel
		local textColor = if state == "done" then Theme.colors.muted else Theme.colors.white
		local children: { any } = {
			New("UIPadding")({
				PaddingLeft = UDim.new(0, layout.gap * 2),
				PaddingRight = UDim.new(0, layout.gap * 2),
			}),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, layout.gap * 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			-- Its number, or a tick once it's done.
			New("Frame")({
				Name = "Number",
				Size = UDim2.fromOffset(layout.badge, layout.badge),
				BackgroundColor3 = Theme.colors.white,
				LayoutOrder = 1,
				Shape.corner(Theme.radius.round),
				Shape.fill(if state == "done" then Theme.fills.green else Theme.fills.panelDeep),
				Shape.outline(Theme.stroke.thin),
				if state == "done"
					then Icon({
						name = "check",
						size = layout.badge * 0.8,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
					})
					else Label({ Text = tostring(number), size = layout.small, Size = UDim2.fromScale(1, 1) }),
			}),
		}
		-- What it asks for: each goal's icon and count.
		for index, goal in goals do
			table.insert(
				children,
				New("Frame")({
					Name = "Goal",
					BackgroundTransparency = 1,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, layout.row - 8),
					LayoutOrder = 1 + index,
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Icon({ name = goalIcon(goal), size = layout.icon, LayoutOrder = 1 }),
					Label({
						Text = goalCount(goal),
						size = layout.text,
						color = textColor,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 2,
					}),
				})
			)
		end
		-- How far along the one under way is.
		if state == "now" and order and not order.ready and not order.recore then
			table.insert(
				children,
				ProgressBar({
					Name = "Progress",
					Size = UDim2.fromOffset(layout.row * 2.6, layout.row * 0.5),
					LayoutOrder = 20,
					textSize = layout.small,
					fill = Theme.fills.green,
					progress = function()
						local now = Store.order()
						return if now then now.progress / math.max(now.goal, 1) else 0
					end,
					text = function()
						local now = Store.order()
						if now == nil then
							return ""
						end
						return Text.fill(Strings.questList.progress, {
							count = NumberFormat.commas(math.min(now.progress, now.goal)),
							target = NumberFormat.commas(now.goal),
						})
					end,
				})
			)
		end
		-- What it unlocks, after an arrow, or the Sparks it pays when that is nothing new.
		table.insert(
			children,
			Icon({
				name = "next",
				size = layout.reward * 0.7,
				LayoutOrder = 30,
				color = textColor,
			})
		)
		local icons = rewardIcons(layer, quest, state)
		for index, icon in icons do
			table.insert(children, Icon({ name = icon, size = layout.reward, LayoutOrder = 30 + index }))
		end
		if #icons == 0 then
			table.insert(
				children,
				New("Frame")({
					Name = "Sparks",
					BackgroundTransparency = 1,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, layout.row - 8),
					LayoutOrder = 31,
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Icon({ name = "sparks", size = layout.reward, LayoutOrder = 1 }),
					Label({
						Text = Text.fill(
							Strings.questList.sparks,
							{ count = NumberFormat.commas(Progress.sparksOf(layer, number)) }
						),
						size = layout.text,
						color = textColor,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 2,
					}),
				})
			)
		end
		return New("Frame")({
			Name = `Quest{number}`,
			LayoutOrder = number,
			Size = UDim2.new(1, 0, 0, layout.row),
			BackgroundColor3 = Theme.colors.white,
			Shape.corner(layout.row * 0.3),
			Shape.fill(fill),
			Shape.outline(Theme.stroke.thin),
			children,
		})
	end

	return New("Frame")({
		Name = "QuestList",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		-- In from the window's edges, so that the rows and the scroll bar stay inside its rounded corners.
		New("UIPadding")({
			PaddingTop = UDim.new(0, layout.top),
			PaddingLeft = UDim.new(0, layout.pad),
			PaddingRight = UDim.new(0, layout.pad),
			PaddingBottom = UDim.new(0, layout.pad),
		}),
		New("UIListLayout")({
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, layout.gap),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		-- The layer, with arrows to the others that are open.
		New("Frame")({
			Name = "Layers",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, layout.head),
			LayoutOrder = 1,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, layout.gap * 3),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			arrow("Back", -1, 180),
			Label({
				Name = "Layer",
				Text = function()
					local layer = Store.questsLayer()
					local words = Strings.layers[layer]
					local name = if words then words.name else ""
					local title = Text.fill(Strings.questList.layer, { layer = layer })
					return Text.fill(Strings.hud.depthGauge.named, { layer = title, name = name })
				end,
				size = layout.text,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
			arrow("On", 1, 0),
		}),
		ScrollBox.View({
			Name = "QuestsBox",
			radius = 0,
			thickness = 8,
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 1, -layout.head - layout.gap),
			-- The rows never swell and can't be selected, so they need no more room than this for their outlines. The
			-- fades are as wide and as high as the room: more would put them over the window's outline at the left, and
			-- over the bottom of the arrows at the top.
			pad = { top = Theme.stroke.thick, right = Theme.stroke.thick, bottom = Theme.stroke.thick },
			bleed = { left = Theme.stroke.thick, top = Theme.stroke.thick, right = Theme.stroke.thick },
			-- The window's own colour where the box's edges are.
			fade = {
				top = Theme.fills.panel.top:Lerp(Theme.fills.panel.bottom, 0.15),
				bottom = Theme.fills.panel.bottom:Lerp(Theme.fills.panel.top, 0.05),
			},
			frame = { Name = "Quests" },
			New("UIListLayout")({
				Padding = UDim.new(0, layout.gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			function()
				local layer = Store.questsLayer()
				-- Redrawn as the quests move on.
				Store.quest()
				Store.order()
				Store.recore()
				local rows = {}
				local quests: { any } = Content.quests[layer] or {}
				for number, quest in quests do
					table.insert(
						rows,
						Vide.untrack(function()
							return row(layer, number, quest)
						end)
					)
				end
				return rows
			end,
		}),
	})
end
