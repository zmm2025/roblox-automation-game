--!strict
-- Rare finds on the player's own plot, as they happen. The server says a variant is on its way; when its item first
-- shows up on a belt, it gets its moment there. A Shiny gets a sting and a burst, a Golden a soft flash and the camera
-- pushing in to look, and a Prismatic or a Voidheart the whole screen. Each is named once: a Prismatic or a Voidheart by
-- the big words across the middle, and any other on the card at the bottom of the screen. A reveal lasts at least
-- REVEAL_SECONDS: if the find gets to a seller sooner, a copy of it turns in the air over the seller's intake until then,
-- so it is never gone before it has been seen. Effects are pooled, flashes and camera moves are spaced out, and the big
-- moments queue, so a rush of them still reads well. While one of those has the screen, the rest waits for it to be over:
-- the notices, the cards and the button to go and look.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../state/Comfort")
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local Items = require(script.Parent.Parent.factory.Items)
local LookAt = require(script.Parent.Parent.juice.LookAt)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Luck = require(ReplicatedStorage.Shared.rules.Luck)
local Motion = require(script.Parent.Parent.factory.Motion)
local NoticeTurn = require("../state/NoticeTurn")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Ride = require(script.Parent.Parent.factory.Ride)
local Shake = require(script.Parent.Parent.juice.Shake)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local SlowMo = require(script.Parent.Parent.juice.SlowMo)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local Reveals = {}

-- Set by the guide: called when the player's first Shiny item comes into view, or isn't seen in time (with nil), to
-- say what it is and point at it.
Reveals.onFirstShiny = nil :: ((follow: (() -> Vector3?)?) -> ())?

-- A variant the server has put on a drill, waiting for its item to be seen.
type Pending = { variant: string, at: number, said: boolean, item: string? }
-- A find that is followed: where it is, nil while it's out of sight, and where it goes in the next so many seconds.
type Trail = { at: () -> Vector3?, ahead: (seconds: number) -> Ride.Ride? }
-- A big moment, waiting for its turn.
type Moment = { variant: string, item: string?, trail: Trail? }

-- The most waiting at once. A Gold Rush makes them five times as common.
local MOST_PENDING = 12
local MOST_MOMENTS = 3
-- The least time between two flashes, and between two camera moves.
local FLASH_GAP = 1
local PUSH_GAP = 5
-- A Golden's look: in, held on the find for at least REVEAL_SECONDS, and back.
local PUSH_SECONDS = 3.2
local BIG_PUSH_SECONDS = 3.2
-- The least time a reveal keeps the find in sight.
local REVEAL_SECONDS = 2.5
-- The big moment: how long the world holds still, and how long the words stay up.
local HOLD_SECONDS = 0.7
local MOMENT_SECONDS = 3.2
-- How long the button to go and look stays up.
local LOOK_SECONDS = 7
-- How long a find can be out of sight, as while a machine works on it, before it is taken to have sold.
local SOLD_SECONDS = 3
-- How near to where its line goes in somewhere a find was last seen to have gone in there.
local STOP_STUDS = 3
-- How often to look for it, which goes through every item on the plot.
local FIND_SECONDS = 0.25
-- How far an item can move between two draws and still be the same one, after a machine.
local SAME_STUDS = 14

local STINGS: { [string]: string } = {
	shiny = "Variant",
	golden = "Golden",
	prismatic = "RareMoment",
	voidheart = "RareMoment",
}
local BIG: { [string]: boolean } = { prismatic = true, voidheart = true }

local pending: { Pending } = {}
local moments: { Moment } = {}
local lastFlash, lastPush = -math.huge, -math.huge
-- What the Look button looks for.
local lookFor: { variant: string, near: Vector3? }? = nil
local lookTime: NoticeTurn.Time = NoticeTurn.time(0)
-- When the find the Look button is for was last on a belt.
local lookSeenAt = 0

local function colorOf(variant: string): Color3
	local mark = Theme.variants[variant]
	return if mark then mark.color else Theme.colors.white
end

local function flash(variant: string, strength: number)
	local now = os.clock()
	if now - lastFlash < FLASH_GAP or Comfort.still() then
		return
	end
	lastFlash = now
	Store.flashScreen(colorOf(variant), strength)
end

-- Whether the camera may go and look by itself.
local function mayPush(): boolean
	return not Comfort.still()
		and Store.screen() == nil
		and not Store.buildActive()
		and Store.cinematic() == nil
		-- Prompts with buttons, such as the Offline Vault's Claim.
		and Store.vault() == nil
		and Store.finaleReward() == nil
		and not LookAt.isPlaying()
		and os.clock() - lastPush >= PUSH_GAP
end

-- Follows an item along, and on through a machine as whatever it becomes.
local function follower(plotIndex: number, variant: string, uid: number?, start: Vector3?): Trail
	local current, last = uid, start
	local function where(): Vector3?
		local at = if current then Items.where(plotIndex, current) else nil
		if at == nil and last then
			local next, seen = Items.findRare(plotIndex, variant, last)
			if next and seen and (seen - last).Magnitude < SAME_STUDS then
				current, at = next, seen
			end
		end
		if at then
			last = at
		end
		return at
	end
	return {
		at = where,
		ahead = function(seconds)
			return if current then Items.ahead(plotIndex, current, seconds) else nil
		end,
	}
end

local function push(trail: Trail, seconds: number, wide: boolean?, onBack: (() -> ())?)
	lastPush = os.clock()
	LookAt.play(trail.at, seconds, wide, onBack, trail.ahead)
end

-- Offers a button to go and look, for when the camera can't go by itself.
local function offerLook(variant: string, near: Vector3?)
	lookFor = { variant = variant, near = near }
	lookTime = NoticeTurn.time(LOOK_SECONDS)
	lookSeenAt = os.clock()
	local lookedAt = -math.huge
	Store.setLook(variant, function(): boolean
		local now = os.clock()
		local plotIndex = SimClient.localPlot()
		if now - lookedAt >= FIND_SECONDS then
			lookedAt = now
			if plotIndex and Items.findRare(plotIndex, variant, near) then
				lookSeenAt = now
			end
		end
		return now - lookSeenAt < SOLD_SECONDS
	end)
end

-- Names the find on the card at the bottom of the screen: its variant and item in the variant's colour, and what it
-- multiplies its price by.
local function banner(variant: string, item: string?)
	local words = (Strings.variants :: any)[variant]
	if words == nil then
		return
	end
	local def = Lookup.variants[variant]
	local times = NumberFormat.commas(if def then def.multiplier else 1)
	local title = if item
		then Text.fill(Strings.reveals.findTitle, { variant = words.name, item = Wording.item(item) })
		else Text.fill(Strings.reveals.findUnknown, { variant = words.name })
	Store.showFind(variant, item, title, Text.fill(Strings.reveals.findWorth, { count = times }))
end

-- Follows a find for its reveal. If it is gone before REVEAL_SECONDS are up, such as into a seller on a short belt or
-- through the slab in a Lift, a copy of it comes up over where it went until then, and the camera stays on that.
local function lasting(trail: Trail, item: string?, variant: string): Trail
	local endsAt = os.clock() + REVEAL_SECONDS + 0.5
	local last: Vector3? = nil
	local bottom: number? = nil
	local ghost: { from: Vector3, to: Vector3, at: number }? = nil
	-- Where it could go in, for how high over that the copy can be seen.
	local ends: { Ride.End } = {}
	local function ahead(seconds: number): Ride.Ride?
		local ride = if ghost == nil then trail.ahead(seconds) else nil
		if ride then
			ends = ride.ends
		end
		return ride
	end
	ahead(REVEAL_SECONDS)
	local function where(): Vector3?
		local now = os.clock()
		if ghost then
			return ghost.from:Lerp(ghost.to, Motion.rise((now - ghost.at) / Motion.RISE_SECONDS))
		end
		local at = trail.at()
		if at and bottom == nil then
			bottom = WorldConfig.floorY(WorldConfig.floorOfY(at.Y))
		end
		if at and bottom and at.Y >= bottom and at.Y <= bottom + Ride.CEILING then
			last = at
			return at
		end
		local left = endsAt - now
		if last and bottom and item and left > 0.3 then
			local from = last :: Vector3
			local to = from + Vector3.yAxis * math.clamp(bottom + Ride.CEILING - from.Y, 0, Ride.LIFT)
			for _, stop in ends do
				local plotIndex = SimClient.localPlot() or 1
				local over = Vector3.new(WorldConfig.plotToWorldXYZ(plotIndex, stop.x, stop.over + bottom, stop.z))
				if Vector3.new(over.X - from.X, 0, over.Z - from.Z).Magnitude < STOP_STUDS then
					to = Vector3.new(from.X, over.Y, from.Z)
				end
			end
			ghost = { from = from, to = to, at = now }
			Items.ghost(item, from, to, colorOf(variant), left)
		end
		return last
	end
	return { at = where, ahead = ahead }
end

local function burst(variant: string, position: Vector3, waves: number)
	local art = Visuals.variants[variant]
	local color = colorOf(variant)
	for wave = 1, waves do
		task.delay((wave - 1) * 0.15, function()
			Effects.burst(position + Vector3.yAxis, color, art.burst, true)
			Effects.glow(position, color, art.beam * (1 + wave * 0.4))
		end)
	end
end

-- The big ones ------------------------------------------------------------------------------------------------------

local playing = false
-- Whether the player could have missed the big words that are up: they were away, or a cinematic was over them.
local missed = false

local function playMoment(moment: Moment)
	playing = true
	missed = false
	local variant = moment.variant
	local color = colorOf(variant)
	Store.setReveal(variant, moment.item)
	Cues.play("RareMoment")
	SlowMo.play(color, HOLD_SECONDS)
	local trail = if moment.trail then lasting(moment.trail, moment.item, variant) else nil
	local pushed = false
	if trail and mayPush() then
		pushed = true
		-- Further back, so that the find has room around it in the shot.
		-- Its words go as the camera comes back, so that nothing is over the HUD once that is up.
		push(trail, BIG_PUSH_SECONDS, true, function()
			Store.setReveal(nil)
		end)
	end
	task.delay(HOLD_SECONDS, function()
		Shake.add(0.7)
		flash(variant, 0.55)
		local at = if trail then trail.at() else nil
		if at then
			burst(variant, at, 3)
		end
	end)
	task.delay(MOMENT_SECONDS, function()
		Store.setReveal(nil)
		if missed then
			banner(variant, moment.item)
		end
		if trail and not pushed then
			offerLook(variant, trail.at())
		end
		playing = false
	end)
end

local function nextMoment()
	if playing or #moments == 0 or Store.cinematic() ~= nil then
		return
	end
	playMoment(table.remove(moments, 1) :: Moment)
end

-- A rare find comes into view, or was never seen in time.
local function reveal(variant: string, item: string?, trail: Trail?, said: boolean?)
	local at = if trail then trail.at() else nil
	if BIG[variant] then
		if #moments < MOST_MOMENTS then
			table.insert(moments, { variant = variant, item = item, trail = trail })
		else
			banner(variant, item)
		end
		return
	end
	Cues.play(STINGS[variant] or "Variant")
	if at then
		burst(variant, at, if variant == "golden" then 2 else 1)
	end
	local explain = Reveals.onFirstShiny
	if said and variant == "shiny" and explain then
		explain(if at and trail then trail.at else nil)
	end
	if said then
		return
	end
	if variant == "golden" then
		flash(variant, 0.3)
		if trail and at and mayPush() and Store.reveal() == nil then
			-- Named as the camera goes in, not after.
			banner(variant, item)
			push(lasting(trail, item, variant), PUSH_SECONDS)
		elseif at then
			banner(variant, item)
			offerLook(variant, at)
		else
			banner(variant, item)
		end
	else
		banner(variant, item)
	end
end

-- From the server: a variant is on its way from one of the player's drills. `said` when something else has said so.
-- The find's card at the bottom of the screen alone, for captures of it.
function Reveals.card(variant: string, item: string?)
	banner(variant, item)
end

-- `item` is what the drill digs it on, as the server says, for naming a find that is never seen.
function Reveals.announce(variant: string, said: boolean?, item: string?)
	if #pending >= MOST_PENDING then
		-- Too many at once to give each its own moment.
		banner(variant, item)
		return
	end
	table.insert(pending, { variant = variant, at = os.clock(), said = said == true, item = item })
end

-- From the server: a variant that was on its way has lost its drill, and is told of again with the next. Returns whether
-- something else had said so.
function Reveals.withdraw(variant: string, item: string?): boolean
	for index, waiting in pending do
		if waiting.variant == variant and waiting.item == item then
			table.remove(pending, index)
			return waiting.said
		end
	end
	return false
end

-- Goes and looks at what the Look button is for.
function Reveals.look()
	local wanted = lookFor
	local plotIndex = SimClient.localPlot()
	Store.setLook(nil)
	lookFor = nil
	if wanted == nil or plotIndex == nil then
		return
	end
	Store.closeScreen()
	local uid, at = Items.findRare(plotIndex, wanted.variant, wanted.near)
	if uid and at then
		local item = Items.info(plotIndex, uid)
		push(lasting(follower(plotIndex, wanted.variant, uid, at), item, wanted.variant), PUSH_SECONDS)
	end
end

-- Shows the sale of a rare item at its seller: bigger the rarer it is.
-- How much happens as a rare item sells, by its variant: bursts of its colour, and a shake. The rarer, the more; a
-- plain sale has none of it. Only the two rarest play a sound of their own.
local SOLD: { [string]: { waves: number, shake: number } } = {
	shiny = { waves = 1, shake = 0 },
	golden = { waves = 1, shake = 0.15 },
	prismatic = { waves = 2, shake = 0.4 },
	voidheart = { waves = 3, shake = 0.5 },
}

function Reveals.sold(variant: string, position: Vector3)
	local how = SOLD[variant]
	if how == nil then
		return
	end
	if BIG[variant] then
		Cues.play("RareSale")
	end
	if how.shake > 0 then
		Shake.add(how.shake)
	end
	burst(variant, position, how.waves)
end

local function seen(plotIndex: number, uid: number, itemId: string, variant: string, at: CFrame)
	if plotIndex ~= SimClient.localPlot() then
		return
	end
	for index, waiting in pending do
		if waiting.variant == variant then
			table.remove(pending, index)
			reveal(variant, itemId, follower(plotIndex, variant, uid, at.Position), waiting.said)
			return
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	if playing and Store.reveal() ~= nil and (Store.cinematic() ~= nil or not Store.here()) then
		missed = true
	end
	for index = #pending, 1, -1 do
		local waiting = pending[index]
		if now - waiting.at > Luck.UNSEEN_SECONDS then
			table.remove(pending, index)
			-- Somewhere out of sight. It still gets its moment, without the world.
			reveal(waiting.variant, waiting.item, nil, waiting.said)
		end
	end
	local look = Store.look()
	if look then
		-- Its time starts once it is drawn: after the reveal, and after its find's card and anything else before it. It
		-- goes too once the find has sold: there is nothing to look at then.
		local hasPlace = not Store.finding() and Store.noticeSlot() == "look"
		if NoticeTurn.pass(lookTime, dt, hasPlace, true, Store.finding()) or (look.still and not look.still()) then
			Store.setLook(nil)
			lookFor = nil
		end
	end
	nextMoment()
end

function Reveals.start()
	Items.rare = seen
	RunService.Heartbeat:Connect(FrameProbe.wrap("play.Reveals", step))
end

return Reveals
