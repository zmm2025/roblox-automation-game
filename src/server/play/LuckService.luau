--!strict
-- Puts rare variants on what players' drills dig up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local Content = require(ReplicatedStorage.Shared.content.Content)
local EventService = require(script.Parent.EventService)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local Friends = require(script.Parent.Friends)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Luck = require(ReplicatedStorage.Shared.rules.Luck)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local ProgressService = require(script.Parent.ProgressService)
local SimService = require(script.Parent.Parent.sim.SimService)

-- A variant waiting for a drill to be running, and for testing, the item it should be on.
type Due = { variant: string, item: string? }

type Fortune = {
	clock: Luck.Clock,
	waiting: { Due },
}

local STEP_SECONDS = 1

local LuckService = {}

local fortunes: { [Player]: Fortune } = {}

-- The drills on a plot that are digging, in order.
local function activeDrills(plotIndex: number): { number }
	local world = SimService.world()
	local drills: { number } = {}
	world:forEachBuilding(plotIndex, function(building)
		if Lookup.buildings[building.typeId].kind == "drill" then
			if world:view(plotIndex, building.id) == "Working" then
				table.insert(drills, building.id)
			end
		end
	end)
	table.sort(drills)
	return drills
end

-- Whether a drill would carry a variant to an item: it digs it, or it digs on that item's layer.
local function leadsTo(plotIndex: number, drillId: number, item: string): boolean
	local drill = SimService.world():building(plotIndex, drillId)
	local floor = drill and Content.floors[drill.floor]
	if drill == nil or floor == nil then
		return false
	end
	for _, node in floor.nodes do
		if node.x == drill.x and node.z == drill.z then
			local cycle: { string } = (node :: any).cycle or { node.item }
			if node.item == item or table.find(cycle, item) then
				return true
			end
		end
	end
	local def = Lookup.items[item]
	return def ~= nil and def.layer == drill.floor
end

-- The drill to put a variant on: one of the right ones, if it is for an item and there are any.
local function pickDrill(plotIndex: number, fortune: Fortune, drills: { number }, item: string?): number
	if item then
		local fitting = {}
		for _, drillId in drills do
			if leadsTo(plotIndex, drillId, item) then
				table.insert(fitting, drillId)
			end
		end
		if #fitting > 0 then
			return fitting[Luck.pick(fortune.clock, #fitting)]
		end
	end
	return drills[Luck.pick(fortune.clock, #drills)]
end

-- How lucky a player is, in permille.
local function luckOf(player: Player, data: PlayerData.Data): number
	return Luck.permille({
		codexEntries = if data.progress.codexLuck then Codex.luckEntries(data.codex) else 0,
		friends = Friends.count(player),
		eventPermille = EventService.luckPermille(),
	})
end

local function roll(player: Player, fortune: Fortune, data: PlayerData.Data, plotIndex: number)
	local drills = activeDrills(plotIndex)
	local waiting = fortune.waiting
	if Progress.variantsOpen(data.progress) then
		for _, variant in Luck.step(fortune.clock, STEP_SECONDS, luckOf(player, data), #drills > 0) do
			table.insert(waiting, { variant = variant })
		end
	end
	if #drills == 0 then
		return
	end
	-- One at a time on a Drill, which would keep only the rarest of several. The rest wait for the next Drill to be free.
	local free = {}
	for _, drillId in drills do
		if not SimService.world():hasVariantNext(plotIndex, drillId) then
			table.insert(free, drillId)
		end
	end
	fortune.waiting = {}
	for _, due in waiting do
		if #free == 0 then
			table.insert(fortune.waiting, due)
			continue
		end
		local drillId = pickDrill(plotIndex, fortune, free, due.item)
		table.remove(free, table.find(free, drillId))
		-- Named now, while the drill has yet to dig it: a find the player can't see still says what it is.
		local item = SimService.world():digs(plotIndex, drillId)
		if SimService.issue(plotIndex, { kind = "SetNextVariant", drillId = drillId, variant = due.variant }) then
			Net.Reward.fire(player, { kind = "Variant", variant = due.variant, item = item })
		end
	end
end

local sinceRolled = 0

local function step(dt: number)
	sinceRolled += dt
	if sinceRolled < STEP_SECONDS then
		return
	end
	sinceRolled -= STEP_SECONDS
	for player, fortune in fortunes do
		local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
		if data and plotIndex then
			roll(player, fortune, data, plotIndex)
		end
	end
end

-- Whether a player was given their first Shiny but left before a Drill dug it: nothing rare is in their Codex.
local function isOwedShiny(data: PlayerData.Data): boolean
	if not data.progress.firstShiny then
		return false
	end
	for _, variants in data.codex do
		for variant in variants do
			if variant ~= Lookup.PLAIN then
				return false
			end
		end
	end
	return true
end

function LuckService.init()
	PlayerData.loaded:Connect(function(player, data)
		local waiting: { Due } = {}
		if isOwedShiny(data) then
			table.insert(waiting, { variant = Content.tuning.firstShiny.variant })
		end
		fortunes[player] = { clock = Luck.new(math.random(0, 2 ^ 31 - 1)), waiting = waiting }
	end)
	ProgressService.variantForced:Connect(function(player, variant)
		local fortune = fortunes[player]
		if fortune then
			table.insert(fortune.waiting, { variant = variant })
		end
	end)
	PlayerData.released:Connect(function(player)
		fortunes[player] = nil
	end)
end

-- Puts a variant on the next item one of a player's drills makes, as soon as one is running. With an item, on a drill
-- that digs it, or else one on its layer, if there is one. For testing. Returns whether the variant is one.
function LuckService.force(player: Player, variant: string, item: string?): boolean
	local fortune = fortunes[player]
	if fortune == nil or Lookup.variants[variant] == nil or variant == Lookup.PLAIN then
		return false
	end
	table.insert(fortune.waiting, { variant = variant, item = if item and Lookup.items[item] then item else nil })
	return true
end

function LuckService.start()
	RunService.Heartbeat:Connect(FrameProbe.wrap("luck", step))
end

return LuckService
