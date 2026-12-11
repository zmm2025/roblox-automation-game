--!strict
-- While a Cargo Tube is picked, marks every other tube on the plot with its colour, so the player can see where its
-- items go. The markers are kept for next time.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingModel = require(script.Parent.Parent.factory.BuildingModel)
local Colors = require(script.Parent.Parent.factory.Colors)
local ChannelTags = require(script.Parent.ChannelTags)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local LanePath = require(script.Parent.Parent.factory.LanePath)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Preview = require(script.Parent.Preview)
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local Links = {}

local HIDDEN = CFrame.new(0, 10_000, 0)
-- How high over a tube the marker floats, and its size. Its beam comes up from over the tube's channel number.
local BEAM_FROM = LanePath.TUBE_CAP + ChannelTags.TOP + 0.3
local HEIGHT = BEAM_FROM + 4
local SIZE = Vector3.new(1.8, 1.8, 1.8)
local BEAM = Vector3.new(0.35, HEIGHT - BEAM_FROM, 0.35)

type Marker = { gem: BasePart, beam: BasePart }

local folder: Folder? = nil
local markers: { Marker } = {}
local shown = 0
-- What is shown now, so that nothing moves when it's the same.
local shownKey = ""

local function isTube(typeId: string): boolean
	local kind = Kinds.of[typeId]
	return kind == "tube_in" or kind == "tube_out"
end

local function markerAt(index: number): Marker
	local marker = markers[index]
	if marker == nil then
		if folder == nil then
			local made = Instance.new("Folder")
			made.Name = "TubeLinks"
			made.Parent = workspace
			folder = made
		end
		local gem = Pieces.block(SIZE, Color3.new(1, 1, 1), Enum.Material.Neon)
		gem.Name = "Link"
		gem.Parent = folder
		local beam = Pieces.block(BEAM, Color3.new(1, 1, 1), Enum.Material.Neon)
		beam.Name = "LinkBeam"
		beam.Transparency = 0.4
		beam.Parent = folder
		marker = { gem = gem, beam = beam }
		markers[index] = marker
	end
	return marker
end

function Links.hide()
	for index = 1, shown do
		local marker = markers[index]
		marker.gem.CFrame = HIDDEN
		marker.beam.CFrame = HIDDEN
	end
	shown = 0
	shownKey = ""
end

-- Marks the tubes that share the colour of `picked`, picked one included. Returns how many others there are, or 0 for
-- something that isn't a tube.
function Links.show(preview: Preview.Preview, picked: Preview.Building): number
	if not isTube(picked.typeId) then
		Links.hide()
		return 0
	end
	local channel = Settings.channel(picked.config)
	local found: { Preview.Building } = {}
	preview:each(function(building)
		if isTube(building.typeId) and Settings.channel(building.config) == channel then
			table.insert(found, building)
		end
	end)
	table.sort(found, function(a, b)
		return a.id < b.id
	end)
	local key = `{preview.plotIndex} {channel}`
	for _, building in found do
		key ..= ` {building.id}:{building.floor}:{building.x}:{building.z}`
	end
	if key ~= shownKey then
		Links.hide()
		shownKey = key
		local color = Colors.glow(Visuals.channels[channel])
		for index, building in found do
			local origin = BuildingModel.origin(
				preview.plotIndex,
				building.typeId,
				building.floor,
				building.x,
				building.z,
				building.rot
			)
			local marker = markerAt(index)
			marker.gem.Color = color
			marker.beam.Color = color
			marker.gem.CFrame = origin * CFrame.new(0, HEIGHT, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35.26))
			marker.beam.CFrame = origin * CFrame.new(0, BEAM_FROM + BEAM.Y / 2, 0)
		end
		shown = #found
	end
	return #found - 1
end

return Links
