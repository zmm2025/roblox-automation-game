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
local GeodePips = require("./GeodePips")
local Input = require("../input/Input")
local ItemFlight = require("./ItemFlight")
local Meteors = require("./Meteors")
local Net = require(ReplicatedStorage.Net)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local PickaxeModel = require("./PickaxeModel")
local Popups = require("./Popups")
local Reach = require(ReplicatedStorage.Shared.Reach)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Veins = require("./Veins")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

-- A node within reach, or a meteor or the Giant Geode.
type Target = { plotIndex: number, floor: number, node: number, strike: number?, at: Vector3? }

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

-- The floor the player is standing on, if it's their own, or someone else's with a Hyper Vein to help with. The
-- second is that vein's node.
local function floorUnder(position: Vector3): (number?, number?, number?)
	local plotIndex, floor = WorldConfig.locate(position)
	if plotIndex == nil or floor == nil or Content.floors[floor] == nil then
		return nil, nil, nil
	end
	if plotIndex == SimClient.localPlot() then
		return plotIndex, floor, nil
	end
	local vein = Veins.on(plotIndex, floor)
	if vein then
		return plotIndex, floor, vein
	end
	return nil, nil, nil
end

-- Only a neighbour's Hyper Vein can be hit on their plot.
local function allowed(index: number?, only: number?): boolean
	return index ~= nil and (only == nil or index == only)
end

-- The node at a point on the screen, if it's within reach.
local function nodeAt(screen: Vector2, position: Vector3): Target?
	local camera = workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local plotIndex, floor, only = floorUnder(position)
	if plotIndex and floor then
		local index = Reach.nodeAlong(plotIndex, floor, ray.Origin, ray.Origin + ray.Direction)
		local node = index and Content.floors[floor].nodes[index]
		if allowed(index, only) and node and Reach.toNode(plotIndex, floor, node, position) <= TUNING.reachStuds then
			return { plotIndex = plotIndex, floor = floor, node = index :: number }
		end
	end
	local strike, at = Meteors.along(ray.Origin, ray.Direction * 1000, position)
	if strike then
		return { plotIndex = 0, floor = 0, node = 0, strike = strike, at = at }
	end
	return nil
end

local function nearest(position: Vector3): Target?
	-- Something an event brought comes first: it's there for a short time.
	local strike, at = Meteors.nearest(position)
	if strike then
		return { plotIndex = 0, floor = 0, node = 0, strike = strike, at = at }
	end
	local plotIndex, floor, only = floorUnder(position)
	if plotIndex == nil or floor == nil then
		return nil
	end
	if only then
		local node = Content.floors[floor].nodes[only]
		return if Reach.toNode(plotIndex, floor, node, position) <= TUNING.reachStuds
			then { plotIndex = plotIndex, floor = floor, node = only }
			else nil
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
	local humanoid = (root.Parent :: Instance):FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.MoveDirection.Magnitude > 0.1 then
		return
	end
	local at: Vector3
	if target.at then
		at = target.at
	else
		local node = nodeDef(target)
		local half = (Content.nodeSize - 1) / 2
		at = WorldConfig.cellToWorld(target.plotIndex, target.floor, node.x + half, node.z + half).Position
	end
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
	if target.strike then
		Net.StrikeHit.fire({ id = target.strike })
		Meteors.shake(target.strike)
		local item = Meteors.item(target.strike)
		if target.at and item then
			local art = Visuals.items[item]
			local toward = (root.Position - target.at).Unit
			Effects.burst(target.at + toward * 2, if art then Colors.of(art.color) else Theme.colors.gold, 9, true)
		end
		return
	end
	local at = FactoryView.hitNode(target.plotIndex, target.floor, target.node, root.Position)
	local isOwn = target.plotIndex == SimClient.localPlot()
	Net.MineHit.fire({ floor = target.floor, node = target.node, plot = if isOwn then nil else target.plotIndex })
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
		local bag = Store.backpack()
		Store.toast(Strings.pickaxe.backpackFull, "warning", "backpack", nil, function(): boolean
			-- Not once it is sold, or a bigger one is bought.
			local now = Store.backpack()
			return now.count >= bag.count and now.capacity <= bag.capacity
		end)
	end
end

-- What a hit got, shown at `top`. `isNode` is for a node of the floor, rather than a meteor.
local function show(hit: any, top: Vector3, isNode: boolean?)
	if hit.kind == "BagFull" then
		tellFull()
	elseif hit.kind == "Ore" then
		local color = Colors.of(Visuals.items[hit.item].color)
		local item = nameOf(hit.item)
		-- Hits in a row count up on one number rather than piling up over each other.
		Popups.tally(`ore {math.floor(top.X)} {math.floor(top.Z)}`, top, hit.count, function(total: number): string
			return Text.fill(Strings.pickaxe.hit, { count = NumberFormat.commas(total), item = item })
		end, color)
		Cues.play("Hit", top)
		for _ = 1, math.min(hit.count, MOST_CHUNKS) do
			local scatter = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 3
			ItemFlight.throw(hit.item, top - Vector3.yAxis * 2 + scatter, toBackpack, 0.45, 3)
		end
	elseif hit.kind == "Crack" then
		if isNode then
			-- The count over it says how many hits are left, and the cracks on it show how far it's gone: no number
			-- pops up as well, which would say the same thing over the top of it.
			GeodePips.show(top - Vector3.yAxis * 1.5, hit.left)
		else
			local words = if hit.left == 1
				then Strings.geode.oneHitLeft
				else Text.fill(Strings.geode.hitsLeft, { count = hit.left })
			Popups.show(top, words, Theme.colors.white)
		end
		Cues.play("Crack", top)
	elseif hit.kind == "Gem" then
		Store.addBagGem()
		if isNode then
			GeodePips.show(top - Vector3.yAxis * 1.5, 0)
		end
		local rarity = (Content.items :: any)[1].rarity
		for _, item in Content.items do
			if item.id == hit.item then
				rarity = item.rarity
			end
		end
		local color = Theme.rarities[rarity or "common"].color
		local label = (Strings.rarities :: any)[rarity or "common"]
		local said = Text.fill(Strings.geode.result, { rarity = label, item = nameOf(hit.item) })
		if isNode then
			Popups.show(top, said, color, 3)
		else
			-- A meteor's gem: in the notices at the bottom, so it never lands on the hit count and the ore over the
			-- meteor.
			Store.toast(said, "success", hit.item)
		end
		Effects.burst(top, color, 34, true)
		Effects.ring(top - Vector3.yAxis * 3, color, 9)
		Cues.play("Gem", top)
		ItemFlight.throw(hit.item, top, toBackpack, 0.8, 6)
	end
end

local function hearResult(message: any)
	local plotIndex = message.plot or SimClient.localPlot()
	local floor = Content.floors[message.floor]
	local node = floor and floor.nodes[message.node]
	if plotIndex == nil or node == nil then
		return
	end
	local half = (Content.nodeSize - 1) / 2
	local top = WorldConfig.cellToWorld(plotIndex, message.floor, node.x + half, node.z + half).Position
		+ Vector3.yAxis * 5
	show(message.hit, top, true)
	local total = Content.handTools.geode.hitsToCrack
	if message.hit.kind == "Crack" then
		FactoryView.crackNode(plotIndex, message.floor, message.node, total - message.hit.left, total)
	elseif message.hit.kind == "Gem" then
		FactoryView.crackNode(plotIndex, message.floor, message.node, total, total)
	end
	if message.plot and message.hit.kind == "Ore" then
		Veins.helped(message.plot)
	end
end

local function hearStrike(message: any)
	local at = Meteors.centre(message.id)
	if at == nil then
		return
	end
	show(message.hit, at + Vector3.yAxis * 4)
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
	Net.StrikeResult.on(hearStrike)
	RunService.Heartbeat:Connect(FrameProbe.wrap("play.Pickaxe", step))
end

-- Holds the pickaxe's key down, or lets go of it. For tests.
function Pickaxe.hold(isHeld: boolean)
	key = isHeld
end

return Pickaxe
