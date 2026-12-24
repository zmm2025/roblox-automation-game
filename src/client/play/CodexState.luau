--!strict
-- The player's Codex on this side: what the server says has been found and claimed, and a card for each new discovery,
-- one at a time, never over a breakthrough, a celebration or a rare find's moment. While building, each is a line in
-- the notices instead, so that nothing covers what is being built (see CardRoute).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CardRoute = require("../state/CardRoute")
local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local Cues = require("./Cues")
local Discoveries = require("./Discoveries")
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Net = require(ReplicatedStorage.Net)
local NoticeTurn = require("../state/NoticeTurn")
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Wording = require("../ui/Wording")
local FrameProbe = require("../FrameProbe")

local CodexState = {}

-- How often to see whether the next card can go up.
local CHECK_SECONDS = 0.2
-- How long the card takes to come in, flip, and be stamped.
local STAMP_SECONDS = 0.55

local queue = Discoveries.new()
-- How long the card up has left, and until when a line in the notices has a moment to itself.
local cardTime: NoticeTurn.Time? = nil
local showingUntil = 0
local lastStep = os.clock()

-- Something else has the notices' place, or a prompt with buttons is up at the bottom, such as the finale's reward
-- card: the card waits, and comes back with its full time (see NoticeTurn).
local function blocked(): boolean
	return NoticeTurn.discoveryWaits({
		screen = Store.screen() ~= nil,
		cinematic = Store.cinematic() ~= nil,
		reveal = Store.reveal() ~= nil,
		prompt = Store.finaleReward() ~= nil or Store.vault() ~= nil,
		moment = Store.moment() ~= nil,
		summary = Store.summary() ~= nil,
		holder = Store.noticeSlot(),
	})
end

local function route(): CardRoute.Route
	return CardRoute.of({ building = Store.buildActive(), revealing = Store.reveal() ~= nil })
end

-- Says a discovery in the notices instead of on its card.
local function say(card: Discoveries.Card)
	local item = Wording.item(card.item)
	if card.variant == Lookup.PLAIN then
		Store.toast(Text.fill(Strings.codex.newItem, { item = item }), "success", card.item)
	else
		local name = (Strings.variants :: any)[card.variant].name
		Store.toast(
			Text.fill(Strings.codex.newVariant, { variant = name, item = item }),
			"rare",
			card.item,
			card.variant
		)
	end
	Cues.play("Discovery")
end

-- Takes the card down, if it's still up.
function CodexState.dismiss()
	if queue.showing then
		Discoveries.finish(queue)
		Store.setDiscovery(nil)
	end
end

-- Opens the Codex at what the card shows.
function CodexState.open()
	local discovery = Store.discovery()
	CodexState.dismiss()
	Store.openCodex(if discovery then discovery.item else nil)
end

-- From the server: something was found for the first time.
function CodexState.discovered(item: string, variant: string)
	Discoveries.push(queue, item, variant)
end

local function step()
	local now = os.clock()
	local since = now - lastStep
	lastStep = now
	-- Its time runs only while it is drawn: not while it waits for the place.
	local time = cardTime
	local isSeen = false
	if queue.showing and time and Store.noticeSlot() == "discovery" then
		isSeen = NoticeTurn.pass(time, since, true)
	end
	if Store.screen() == "codex" then
		-- It's all there to see.
		Discoveries.clear(queue)
	end
	-- Something bigger has come along, or build mode has opened: it makes way.
	local isBlocked = blocked()
	local isLane = route() == "lane"
	if queue.showing and (isSeen or isBlocked or isLane) then
		if not isSeen and Store.screen() ~= "codex" then
			-- Cut short, so it comes back once the bigger thing is over, or at once in the notices, if it is to come back
			-- at all.
			Discoveries.putBack(queue, Store.reveal() ~= nil)
			Store.setDiscovery(nil)
			if isLane then
				showingUntil = now
			end
		else
			-- The next one waits a moment, so that the two don't run together.
			CodexState.dismiss()
		end
		return
	end
	if isLane and now < showingUntil then
		-- The last line has a moment to itself.
		return
	end
	local card = Discoveries.next(queue, isBlocked)
	if card and isLane then
		Discoveries.finish(queue)
		showingUntil = now + Discoveries.seconds(queue)
		say(card)
	elseif card then
		cardTime = Discoveries.time(queue, Discoveries.seconds(queue) + STAMP_SECONDS)
		Store.setDiscovery(card.item, card.variant, card.more)
		task.delay(STAMP_SECONDS * 0.7, Cues.play, "Discovery")
	end
end

function CodexState.start()
	Net.Codex.on(function(message)
		Store.setCodexBook(Codex.unpack(message.items))
	end)
	local since = 0
	RunService.Heartbeat:Connect(FrameProbe.wrap("play.CodexState", function(dt)
		since += dt
		if since >= CHECK_SECONDS then
			since = 0
			step()
		end
	end))
end

return CodexState
