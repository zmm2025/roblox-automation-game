--!strict
-- Shortcuts through the game, for testing. Does nothing in a live server.
--
-- Type them in the chat:
--   /cash 5000        gives cash
--   /sparks 50        gives Sparks
--   /quest            meets the current quest's target, leaving it to be claimed; claims one that is met already
--   /layer 2          finishes and claims quests, and breaks through, until that layer opens
--   /recore           does a Recore, once layer 4 is done
--   /rebuild 1        builds what can be paid for of a floor's blueprint
--   /away 60          leaves and comes back, as if that many minutes had passed
--   /factory starter  asks for a factory from DebugLayouts, which has to be unlocked and paid for as usual
--   /variant golden   puts a variant on the next item a running drill makes; add an item, such as sunstone_ore, for a
--                     drill that digs it, or one on its layer
--   /event goldRush   starts a server event now: goldRush, overdrive, meteorShower or giantGeode, or miniMeteor for
--                     a new player's own meteor. "/event end" ends the one running
--   /hyper            starts a Hyper Vein on your plot
--   /find glowglass golden   adds a variant of an item to the Collection, found and not claimed yet
--   /rush             offers you a Rush Quest
--   /friends 2        gives you that many friends who aren't there, up to 5, for Friend Boost; 0 takes them away
--
-- A Studio test can invoke ServerStorage.PlayDebug with one of these names, a player, and what follows it. It also has
-- "ore", an item and a count, to fill a backpack; "place", buildings or the name of a DebugLayouts factory, to put a
-- factory on their plot for nothing; "clear", to take everything off it; "state", for what the server knows about a
-- player; "events", for the server's events and what they brought to mine; "crew", a count and seconds, for stand-ins
-- for other players hitting the Giant Geode; "expireRush", to run a player's Rush Quest out of time; and "winRush", to
-- finish it as if the rest had sold. "beacons", a tier and a number of Recores, gives every plot a Star Beacon of that
-- tier and a Core Drill grown that much, for measuring. "leaders", a count up to 5, adds that many stand-ins for other
-- players to the Top Level leaderboards (0 takes them away); "boards" puts plain stand-in boards on the Top Level for
-- the leaderboards to draw on, where it has none of its own yet.
--
-- Studio's developer panel (client/ui/dev/DevPanel) has buttons for these. It asks for them through the DevPanel
-- RemoteFunction in ReplicatedStorage, which only exists in Studio, and only for the commands and arguments that
-- shared/dev/DevCommands allows.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TextChatService = game:GetService("TextChatService")

local BeaconService = require(script.Parent.BeaconService)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local EconomyService = require(script.Parent.EconomyService)
local EventService = require(script.Parent.EventService)
local Friends = require(script.Parent.Friends)
local LuckService = require(script.Parent.LuckService)
local MiningService = require(script.Parent.MiningService)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local DebugLayouts = require(script.Parent.Parent.sim.DebugLayouts)
local DevCommands = require(ReplicatedStorage.Shared.dev.DevCommands)
local LeaderboardService = require(script.Parent.LeaderboardService)
local Leaderboards = require(ReplicatedStorage.Shared.rules.Leaderboards)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local ProgressService = require(script.Parent.ProgressService)
local RecoreService = require(script.Parent.RecoreService)
local RushService = require(script.Parent.RushService)
local SimDebug = require(script.Parent.Parent.sim.SimDebug)
local SimService = require(script.Parent.Parent.sim.SimService)
local VeinService = require(script.Parent.VeinService)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)

local PlayDebug = {}

local function whole(value: any, default: number): number
	return (tonumber(value) or default) // 1
end

local commands: { [string]: (player: Player, ...any) -> any } = {
	cash = function(player, amount)
		EconomyService.giveCash(player, whole(amount, 1000))
		return true
	end,
	sparks = function(player, amount)
		EconomyService.giveSparks(player, whole(amount, 50))
		return true
	end,
	-- Meets the quest's target, leaving it to be claimed; a quest that is met already is claimed.
	quest = function(player)
		return ProgressService.meetQuest(player)
	end,
	layer = function(player, layer)
		local target = math.min(whole(layer, 2), #Content.floors)
		local data = PlayerData.get(player)
		while data and data.progress.deepest < target do
			-- With every quest claimed and the layer ready, there is no quest to finish: only the button to press.
			if not ProgressService.completeQuest(player) and not ProgressService.breakThrough(player) then
				return false
			end
		end
		return true
	end,
	recore = function(player)
		return RecoreService.recore(player)
	end,
	rebuild = function(player, floor)
		return RecoreService.rebuild(player, whole(floor, 1))
	end,
	away = function(player, minutes)
		PlayerData.release(player)
		PlayerData.skipTime(whole(minutes, 60) * 60)
		PlotService.assign(player)
		task.spawn(PlayerData.load, player)
		return true
	end,
	factory = function(player, name)
		local wanted = name or "starter"
		if SimDebug.build(player, wanted) then
			return true
		end
		-- Says which there are, on the player's screen and in the output.
		local text = Text.fill(Strings.debug.unknownFactory, {
			name = wanted,
			names = table.concat(SimDebug.layouts(), ", "),
		})
		warn(text)
		pcall(SimDebug.tell, player, text)
		return false
	end,
	find = function(player, item, variant)
		if type(item) ~= "string" or Lookup.items[item] == nil then
			return false
		end
		if variant ~= nil and (type(variant) ~= "string" or Lookup.variants[variant] == nil) then
			return false
		end
		ProgressService.discover(player, { [item] = { [variant or Lookup.PLAIN] = 1 } })
		return true
	end,
	variant = function(player, kind, item)
		return LuckService.force(player, kind or "shiny", item)
	end,
	event = function(player, name)
		if name == "end" then
			return EventService.finish()
		end
		return EventService.force(name or "goldRush", player)
	end,
	-- Stand-ins for other players at the Giant Geode: `count` copies of the player's character, each in its own colours,
	-- round the rock, hitting it now and then for `seconds`. Real players can't be had in a single-player test.
	crew = function(player, count, seconds)
		local centre, size = EventService.geode()
		local character = player.Character
		if centre == nil or size == nil or character == nil then
			return false
		end
		local many = math.clamp(whole(count, 3), 1, 5)
		local colours = { "#ff4fd8", "#4de8ff", "#ffe14d", "#43e56b", "#ff8a1f" }
		local stage = Vector3.new(centre.X, centre.Y - size / 2, centre.Z)
		local outward = Vector3.new(centre.X, 0, centre.Z).Unit
		local made: { Model } = {}
		character.Archivable = true
		for index = 1, many do
			local copy = character:Clone() :: Model
			copy.Name = `StandIn{index}`
			for _, thing in copy:GetDescendants() do
				if thing:IsA("Shirt") or thing:IsA("Pants") or thing:IsA("ShirtGraphic") or thing:IsA("Script") then
					thing:Destroy()
				elseif thing:IsA("BasePart") then
					thing.Anchored = thing.Name == "HumanoidRootPart"
				end
			end
			local body = copy:FindFirstChildOfClass("BodyColors")
			if body then
				local colour = Color3.fromHex(colours[index])
				body.TorsoColor3 = colour
				body.LeftArmColor3, body.RightArmColor3 = colour, colour
			end
			local humanoid = copy:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
			-- Round the side of the rock that faces the shaft, a step back from it.
			local angle = (index - (many + 1) / 2) * 0.55
			local away = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(-outward)
			local foot = stage + away * (size / 2 + 3)
			copy:PivotTo(CFrame.lookAt(foot + Vector3.yAxis * 3, Vector3.new(centre.X, foot.Y + 3, centre.Z)))
			copy.Parent = workspace
			table.insert(made, copy)
		end
		character.Archivable = false
		task.spawn(function()
			local deadline = os.clock() + whole(seconds, 20)
			local turn = 0
			while os.clock() < deadline do
				turn += 1
				local copy = made[turn % #made + 1]
				if not EventService.standInHit(-1000 - (turn % #made), copy:GetPivot().Position) then
					break
				end
				task.wait(0.9 / #made)
			end
			for _, copy in made do
				copy:Destroy()
			end
		end)
		return true
	end,
	hyper = function(player)
		return VeinService.begin(player)
	end,
	rush = function(player)
		return RushService.offer(player)
	end,
	expireRush = function(player)
		return RushService.expire(player)
	end,
	winRush = function(player)
		return RushService.win(player)
	end,
	events = function()
		return EventService.state()
	end,
	beacons = function(_player, tier, recores)
		BeaconService.showAll(whole(tier, 7), whole(recores, 0))
		return true
	end,
	leaders = function(_player, many)
		LeaderboardService.pretend(whole(many, 5))
		return true
	end,
	-- Stand-ins for friends in the server, with made-up names: the server counts them and pays for them as it does for
	-- real ones.
	friends = function(player, many)
		local names = Strings.debug.pretendNames
		Friends.pretend(player, table.move(names, 1, math.clamp(whole(many, 1), 0, #names), 1, {}))
		return Friends.count(player)
	end,
	-- Three plain boards in an arc behind the spawn point, facing the shaft, with the parts the leaderboards draw on.
	boards = function()
		local world = workspace:FindFirstChild("World")
		if world == nil then
			return false
		end
		for _, board in Leaderboards.BOARDS do
			if world:FindFirstChild(board.model, true) then
				return false
			end
		end
		local folder = Instance.new("Folder")
		folder.Name = "LeaderboardStandIns"
		local below = RaycastParams.new()
		below.FilterDescendantsInstances = { folder }
		for index, board in Leaderboards.BOARDS do
			local angle = (index - 2) * 0.09
			local x, z = math.sin(angle) * 156, math.cos(angle) * 156
			local hit = workspace:Raycast(Vector3.new(x, WorldConfig.RIM_Y + 30, z), Vector3.new(0, -60, 0), below)
			local floor = if hit then hit.Position.Y else WorldConfig.RIM_Y
			local base = CFrame.lookAt(Vector3.new(x, floor, z), Vector3.new(0, floor, 0))
			local model = Instance.new("Model")
			model.Name = board.model
			local function part(name: string, size: Vector3, at: CFrame, shown: boolean)
				local made = Instance.new("Part")
				made.Name = name
				made.Anchored = true
				made.CanCollide = shown
				made.CanQuery = false
				made.CanTouch = false
				made.Size = size
				made.CFrame = at
				made.Color = Color3.fromHex("#17122F")
				made.Material = Enum.Material.SmoothPlastic
				made.Transparency = if shown then 0 else 1
				made.Parent = model
				return made
			end
			part("Body", Vector3.new(9, 11, 0.8), base * CFrame.new(0, 5.5, 0), true)
			part(Leaderboards.SCREEN, Vector3.new(7, 8, 0.05), base * CFrame.new(0, 4.96, -0.45), false)
			part(Leaderboards.HEADER, Vector3.new(7, 1.44, 0.05), base * CFrame.new(0, 9.96, -0.45), false)
			model.Parent = folder
		end
		folder.Parent = world
		return true
	end,
	ore = function(player, item, count)
		MiningService.fill(player, item, count)
		return true
	end,
	place = function(player, buildings)
		local list = if type(buildings) == "string" then DebugLayouts[buildings] else buildings
		return #SimService.place(PlotService.getPlot(player) or 0, list)
	end,
	clear = function(player)
		local plotIndex = PlotService.getPlot(player)
		if plotIndex == nil then
			return false
		end
		local world = SimService.world()
		local ids = {}
		world:forEachBuilding(plotIndex, function(building)
			table.insert(ids, building.id)
		end)
		for _, id in ids do
			SimService.issue(plotIndex, { kind = "Remove", id = id })
		end
		return true
	end,
	state = function(player)
		local plotIndex = PlotService.getPlot(player)
		-- What is built now, with ids, to send commands about.
		local buildings = {}
		if plotIndex then
			SimService.world():forEachBuilding(plotIndex, function(building)
				table.insert(buildings, {
					id = building.id,
					typeId = building.typeId,
					floor = building.floor,
					x = building.x,
					z = building.z,
					rot = building.rot,
					tier = building.tier,
					config = building.config,
				})
			end)
		end
		return {
			buildings = buildings,
			data = PlayerData.get(player),
			bag = MiningService.bag(player),
			vein = VeinService.state(player),
			rush = RushService.state(player),
			plot = plotIndex,
			layout = if plotIndex then SimService.layout(plotIndex) else nil,
			floors = if plotIndex then PlotService.getUnlocked(plotIndex) else nil,
		}
	end,
}

-- The ones that make sense in the chat.
local CHAT = {
	"cash",
	"sparks",
	"quest",
	"layer",
	"recore",
	"rebuild",
	"away",
	"factory",
	"variant",
	"event",
	"hyper",
	"rush",
	"find",
	"leaders",
	"boards",
	"friends",
}

-- Answers the developer panel: checks what it asks for, runs that command, and says whether it worked and why not.
local function startPanelRemote()
	local context: DevCommands.Context = { factories = SimDebug.layouts() }
	local remote = Instance.new("RemoteFunction")
	remote.Name = DevCommands.REMOTE
	remote:SetAttribute(DevCommands.FACTORIES, table.concat(context.factories, ","))
	remote.OnServerInvoke = function(player: Player, command: any, args: any): (boolean, string?)
		local allowed, problem = DevCommands.check(command, args, context)
		if not allowed then
			return false, problem
		end
		local ran, result = pcall(commands[command], player, table.unpack(args))
		if not ran then
			warn(`[PlayDebug] {command} failed: {result}`)
			return false, tostring(result)
		end
		return DevCommands.outcome(command, result)
	end
	remote.Parent = ReplicatedStorage
end

function PlayDebug.init() end

function PlayDebug.start()
	if not RunService:IsStudio() then
		return
	end
	local debugFunction = Instance.new("BindableFunction")
	debugFunction.Name = "PlayDebug"
	debugFunction.OnInvoke = function(command: string, ...)
		return (commands[command] :: any)(...)
	end
	debugFunction.Parent = ServerStorage
	startPanelRemote()

	for _, name in CHAT do
		local chat = Instance.new("TextChatCommand")
		chat.Name = name
		chat.PrimaryAlias = `/{name}`
		chat.Triggered:Connect(function(source, text)
			local player = Players:GetPlayerByUserId(source.UserId)
			if player then
				commands[name](player, unpack(string.split(text, " "), 2))
			end
		end)
		chat.Parent = TextChatService
	end
end

return PlayDebug
