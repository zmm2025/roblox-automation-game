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
	prompt: boolean?,
	building: boolean?,
	-- What would like the place.
	moment: boolean?,
	discovery: boolean?,
	summary: boolean?,
	-- The summary is a rare find's card, which shows with its own reveal.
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
-- a cinematic, a prompt, or another reveal, or while a card for something new has the place. During a rare find's
-- reveal its own card goes first, and an unlock card waits.
function NoticeTurn.summaryCovered(state: State): boolean
	return state.screen == true
		or state.cinematic == true
		or state.prompt == true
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
