--!strict
-- Puts rare variants on what players' drills dig up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local Content = require(ReplicatedStorage.Shared.content.Content)
local EventService = require(script.Parent.EventService)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local Fresh = require(script.Parent.Parent.sim.Fresh)
local Friends = require(script.Parent.Friends)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Luck = require(ReplicatedStorage.Shared.rules.Luck)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local ProgressService = require(script.Parent.ProgressService)
local SimService = require(script.Parent.Parent.sim.SimService)
local Sources = require(ReplicatedStorage.Shared.rules.Sources)

-- A variant waiting for a drill to be running.
type Due = {
	variant: string,
	-- The item it should be on: what the first drill it was put on digs, or for testing, the one asked for.
	item: string?,
	-- When the player was told of it, by os.clock. Nil if they are to be told as it goes on its next drill.
	toldAt: number?,
	-- Its card has shown without it once, so the player was or is told of it a second time, and not a third.
	repeated: boolean?,
	-- The guaranteed Shiny.
	isFirst: boolean?,
	-- Waits until the player can see it: past the title, and with nothing left in the Offline Vault, which covers it.
	forArrival: boolean?,
}

-- A variant on a drill, which has yet to dig it, the item it digs next, and the plot's tick when it was put there.
type Placed = { due: Due, drillId: number, item: string?, tick: number }

type Fortune = {
	clock: Luck.Clock,
	waiting: { Due },
	placed: { Placed },
	-- How many of each variant the plot's drills have dug that are yet to be matched with one in `placed`.
	dug: { [string]: number },
	-- Seconds of play since their data loaded, and where they were at the last count.
	played: number,
	at: Vector3?,
}

local STEP_SECONDS = 1
-- The most seconds of play that an owed first Shiny waits for the title and the Offline Vault to go.
local ARRIVAL_SECONDS = 60

local LuckService = {}

local fortunes: { [Player]: Fortune } = {}
-- Who is past the title. It outlasts their data, which may be let go and loaded again while they are here.
local arrived: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any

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

-- Whether a drill digs an item.
local function digs(plotIndex: number, drillId: number, item: string): boolean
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
	return false
end

-- Whether a drill is on an item's layer.
local function isOnLayer(plotIndex: number, drillId: number, item: string): boolean
	local drill, def = SimService.world():building(plotIndex, drillId), Lookup.items[item]
	return drill ~= nil and def ~= nil and def.layer == drill.floor
end

-- The drill to put a variant on, of those that are free. For an item, one that digs it if any running drill does, or
-- else one on its layer. Nil if all of those are taken: it waits for one.
local function pickDrill(
	plotIndex: number,
	fortune: Fortune,
	drills: { number },
	free: { number },
	item: string?
): number?
	local from = free
	if item then
		for _, fits in { digs, isOnLayer } do
			local isAny, fitting = false, {}
			for _, drillId in drills do
				if fits(plotIndex, drillId, item) then
					isAny = true
					if table.find(free, drillId) then
						table.insert(fitting, drillId)
					end
				end
			end
			if isAny then
				from = fitting
				break
			end
		end
	end
	return if #from > 0 then from[Luck.pick(fortune.clock, #from)] else nil
end

-- How lucky a player is, in permille.
local function luckOf(player: Player, data: PlayerData.Data): number
	return Luck.permille({
		codexEntries = if data.progress.codexLuck then Codex.luckEntries(data.codex) else 0,
		friends = Friends.count(player),
		eventPermille = EventService.luckPermille(),
	})
end

-- A variant's drill went before digging it, so it waits for another. If its card hasn't shown yet, it doesn't show until
-- then. If it has, the player is told once more, so that the find itself is marked when it comes.
local function lose(player: Player, fortune: Fortune, entry: Placed)
	local due = entry.due
	if due.toldAt and os.clock() - due.toldAt < Luck.UNSEEN_SECONDS then
		due.toldAt = nil
		Net.Reward.fire(player, { kind = "VariantOff", variant = due.variant, item = entry.item })
	elseif not due.repeated then
		due.toldAt, due.repeated = nil, true
	end
	table.insert(fortune.waiting, due)
end

-- Sees which of the variants put on drills have been dug, and which have lost their drill.
local function settle(player: Player, fortune: Fortune, plotIndex: number)
	local world = SimService.world()
	local tick = world:tick(plotIndex)
	local placed: { Placed } = {}
	for _, entry in fortune.placed do
		local variant = entry.due.variant
		-- It gets to the drill on the tick after it is sent.
		if tick <= entry.tick + 1 or world:hasVariantNext(plotIndex, entry.drillId) then
			table.insert(placed, entry)
		elseif (fortune.dug[variant] or 0) > 0 then
			fortune.dug[variant] -= 1
		else
			lose(player, fortune, entry)
		end
	end
	fortune.placed = placed
	if #placed == 0 then
		table.clear(fortune.dug)
	end
end

-- Counts a second of play: any once the client has said that the title is gone, and until then, one in which they moved.
local function countPlay(player: Player, fortune: Fortune)
	local character = player.Character
	local root = character and character.PrimaryPart
	local before, at = fortune.at, root and root.Position
	local hasMoved = before and at and math.abs(at.X - before.X) + math.abs(at.Z - before.Z) > 1
	fortune.at = at
	if arrived[player] or hasMoved then
		fortune.played += STEP_SECONDS
	end
end

local function roll(player: Player, fortune: Fortune, data: PlayerData.Data, plotIndex: number)
	countPlay(player, fortune)
	local canSee = fortune.played >= ARRIVAL_SECONDS or (arrived[player] and data.vault.cash == 0)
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
	local free = table.clone(drills)
	for _, entry in fortune.placed do
		local at = table.find(free, entry.drillId)
		if at then
			table.remove(free, at)
		end
	end
	fortune.waiting = {}
	for _, due in waiting do
		local drillId = if due.forArrival and not canSee
			then nil
			else pickDrill(plotIndex, fortune, drills, free, due.item)
		if drillId == nil then
			table.insert(fortune.waiting, due)
			continue
		end
		table.remove(free, table.find(free, drillId))
		-- Named now, while the drill has yet to dig it: a find the player can't see still says what it is.
		local item = SimService.world():digs(plotIndex, drillId)
		if SimService.issue(plotIndex, { kind = "SetNextVariant", drillId = drillId, variant = due.variant }) then
			local tick = SimService.world():tick(plotIndex)
			table.insert(fortune.placed, { due = due, drillId = drillId, item = item, tick = tick })
			due.item = due.item or item
			if due.toldAt == nil then
				due.toldAt = os.clock()
				Net.Reward.fire(player, { kind = "Variant", variant = due.variant, item = item })
			end
		end
	end
end

local sinceRolled = 0

local function step(dt: number)
	for player, fortune in fortunes do
		local plotIndex = PlotService.getPlot(player)
		if plotIndex and #fortune.placed > 0 then
			settle(player, fortune, plotIndex)
		end
	end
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

-- Whether a player was given their first Shiny but no Drill has dug it yet: nothing rare is in their Codex.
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
			table.insert(waiting, { variant = Content.tuning.firstShiny.variant, isFirst = true, forArrival = true })
		end
		fortunes[player] = {
			clock = Luck.new(0, Fresh.number),
			waiting = waiting,
			placed = {},
			dug = {},
			played = 0,
			at = nil,
		}
	end)
	ProgressService.variantForced:Connect(function(player, variant)
		local fortune = fortunes[player]
		if fortune then
			table.insert(fortune.waiting, { variant = variant, isFirst = true })
		end
	end)
	-- Only drills dig these, so a rare one is a variant that was put on one of them.
	SimService.statsDrained:Connect(function(plotIndex, stats)
		local player = PlotService.getOwner(plotIndex)
		local fortune = player and fortunes[player]
		if fortune == nil or #fortune.placed == 0 then
			return
		end
		for item, variants in stats.produced do
			if Sources.dug[item] then
				for variant, count in variants do
					fortune.dug[variant] = (fortune.dug[variant] or 0) + count
				end
			end
		end
	end)
	-- A Recore takes the finds of the run with it, all but the first Shiny if it is still owed.
	SimService.plotReset:Connect(function(plotIndex)
		local player = PlotService.getOwner(plotIndex)
		local fortune, data = player and fortunes[player], player and PlayerData.get(player)
		if fortune == nil or data == nil then
			return
		end
		for _, entry in fortune.placed do
			lose(player :: Player, fortune, entry)
		end
		local kept: { Due } = {}
		if isOwedShiny(data) then
			for _, due in fortune.waiting do
				if due.isFirst then
					table.insert(kept, due)
				end
			end
		end
		fortune.waiting, fortune.placed, fortune.dug = kept, {}, {}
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
	Net.Arrived.on(function(player)
		arrived[player] = true
	end)
	RunService.Heartbeat:Connect(FrameProbe.wrap("luck", step))
end

return LuckService
