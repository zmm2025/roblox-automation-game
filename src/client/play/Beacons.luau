--!strict
-- Marks on things in the world worth walking over to: a bobbing arrow, a ring of light that pulses on the ground, a
-- light, and a word over it all that shows through walls. Each kind keeps its own few and moves them around.
--   local marks = Beacons.pool("Vein", color, 6)
--   local mark = marks:take()   mark:place(position, studs, clock)   marks:give(mark)

local GuiService = game:GetService("GuiService")

local Pieces = require(script.Parent.Parent.factory.Pieces)
local Theme = require("../ui/Theme")

export type Mark = {
	folder: Folder,
	arrow: { { part: BasePart, offset: CFrame } },
	ring: Part,
	light: PointLight,
	label: TextLabel,
	sparkles: ParticleEmitter,
	place: (self: Mark, position: Vector3, studs: number, clock: number) -> (),
}

export type Pool = {
	take: (self: Pool) -> Mark,
	give: (self: Pool, mark: Mark) -> (),
	-- How many have been made, for the counts of parts.
	made: number,
}

local ARROW_STUDS = 4
local BOB_STUDS, BOB_SECONDS = 1.2, 0.7
-- The arrow is this high over the top of what it marks.
local ARROW_OVER = 3
-- The word shows within this many studs.
local LABEL_STUDS = 260

local HIDDEN = CFrame.new(0, 10_000, 0)

local Beacons = {}

local root: Folder? = nil

local function parentOf(): Folder
	if root == nil then
		local folder = Instance.new("Folder")
		folder.Name = "Beacons"
		folder.Parent = workspace
		root = folder
	end
	return root :: Folder
end

local function place(self: Mark, position: Vector3, studs: number, clock: number)
	local still = GuiService.ReducedMotionEnabled
	local beat = if still then 0.5 else 0.5 + 0.5 * math.sin(clock * 7)
	local bob = if still then 0.5 else math.abs(math.sin(clock / BOB_SECONDS * math.pi))
	local camera = workspace.CurrentCamera
	local tip = position + Vector3.yAxis * (studs / 2 + ARROW_OVER + BOB_STUDS * bob)
	local toCamera = if camera then (camera.CFrame.Position - tip) * Vector3.new(1, 0, 1) else Vector3.zero
	local frame = if toCamera.Magnitude > 0.1 then CFrame.lookAt(tip, tip + toCamera) else CFrame.new(tip)
	for _, piece in self.arrow do
		piece.part.CFrame = frame * piece.offset
	end
	local across = studs + 2 + beat * 2
	local ground = position - Vector3.yAxis * (studs / 2 - 0.2)
	self.ring.Size = Vector3.new(0.2, across, across)
	self.ring.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.pi / 2)
	self.ring.Transparency = 0.25 + 0.35 * beat
	self.light.Brightness = 2 + 3 * beat
	local attachment = self.sparkles.Parent :: Attachment
	attachment.WorldPosition = position
end

local function newMark(name: string, color: Color3, text: string): Mark
	local folder = Instance.new("Folder")
	folder.Name = name
	local arrow = {}
	local head = ARROW_STUDS * 0.5
	local shaft = Pieces.block(Vector3.new(head * 0.9, ARROW_STUDS - head, 0.9), color, Enum.Material.Neon)
	shaft.Parent = folder
	table.insert(arrow, { part = shaft :: BasePart, offset = CFrame.new(0, head + (ARROW_STUDS - head) / 2, 0) })
	for _, side in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		Pieces.still(wedge, color, Enum.Material.Neon)
		wedge.Size = Vector3.new(0.9, head, head)
		wedge.Parent = folder
		table.insert(arrow, {
			part = wedge :: BasePart,
			offset = CFrame.new(side * head / 2, head / 2, 0)
				* CFrame.Angles(0, side * math.pi / 2, 0)
				* CFrame.Angles(0, 0, math.pi),
		})
	end

	local ring = Pieces.block(Vector3.one, color, Enum.Material.Neon)
	ring.Shape = Enum.PartType.Cylinder
	ring.Parent = folder

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 18
	light.Parent = ring

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(220, 40)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, ARROW_STUDS + 1.5, 0)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = LABEL_STUDS
	billboard.Adornee = shaft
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
		arrow = arrow,
		ring = ring,
		light = light,
		label = label,
		sparkles = sparkles,
		place = place,
	}
	return mark :: Mark
end

local function hide(mark: Mark)
	for _, piece in mark.arrow do
		piece.part.CFrame = HIDDEN
	end
	mark.ring.CFrame = HIDDEN
	mark.folder.Parent = nil
	mark.sparkles.Enabled = false
end

-- A pool of marks of one colour, with the same word on each, which makes no more than `most`.
function Beacons.pool(name: string, color: Color3, text: string, most: number): Pool
	local spare: { Mark } = {}
	local pool = { made = 0 }
	function pool.take(self: Pool): Mark
		local mark = table.remove(spare)
		if mark == nil then
			assert(self.made < most, `Too many {name} marks`)
			self.made += 1
			mark = newMark(name, color, text)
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

return Beacons
