--!strict
-- Makes the player's own character stand out from the Drills, machines and ore nodes round it on every layer: a white
-- outline and a faint white wash over its whole shape, and a pool of light on the floor under its feet, in colours no layer, machine or ore
-- uses. Only the parts of it in sight are outlined, so it never shows through walls. Other players who are hitting the
-- Giant Geode with it are outlined in the Geode's pink instead: see Crew.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Standout = {}

local OUTLINE = Color3.fromHex("#ffffff")
local RING = Color3.fromHex("#ffffff")
-- How see-through the outline is: a little, so it reads as light round the shape rather than a drawn line.
local OUTLINE_SEEN = 0.15
-- A faint white wash over it too, so it looks lit against the darker and busier layers.
local FILL_SEEN = 0.8
-- The ring under the feet: across, thick, and how see-through, breathing slowly between the two.
local RING_STUDS = 4.2
local RING_THICK = 0.08
local RING_SEEN = { 0.35, 0.6 }
local RING_SECONDS = 1.6
-- How far down from the root the floor is looked for, and how far over it the ring sits so it never flickers.
local FLOOR_REACH = 6
local RING_LIFT = 0.06

local outline: Highlight? = nil
local ring: BasePart? = nil
local rays = RaycastParams.new()
rays.FilterType = Enum.RaycastFilterType.Exclude
rays.RespectCanCollide = true

local function newRing(): BasePart
	local made = Instance.new("Part")
	made.Name = "YouRing"
	made.Shape = Enum.PartType.Cylinder
	made.Material = Enum.Material.Neon
	made.Color = RING
	made.Anchored = true
	made.CanCollide = false
	made.CanQuery = false
	made.CanTouch = false
	made.CastShadow = false
	made.Size = Vector3.new(RING_THICK, RING_STUDS, RING_STUDS)
	made.Transparency = 1
	return made
end

local function dress(character: Model)
	local made = outline or Instance.new("Highlight")
	made.Name = "YouOutline"
	made.FillColor = OUTLINE
	made.FillTransparency = FILL_SEEN
	made.OutlineColor = OUTLINE
	made.OutlineTransparency = OUTLINE_SEEN
	made.DepthMode = Enum.HighlightDepthMode.Occluded
	made.Adornee = character
	made.Parent = character
	outline = made
	-- Beside the character rather than in it, so it is never part of the character's body.
	local made2 = ring or newRing()
	ring = made2
	made2.Parent = workspace.CurrentCamera
	rays.FilterDescendantsInstances = { character }
end

-- Keeps the ring on the floor under the character, or out of sight while it is in the air.
local function frame()
	local shown = ring
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if shown == nil or root == nil then
		return
	end
	local hit = workspace:Raycast(root.Position, Vector3.yAxis * -FLOOR_REACH, rays)
	if hit == nil then
		shown.Transparency = 1
		return
	end
	local wave = math.sin(os.clock() / RING_SECONDS * math.pi * 2)
	local beat = if GuiService.ReducedMotionEnabled then 0.5 else 0.5 + 0.5 * wave
	shown.Transparency = RING_SEEN[1] + (RING_SEEN[2] - RING_SEEN[1]) * beat
	shown.CFrame = CFrame.new(hit.Position + Vector3.yAxis * RING_LIFT) * CFrame.Angles(0, 0, math.pi / 2)
end

function Standout.start()
	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(dress)
	if player.Character then
		dress(player.Character)
	end
	RunService.PreRender:Connect(frame)
end

-- What is shown, for tests.
function Standout.state(): any
	return {
		outlined = outline ~= nil and outline.Parent ~= nil and outline.Adornee == Players.LocalPlayer.Character,
		ring = ring ~= nil and ring.Parent ~= nil and ring.Transparency < 1,
	}
end

return Standout
