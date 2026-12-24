--!strict
--# selene: allow(mixed_table)
-- The three leaderboards on the Top Level: Deepest Mine, Richest Miner and Rarest Find, for the players in this server.
-- The server sends the rows (see server/play/LeaderboardService); this draws them on the board models, which stand
-- among the Top Level's props in workspace.World. Each board has two flat invisible parts, Screen and Header, and each
-- gets one SurfaceGui on its outward face. Nothing is drawn per frame: the rows are made again only when new ones come.
--
-- A row is its place, the player's headshot, their name, and the figure, with icons before words: a layer badge, cash,
-- or the find's icon. The top row takes the board's colour, and the player's own row has a gold edge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../ui/components/Icon")
local Label = require("../ui/components/Label")
local Leaderboards = require(ReplicatedStorage.Shared.rules.Leaderboards)
local Net = require(ReplicatedStorage.Net)
local New = require("../ui/New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local OverEdge = require("../ui/components/OverEdge")
local Round = require(ReplicatedStorage.Shared.util.Round)
local Shape = require("../ui/components/Shape")
local SimDebugClient = require(script.Parent.Parent.sim.SimDebugClient)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Wording = require("../ui/Wording")

type Row = Leaderboards.Row
type Key = "deepest" | "richest" | "rarest"

local LeaderboardsView = {}

-- How sharp the boards are drawn. The Screen is about 7 by 8 studs.
local PIXELS_PER_STUD = 50
-- Further than this, a board isn't drawn: from across the Top Level it would be too small to read anyway.
local MOST_STUDS = 260
local ROW_GAP = 6
-- The soft glow round a rare find: how far each layer reaches past the well, in pixels, and how see-through it is.
local GLOW_SPREAD = { 16, 10, 4 }
local GLOW_FADE = { 0.86, 0.74, 0.58 }
local CORNER = 12
-- Below this, a UserId is a Studio stand-in, which shows the player's own face.
local STAND_IN = -1000

-- `figure` is how wide the figure at a row's right end may be, in pixels, which the name stops short of.
local STYLE: { [Key]: { icon: string, title: string, accent: Color3, figure: number } } = {
	deepest = {
		icon = "drill",
		title = Strings.social.leaderboards.deepest,
		accent = Color3.fromHex("3DE8D0"),
		figure = 104,
	},
	richest = {
		icon = "coin",
		title = Strings.social.leaderboards.richest,
		accent = Color3.fromHex("FFC931"),
		figure = 132,
	},
	rarest = {
		icon = "gem",
		title = Strings.social.leaderboards.rarest,
		accent = Color3.fromHex("FF5FB8"),
		figure = 56,
	},
}
-- The player's own row keeps its usual fill and gets a gold edge, so that it never looks like a second winner.
local OWN_EDGE = 3
local ROW_COLOR = Color3.fromHex("2A1C5C")
local DARK_TEXT = Theme.colors.ink

local boards = Vide.source({ deepest = {}, richest = {}, rarest = {} } :: { [Key]: { Row } })
-- The board models with SurfaceGuis on them, and how to take those away.
local drawn: { [Model]: () -> () } = {}

-- The face of a flat part that looks out of its model: across its thinnest side, away from a point behind it.
function LeaderboardsView.outwardFace(part: BasePart, middle: Vector3): Enum.NormalId
	local size = part.Size
	local axis: Enum.NormalId, negative: Enum.NormalId, direction: Vector3
	if size.Z <= size.X and size.Z <= size.Y then
		axis, negative, direction = Enum.NormalId.Back, Enum.NormalId.Front, part.CFrame.ZVector
	elseif size.X <= size.Y then
		axis, negative, direction = Enum.NormalId.Right, Enum.NormalId.Left, part.CFrame.XVector
	else
		axis, negative, direction = Enum.NormalId.Top, Enum.NormalId.Bottom, part.CFrame.YVector
	end
	return if (part.Position - middle):Dot(direction) >= 0 then axis else negative
end

local function headshot(user: number): string
	local id = if user <= STAND_IN then Players.LocalPlayer.UserId else user
	return `rbxthumb://type=AvatarHeadShot&id={math.max(id, 1)}&w=150&h=150`
end

-- What a row shows under the name, if anything.
local function detail(key: Key, row: Row): string?
	if key == "deepest" then
		local layer = (Strings.layers :: any)[row.value]
		return if layer then layer.name else nil
	elseif key == "rarest" and row.item then
		local item = Wording.item(row.item)
		local variant = (Strings.variants :: any)[row.variant or ""]
		return if variant
			then Text.fill(Strings.social.leaderboards.find, { variant = variant.name, item = item })
			else item
	end
	return nil
end

local function chip(text: string, color: Color3, height: number, order: number): any
	return New("Frame")({
		Name = "Chip",
		LayoutOrder = order,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = color,
		Shape.corner(Theme.radius.round),
		New("UIPadding")({ PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
		Label({
			Text = text,
			size = height - 6,
			color = DARK_TEXT,
			stroke = 0,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})
end

-- The figure at the right end of a row: icons and numbers.
local function figure(key: Key, row: Row, height: number): { any }
	local parts: { any } = {}
	if key == "deepest" then
		local palette = Theme.layers[row.value] or Theme.layers[1]
		table.insert(
			parts,
			chip(Text.fill(Strings.social.leaderboards.layer, { layer = row.value }), palette.glow, height, 1)
		)
		if row.extra > 0 then
			table.insert(parts, Icon({ name = "recore", size = height, LayoutOrder = 2 }))
			table.insert(
				parts,
				Label({
					LayoutOrder = 3,
					Text = Text.fill(Strings.social.leaderboards.recores, { count = row.extra }),
					size = height - 4,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, height),
				})
			)
		end
	elseif key == "richest" then
		table.insert(parts, Icon({ name = "coin", size = height, LayoutOrder = 1 }))
		table.insert(
			parts,
			Label({
				LayoutOrder = 2,
				-- To two significant figures from $1,000 up, and never more than they have earned: $65K.
				Text = NumberFormat.cash(Round.down(row.value)),
				size = height,
				color = Theme.colors.gold,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, height),
			})
		)
	elseif row.item then
		local mark = Theme.variants[row.variant or ""]
		local well = height + 14
		-- A rare variant glows softly in its colour behind the well, fading outwards, as the find's card does: never a
		-- ring.
		local glow: { any } = {}
		if mark then
			for index, spread in GLOW_SPREAD do
				table.insert(
					glow,
					New("Frame")({
						Name = `Glow{index}`,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						Size = UDim2.new(1, spread, 1, spread),
						BackgroundColor3 = mark.color,
						BackgroundTransparency = GLOW_FADE[index],
						ZIndex = 1,
						Shape.corner(CORNER + spread // 2),
					})
				)
			end
		end
		table.insert(
			parts,
			New("Frame")({
				Name = "Find",
				LayoutOrder = 1,
				Size = UDim2.fromOffset(well, well),
				BackgroundTransparency = 1,
				glow,
				New("Frame")({
					Name = "Well",
					Size = UDim2.fromScale(1, 1),
					BackgroundColor3 = Theme.colors.track,
					ZIndex = 2,
					Shape.corner(CORNER),
					Icon({
						name = row.item,
						size = height + 4,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
					}),
					if mark
						then Icon({
							name = mark.symbol,
							size = 20,
							color = mark.color,
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = UDim2.new(1, -3, 0, 3),
							ZIndex = 3,
							-- A badge on the corner, half over the edge.
							OverEdge.mark(),
						})
						else nil,
				}),
			})
		)
	else
		table.insert(
			parts,
			Label({
				LayoutOrder = 1,
				Text = Strings.social.leaderboards.none,
				size = height,
				color = Theme.colors.muted,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, height),
			})
		)
	end
	return parts
end

local function rowFrame(key: Key, row: Row, order: number, height: number): any
	local style = STYLE[key]
	local own = row.user == Players.LocalPlayer.UserId
	local top = row.place == 1
	local fillColor = if top then style.accent else ROW_COLOR
	local fillTransparency = if top then 0.25 else 0.15
	local sub = detail(key, row)
	local face = height - 12
	return New("Frame")({
		Name = `Row{order}`,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = fillColor,
		BackgroundTransparency = fillTransparency,
		Shape.corner(CORNER),
		if own
			then New("UIStroke")({
				Name = "Own",
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Thickness = OWN_EDGE,
				Color = Theme.colors.gold,
			})
			else nil,
		Label({
			Name = "Place",
			Text = Text.fill(Strings.social.leaderboards.place, { place = row.place }),
			size = 26,
			color = if top then Theme.colors.white else Theme.colors.muted,
			Position = UDim2.fromOffset(4, 0),
			Size = UDim2.new(0, 30, 1, 0),
		}),
		New("ImageLabel")({
			Name = "Face",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 38, 0.5, 0),
			Size = UDim2.fromOffset(face, face),
			BackgroundColor3 = Theme.colors.track,
			Image = headshot(row.user),
			Shape.corner(Theme.radius.round),
		}),
		New("Frame")({
			Name = "Who",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(44 + face, 0),
			Size = UDim2.new(1, -(44 + face + style.figure + 12), 1, 0),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Vertical,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Label({
				Name = "Name",
				LayoutOrder = 1,
				Text = row.name,
				size = 21,
				font = "bodyHeavy",
				color = if own then Theme.colors.gold else Theme.colors.white,
				stroke = 2,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Size = UDim2.new(1, 0, 0, 24),
			}),
			if sub
				then Label({
					Name = "Detail",
					LayoutOrder = 2,
					Text = sub,
					size = 15,
					font = "body",
					color = Theme.colors.muted,
					stroke = 2,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Size = UDim2.new(1, 0, 0, 18),
				})
				else nil,
		}),
		New("Frame")({
			Name = "Figure",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, height),
			BackgroundTransparency = 1,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			figure(key, row, 30),
		}),
	})
end

local function surface(part: BasePart, middle: Vector3): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = `Leaderboard{part.Name}`
	gui.Adornee = part
	gui.Face = LeaderboardsView.outwardFace(part, middle)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS_PER_STUD
	gui.LightInfluence = 0
	gui.MaxDistance = MOST_STUDS
	gui.ResetOnSpawn = false
	-- clip: the board's padding is wider than the outlines on it.
	gui.ClipsDescendants = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	return gui
end

-- Puts its two SurfaceGuis on a board model.
local function draw(model: Model, key: Key)
	if drawn[model] then
		return
	end
	local screen = model:FindFirstChild(Leaderboards.SCREEN)
	local header = model:FindFirstChild(Leaderboards.HEADER)
	if not (screen and screen:IsA("BasePart") and header and header:IsA("BasePart")) then
		return
	end
	local style = STYLE[key]
	-- The board's pivot is at its foot, behind both faces.
	local middle = model:GetPivot().Position
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local headGui = surface(header, middle)
	local stopHeader = Vide.mount(function()
		return New("Frame")({
			Name = "Title",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Icon({ name = style.icon, size = 48, LayoutOrder = 1 }),
			Label({
				LayoutOrder = 2,
				Text = style.title,
				size = 40,
				gradient = { top = Theme.colors.white, bottom = style.accent },
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
			}),
		})
	end, headGui)
	headGui.Parent = playerGui

	local screenGui = surface(screen, middle)
	local rows = Leaderboards.MOST_ROWS
	local high = screen.Size.Y * PIXELS_PER_STUD
	local rowHeight = math.floor((high - 16 - ROW_GAP * (rows - 1)) / rows)
	local stopScreen = Vide.mount(function()
		return New("Frame")({
			Name = "List",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			New("UIPadding")({
				PaddingTop = UDim.new(0, 8),
				PaddingBottom = UDim.new(0, 8),
				PaddingLeft = UDim.new(0, 8),
				PaddingRight = UDim.new(0, 8),
			}),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Vertical,
				Padding = UDim.new(0, ROW_GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			function()
				local list = boards()[key]
				local frames = {}
				for index, row in list do
					table.insert(frames, rowFrame(key, row, index, rowHeight))
				end
				return frames
			end,
		})
	end, screenGui)
	screenGui.Parent = playerGui

	local function remove()
		if drawn[model] == nil then
			return
		end
		drawn[model] = nil
		stopHeader()
		stopScreen()
		headGui:Destroy()
		screenGui:Destroy()
	end
	drawn[model] = remove
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			remove()
		end
	end)
end

local KEYS: { [string]: Key } = {}
for _, board in Leaderboards.BOARDS do
	KEYS[board.model] = board.key :: Key
end

-- A board model, or one of its parts, has turned up.
local function noticed(thing: Instance)
	local model = if thing:IsA("Model") then thing else thing.Parent
	if model and model:IsA("Model") and KEYS[model.Name] then
		draw(model, KEYS[model.Name])
	end
end

local function watch(world: Instance)
	for _, thing in world:GetDescendants() do
		if thing:IsA("Model") then
			noticed(thing)
		end
	end
	world.DescendantAdded:Connect(noticed)
end

function LeaderboardsView.start()
	Net.Leaderboards.on(function(message: any)
		boards({ deepest = message.deepest, richest = message.richest, rarest = message.rarest })
	end)
	task.spawn(function()
		watch(workspace:WaitForChild("World"))
	end)
	-- For Studio tests: the rows on each board, and which boards are drawn.
	SimDebugClient.add("leaderboards", function()
		local shown = {}
		for model in drawn do
			table.insert(shown, model.Name)
		end
		table.sort(shown)
		local now = boards()
		return {
			drawn = shown,
			deepest = table.clone(now["deepest" :: Key]),
			richest = table.clone(now["richest" :: Key]),
			rarest = table.clone(now["rarest" :: Key]),
		}
	end)
end

return LeaderboardsView
