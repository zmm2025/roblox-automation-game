--!strict
-- Optional advice: a small chip at the bottom of the screen, above the build bar and under the card for a find, with a
-- light bulb and a few words, such as "Upgrade a Forge". Never a step the player must do (that is on the Core Quest
-- card) and never with an arrow in the world. One at a time; it goes by itself after a while, when the player does it
-- (Tips.done), or when it's tapped away. Anything may ask for one:
--   Tips.show("spend_sparks")                         -- words from Strings.tips
--   Tips.show("upgrade_part", { part = "Forge" })     -- with values filled in
--   Tips.show("boost_recipe", { name = "Solar Crowns" }, line, "boost_recipe_x")  -- with a recipe in pictures
--                                                     (Store.TipLine), and a key of its own so it counts apart
--   Tips.done("upgrade_part")                         -- the player did it: it goes, if it's up
-- A tip comes once ever: one that was up for long enough to read, tapped away or done isn't shown again, this visit or
-- the next (state/Remembered). One that was taken down before that may come back after a while. None comes up close
-- after another, or after the Shop button's mark: see Nudges.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hints = require("../input/Hints")
local NoticeTurn = require("./NoticeTurn")
local Nudges = require("./Nudges")
local Remembered = require("./Remembered")
local Store = require("./Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Vide = require(ReplicatedStorage.Packages.Vide)

local Tips = {}

-- How long one stays up, counted only while it is drawn, and how long before the same one can come back after it was
-- taken down.
Tips.SECONDS = 8
-- How long it has to have been drawn to count as read.
Tips.READ_SECONDS = 3
local STEP_SECONDS = 0.25
Tips.AGAIN_SECONDS = 90
-- The most words a tip may have.
Tips.MOST_WORDS = 5

-- `id` is the tip's key: the words' id, or the key given for it.
type Waiting = { id: string, text: string, line: Store.TipLine?, said: Hints.Line?, action: string? }

local waiting: { Waiting } = {}
-- Read, tapped away or done: not again this visit.
local finished: { [string]: boolean } = {}
-- When each was last taken down after it had been drawn.
local lastShown: { [string]: number } = {}
local turn = 0
-- Whether the one that is up has been drawn yet: it may wait behind cards or a screen first.
local isDrawn = false
-- How much of its time it has left.
local left = 0

-- The words for a tip, or nil if it has none. For one that names a key, those without it: see Store.Tip.
function Tips.text(id: string, values: { [string]: any }?): string?
	local words = (Strings.tips :: any)[id]
	if type(words) == "table" then
		words = words.prompt
	end
	if type(words) ~= "string" then
		return nil
	end
	return if values then Text.fill(words, values) else words
end

-- How many words some text has.
function Tips.words(text: string): number
	local count = 0
	for _ in string.gmatch(text, "%S+") do
		count += 1
	end
	return count
end

local showNext: () -> ()

local function finish(id: string, forGood: boolean)
	local tip = Store.tip()
	local isUp = tip ~= nil and tip.id == id
	if forGood or (isUp and left <= Tips.SECONDS - Tips.READ_SECONDS) then
		finished[id] = true
		Remembered.tell(id)
	end
	for index = #waiting, 1, -1 do
		if waiting[index].id == id then
			table.remove(waiting, index)
		end
	end
	if isUp then
		if isDrawn then
			lastShown[id] = os.clock()
		end
		Store.tip(nil)
		turn += 1
		task.delay(0.4, showNext)
	end
end

function showNext()
	if Store.tip() ~= nil or #waiting == 0 then
		return
	end
	local wait = Nudges.left()
	if wait > 0 then
		task.delay(wait, showNext)
		return
	end
	local next = table.remove(waiting, 1)
	if next == nil then
		return
	end
	Store.tip(
		table.freeze({ id = next.id, text = next.text, line = next.line, said = next.said, action = next.action })
	)
	isDrawn = false
	Nudges.said()
	turn += 1
	local mine = turn
	-- Its time starts when it is drawn: not while cards, a screen or a cinematic have the notices' place.
	left = Tips.SECONDS
	local function step()
		if turn ~= mine then
			return
		end
		local slot = Vide.untrack(Store.noticeSlot)
		if slot == "tip" and not isDrawn then
			isDrawn = true
			Nudges.said()
		end
		left = NoticeTurn.countdown(left, STEP_SECONDS, slot, "tip")
		if left <= 0 then
			finish(next.id, true)
		else
			task.delay(STEP_SECONDS, step)
		end
	end
	task.delay(STEP_SECONDS, step)
end

-- Whether a tip, by its key, isn't to come now: it has been said, done or tapped away (this visit or an earlier one), or
-- was taken down not long ago.
function Tips.isOver(id: string): boolean
	local last = lastShown[id]
	return finished[id] or Remembered.isTold(id) or (last ~= nil and os.clock() - last < Tips.AGAIN_SECONDS)
end

-- Asks for a tip. Does nothing if it is up or waiting already, or isn't to come now.
function Tips.show(words: string, values: { [string]: any }?, line: Store.TipLine?, key: string?)
	local id = key or words
	if Tips.isOver(id) then
		return
	end
	local tip = Store.tip()
	if tip and tip.id == id then
		return
	end
	for _, one in waiting do
		if one.id == id then
			return
		end
	end
	local text = Tips.text(words, values)
	if text == nil then
		return
	end
	local said = (Strings.tips :: any)[words]
	table.insert(waiting, {
		id = id,
		text = text,
		line = line,
		said = if type(said) == "table" then said else nil,
		action = Hints.tips[words],
	})
	showNext()
end

-- The player did what it says: it goes, and isn't shown again.
function Tips.done(id: string)
	finish(id, true)
end

-- Takes it down for now, if it's up or waiting, without counting it as done: such as advice that no longer fits.
function Tips.hide(id: string)
	finish(id, false)
end

-- Tapped away.
function Tips.dismiss()
	local tip = Store.tip()
	if tip then
		finish(tip.id, true)
	end
end

return Tips
