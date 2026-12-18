--!strict
-- Rare finds on the player's own plot, as they happen. The server says a variant is on its way; when its item first
-- shows up on a belt, it gets its moment there. A Shiny gets a sting and a burst, a Golden a soft flash and the camera
-- pushing in to look, and a Prismatic or a Voidheart the whole screen. Effects are pooled, flashes and camera moves are
-- spaced out, and the big moments queue, so a rush of them still reads well. While one of those has the screen, the
-- rest waits for it to be over: the notices, the cards and the button to go and look.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../state/Comfort")
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local Items = require(script.Parent.Parent.factory.Items)
local LookAt = require(script.Parent.Parent.juice.LookAt)
local Shake = require(script.Parent.Parent.juice.Shake)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local SlowMo = require(script.Parent.Parent.juice.SlowMo)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../ui/Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local Reveals = {}

-- Set by the guide: called when the player's first Sparkling item comes into view, or isn't seen in time (with nil), to
-- say what it is and point at it.
Reveals.onFirstSparkling = nil :: ((follow: (() -> Vector3?)?) -> ())?

-- A variant the server has put on a drill, waiting for its item to be seen.
type Pending = { variant: string, at: number, said: boolean }
-- A big moment, waiting for its turn.
type Moment = { variant: string, item: string?, follow: (() -> Vector3?)? }

-- How long a variant waits to be seen before it's shown without the world, and before it's forgotten.
local UNSEEN_SECONDS = 6
-- The most waiting at once. A Gold Rush makes them five times as common.
local MOST_PENDING = 12
local MOST_MOMENTS = 3
-- The least time between two flashes, and between two camera moves.
local FLASH_GAP = 1
local PUSH_GAP = 5
local PUSH_SECONDS = 2.2
local BIG_PUSH_SECONDS = 3.2
-- The big moment: how long the world holds still, and how long the words stay up.
local HOLD_SECONDS = 0.7
local MOMENT_SECONDS = 3.2
-- How long the button to go and look stays up.
local LOOK_SECONDS = 7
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
local lookUntil = 0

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
		and not LookAt.isPlaying()
		and os.clock() - lastPush >= PUSH_GAP
end

-- Follows an item along, and on through a machine as whatever it becomes.
local function follower(plotIndex: number, variant: string, uid: number?, start: Vector3?): () -> Vector3?
	local current, last = uid, start
	return function()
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
end

local function push(follow: () -> Vector3?, seconds: number, wide: boolean?)
	lastPush = os.clock()
	LookAt.play(follow, seconds, wide)
end

-- Offers a button to go and look, for when the camera can't go by itself.
local function offerLook(variant: string, near: Vector3?)
	lookFor = { variant = variant, near = near }
	lookUntil = os.clock() + LOOK_SECONDS
	Store.setLook(variant)
end

local function banner(variant: string)
	local words = (Strings.variants :: any)[variant]
	if words then
		local mark = Theme.variants[variant]
		Store.toast(words.banner, "rare", if mark then mark.symbol else "sparkle", variant)
	end
end

local function burst(variant: string, position: Vector3, waves: number)
	local art = Visuals.variants[variant]
	local color = colorOf(variant)
	for wave = 1, waves do
		task.delay((wave - 1) * 0.15, function()
			Effects.burst(position + Vector3.yAxis, color, art.burst, true)
			Effects.ring(position, color, art.beam * (1 + wave * 0.4))
		end)
	end
end

-- The big ones ------------------------------------------------------------------------------------------------------

local playing = false

local function playMoment(moment: Moment)
	playing = true
	local variant = moment.variant
	local color = colorOf(variant)
	Store.setReveal(variant, moment.item)
	Cues.play("RareMoment")
	SlowMo.play(color, HOLD_SECONDS)
	local follow = moment.follow
	local pushed = false
	if follow and mayPush() then
		pushed = true
		-- Further back, so that the find has room around it in the shot.
		push(follow, BIG_PUSH_SECONDS, true)
	end
	task.delay(HOLD_SECONDS, function()
		Shake.add(0.7)
		flash(variant, 0.55)
		local at = if follow then follow() else nil
		if at then
			burst(variant, at, 3)
		end
	end)
	task.delay(MOMENT_SECONDS, function()
		Store.setReveal(nil)
		if follow and not pushed then
			offerLook(variant, follow())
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
local function reveal(variant: string, item: string?, follow: (() -> Vector3?)?, said: boolean?)
	local at = if follow then follow() else nil
	if BIG[variant] then
		if #moments < MOST_MOMENTS then
			table.insert(moments, { variant = variant, item = item, follow = follow })
		else
			banner(variant)
		end
		return
	end
	Cues.play(STINGS[variant] or "Variant")
	if at then
		burst(variant, at, if variant == "golden" then 2 else 1)
	end
	local explain = Reveals.onFirstSparkling
	if said and variant == "shiny" and explain then
		explain(if at then follow else nil)
	end
	if said then
		return
	end
	if variant == "golden" then
		flash(variant, 0.3)
		if follow and at and mayPush() and Store.reveal() == nil then
			push(follow, PUSH_SECONDS)
			banner(variant)
		elseif at then
			offerLook(variant, at)
		else
			banner(variant)
		end
	else
		banner(variant)
	end
end

-- From the server: a variant is on its way from one of the player's drills. `said` when something else has said so.
function Reveals.announce(variant: string, said: boolean?)
	if #pending >= MOST_PENDING then
		-- Too many at once to give each its own moment.
		banner(variant)
		return
	end
	table.insert(pending, { variant = variant, at = os.clock(), said = said == true })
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
		push(follower(plotIndex, wanted.variant, uid, at), PUSH_SECONDS)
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

local function step()
	local now = os.clock()
	for index = #pending, 1, -1 do
		local waiting = pending[index]
		if now - waiting.at > UNSEEN_SECONDS then
			table.remove(pending, index)
			-- Somewhere out of sight. It still gets its moment, without the world.
			reveal(waiting.variant, nil, nil, waiting.said)
		end
	end
	if Store.look() and Store.reveal() then
		-- Its time starts once the reveal is over.
		lookUntil = math.max(lookUntil, now + LOOK_SECONDS)
	elseif Store.look() and now > lookUntil then
		Store.setLook(nil)
		lookFor = nil
	end
	nextMoment()
end

function Reveals.start()
	Items.rare = seen
	RunService.Heartbeat:Connect(step)
end

return Reveals
