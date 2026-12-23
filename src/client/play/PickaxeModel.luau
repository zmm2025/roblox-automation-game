--!strict
-- The pickaxe in every player's hand, and the swing. Both are only on this client: the server just counts other
-- players' swings in an attribute.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local FrameProbe = require("../FrameProbe")

type Holder = {
	character: Model,
	-- The joints that a swing turns: the shoulder, and the waist of a character that has one.
	shoulder: any,
	waist: any?,
	swungAt: number,
}

local PickaxeModel = {}

-- MiningService's.
local SWINGS = "PickaxeSwings"

local MODEL = "pickaxe"
local SCALE = 0.85
-- From the hand's grip to the handle, with the points of the head fore and aft.
local GRIP = CFrame.new(0, -0.35, 0) * CFrame.Angles(0, math.rad(90), 0)

local SWING_SECONDS = Content.handTools.pickaxe.cooldownSeconds * 0.95
-- How far through a swing the arm is all the way up, and the pickaxe lands.
local UP, DOWN = 0.36, 0.52
local UP_RADIANS, DOWN_RADIANS = math.rad(165), math.rad(35)
local LEAN_UP, LEAN_DOWN = math.rad(10), math.rad(-22)

-- Between swings the arm holds the pickaxe a little forward, and keeps only this much of the arm swing that walking and
-- running give it, so the pickaxe doesn't flick back and forth with every stride.
local CARRY = CFrame.Angles(math.rad(22), 0, 0)
local STRIDE_KEPT = 0.2

-- How long after a swing starts the pickaxe lands.
PickaxeModel.CONTACT_SECONDS = SWING_SECONDS * DOWN

local holders: { [Player]: Holder } = {}

local function find(character: Model, part: string, joint: string): any
	local found = character:FindFirstChild(part)
	local instance = found and found:FindFirstChild(joint)
	return if instance and (instance:IsA("Motor6D") or instance:IsA("AnimationConstraint")) then instance else nil
end

local function giveTo(player: Player, character: Model)
	local hand = character:WaitForChild("RightHand", 5) or character:FindFirstChild("Right Arm")
	local grip = hand and hand:WaitForChild("RightGripAttachment", 5)
	local shoulder = find(character, "RightUpperArm", "RightShoulder") or find(character, "Torso", "Right Shoulder")
	if not (hand and hand:IsA("BasePart") and grip and grip:IsA("Attachment")) or player.Character ~= character then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Pickaxe"
	for _, piece in Pieces.of(MODEL) do
		local part = piece.part:Clone()
		part.Size *= SCALE
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		local offset = CFrame.new(piece.offset.Position * SCALE) * piece.offset.Rotation
		local weld = Instance.new("Weld")
		weld.Part0 = hand
		weld.Part1 = part
		weld.C0 = grip.CFrame * GRIP * offset
		weld.Parent = part
		part.Parent = model
	end
	model.Parent = character
	if shoulder then
		holders[player] = {
			character = character,
			shoulder = shoulder,
			waist = find(character, "UpperTorso", "Waist"),
			swungAt = 0,
		}
	end
end

local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end

-- The turn of the arm and the waist, and how much of it there is, `t` of the way through a swing.
local function pose(t: number): (number, number, number)
	if t < UP then
		local up = smooth(t / UP)
		return UP_RADIANS, LEAN_UP * up, up
	elseif t < DOWN then
		local down = ((t - UP) / (DOWN - UP)) ^ 2
		return UP_RADIANS + (DOWN_RADIANS - UP_RADIANS) * down, LEAN_UP + (LEAN_DOWN - LEAN_UP) * down, 1
	end
	local back = smooth((t - DOWN) / (1 - DOWN))
	return DOWN_RADIANS, LEAN_DOWN * (1 - back), 1 - back
end

-- After the animations have moved the joints.
local function step()
	local now = os.clock()
	for _, holder in holders do
		local shoulder, waist = holder.shoulder, holder.waist
		if shoulder.Parent == nil then
			continue
		end
		local carried = CARRY:Lerp(shoulder.Transform, STRIDE_KEPT)
		local t = (now - holder.swungAt) / SWING_SECONDS
		if t < 1 then
			local arm, lean, share = pose(t)
			shoulder.Transform = carried:Lerp(CFrame.Angles(arm, 0, 0), share)
			if waist then
				waist.Transform *= CFrame.Angles(lean, 0, 0)
			end
		else
			shoulder.Transform = carried
		end
	end
end

-- Swings a player's pickaxe.
function PickaxeModel.swing(player: Player)
	local holder = holders[player]
	if holder then
		holder.swungAt = os.clock()
	end
end

local function add(player: Player)
	player.CharacterAdded:Connect(function(character)
		giveTo(player, character)
	end)
	player.CharacterRemoving:Connect(function()
		holders[player] = nil
	end)
	if player ~= Players.LocalPlayer then
		player:GetAttributeChangedSignal(SWINGS):Connect(function()
			PickaxeModel.swing(player)
		end)
	end
	local character = player.Character
	if character then
		task.spawn(giveTo, player, character)
	end
end

function PickaxeModel.start()
	Players.PlayerAdded:Connect(add)
	Players.PlayerRemoving:Connect(function(player)
		holders[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		add(player)
	end
	RunService.PreSimulation:Connect(FrameProbe.wrap("play.PickaxeModel", step))
end

return PickaxeModel
