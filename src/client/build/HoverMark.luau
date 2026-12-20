--!strict
-- The square round what the inspect card is about: four still bars of light round a building's cells, in the look of
-- build mode's square round the spot to build on, or a small one round an item on a belt that moves along with it. So
-- which thing the card is about is plain without reading it. Drawn in the same frame as the pointer arrives. A
-- building also gets a soft glow of the same gold over itself, so the highlight still shows when something in front
-- hides the square on the floor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Parent.factory.Colors)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- Round a rectangle of cells: `x` and `z` are its north-west cell.
export type Cells = { plotIndex: number, floor: number, x: number, z: number, width: number, depth: number }

local HoverMark = {}

local COLOR = Colors.of("#ffd64a")
local CELL = WorldConfig.CELL
-- How far out from the cells the bars go, how thick they are, and how high over the floor they float.
local MARGIN = 0.6
local THICK = 0.3
local LIFT = 0.25
-- Round an item: how wide the square is, and how far over the item's middle it floats, to clear a Belt's rails.
local ITEM_STUDS = 3
local ITEM_LIFT = 0.25
local TRANSPARENCY = 0.15

-- How see-through the glow over a building is.
local GLOW = 0.72

local bars: { Part } = {}
local folder: Folder? = nil
local glow: Highlight? = nil

local function glowOn(model: Model?)
	if model == nil then
		if glow then
			glow.Adornee = nil
			glow.Enabled = false
		end
		return
	end
	local made: Highlight
	if glow then
		made = glow
	else
		made = Instance.new("Highlight")
		made.Name = "HoverGlow"
		made.FillColor = COLOR
		made.FillTransparency = GLOW
		made.OutlineTransparency = 1
		made.DepthMode = Enum.HighlightDepthMode.Occluded
		made.Parent = folder
		glow = made
	end
	made.Adornee = model
	made.Enabled = true
end

local function ready(): { Part }
	if folder == nil then
		local made = Instance.new("Folder")
		made.Name = "HoverMark"
		made.Parent = workspace
		folder = made
		for i = 1, 4 do
			local bar = Pieces.block(Vector3.one, COLOR, Enum.Material.Neon)
			bar.Name = "HoverMark"
			bar.Transparency = TRANSPARENCY
			bars[i] = bar
		end
	end
	return bars
end

-- Four bars round a rectangle `across` by `deep` studs, with `middle` at its middle.
local function frame(middle: CFrame, across: number, deep: number, thick: number)
	local parts = ready()
	for side, bar in parts do
		local alongX = side % 2 == 1
		local length = (if alongX then across else deep) + thick
		local reach = (if alongX then deep else across) / 2
		local sign = if side <= 2 then -1 else 1
		bar.Size = Vector3.new(length, thick, thick)
		local offset = if alongX
			then CFrame.new(0, 0, sign * reach)
			else CFrame.new(sign * reach, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
		bar.CFrame = middle * offset
		bar.Parent = folder
	end
end

-- `model`, when given, is the building's own model, which gets the glow.
function HoverMark.cells(cells: Cells, model: Model?)
	local middle = WorldConfig.cellToWorld(
		cells.plotIndex,
		cells.floor,
		cells.x + (cells.width - 1) / 2,
		cells.z + (cells.depth - 1) / 2
	) * CFrame.new(0, LIFT, 0)
	frame(middle, cells.width * CELL + MARGIN, cells.depth * CELL + MARGIN, THICK)
	glowOn(model)
end

function HoverMark.item(at: Vector3)
	frame(CFrame.new(at + Vector3.yAxis * ITEM_LIFT), ITEM_STUDS, ITEM_STUDS, THICK)
	glowOn(nil)
end

function HoverMark.hide()
	for _, bar in bars do
		bar.Parent = nil
	end
	glowOn(nil)
end

return HoverMark
