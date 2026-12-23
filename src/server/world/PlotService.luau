--!strict
-- Who owns which plot, and how many of each plot's floors are open.
--
-- Each plot's model (workspace.World.Plots.Plot1 to Plot6) carries PlotIndex, OwnerUserId (missing while it's free) and
-- UnlockedFloors attributes, and each player a PlotIndex attribute, so clients can read them too. BeaconService adds
-- BeaconTier and Recores.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FloorBuilder = require(script.Parent.FloorBuilder)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local Signal = require(ReplicatedStorage.Packages.Signal)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

type Plot = {
	index: number,
	model: Model,
	spawn: SpawnLocation,
	owner: Player?,
	-- Floors 1 to this are open.
	unlocked: number,
}

type Event<T...> = {
	Fire: (self: any, T...) -> (),
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

local PlotService = {}

-- Fires with (plotIndex, owner or nil) when a plot is taken or freed.
PlotService.ownerChanged = (Signal.new() :: any) :: Event<number, Player?>
-- Fires with (plotIndex, floor) when a floor opens.
PlotService.floorUnlocked = (Signal.new() :: any) :: Event<number, number>

local plots: { Plot } = {}

local function floorModel(plot: Plot, floor: number): Model
	return plot.model:FindFirstChild(`Floor{floor}`) :: Model
end

-- Updates what depends on how deep the plot is.
local function refreshDepth(plot: Plot)
	for floor = 1, plot.unlocked do
		local model = floorModel(plot, floor)
		FloorBuilder.setLiftActive(model, plot.unlocked > 1)
		FloorBuilder.setDrillTip(model, plot.index, floor, floor == plot.unlocked)
	end
	plot.model:SetAttribute("UnlockedFloors", plot.unlocked)
end

local function openTo(plot: Plot, floor: number, quiet: boolean)
	local first = plot.unlocked + 1
	local last = math.min(floor, WorldConfig.LAYER_COUNT)
	if last < first then
		return
	end
	for opening = first, last do
		FloorBuilder.open(floorModel(plot, opening), plot.index, opening, quiet)
	end
	plot.unlocked = last
	refreshDepth(plot)
	for opened = first, last do
		PlotService.floorUnlocked:Fire(plot.index, opened)
	end
end

-- Closes everything below floor 1 for the next owner.
local function reseal(plot: Plot)
	for floor = 2, plot.unlocked do
		floorModel(plot, floor):Destroy()
		FloorBuilder.buildSealed(plot.model, plot.index, floor)
	end
	plot.unlocked = 1
	refreshDepth(plot)
end

-- The floor surface where a plot's owner appears: on floor 1, looking out past the Core.
local function spawnFrame(plotIndex: number): CFrame
	local x, z = WorldConfig.rectCentre(WorldConfig.SPAWN)
	local frame = WorldConfig.cellToWorld(plotIndex, 1, x, z)
	return CFrame.lookAt(frame.Position, Vector3.new(0, frame.Y, 0))
end

local function buildSpawn(plotIndex: number, parent: Instance): SpawnLocation
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "PlotSpawn"
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.CanTouch = false
	spawn.CanQuery = false
	spawn.Transparency = 1
	spawn.Size = Vector3.new(4, 1, 4)
	spawn.Duration = 0
	spawn.Neutral = true
	-- Off until the plot has an owner, so nobody else can appear here.
	spawn.Enabled = false
	spawn.CFrame = spawnFrame(plotIndex) * CFrame.new(0, -0.5, 0)
	spawn.Parent = parent
	return spawn
end

local function setSign(plot: Plot, text: string?)
	local old = plot.model:FindFirstChild("OwnerSign")
	if old then
		old:Destroy()
	end
	if not text then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "OwnerSign"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	-- Above the Core, just outside the plot.
	anchor.CFrame = WorldConfig.plotCFrame(plot.index)
		* CFrame.new(WorldConfig.FLOOR_SIZE / 2, 33, WorldConfig.FLOOR_SIZE + 10)

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(40, 8)
	gui.LightInfluence = 0
	gui.MaxDistance = 1000
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromHex("#2b2140")
	stroke.Thickness = 4
	stroke.Parent = label

	anchor.Parent = plot.model
end

local function plotOf(player: Player): Plot?
	for _, plot in plots do
		if plot.owner == player then
			return plot
		end
	end
	return nil
end

local function freePlot(): Plot?
	for _, plot in plots do
		if not plot.owner then
			return plot
		end
	end
	return nil
end

-- Gives a player a plot, if they have none.
function PlotService.assign(player: Player)
	if plotOf(player) then
		return
	end
	local plot = freePlot()
	if not plot then
		warn(`[Deepbelt] no free plot for {player.Name}`)
		return
	end
	plot.owner = player
	plot.model:SetAttribute("OwnerUserId", player.UserId)
	player:SetAttribute("PlotIndex", plot.index)
	setSign(plot, player.DisplayName)
	plot.spawn.Enabled = true
	player.RespawnLocation = plot.spawn
	-- In case they spawned while the server was still starting.
	PlotService.sendHome(player)
	PlotService.ownerChanged:Fire(plot.index, player)
end

-- Takes back a player's plot. Players don't lose it by leaving: FactoryService calls this once it's saved.
function PlotService.release(player: Player)
	local plot = plotOf(player)
	if not plot then
		return
	end
	plot.owner = nil
	plot.spawn.Enabled = false
	plot.model:SetAttribute("OwnerUserId", nil)
	setSign(plot, nil)
	reseal(plot)
	PlotService.ownerChanged:Fire(plot.index, nil)
end

-- The index of a player's plot.
function PlotService.getPlot(player: Player): number?
	local plot = plotOf(player)
	return if plot then plot.index else nil
end

function PlotService.getOwner(plotIndex: number): Player?
	return plots[plotIndex].owner
end

-- A plot's model, which carries what clients need to know about it as attributes.
function PlotService.model(plotIndex: number): Model
	return plots[plotIndex].model
end

-- Every plot's model, by index.
function PlotService.models(): { Model }
	local list = {}
	for index, plot in plots do
		list[index] = plot.model
	end
	return list
end

-- How many floors are open, counting from the top.
function PlotService.getUnlocked(plotIndex: number): number
	return plots[plotIndex].unlocked
end

-- Opens a floor, along with any still sealed above it. `quiet` leaves out the explosion.
function PlotService.unlockFloor(plotIndex: number, floor: number, quiet: boolean?)
	openTo(plots[plotIndex], floor, quiet == true)
end

-- Seals every floor but the first again, as a Recore does.
function PlotService.relock(plotIndex: number)
	reseal(plots[plotIndex])
end

-- Puts a player's character back on their own floor 1.
function PlotService.sendHome(player: Player)
	local plot = plotOf(player)
	local character = player.Character
	if plot and character then
		character:PivotTo(spawnFrame(plot.index) * CFrame.new(0, 3.5, 0))
	end
end

-- `plotModels` is what WorldBuilder.build returned.
function PlotService.start(plotModels: Instance)
	for index = 1, WorldConfig.PLOT_COUNT do
		local model = plotModels:FindFirstChild(`Plot{index}`) :: Model
		local plot: Plot = { index = index, model = model, spawn = buildSpawn(index, model), owner = nil, unlocked = 0 }
		plots[index] = plot
		openTo(plot, 1, true)

		-- In Studio, setting DebugUnlock on a plot's model opens its floors down to that one.
		if RunService:IsStudio() then
			model:GetAttributeChangedSignal("DebugUnlock"):Connect(function()
				local floor = model:GetAttribute("DebugUnlock")
				if type(floor) == "number" then
					PlotService.unlockFloor(index, floor)
				end
			end)
		end
	end

	Players.PlayerAdded:Connect(FrameProbe.wrap("join.assign", PlotService.assign))
	for _, player in Players:GetPlayers() do
		PlotService.assign(player)
	end
end

return PlotService
