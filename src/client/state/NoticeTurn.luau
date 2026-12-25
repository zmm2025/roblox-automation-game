--!strict
-- Whose turn it is in the notices' place at the bottom of the screen, which shows one thing at a time: the card for a
-- find, a reward or something new, the chip that asks to look at a rare find, a toast, a tip, or the chip for a stuck
-- line, in that order. While a prompt with buttons is up at the bottom, such as the finale's reward card ("Recore
-- Again", "Later") or the Offline Vault, nothing takes the place, so nothing covers its buttons; and a card waiting
-- meanwhile keeps its time for when it shows. Pure, so the tests run it under Lune. hud/Lane hands the place over.
--   NoticeTurn.wanted({ toast = true, stuck = true }) --> "toast"

export type Slot = "moment" | "discovery" | "summary" | "look" | "toast" | "stuck" | "tip"

-- What is up or waiting now. Anything left out is false.
export type State = {
	-- A screen is open, a cinematic or a rare find's big reveal is on, or a prompt with buttons is up at the bottom.
	screen: boolean?,
	cinematic: boolean?,
	reveal: boolean?,
	-- The reveal has the big words across the middle, which name their find.
	words: boolean?,
	prompt: boolean?,
	building: boolean?,
	-- What would like the place.
	moment: boolean?,
	discovery: boolean?,
	summary: boolean?,
	-- The summary is a rare find's card, which shows while the camera is on the find.
	find: boolean?,
	look: boolean?,
	toast: boolean?,
	-- The toast up is a warning, which answers something the player just did: it shows at once, and a card steps aside.
	warning: boolean?,
	stuck: boolean?,
	tip: boolean?,
	-- What has the place now, if anything.
	holder: string?,
}

local NoticeTurn = {}

-- Whether the card for a find or a reward is out of sight for now, and its time stands still: under an open screen,
-- a cinematic, a prompt, or another reveal, or while a card for something new has the place. While the camera is on a
-- rare find its own card goes first, and an unlock card waits. No card shows under the big words of a reveal.
function NoticeTurn.summaryCovered(state: State): boolean
	return state.screen == true
		or state.cinematic == true
		or state.prompt == true
		or state.words == true
		or (state.reveal == true and not state.find)
		or (state.moment == true and not state.reveal)
		or state.discovery == true
end

-- Whether a "New item!" card waits its turn rather than coming up now: it is put back, with its full time, and comes
-- once what is up has gone. A toast that has the place, such as a warning that stepped in front, is up too: the card
-- would play its flip and sound unseen behind it.
function NoticeTurn.discoveryWaits(state: State): boolean
	return state.screen == true
		or state.cinematic == true
		or state.reveal == true
		or state.prompt == true
		or state.moment == true
		or state.summary == true
		or state.holder == "toast"
end

-- The card that would like the place, if one would. Neither card for something new shows while building: what they say
-- goes in a toast then. An unlock card waits out a rare find's reveal, rather than running its time unseen under it.
function NoticeTurn.card(state: State): ("moment" | "discovery" | "summary")?
	if state.cinematic or state.prompt then
		return nil
	end
	if not state.building then
		if state.moment and not state.reveal then
			return "moment"
		elseif state.discovery then
			return "discovery"
		end
	end
	if state.summary and not NoticeTurn.summaryCovered(state) then
		return "summary"
	end
	return nil
end

-- How long something in the notices' place has left after `step` more seconds: its time runs only while it has the
-- place (`slot` is what has it now), so one that waits behind cards, a screen or a cinematic gets all of it once drawn.
function NoticeTurn.countdown(left: number, step: number, slot: string?, mine: string): number
	return if slot == mine then left - step else left
end

-- A card that a rare find goes ahead of isn't worth bringing back for less than this.
local LEAST_SECONDS = 1

-- How long a card has, and how often it has been interrupted. A card is interrupted when something takes the notices'
-- place from it: a warning, a screen, a prompt or a bigger card. `up` is whether it is being seen: it has the place, and
-- the player is there.
export type Time = { whole: number, left: number, up: boolean, breaks: number }

function NoticeTurn.time(seconds: number): Time
	return { whole = seconds, left = seconds, up = false, breaks = 0 }
end

-- The card has lost the place. Returns whether that is the end of it: it comes back once, for the time it has left, and
-- only if it was up for less than half its time. So a card never blinks on and off while a player presses something that
-- is refused again and again. One that wasn't up yet has lost nothing.
function NoticeTurn.interrupt(time: Time): boolean
	if not time.up then
		return false
	end
	time.up = false
	time.breaks += 1
	return time.breaks > 1 or time.left <= time.whole / 2
end

-- A rare find goes ahead of the card. That is no interruption, as finds can come close together: it comes back for all it
-- has left. Returns whether that is the end of it, as next to nothing was left.
function NoticeTurn.stepAside(time: Time): boolean
	if not time.up then
		return false
	end
	time.up = false
	return time.left < LEAST_SECONDS
end

-- `step` more seconds have gone by. `hasPlace` is whether the card has the notices' place, and `here` whether the player
-- is there: its time stands still while they are away, and nothing interrupts it. `forFind` is whether a rare find's
-- reveal is what has the place. Returns whether the card is over.
function NoticeTurn.pass(time: Time, step: number, hasPlace: boolean, here: boolean?, forFind: boolean?): boolean
	if not hasPlace then
		return if forFind then NoticeTurn.stepAside(time) else NoticeTurn.interrupt(time)
	end
	time.up = here ~= false
	if time.up then
		time.left -= step
	end
	return time.left <= 0
end

-- The card says more now, so it has its time again, but no more goes at coming back than it had.
function NoticeTurn.renew(time: Time, seconds: number)
	time.whole = seconds
	time.left = seconds
end

-- What has the turn now. Over an open screen, only a toast, along the top.
function NoticeTurn.wanted(state: State): Slot?
	if state.screen then
		return if state.toast then "toast" else nil
	end
	if state.prompt then
		return nil
	end
	if state.toast and state.warning then
		return "toast"
	end
	local card = NoticeTurn.card(state)
	if card then
		return card :: Slot
	end
	if state.reveal or state.cinematic then
		return nil
	end
	if state.look then
		return "look"
	elseif state.toast then
		return "toast"
	elseif state.tip then
		-- Before the stuck chip, which has no time limit: a tip goes after 8 s, so the chip still gets its turn.
		return "tip"
	elseif state.stuck then
		return "stuck"
	end
	return nil
end

return NoticeTurn
