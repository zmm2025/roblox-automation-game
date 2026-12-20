--!strict
-- The rollers and the flared castings are part of the machine mesh. Only their
-- moving shutters and independently lit direction inserts need separate parts.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Colors)
local Layout = require(script.Parent.Layout)
local Openings = require(script.Parent.Openings)
local Pieces = require(script.Parent.Pieces)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

export type Made = { part: BasePart, offset: CFrame }

local Mouths = {}
Mouths.TAKE = Colors.of(Visuals.openings.take)
Mouths.GIVE = Colors.of(Visuals.openings.give)
Mouths.ATTRIBUTE = "Opening"
-- A way out that nothing takes from. It is shut outside build mode, so a working machine never looks like it is
-- missing a Belt, and open in it, as a place a Belt could go. See SpareOutlets.
Mouths.SPARE = "SpareOutlet"

local CELL = WorldConfig.CELL
local LIT = Colors.scale(Colors.of(Visuals.openings.lit), 0.85)
local QUIET = Colors.of(Visuals.openings.quiet)
local AMBER = Colors.glow(Visuals.openings.give)

local function light(part: BasePart, on: boolean)
	part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Color = if on then LIT else QUIET
end

-- Each insert has its origin at the middle of the grid edge, looking out. `sent` has the ways out that something takes
-- from (see Layout.sent); without it, every way out counts as used.
function Mouths.build(
	openings: { Openings.Opening },
	width: number,
	depth: number,
	fed: { [string]: boolean }?,
	loud: boolean?,
	sent: { [string]: boolean }?
): { Made }
	local list: { Made } = {}
	for _, opening in openings do
		local slot = Layout.slot(opening)
		local edge = CFrame.new((opening.x + 0.5 - width / 2) * CELL, 0, (opening.z + 0.5 - depth / 2) * CELL)
			* CFrame.Angles(0, -opening.dir * math.pi / 2, 0)
			* CFrame.new(0, 0, -CELL / 2)
		local function insert(asset: string, name: string): BasePart
			local piece = Pieces.of(asset)[1]
			local part = piece.part:Clone()
			part.Name = name
			part.CastShadow = false
			part:SetAttribute(Mouths.ATTRIBUTE, true)
			part:SetAttribute("OpeningSlot", slot)
			table.insert(list, { part = part, offset = edge * piece.offset })
			return part
		end
		if opening.way == "in" then
			local lamp = insert(Visuals.openings.hopper, "HopperLight")
			local isFed = fed ~= nil and fed[slot] == true
			lamp:SetAttribute("OpeningFed", isFed)
			light(lamp, loud == true or isFed)
		else
			local lamp = insert(Visuals.openings.outfeed, "OutfeedLight")
			lamp.Color = AMBER
			lamp.Material = Enum.Material.Neon
			insert(Visuals.openings.shutter, "OutfeedShutter").Transparency = 1
			if sent ~= nil and not sent[slot] then
				CollectionService:AddTag(lamp, Mouths.SPARE)
			end
		end
	end
	return list
end

function Mouths.of(
	typeId: string,
	rot: number,
	width: number,
	depth: number,
	fed: { [string]: boolean }?,
	sent: { [string]: boolean }?
): { Made }
	return Mouths.build(Openings.of(typeId, rot), width, depth, fed, nil, sent)
end

-- Build mode can expose a spare outlet independently of its neighbours.
function Mouths.setOpen(model: Model, slot: string, open: boolean)
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute("OpeningSlot") == slot then
			if part.Name == "OutfeedShutter" then
				part.Transparency = if open then 1 else 0
			elseif part.Name == "OutfeedLight" then
				part.Transparency = if open then 0 else 1
			end
		end
	end
end

function Mouths.wake(model: Model, isAwake: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute("OpeningFed") ~= nil then
			light(part, isAwake or part:GetAttribute("OpeningFed") == true)
		end
	end
end

return Mouths
