--!strict
-- Marks on things in the world worth walking over to: a crown model whose ring turns on the ground and whose jewels bob
-- over the top, a light, sparkles, and a word over it all that shows through walls. Each kind keeps its own few and
-- moves them around.
--   local marks = Marks.pool("HyperVein", Visuals.veinCrown, color, text, 6)
--   local mark = marks:take()   mark:tint(oreColor)   mark:place(foot, clock)   marks:give(mark)

local Comfort = require("../state/Comfort")
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Theme = require("../ui/Theme")
local WorldLabels = require("../ui/WorldLabels")

-- How a crown moves: its model, how fast its ring turns in turns a second, and how long one bob takes.
export type Art = { model: string, spin: number, bobSeconds: number }

export type Mark = {
	folder: Folder,
	parts: { BasePart },
	pieces: { Pieces.Piece },
	light: PointLight,
	label: TextLabel,
	sparkles: ParticleEmitter,
	art: Art,
	tint: (self: Mark, color: Color3) -> (),
	place: (self: Mark, foot: Vector3, clock: number) -> (),
}

export type Pool = {
	take: (self: Pool) -> Mark,
	give: (self: Pool, mark: Mark) -> (),
	-- How many have been made, for the counts of parts.
	made: number,
}

-- The word shows within this many studs.
local LABEL_STUDS = 260

local Marks = {}

local root: Folder? = nil

local function parentOf(): Folder
	if root == nil then
		local folder = Instance.new("Folder")
		folder.Name = "Marks"
		folder.Parent = workspace
		root = folder
	end
	return root :: Folder
end

local function bobOf(piece: Pieces.Piece): (Vector3, number, number)
	local part = piece.part
	local axis = part:GetAttribute("BobAxis") :: Vector3? or Vector3.yAxis
	local low = part:GetAttribute("BobMin") :: number? or 0
	local high = part:GetAttribute("BobMax") :: number? or 0
	return axis, low, high
end

-- Stands it with its foot at `foot`. The ring turns about its own middle, and the crown, its glow and its jewels bob
-- together, as the Bob piece says.
local function place(self: Mark, foot: Vector3, clock: number)
	local still = Comfort.still()
	local beat = if still then 0.5 else 0.5 + 0.5 * math.sin(clock * 7)
	local at = CFrame.new(foot)
	local turn = if still then 0 else clock * self.art.spin * 2 * math.pi
	local lift = Vector3.zero
	for _, piece in self.pieces do
		if piece.role == "Bob" then
			local axis, low, high = bobOf(piece)
			local wave = if still then 0.5 else 0.5 + 0.5 * math.sin(clock / self.art.bobSeconds * 2 * math.pi)
			lift = axis * (low + (high - low) * wave)
		end
	end
	local frames = table.create(#self.parts)
	for index, piece in self.pieces do
		if piece.role == "Spin" then
			local pivot = piece.offset * piece.part.PivotOffset
			local axis = piece.part:GetAttribute("SpinAxis") :: Vector3? or Vector3.yAxis
			frames[index] = at * pivot * CFrame.fromAxisAngle(axis, turn) * piece.part.PivotOffset:Inverse()
		elseif piece.role == "Body" then
			frames[index] = at * piece.offset
		else
			frames[index] = at * piece.offset + lift
		end
	end
	workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	self.light.Brightness = 2 + 3 * beat
	local attachment = self.sparkles.Parent :: Attachment
	attachment.WorldPosition = foot + Vector3.yAxis * 2
end

local function tint(self: Mark, color: Color3)
	for index, piece in self.pieces do
		if piece.role == "Tint" then
			self.parts[index].Color = color
		end
	end
end

local function newMark(name: string, art: Art, color: Color3, text: string): Mark
	local folder = Instance.new("Folder")
	folder.Name = name
	local pieces = Pieces.of(art.model)
	local parts: { BasePart } = {}
	local top: BasePart? = nil
	for index, piece in pieces do
		local part = piece.part:Clone()
		Pieces.still(part, part.Color, part.Material)
		part.Parent = folder
		parts[index] = part
		if piece.role == "Bob" then
			top = part
		end
	end
	local high = top or parts[1]

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 18
	light.Parent = high

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(220, 40)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = LABEL_STUDS
	billboard.Adornee = high
	billboard.Parent = folder
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.fonts.display
	label.TextScaled = true
	label.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.45)
	label.Text = text
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.ink
	stroke.Thickness = 3
	stroke.Parent = label
	label.Parent = billboard
	-- Not drawn under the cash or the HUD's top strip.
	WorldLabels.keepClear(billboard)

	local host = Instance.new("Attachment")
	host.Parent = workspace.Terrain
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Lifetime = NumberRange.new(0.6, 1)
	sparkles.Speed = NumberRange.new(4, 9)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Acceleration = Vector3.new(0, 6, 0)
	sparkles.Rate = 10
	sparkles.Parent = host

	local mark = {
		folder = folder,
		parts = parts,
		pieces = pieces,
		light = light,
		label = label,
		sparkles = sparkles,
		art = art,
		tint = tint,
		place = place,
	}
	return mark :: Mark
end

local function hide(mark: Mark)
	mark.folder.Parent = nil
	mark.sparkles.Enabled = false
end

-- A pool of marks of one model and colour, with the same word on each, which makes no more than `most`.
function Marks.pool(name: string, art: Art, color: Color3, text: string, most: number): Pool
	local spare: { Mark } = {}
	local pool = { made = 0 }
	function pool.take(self: Pool): Mark
		local mark = table.remove(spare)
		if mark == nil then
			assert(self.made < most, `Too many {name} marks`)
			self.made += 1
			mark = newMark(name, art, color, text)
		end
		local taken = mark :: Mark
		taken.folder.Parent = parentOf()
		taken.sparkles.Enabled = true
		return taken
	end
	function pool.give(_self: Pool, mark: Mark)
		hide(mark)
		table.insert(spare, mark)
	end
	return pool :: any
end

return Marks
