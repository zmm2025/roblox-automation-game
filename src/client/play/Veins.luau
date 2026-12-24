--!strict
-- Every plot's Hyper Vein and overcharged floor, as the server tells them. A vein's node breathes between its ore's
-- colour and the vein's, with a beam of light rising out of it that anyone can see, so neighbours can come and help. The player's own shows on the HUD too, with a pointer at the edge of
-- the screen while it's out of sight. An overcharged floor's machines spin and glow faster.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Machines = require(script.Parent.Parent.factory.Machines)
local Marks = require("./Marks")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local PowerWatch = require("./PowerWatch")
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

-- `heardAt` is when this client heard of it, by os.clock: its mark's word is big for a few seconds from then.
type Vein = { floor: number, node: number, endsAt: number, hits: number, heardAt: number, mark: Marks.Mark? }
type Overcharge = { floor: number, endsAt: number }

local Veins = {}

-- Set by the guide: says what a Hyper Vein is, the first time one comes up. Returns whether it did.
Veins.explain = function(): boolean
	return false
end

local TUNING = Content.handTools.hyperVein
local STORE_SECONDS = 0.25
-- How big a node is, in studs.
local NODE_STUDS = Content.nodeSize * WorldConfig.CELL

local veins: { [number]: Vein } = {}
local overcharges: { [number]: Overcharge } = {}
local marks: Marks.Pool? = nil
-- How much wider than other marks the vein's is, for its hits, prize and time.
local MARK_WIDE = 1.75

local function now(): number
	return workspace:GetServerTimeNow()
end

local function marksOf(): Marks.Pool
	if marks == nil then
		local color = Colors.glow(Visuals.hyperVein)
		marks = Marks.pool("HyperVein", color, Strings.pickaxe.richVein.marker, 6, "pickaxe", MARK_WIDE)
	end
	return marks :: Marks.Pool
end

-- What the vein's mark says: the hits still to go and the prize, or once that is won the extra ore, and the time left.
-- On a rock with a Drill on it, that the Drill's rock is still hit by hand.
local function markWords(plotIndex: number, vein: Vein, time: number): string
	local words = Strings.pickaxe.richVein
	local left = math.max(TUNING.hitsToOvercharge - vein.hits, 0)
	local values: { [string]: string | number } = {
		hits = left,
		times = TUNING.overchargePermille // 1000,
		ore = TUNING.oreMultiplier,
		time = NumberFormat.time(math.max(math.ceil(vein.endsAt - time), 0)),
	}
	if left == 0 then
		return Text.fill(words.markerDone, values)
	end
	local def = Content.floors[vein.floor].nodes[vein.node]
	local world = SimClient.world()
	local there = if SimClient.isSubscribed(plotIndex)
		then world:buildingAt(plotIndex, vein.floor, def.x, def.z)
		else nil
	local drilled = there ~= nil and Kinds.of[there.typeId] == "drill"
	return Text.fill(if drilled then words.markerDrill else words.markerLine, values)
end

-- How far a node's middle is over the floor.
local NODE_FOOT = 2.5

-- The middle of a node, halfway up it.
function Veins.nodeCentre(plotIndex: number, floor: number, node: number): Vector3?
	local def = Content.floors[floor] and Content.floors[floor].nodes[node]
	if def == nil then
		return nil
	end
	local half = (Content.nodeSize - 1) / 2
	return WorldConfig.cellToWorld(plotIndex, floor, def.x + half, def.z + half).Position + Vector3.yAxis * NODE_FOOT
end

-- The node on a plot's floor that is its Hyper Vein now, if it has one there.
function Veins.on(plotIndex: number, floor: number): number?
	local vein = veins[plotIndex]
	return if vein and vein.floor == floor and vein.endsAt > now() then vein.node else nil
end

-- Where the player's own Hyper Vein is, for the pointer at the edge of the screen.
function Veins.own(): Vector3?
	local plotIndex = SimClient.localPlot()
	local vein = plotIndex and veins[plotIndex]
	if vein and vein.hits >= TUNING.hitsToOvercharge then
		-- Its job is done: nothing needs to point at it any more.
		return nil
	end
	return if plotIndex and vein then Veins.nodeCentre(plotIndex, vein.floor, vein.node) else nil
end

local function endVein(plotIndex: number)
	local vein = veins[plotIndex]
	veins[plotIndex] = nil
	if vein then
		FactoryView.chargeNode(plotIndex, vein.floor, vein.node, nil)
	end
	if vein and vein.mark then
		marksOf():give(vein.mark)
	end
end

local function setBoost(plotIndex: number, floor: number, times: number)
	Machines.setBoost(plotIndex, floor, times)
end

local function hearVein(message: any)
	local before = veins[message.plot]
	local isOwn = message.plot == SimClient.localPlot()
	local at = Veins.nodeCentre(message.plot, message.floor, message.node)
	if before == nil or before.floor ~= message.floor or before.node ~= message.node then
		endVein(message.plot)
		veins[message.plot] = {
			floor = message.floor,
			node = message.node,
			endsAt = message.endsAt,
			hits = message.hits,
			heardAt = os.clock(),
			mark = nil,
		}
		-- One that is already being hit is only news if it's new to this player.
		if isOwn and message.hits == 0 then
			-- The first one says what it does.
			if not Veins.explain() then
				local vein = veins[message.plot]
				Store.toast(Strings.pickaxe.richVein.spawn, "rare", "pickaxe", nil, function(): boolean
					return veins[message.plot] == vein
				end)
			end
			Cues.play("VeinSpawn", at)
		end
		return
	end
	if message.hits > before.hits and at then
		Cues.play("VeinHit", at)
		Effects.burst(at, Colors.glow(Visuals.hyperVein), 18, true)
		-- Hits after the overcharge still give extra ore, but the ring stops growing.
		local counted = math.min(message.hits, TUNING.hitsToOvercharge)
		Effects.ring(at - Vector3.yAxis * 2, Colors.glow(Visuals.hyperVein), NODE_STUDS + 4 * counted)
	end
	before.hits = message.hits
	before.endsAt = message.endsAt
end

local function hearOvercharge(message: any)
	local plotIndex = message.plot
	local before = overcharges[plotIndex]
	if before then
		setBoost(plotIndex, before.floor, 1)
		overcharges[plotIndex] = nil
	end
	if message.endsAt <= now() then
		return
	end
	overcharges[plotIndex] = { floor = message.floor, endsAt = message.endsAt }
	setBoost(plotIndex, message.floor, TUNING.overchargePermille / 1000)
	if before then
		return
	end
	-- Seen by anyone on that floor: rings run out across it.
	PowerWatch.pulse(plotIndex, message.floor, Visuals.overcharge)
	local isOwn = plotIndex == SimClient.localPlot()
	local at = Veins.nodeCentre(plotIndex, message.floor, 1)
	Cues.play("Overcharge", if isOwn then nil else at)
	if isOwn then
		local time = NumberFormat.time(math.ceil(message.endsAt - now()))
		Store.toast(Text.fill(Strings.pickaxe.richVein.overcharge, { time = time }), "rare", "bolt")
		if message.helper then
			Store.toast(
				Text.fill(Strings.pickaxe.richVein.overchargedBy, { player = message.helper }),
				"success",
				"heart"
			)
		end
	end
end

function Veins.hear(message: any)
	if message.kind == "Vein" then
		hearVein(message)
	elseif message.kind == "VeinEnded" then
		endVein(message.plot)
	elseif message.kind == "Overcharge" then
		hearOvercharge(message)
	elseif message.kind == "Helped" then
		Store.toast(Text.fill(Strings.pickaxe.richVein.helped, { player = message.player }), "success", "heart")
		Cues.play("Helped")
	end
end

-- The player helped on someone else's Hyper Vein.
function Veins.helped(plotIndex: number)
	local owner = nil
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("PlotIndex") == plotIndex then
			owner = player.DisplayName
		end
	end
	if owner then
		Store.toast(Text.fill(Strings.pickaxe.richVein.neighborHelp, { player = owner }), "success", "heart")
	end
end

local function frame()
	local clock = os.clock()
	local time = now()
	for plotIndex, vein in veins do
		if vein.endsAt <= time then
			endVein(plotIndex)
			continue
		end
		local at = Veins.nodeCentre(plotIndex, vein.floor, vein.node)
		-- Only marked while it can be seen: on the floor the camera is on.
		local seen = at ~= nil and WorldConfig.layerOfY(at.Y) == WorldConfig.layerOfY(workspace.CurrentCamera.CFrame.Y)
		if seen and vein.mark == nil then
			local mark = marksOf():take()
			-- It breathes between the vein's colour and the ore's.
			local def = Content.floors[vein.floor].nodes[vein.node]
			local art = Visuals.items[def.item]
			mark:tint(if art then Colors.of(art.color) else Colors.of(Visuals.hyperVein))
			-- Big only as news: coming back to its floor later finds it small.
			mark.since = vein.heardAt
			vein.mark = mark
		elseif not seen and vein.mark then
			marksOf():give(vein.mark :: Marks.Mark)
			vein.mark = nil
		end
		-- The node's own glow breathes in the vein's colour. Asked each frame, as a floor's drawing can be rebuilt.
		FactoryView.chargeNode(
			plotIndex,
			vein.floor,
			vein.node,
			if vein.mark then Colors.glow(Visuals.hyperVein) else nil
		)
		if vein.mark and at then
			-- Standing on the floor round the node.
			vein.mark:place(at - Vector3.yAxis * NODE_FOOT, clock)
			vein.mark:say(markWords(plotIndex, vein, time))
		end
	end
	for plotIndex, overcharge in overcharges do
		if overcharge.endsAt <= time then
			overcharges[plotIndex] = nil
			setBoost(plotIndex, overcharge.floor, 1)
		end
	end
end

local function updateStore()
	local plotIndex = SimClient.localPlot()
	local time = now()
	local vein = plotIndex and veins[plotIndex]
	Store.vein(if vein
		then table.freeze({
			hits = math.min(vein.hits, TUNING.hitsToOvercharge),
			needed = TUNING.hitsToOvercharge,
			secondsLeft = math.max(math.ceil(vein.endsAt - time), 0),
		})
		else nil)
	local overcharge = plotIndex and overcharges[plotIndex]
	Store.overcharge(if overcharge
		then table.freeze({
			floor = overcharge.floor,
			secondsLeft = math.max(math.ceil(overcharge.endsAt - time), 0),
		})
		else nil)
end

function Veins.start()
	RunService.Heartbeat:Connect(FrameProbe.wrap("play.Veins", frame))
	task.spawn(function()
		while true do
			updateStore()
			task.wait(STORE_SECONDS)
		end
	end)
end

-- What there is now, for tests.
function Veins.state(): any
	local list = {}
	for plotIndex, vein in veins do
		list[tostring(plotIndex)] =
			{ floor = vein.floor, node = vein.node, hits = vein.hits, marked = vein.mark ~= nil }
	end
	local charged = {}
	for plotIndex, overcharge in overcharges do
		charged[tostring(plotIndex)] = overcharge.floor
	end
	return { veins = list, overcharges = charged, marks = if marks then marks.made else 0 }
end

return Veins
