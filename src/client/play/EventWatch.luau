--!strict
-- Hears what the server says about its events, Hyper Veins, Rush Quests and other players' rare finds, and shows it:
-- the countdown at the top, a banner when an event starts, a gold tint and sparkling belts in a Gold Rush, Overdrive's
-- charge, the Rush Quest card, and the ticker. Hyper Veins and meteors have their own modules.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Belts = require(script.Parent.Parent.factory.Belts)
local Colors = require(script.Parent.Parent.factory.Colors)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local Machines = require(script.Parent.Parent.factory.Machines)
local Meteors = require("./Meteors")
local Net = require(ReplicatedStorage.Net)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local PowerWatch = require("./PowerWatch")
local SimClient = require(script.Parent.Parent.sim.SimClient)
local StarBeacons = require(script.Parent.Parent.world.StarBeacons)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Veins = require("./Veins")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

type Schedule = { event: string?, startedAt: number, endsAt: number, nextAt: number }

local EventWatch = {}

local STORE_SECONDS = 0.25
-- How often a belt sparkles in a Gold Rush.
local SPARKLE_SECONDS = 0.12
local FILLS: { [string]: string } = {
	goldRush = "gold",
	overdrive = "blue",
	meteorShower = "orange",
	giantGeode = "pink",
}
local ICONS: { [string]: string } = {
	goldRush = "coin",
	overdrive = "bolt",
	meteorShower = "meteor",
	giantGeode = "geode",
}
local TINT_IN = TweenInfo.new(1.2, Enum.EasingStyle.Sine)
local TINT_OUT = TweenInfo.new(2, Enum.EasingStyle.Sine)

local schedule: Schedule? = nil
-- The event shown, so a change of it can be seen.
local shown: string? = nil
local tint: ColorCorrectionEffect? = nil
local overdriveOn = false
local rushSeconds = 0
-- A Rush Quest whose time ran out this long ago is put away, even if the server never said so.
local RUSH_GRACE_SECONDS = 2
local lastSparkle = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

local function nameOf(item: string): string
	local strings = (Strings.items :: any)[item]
	return if strings then strings.name else item
end

-- Gold Rush --------------------------------------------------------------------------------------------------------------

local function tintOf(): ColorCorrectionEffect
	if tint == nil then
		local made = Instance.new("ColorCorrectionEffect")
		made.Name = "EventTint"
		made.TintColor = Color3.new(1, 1, 1)
		made.Parent = Lighting
		tint = made
	end
	return tint :: ColorCorrectionEffect
end

local function setGold(on: boolean)
	local target = if on then Color3.fromHex("#ffe9a6") else Color3.new(1, 1, 1)
	TweenService:Create(tintOf(), if on then TINT_IN else TINT_OUT, {
		TintColor = target,
		Saturation = if on then 0.15 else 0,
		Brightness = if on then 0.04 else 0,
	}):Play()
end

-- Overdrive ------------------------------------------------------------------------------------------------------------

-- Every plot's drills and machines run twice as fast once Overdrive has charged.
local function setOverdrive(on: boolean)
	if on == overdriveOn then
		return
	end
	overdriveOn = on
	local times = if on then Content.events.overdrive.speedPermille / 1000 else 1
	for plotIndex = 1, WorldConfig.PLOT_COUNT do
		Machines.setBoost(plotIndex, 0, times)
	end
end

local function chargeUp()
	local plotIndex = SimClient.localPlot()
	Cues.play("OverdriveCharge")
	local seconds = Content.events.overdrive.chargeSeconds
	local chargedAt = os.clock() + seconds
	Store.toast(Strings.events.charging, "info", "bolt", nil, function(): boolean
		return os.clock() < chargedAt
	end)
	if plotIndex then
		for beat = 1, 3 do
			task.delay((beat - 1) * seconds / 3, function()
				PowerWatch.pulse(plotIndex, Store.currentFloor(), Visuals.events.overdrive)
			end)
		end
	end
end

-- The schedule ---------------------------------------------------------------------------------------------------------

local function started(kind: string)
	local strings = (Strings.events :: any)[kind]
	Store.showBanner(strings.name, strings.desc, ICONS[kind] or "star", FILLS[kind] or "pink")
	Cues.play("EventStart")
	if kind == "goldRush" then
		setGold(true)
	elseif kind == "overdrive" then
		chargeUp()
	end
end

local function ended(kind: string)
	if kind == "goldRush" then
		setGold(false)
	elseif kind == "overdrive" then
		setOverdrive(false)
	end
end

local function hearSchedule(message: any)
	schedule =
		{ event = message.event, startedAt = message.startedAt, endsAt = message.endsAt, nextAt = message.nextAt }
	if message.event == shown then
		return
	end
	if shown then
		ended(shown)
	end
	shown = message.event
	if message.event then
		-- Joining one that's under way is no surprise worth a banner, but its look still applies.
		if now() - message.startedAt < 5 then
			started(message.event)
		elseif message.event == "goldRush" then
			setGold(true)
		end
	end
end

local function updateEvent()
	local current = schedule
	if current == nil then
		Store.setEvent(nil)
		return
	end
	local time = now()
	if current.event then
		Store.setEvent({ kind = current.event, secondsLeft = math.max(math.ceil(current.endsAt - time), 0) })
		local charged = time - current.startedAt >= Content.events.overdrive.chargeSeconds
		setOverdrive(current.event == "overdrive" and charged and time < current.endsAt)
	else
		Store.setEvent({ kind = nil, secondsLeft = math.max(math.ceil(current.nextAt - time), 0) })
	end
end

-- Prizes and finds -----------------------------------------------------------------------------------------------------

-- The Giant Geode's prize, once, when it cracks.
local function hearPrize(message: any)
	local icons = {}
	for _, gem in message.gems do
		table.insert(icons, gem)
	end
	Store.celebrate(Strings.events.giantGeode.name, Strings.events.geodeCracked, icons)
	-- What it paid, in the notices, where it stays long enough to read.
	local earned = Strings.hud.earned
	local parts: { Store.SummaryPart } = {}
	if message.cash > 0 then
		local words = Text.fill(earned.gemCash, { cash = NumberFormat.cash(message.cash), count = #message.gems })
		table.insert(parts, { icon = "coin", text = words })
	end
	if message.sparks > 0 then
		table.insert(parts, { icon = "sparks", text = Wording.sparks(message.sparks) })
	end
	if #parts > 0 then
		Store.showSummary(Strings.events.geodeCracked, "geode", parts)
	end
end

-- What an event's name is, in a sentence.
local function eventName(kind: string): string
	local words = (Strings.events :: any)[kind]
	return if words then words.name else kind
end

-- Sparks for taking part, and the cash the player's part earned them, in the notices, where it stays until they have
-- been there to read it.
local function hearThanks(message: any)
	local cash = message.cash or 0
	if message.sparks <= 0 and cash <= 0 then
		return
	end
	local earned = Strings.hud.earned
	local title = if message.escaped then earned.geodeEscaped else earned.event
	local parts: { Store.SummaryPart } = {}
	if cash > 0 then
		local words = Text.fill(earned.eventCash, { cash = NumberFormat.cash(cash), event = eventName(message.event) })
		table.insert(parts, { icon = "coin", text = words })
	end
	if message.sparks > 0 then
		table.insert(parts, { icon = "sparks", text = Wording.sparks(message.sparks) })
	end
	Store.showSummary(title, ICONS[message.event] or "sparks", parts)
end

-- Cash that the player's part in an event earned them, as it comes.
local function hearEventCash(message: any)
	Store.earnInEvent(message.event, message.cash, message.total)
end

local function hearRareFind(message: any)
	local variant = (Strings.variants :: any)[message.variant]
	local item = nameOf(message.item)
	local tuning = Content.events.rareFinds
	if tuning.banner[message.variant] then
		local text = Text.fill(
			Strings.social.rareFindBanner,
			{ player = message.player, variant = variant and variant.name or message.variant, item = item }
		)
		Store.showBanner(text, Strings.social.rareFindNote, "crown", "purple", tuning.bannerSeconds)
		Cues.play("Variant")
	else
		Store.tick(
			Text.fill(Strings.social.goldenFindTicker, { player = message.player, item = item }),
			"star",
			tuning.tickerSeconds
		)
		Cues.play("Ticker")
	end
end

-- Someone's Star Beacon lit or grew. The player's own is shown by their finale or Recore; everyone else's grows by
-- itself, with a banner naming who did it.
local function hearBeacon(message: any)
	StarBeacons.hear(message)
	if message.plot == SimClient.localPlot() then
		return
	end
	local text = if message.from == 0
		then Text.fill(Strings.finale.litBanner, { player = message.player })
		else Text.fill(Strings.finale.grewBanner, { player = message.player, level = message.tier })
	Store.showBanner(Strings.finale.bannerTitle, text, "star_beacon", "gold")
	Cues.play("Ticker")
end

local function hearWorld(message: any)
	local kind = message.kind
	if kind == "Vein" or kind == "VeinEnded" or kind == "Overcharge" or kind == "Helped" then
		Veins.hear(message)
	elseif kind == "Strikes" or kind == "Struck" or kind == "StrikeGone" then
		Meteors.hear(message)
	elseif kind == "Schedule" then
		hearSchedule(message)
	elseif kind == "Prize" then
		hearPrize(message)
	elseif kind == "Thanks" then
		hearThanks(message)
	elseif kind == "EventCash" then
		hearEventCash(message)
	elseif kind == "RareFind" then
		hearRareFind(message)
	elseif kind == "BeaconLit" then
		hearBeacon(message)
	end
end

-- Rush Quests ----------------------------------------------------------------------------------------------------------

local rushEndsAt = 0
-- How long the card shows how a Rush Quest ended before it goes.
local RESULT_SECONDS = 3
-- Goes up with each Rush Quest offered, so that a result's timer can tell its card has been replaced.
local rushTurn = 0

-- Takes the card down after a while, unless a new Rush Quest has taken its place.
local function endRushIn(seconds: number)
	local turn = rushTurn
	task.delay(seconds, function()
		local rush = Store.rush()
		if turn == rushTurn and rush and (rush.won or rush.missed) then
			Store.rush(nil)
		end
	end)
end

local function setRush(change: { [string]: any })
	local rush = Store.rush()
	if rush == nil then
		return
	end
	local updated = table.clone(rush)
	for key, value in change do
		updated[key] = value
	end
	Store.rush(table.freeze(updated) :: any)
end

local function hearRush(message: any)
	if message.kind == "Offered" then
		rushTurn += 1
		rushEndsAt = message.endsAt
		rushSeconds = math.max(math.ceil(message.endsAt - now()), 1)
		Store.rush(table.freeze({
			item = message.item,
			count = message.count,
			sold = message.sold,
			secondsLeft = rushSeconds,
			seconds = Content.events.rush.durationSeconds,
			cash = message.cash,
			sparks = message.sparks,
		}))
		Cues.play("RushOffer")
	elseif message.kind == "Progress" then
		setRush({ sold = message.sold })
	elseif message.kind == "Won" then
		local rush = Store.rush()
		-- The card turns into what it paid, for a few seconds, then goes. Nothing else says it.
		setRush({
			won = true,
			sold = if rush then rush.count else 0,
			paidCash = message.cash,
			paidSparks = message.sparks or 0,
		})
		Store.rushesWon(Store.rushesWon() + 1)
		Cues.play("RushWin")
		endRushIn(RESULT_SECONDS)
	elseif message.kind == "Missed" then
		-- Quietly: the card says it ran out of time, then goes.
		setRush({ missed = true })
		endRushIn(RESULT_SECONDS)
	end
end

local function updateRush()
	local rush = Store.rush()
	if rush and not rush.won and not rush.missed then
		local left = math.max(math.ceil(rushEndsAt - now()), 0)
		if left == 0 and now() >= rushEndsAt + RUSH_GRACE_SECONDS then
			-- Its time is up and the server hasn't said it was won: it's over, whatever became of the message.
			setRush({ missed = true })
			endRushIn(RESULT_SECONDS)
		elseif left ~= rush.secondsLeft then
			setRush({ secondsLeft = left })
		end
	end
end

-- Running --------------------------------------------------------------------------------------------------------------

local function frame()
	if shown ~= "goldRush" then
		return
	end
	local clock = os.clock()
	if clock - lastSparkle < SPARKLE_SECONDS then
		return
	end
	lastSparkle = clock
	local spot = Belts.anySpot()
	if spot then
		Effects.burst(spot + Vector3.yAxis * 0.8, Colors.glow(Visuals.events.goldRush), 5)
	end
end

function EventWatch.start()
	Veins.start()
	Meteors.start()
	Net.WorldEvent.on(hearWorld)
	Net.Rush.on(hearRush)
	RunService.Heartbeat:Connect(FrameProbe.wrap("play.EventWatch", frame))
	task.spawn(function()
		while true do
			updateEvent()
			updateRush()
			task.wait(STORE_SECONDS)
		end
	end)
end

-- What is shown, for tests.
function EventWatch.state(): any
	local event = Store.event()
	local rush = Store.rush()
	local banner = Store.banner()
	local tinted = tint ~= nil and (tint :: ColorCorrectionEffect).TintColor ~= Color3.new(1, 1, 1)
	return {
		event = if event then table.clone(event) else nil,
		rush = if rush then table.clone(rush) else nil,
		vein = if Store.vein() then table.clone(Store.vein() :: any) else nil,
		overcharge = if Store.overcharge() then table.clone(Store.overcharge() :: any) else nil,
		banner = if banner then { title = banner.title, text = banner.text } else nil,
		ticker = #Store.ticker(),
		tinted = tinted,
		overdrive = overdriveOn,
		veins = Veins.state(),
		meteors = Meteors.state(),
		player = Players.LocalPlayer.Name,
	}
end

return EventWatch
