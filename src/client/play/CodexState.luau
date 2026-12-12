--!strict
-- The player's Codex on this side: what the server says has been found and claimed, and a card for each new discovery,
-- one at a time, never over a breakthrough, a celebration or a rare find's moment.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local Cues = require("./Cues")
local Discoveries = require("./Discoveries")
local Net = require(ReplicatedStorage.Net)
local Store = require("../state/Store")

local CodexState = {}

-- How often to see whether the next card can go up.
local CHECK_SECONDS = 0.2
-- How long the card takes to come in, flip, and be stamped.
local STAMP_SECONDS = 0.55

local queue = Discoveries.new()
local showingUntil = 0

local function blocked(): boolean
	return Store.cinematic() ~= nil or Store.moment() ~= nil or Store.reveal() ~= nil or Store.screen() ~= nil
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
	if Store.screen() == "codex" then
		-- It's all there to see.
		Discoveries.clear(queue)
	end
	-- Something bigger has come along: it makes way.
	local isBlocked = blocked()
	if queue.showing and (now >= showingUntil or isBlocked) then
		if now < showingUntil and Store.screen() ~= "codex" then
			-- Cut short, so it comes back once the bigger thing is over.
			Discoveries.putBack(queue)
			Store.setDiscovery(nil)
		else
			-- The next one waits a moment, so that the two don't run together.
			CodexState.dismiss()
		end
		return
	end
	local card = Discoveries.next(queue, isBlocked)
	if card then
		showingUntil = now + Discoveries.seconds(queue) + STAMP_SECONDS
		Store.setDiscovery(card.item, card.variant, card.more)
		task.delay(STAMP_SECONDS * 0.7, Cues.play, "Discovery")
	end
end

function CodexState.start()
	Net.Codex.on(function(message)
		Store.setCodexBook(Codex.unpack(message.items))
	end)
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since >= CHECK_SECONDS then
			since = 0
			step()
		end
	end)
end

return CodexState
