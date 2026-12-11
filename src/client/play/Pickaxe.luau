--!strict
-- Swings the player's pickaxe while they hold a key, the mouse or a finger down, and shows what it hits. The server
-- decides what a hit is worth.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Input = require("../input/Input")
local ItemFlight = require("./ItemFlight")
local Net = require(ReplicatedStorage.Net)
local PickaxeModel = require("./PickaxeModel")
local Popups = require("./Popups")
local Reach = require(ReplicatedStorage.Shared.Reach)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- A node within reach.
type Target = { plotIndex: number, floor: number, node: number }

local TUNING = Content.handTools.pickaxe
-- The least time between two messages about a full backpack.
local FULL_SECONDS = 2.5
-- How much of an ore flies to the player from one hit.
local MOST_CHUNKS = 4

local Pickaxe = {}

-- What is being held down.
local key, mouse = false, false
local touch: InputObject? = nil

local nextSwing = 0
local toldFullAt = 0

local function rootOf(): BasePart?
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid and humanoid.Health > 0 then
		return character.PrimaryPart
	end
	return nil
end

local function mayMine(): boolean
	return not Store.buildActive() and Store.screen() == nil
end

-- The player's own floor that they are standing on.
local function floorUnder(position: Vector3): (number?, number?)
	local plotIndex, floor = WorldConfig.locate(position)
	if plotIndex == nil or floor == nil or plotIndex ~= SimClient.localPlot() or Content.floors[floor] == nil then
		return nil, nil
	end
	return plotIndex, floor
end

-- The node at a point on the screen, if it's within reach.
local function nodeAt(screen: Vector2, position: Vector3): Target?
	local camera = workspace.CurrentCamera
	local plotIndex, floor = floorUnder(position)
	if camera == nil or plotIndex == nil or floor == nil then
		return nil
	end
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local index = Reach.nodeAlong(plotIndex, floor, ray.Origin, ray.Origin + ray.Direction)
	local node = index and Content.floors[floor].nodes[index]
	if index and node and Reach.toNode(plotIndex, floor, node, position) <= TUNING.reachStuds then
		return { plotIndex = plotIndex, floor = floor, node = index }
	end
	return nil
end

local function nearest(position: Vector3): Target?
	local plotIndex, floor = floorUnder(position)
	if plotIndex == nil or floor == nil then
		return nil
	end
	local index = Reach.nearestNode(plotIndex, floor, position, TUNING.reachStuds)
	return if index then { plotIndex = plotIndex, floor = floor, node = index } else nil
end

-- A touch counts from its place on the screen without the top bar.
local function pointOf(input: InputObject): Vector2
	local inset = game:GetService("GuiService"):GetGuiInset()
	return Vector2.new(input.Position.X, input.Position.Y) + inset
end

local function pointed(position: Vector3): Target?
	if touch then
		return nodeAt(pointOf(touch), position)
	elseif mouse then
		return nodeAt(UserInputService:GetMouseLocation(), position)
	end
	return nil
end

-- Swinging ------------------------------------------------------------------------------------------------------------

local function nodeDef(target: Target): any
	return Content.floors[target.floor].nodes[target.node]
end

-- Turns the player to face what they hit, unless they're on the move.
local function face(root: BasePart, target: Target)
	local node = nodeDef(target)
	local humanoid = (root.Parent :: Instance):FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.MoveDirection.Magnitude > 0.1 then
		return
	end
	local half = (Content.nodeSize - 1) / 2
	local at = WorldConfig.cellToWorld(target.plotIndex, target.floor, node.x + half, node.z + half).Position
	local level = Vector3.new(at.X, root.Position.Y, at.Z)
	if (level - root.Position).Magnitude > 1 then
		root.CFrame = CFrame.lookAt(root.Position, level)
	end
end

local function land(target: Target)
	local root = rootOf()
	if root == nil then
		return
	end
	local at = FactoryView.hitNode(target.plotIndex, target.floor, target.node, root.Position)
	Net.MineHit.fire({ floor = target.floor, node = target.node })
	if at then
		local art = Visuals.items[nodeDef(target).item]
		local toward = (root.Position - at) * Vector3.new(1, 0, 1)
		local edge = if toward.Magnitude > 0.1 then at + toward.Unit * 2.5 else at
		Effects.burst(edge, Colors.of(art.color), 9, true)
	end
end

local function swing(root: BasePart)
	nextSwing = os.clock() + TUNING.cooldownSeconds
	PickaxeModel.swing(Players.LocalPlayer)
	Cues.play("Swing", root.Position)
	local target = pointed(root.Position) or nearest(root.Position)
	if target then
		face(root, target)
		task.delay(PickaxeModel.CONTACT_SECONDS, land, target)
	end
end

local function letGo()
	key, mouse, touch = false, false, nil
end

local function step()
	if not mayMine() then
		letGo()
		return
	elseif not (key or mouse or touch) or os.clock() < nextSwing then
		return
	end
	local root = rootOf()
	if root then
		swing(root)
	end
end

-- What came of it -----------------------------------------------------------------------------------------------------

local function toBackpack(): Vector3?
	local root = rootOf()
	return root and (root.CFrame * CFrame.new(0, 0.6, 0.8)).Position
end

local function nameOf(item: string): string
	return (Strings.items :: any)[item].name
end

local function tellFull()
	Cues.play("BagFull")
	if os.clock() - toldFullAt > FULL_SECONDS then
		toldFullAt = os.clock()
		Store.toast(Strings.pickaxe.backpackFull, "warning", "backpack")
	end
end

local function hearResult(message: any)
	local plotIndex = SimClient.localPlot()
	local floor = Content.floors[message.floor]
	local node = floor and floor.nodes[message.node]
	if plotIndex == nil or node == nil then
		return
	end
	local half = (Content.nodeSize - 1) / 2
	local top = WorldConfig.cellToWorld(plotIndex, message.floor, node.x + half, node.z + half).Position
		+ Vector3.yAxis * 5
	local hit = message.hit
	if hit.kind == "BagFull" then
		tellFull()
	elseif hit.kind == "Ore" then
		local color = Colors.of(Visuals.items[hit.item].color)
		local words = Text.fill(Strings.pickaxe.hit, { count = hit.count, item = nameOf(hit.item) })
		Popups.show(top, words, color)
		Cues.play("Hit", top)
		for _ = 1, math.min(hit.count, MOST_CHUNKS) do
			local scatter = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 3
			ItemFlight.throw(hit.item, top - Vector3.yAxis * 2 + scatter, toBackpack, 0.45, 3)
		end
	elseif hit.kind == "Crack" then
		local words = if hit.left == 1
			then Strings.geode.oneHitLeft
			else Text.fill(Strings.geode.hitsLeft, { count = hit.left })
		Popups.show(top, words, Theme.colors.white)
		Cues.play("Crack", top)
	elseif hit.kind == "Gem" then
		local rarity = (Content.items :: any)[1].rarity
		for _, item in Content.items do
			if item.id == hit.item then
				rarity = item.rarity
			end
		end
		local color = Theme.rarities[rarity or "common"].color
		local label = (Strings.rarities :: any)[rarity or "common"]
		Popups.show(top, Text.fill(Strings.geode.result, { rarity = label, item = nameOf(hit.item) }), color, 3)
		Effects.burst(top, color, 34, true)
		Effects.ring(top - Vector3.yAxis * 3, color, 9)
		Cues.play("Gem", top)
		ItemFlight.throw(hit.item, top, toBackpack, 0.8, 6)
	end
end

-- Input ---------------------------------------------------------------------------------------------------------------

local function began(input: InputObject, taken: boolean)
	if taken or not mayMine() then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		mouse = true
	elseif input.UserInputType == Enum.UserInputType.Touch and touch == nil then
		-- Anywhere but on a node, a finger turns the camera.
		local root = rootOf()
		if root and nodeAt(pointOf(input), root.Position) then
			touch = input
		end
	end
end

local function ended(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		mouse = false
	elseif input == touch then
		touch = nil
	end
end

function Pickaxe.start()
	PickaxeModel.start()
	Input.onPressed("Mine", function()
		key = true
	end)
	Input.onReleased("Mine", function()
		key = false
	end)
	UserInputService.InputBegan:Connect(began)
	UserInputService.InputEnded:Connect(ended)
	UserInputService.WindowFocusReleased:Connect(letGo)
	Net.MineResult.on(hearResult)
	RunService.Heartbeat:Connect(step)
end

-- Holds the pickaxe's key down, or lets go of it. For tests.
function Pickaxe.hold(isHeld: boolean)
	key = isHeld
end

return Pickaxe
