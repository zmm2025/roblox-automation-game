--!strict
-- In build mode, a number from 1 to 8 floats over every Tube Launcher and Tube Catcher on the player's plot: its
-- channel, on a dot of the channel's colour, so that pairs can be matched without telling colours apart. While a tube
-- is picked, the tubes of its channel stand out and the rest fade. The tags are kept for next time.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingModel = require(script.Parent.Parent.factory.BuildingModel)
local Colors = require(script.Parent.Parent.factory.Colors)
local Icons = require(ReplicatedStorage.Shared.Icons)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local LanePath = require(script.Parent.Parent.factory.LanePath)
local Preview = require(script.Parent.Preview)
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local ChannelTags = {}

-- How far over the top of a tube's glass the tag floats, how big it is in studs, and how far away it can be seen.
local LIFT = 0.8
local STUDS = 2.4
local PICKED_STUDS = 3.2
local RANGE = 140
-- How faded the tags of other channels are while a tube is picked.
local FADED = 0.6

-- How far over the top of a tube's glass the tags reach, at their biggest. Links' markers go over this.
ChannelTags.TOP = LIFT + PICKED_STUDS

-- Each tag floats over an attachment at the middle of its tube, on the floor.
type Tag = { gui: BillboardGui, anchor: Attachment, dot: ImageLabel, number: TextLabel, stroke: UIStroke }

local folder: Folder? = nil
local tags: { Tag } = {}
local shown = 0
-- What is shown now, so that nothing changes when it's the same.
local shownKey = ""

local function isTube(typeId: string): boolean
	local kind = Kinds.of[typeId]
	return kind == "tube_in" or kind == "tube_out"
end

local function tagAt(index: number): Tag
	local found = tags[index]
	if found then
		return found
	end
	if folder == nil then
		local made = Instance.new("Folder")
		made.Name = "ChannelTags"
		made.Parent = workspace
		folder = made
	end
	local anchor = Instance.new("Attachment")
	anchor.Name = "ChannelTag"
	anchor.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "ChannelTag"
	gui.LightInfluence = 0
	gui.MaxDistance = RANGE
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Adornee = anchor

	local art = Icons.get("cargo_channel_dot")
	local dot = Instance.new("ImageLabel")
	dot.Name = "Dot"
	dot.BackgroundTransparency = 1
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = Icons.centred("cargo_channel_dot", 1)
	dot.Size = UDim2.fromScale(1, 1)
	dot.Image = art.Image
	dot.ImageRectOffset = art.ImageRectOffset
	dot.ImageRectSize = art.ImageRectSize
	dot.ScaleType = Enum.ScaleType.Fit
	dot.Parent = gui

	local number = Instance.new("TextLabel")
	number.Name = "Number"
	number.BackgroundTransparency = 1
	number.AnchorPoint = Vector2.new(0.5, 0.5)
	number.Position = UDim2.fromScale(0.5, 0.5)
	number.Size = UDim2.fromScale(0.8, 0.8)
	number.FontFace = Theme.fonts.display
	number.TextScaled = true
	number.TextColor3 = Color3.new(1, 1, 1)
	number.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.ink
	stroke.Thickness = 2.5
	stroke.Parent = number

	gui.Parent = folder
	local made: Tag = { gui = gui, anchor = anchor, dot = dot, number = number, stroke = stroke }
	tags[index] = made
	return made
end

function ChannelTags.hide()
	for index = 1, shown do
		tags[index].gui.Enabled = false
	end
	shown = 0
	shownKey = ""
end

-- Tags every tube on the preview's plot with its channel. `picked` is the channel of the picked tube, if one is.
function ChannelTags.show(preview: Preview.Preview, picked: number?)
	local found: { Preview.Building } = {}
	preview:each(function(building)
		if isTube(building.typeId) then
			table.insert(found, building)
		end
	end)
	table.sort(found, function(a, b)
		return a.id < b.id
	end)
	local key = `{preview.plotIndex} {picked or 0}`
	for _, building in found do
		key ..= ` {building.id}:{building.config}:{building.floor}:{building.x}:{building.z}`
	end
	if key == shownKey then
		return
	end
	ChannelTags.hide()
	shownKey = key
	for index, building in found do
		local channel = Settings.channel(building.config)
		local origin = BuildingModel.origin(
			preview.plotIndex,
			building.typeId,
			building.floor,
			building.x,
			building.z,
			building.rot
		)
		local isPicked = picked == channel
		local faded = picked ~= nil and not isPicked
		local size = if isPicked then PICKED_STUDS else STUDS
		local tag = tagAt(index)
		tag.gui.Size = UDim2.fromScale(size, size)
		tag.gui.StudsOffsetWorldSpace = Vector3.yAxis * (LanePath.TUBE_CAP + LIFT + size / 2)
		tag.dot.ImageColor3 = Colors.of(Visuals.channels[channel])
		tag.dot.ImageTransparency = if faded then FADED else 0
		tag.number.Text = Text.fill(Strings.build.config.channelNumber, { number = channel })
		tag.number.TextTransparency = if faded then FADED else 0
		tag.stroke.Transparency = if faded then FADED else 0
		tag.anchor.WorldCFrame = origin
		tag.gui.Enabled = true
	end
	shown = #found
end

return ChannelTags
