--!strict
-- Everything the HUD shows. The UI reads the sources; whoever knows the real values calls the setters. Nothing in here
-- talks to the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardRoute = require("./CardRoute")
local Comfort = require("./Comfort")
local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local FindFold = require("./FindFold")
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local MomentQueue = require("./MomentQueue")
local NoticeOrder = require("./NoticeOrder")
local NoticeQueue = require("./NoticeQueue")
local NoticeTurn = require("./NoticeTurn")
local Orders = require("./Orders")
local QuestCard = require("./QuestCard")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Vide = require(ReplicatedStorage.Packages.Vide)

local source = Vide.source

export type Order = Orders.Order

export type Tool = "place" | "remove" | "move" | "upgrade" | "clear"

-- A building that the player has picked. `upgrade` is what its next Mk costs, or nil at its last. `config` is a Sorter's
-- filter or a tube's channel.
export type BuildTarget = {
	id: number,
	typeId: string,
	tier: number,
	upgrade: number?,
	refund: number,
	config: number,
	floor: number,
	-- For a tube: how many others on the plot share its colour.
	linked: number,
}

-- Where the player stands on the Recore: how many there have been, whether one can be done now, and the Star Beacon's
-- tier (0 before the finale).
export type RecoreState = { count: number, cleared: number, ready: boolean, beacon: number }

-- What it would take to build a floor again from its blueprint: the price of what can be paid for now, how many changes
-- that is, and what would be left after it. With no changes, `next` is the price of the next part of it, or `waitsFor` the
-- floor that has to be built again first.
export type Rebuild = {
	floor: number,
	price: number,
	changes: number,
	left: number,
	next: number?,
	waitsFor: number?,
}

-- What generators add to the factory's speed, and the most they can, in permille.
export type Power = { boost: number, max: number }

-- What to say about whatever is being lined up: what it costs (less than 0 pays back), and what is wrong with it.
-- `hint` goes under `text`, smaller: what to do instead, where it can't be done.
export type BuildTip = { price: number?, text: string?, hint: string?, ok: boolean }

export type HotbarSlot = { buildingId: string, cost: number, unlocked: boolean }

-- With no kind, secondsLeft counts down to the next event.
export type Event = { kind: string?, secondsLeft: number }

-- The player's own Hyper Vein: how many of the hits it needs it has had. Or its floor overcharged.
export type Vein = { hits: number, needed: number, secondsLeft: number }
export type Overcharge = { floor: number, secondsLeft: number }

-- A Rush Quest: sell `count` of an item before the time is up.
export type Rush = {
	item: string,
	count: number,
	sold: number,
	secondsLeft: number,
	seconds: number,
	cash: number,
	sparks: number,
	-- Set when it's done, for the few seconds the card shows that: won with what it paid, or missed.
	won: boolean?,
	missed: boolean?,
	paidCash: number?,
	paidSparks: number?,
}

-- One line about something someone else found.
export type TickerLine = { id: number, text: string, icon: string }

-- Words across the top of the screen for a moment: an event starting, or someone's very rare find.
export type Banner = { id: number, title: string, text: string, icon: string, fill: string }

export type ToastTone = "info" | "success" | "rare" | "warning"

export type Toast = {
	id: number,
	text: string,
	tone: ToastTone,
	-- An Icon name.
	icon: string?,
	-- How many times it has been shown in a row.
	count: number,
	-- A rare find's variant, which gives it that variant's colour and size.
	variant: string?,
}

-- What was just earned, in the notices: an event's prize or a Rush Quest's. Each part is an icon and an amount, such
-- as a coin and "+$1.48K". It stays long enough to read, or until it's tapped.
-- `next` marks the line that says what comes next.
-- A rare find's card has `variant`, and `item` when it is known: it names the find in its variant's colour. `ticket` is
-- its place in line with the toasts (see NoticeOrder). `count` is how many finds it stands for, with the rest of what
-- FindFold goes by.
export type SummaryPart = { icon: string?, text: string, next: boolean? }
export type Summary = {
	id: number,
	title: string,
	icon: string,
	parts: { SummaryPart },
	variant: string?,
	item: string?,
	ticket: number?,
	count: number?,
	mixed: boolean?,
	rank: number?,
	worth: number?,
	away: boolean?,
}

-- What the player's part in an event earned them: each amount as it comes, which pops by the cash in the event's
-- colour, and what the event has earned them in all so far, on its chip while it runs (0 once it has ended).
export type EventCash = { id: number, event: string, cash: number, total: number }

export type InputMode = "mouse" | "gamepad" | "touch"

-- Something new, to show big for a moment.
export type Moment = {
	id: number,
	title: string,
	name: string,
	-- Icon names, for each thing that's new.
	icons: { string },
	-- What else came with it.
	note: string?,
	-- "unlock" for what a quest unlocked: several of those waiting become one card. See MomentQueue.
	kind: string?,
}

-- What the guide says: a line of text, with "{key}" where the button for `action` goes.
-- `part` is the one it asks the player to put down, if any, on whichever layer: the card of that part in hand says so.
-- `upgrade` is the kind of building it asks for a Level of, if any: a press on another kind says so.
export type Guide = { text: string, action: string?, part: string?, upgrade: string? }

-- A layer that is opening, or the finale, for as long as it takes. The rest of the UI keeps out of the way.
export type Cinematic = {
	layer: number,
	-- The floor is giving way, the way down is open, the new layer has been reached, and the layer's title is leaving
	-- before the HUD comes back; or the finale is playing; or the title and the arrival on joining (see
	-- opening/Opening), which keep the HUD and the guide hidden.
	stage: "rumble" | "ride" | "arrive" | "leave" | "finale" | "title",
}

-- The finale while it plays: whether it can be skipped yet, and whether the star has lit.
export type Finale = { canSkip: boolean, lit: boolean, tier: number }

-- What the finale gave, shown once it's over with the way to Recore again. `sparks` may be 0 on a later one.
export type FinaleReward = { id: number, sparks: number, tier: number }

-- What the Offline Vault holds, and how long it has been filling in seconds. `cap` is the most it can fill for.
export type Vault = { cash: number, seconds: number, cap: number }

-- Coins flying to the cash, from a point on the screen in pixels. With an icon and an anchor, something else flying
-- somewhere else, such as Sparks to the Codex's count of them.
export type Coins = { from: Vector2, count: number, icon: string?, to: string? }

-- A new Codex entry, on a card for a moment. Tapping it opens the Codex there.
export type Discovery = { id: number, item: string, variant: string, more: number }

-- A rare find, slammed on the screen: its variant, and the item if it's known.
export type Reveal = { id: number, variant: string, item: string? }

-- A rare find that the camera could go and look at, while it can't go by itself. `still` says whether it is still there.
export type Look = { id: number, variant: string, still: NoticeQueue.Still? }

-- Where a stuck line on the player's floor breaks: its plot, floor and cell, and that cell in the world.
export type Stuck = { plotIndex: number, floor: number, x: number, z: number, at: Vector3 }

-- A soft flash over the whole screen.
export type Flash = { id: number, color: Color3, strength: number }

-- A tip: a few words of optional advice, at the bottom of the screen, and sometimes a recipe in pictures before them:
-- what goes in, what comes out and how many. See Tips.
export type TipLine = { inputs: { string }, output: string, count: number }
-- One that names a key has its words for each input in `said`, and in `action` what that key does: input/Hints picks
-- between them as things stand. `text` names none.
export type Tip = {
	id: string,
	text: string,
	line: TipLine?,
	said: { prompt: string, keyboard: string?, touch: string?, gamepad: string? }?,
	action: string?,
}

export type Screen = "shop" | "codex" | "recore" | "settings" | "build" | "quests"

local MOMENT_SECONDS = 2.6
local MOMENT_STEP_SECONDS = 0.1
-- Between two moments.
local MOMENT_GAP_SECONDS = 0.3

-- Returns how long it is since it was last asked, or made. A wait takes up to a frame longer than it is asked to, which
-- would add up over a card's time.
local function stopwatch(): () -> number
	local last = os.clock()
	return function(): number
		local now = os.clock()
		local passed = now - last
		last = now
		return passed
	end
end

local Store = {
	cash = source(0),
	cashPerSecond = source(0),
	-- Friend Boost, as the server pays it: what friends in the server add to every sale, in permille.
	friendBoost = source(0),
	sparks = source(0),
	shards = source(0),
	-- All the cash ever earned, which a Recore pays Core Shards for.
	lifetime = source(0),

	currentFloor = source(1),
	deepestFloor = source(1),
	-- The Core Drill's charge towards the next breakthrough, 0 to 1.
	coreCharge = source(0),

	-- Which of the deepest floor's quests the player is on. 0 until it's known.
	quest = source(0),
	order = source(nil :: Order?),
	-- What the Core Quest's card is in the middle of after a claim: see QuestCard, and Store.questPhase.
	questBeat = source(nil :: QuestCard.Beat?),
	-- Goes up by one each time an order is completed.
	ordersCompleted = source(0),

	backpack = source({ count = 0, capacity = 10 }),
	-- How many of what's in the backpack are gems, as far as this client has seen them go in.
	bagGems = source(0),
	-- Goes up by one with each piece of ore that flies into the bag's readout.
	bagLanded = source(0),

	buildActive = source(false),
	buildTool = source("place" :: Tool),
	-- The building that is ready to place, and the one that has been picked up to move.
	buildPart = source(nil :: string?),
	buildCarry = source(nil :: string?),
	buildTarget = source(nil :: BuildTarget?),
	buildTip = source(nil :: BuildTip?),
	-- Everything there is to build, and the first slots of the hotbar. The hotbar's last one opens the build menu.
	parts = source({} :: { HotbarSlot }),
	hotbar = source({} :: { HotbarSlot }),

	-- What the player has unlocked, by building or feature id.
	unlocks = source({} :: { [string]: boolean }),
	-- The highest tier unlocked of each building that has had one. The rest are at 1.
	tiers = source({} :: { [string]: number }),
	-- The level of each upgrade, by its id in content/Upgrades.
	upgrades = source({} :: { [string]: number }),
	-- The highest level on sale of each upgrade that a quest has put on sale.
	tracks = source({} :: { [string]: number }),
	-- The boosted recipes unlocked.
	recipes = source({} :: { [string]: boolean }),
	-- How many times as often as usual Hyper Veins come.
	veinRate = source(1),
	recore = source({ count = 0, cleared = 0, ready = false, beacon = 0 } :: RecoreState),
	-- The floor the player stands on's blueprint, while there's something to rebuild.
	rebuild = source(nil :: Rebuild?),
	-- The player's plot's power, once generators are unlocked.
	power = source(nil :: Power?),
	-- Goes up by one each time the power reaches its most.
	surges = source(0),
	-- Left rail buttons with something new behind them.
	dots = source({} :: { [string]: boolean }),
	codex = source({ found = 0, total = 0 }),
	-- Which items and variants have been found, and claimed, as the server says.
	codexBook = source({} :: Codex.State),
	-- The item to show when the Collection opens, or to go to while it is open.
	codexFocus = source(nil :: string?),
	discovery = source(nil :: Discovery?),
	reveal = source(nil :: Reveal?),
	look = source(nil :: Look?),
	-- Where the camera is while it is taken to a find: there, or on its way back. See juice/LookAt.
	looking = source(nil :: ("there" | "back")?),
	-- A line on the floor in sight that has been stuck for a while: where it breaks. See play/StuckLine.
	stuck = source(nil :: Stuck?),
	-- Whether a line of the player's has reached the Core at least once, this visit or before. See play/StuckLine.
	lineJoined = source(false),
	flash = source(nil :: Flash?),
	-- Goes up by one with each Spark that gets to where it was thrown.
	sparksLanded = source(0),

	event = source(nil :: Event?),
	vein = source(nil :: Vein?),
	overcharge = source(nil :: Overcharge?),
	rush = source(nil :: Rush?),
	eventCash = source(nil :: EventCash?),
	-- What the running event has earned the player so far, for its chip.
	eventTally = source(nil :: { event: string, total: number }?),
	-- Goes up by one each time a Rush Quest is done in time.
	rushesWon = source(0),
	ticker = source({} :: { TickerLine }),
	banner = source(nil :: Banner?),
	-- The toast that is showing: one at a time, the rest wait their turn. See NoticeQueue.
	-- The one toast up, if any, under its own id, so `#` doesn't count it: ask Lane.toast.
	toasts = source({} :: { [number]: Toast }),
	summary = source(nil :: Summary?),
	-- What the notices' place at the bottom shows now, one thing at a time: see NoticeTurn and hud/Lane.
	noticeSlot = source(nil :: NoticeTurn.Slot?),
	tip = source(nil :: Tip?),
	-- What the Shop opens at: "sparks" for what Sparks buy. Cleared once it has.
	shopFocus = source(nil :: string?),
	-- Which layer's quests the quest list shows, while it is open.
	questsLayer = source(1),
	moment = source(nil :: Moment?),
	coins = source(nil :: Coins?),
	-- Goes up by one with each coin that gets to the cash.
	coinsLanded = source(0),

	guide = source(nil :: Guide?),
	-- The part of the HUD that the guide points at: one of ui/Anchors.
	guideAnchor = source(nil :: string?),
	cinematic = source(nil :: Cinematic?),
	finale = source(nil :: Finale?),
	-- Asked to skip the finale that's playing.
	finaleSkipped = source(false),
	finaleReward = source(nil :: FinaleReward?),

	-- Waiting to be collected.
	vault = source(nil :: Vault?),
	-- The player's own things have arrived from the server.
	loaded = source(false),

	screen = source(nil :: Screen?),
	-- What the menu key opens.
	lastScreen = source("shop" :: Screen),

	inputMode = source("mouse" :: InputMode),
	-- Whether a gamepad's selection is on the HUD, or was as a screen opened over it. See input/Focus.
	hudSelected = source(false),
	-- Whether the player is there to see what happens. See Presence.
	here = source(true),
}

function Store.setCash(amount: number)
	Store.cash(amount)
end

function Store.setCashPerSecond(amount: number)
	Store.cashPerSecond(amount)
end

function Store.setCurrencies(sparks: number, shards: number, lifetime: number?)
	Store.sparks(sparks)
	Store.shards(shards)
	if lifetime then
		Store.lifetime(lifetime)
	end
end

function Store.setRecore(state: RecoreState)
	local before = Store.recore()
	if
		before.count ~= state.count
		or before.cleared ~= state.cleared
		or before.ready ~= state.ready
		or before.beacon ~= state.beacon
	then
		Store.recore(table.freeze(table.clone(state)))
	end
end

function Store.setRecipes(recipes: { [string]: boolean })
	Store.recipes(table.freeze(recipes))
end

function Store.setRebuild(rebuild: Rebuild?)
	local before = Store.rebuild()
	if
		(before == nil) ~= (rebuild == nil)
		or (
			before
			and rebuild
			and (
				before.floor ~= rebuild.floor
				or before.price ~= rebuild.price
				or before.changes ~= rebuild.changes
				or before.left ~= rebuild.left
				or before.next ~= rebuild.next
				or before.waitsFor ~= rebuild.waitsFor
			)
		)
	then
		Store.rebuild(if rebuild then table.freeze(table.clone(rebuild)) else nil)
	end
end

function Store.setPower(power: Power?)
	local before = Store.power()
	if
		(before == nil) ~= (power == nil)
		or (before and power and (before.boost ~= power.boost or before.max ~= power.max))
	then
		Store.power(if power then table.freeze(table.clone(power)) else nil)
	end
end

-- The power has just reached its most.
function Store.surge()
	Store.surges(Store.surges() + 1)
end

-- On a phone, whether the panel of layers is open: see hud/LayersPanel.
Store.layersOpen = Vide.source(false)

-- `current` is the floor the player is standing on; `deepest` the last one they have unlocked.
function Store.setFloors(current: number, deepest: number)
	Store.currentFloor(current)
	Store.deepestFloor(deepest)
end

function Store.setCoreCharge(charge: number)
	Store.coreCharge(math.clamp(charge, 0, 1))
end

function Store.setOrder(order: Order?)
	Store.order(if order then table.freeze(table.clone(order)) else nil)
end

function Store.setOrderProgress(progress: number)
	local order = Store.order()
	if order and order.progress ~= progress then
		local updated = table.clone(order)
		updated.progress = progress
		Store.order(table.freeze(updated))
	end
end

-- What the Core Quest's card is at, full or slim: both forms go by it.
function Store.questPhase(): QuestCard.Phase
	return QuestCard.phase(Store.order(), Store.questBeat() :: QuestCard.Beat?)
end

-- Goes up each time a quest is completed, so that an older celebration's timers can tell.
local beatTurn = 0

-- Celebrates the order on the card. `showNext` puts the next one on it, as the celebration ends, and `settled` is called
-- once the card says what that one waits for.
function Store.completeOrder(showNext: (() -> ())?, settled: (() -> ())?)
	beatTurn += 1
	local turn = beatTurn
	local function settle()
		Store.questBeat(nil)
		if settled then
			settled()
		end
	end
	Store.questBeat("done")
	Store.ordersCompleted(Store.ordersCompleted() + 1)
	task.delay(QuestCard.DONE_SECONDS, function()
		if turn ~= beatTurn then
			return
		end
		-- The next one goes on the card before the celebration ends, so the old one is never seen waiting again.
		if showNext then
			showNext()
		end
		local beat = QuestCard.after(Store.order())
		if beat == nil then
			settle()
			return
		end
		Store.questBeat(beat)
		task.delay(QuestCard.GOAL_SECONDS, function()
			if turn == beatTurn then
				settle()
			end
		end)
	end)
end

function Store.setBackpack(count: number, capacity: number)
	Store.backpack(table.freeze({ count = count, capacity = capacity }))
	if count == 0 then
		Store.bagGems(0)
	end
end

-- A gem went into the backpack.
function Store.addBagGem()
	Store.bagGems(Store.bagGems() + 1)
end

function Store.setBuildActive(active: boolean)
	if active then
		Store.screen(nil)
	end
	Store.buildActive(active)
	if active then
		-- Not over what's being built: a card that's up goes into the notices instead.
		Store.laneMoment()
	end
	if not active then
		Store.buildTool("place")
		Store.buildPart(nil)
		Store.buildCarry(nil)
		Store.buildTarget(nil)
		Store.buildTip(nil)
	end
end

function Store.toggleBuild()
	Store.setBuildActive(not Store.buildActive())
end

function Store.setBuildTool(tool: Tool)
	Store.buildTool(tool)
	Store.buildCarry(nil)
	Store.buildTarget(nil)
	if tool ~= "place" then
		Store.buildPart(nil)
	end
end

-- Turns a tool on, or back off if it's the one in use.
function Store.toggleBuildTool(tool: Tool)
	Store.setBuildTool(if Store.buildTool() == tool then "place" else tool)
end

function Store.setParts(parts: { HotbarSlot }, hotbar: { HotbarSlot })
	Store.parts(parts)
	Store.hotbar(hotbar)
end

-- Gets a building ready to place, starting build mode, or puts it away with nil.
function Store.holdPart(id: string?)
	if id ~= nil then
		Store.setBuildActive(true)
		Store.setBuildTool("place")
	end
	Store.buildPart(id)
end

-- The hotbar slot of what the player is holding.
function Store.buildSlot(): number?
	local part = Store.buildPart()
	if part == nil then
		return nil
	end
	local slots = Store.hotbar()
	for index, slot in slots do
		if slot.buildingId == part then
			return index
		end
	end
	return #slots + 1
end

-- Selects a hotbar slot, or deselects with nil. The one after the last opens the build menu. Does nothing for a locked
-- slot.
function Store.selectSlot(index: number?)
	local slot = if index then Store.hotbar()[index] else nil
	if index == nil then
		Store.holdPart(nil)
	elseif slot == nil then
		Store.toggleScreen("build")
	elseif slot.unlocked then
		Store.holdPart(slot.buildingId)
	end
end

-- Moves the selection left (-1) or right (1), skipping locked slots.
function Store.stepSlot(direction: number)
	local slots = Store.hotbar()
	local index = Store.buildSlot() or (if direction > 0 then 0 else #slots + 1)
	for _ = 1, #slots do
		index = (index - 1 + direction) % #slots + 1
		if slots[index].unlocked then
			Store.selectSlot(index)
			return
		end
	end
end

-- Steps back once: puts down what is being moved, then the tool, then deselects, then leaves build mode.
function Store.cancelBuild()
	if Store.buildCarry() ~= nil then
		Store.buildCarry(nil)
	elseif Store.buildTool() ~= "place" then
		Store.setBuildTool("place")
	elseif Store.buildTarget() ~= nil then
		Store.buildTarget(nil)
	elseif Store.buildPart() ~= nil then
		Store.holdPart(nil)
	else
		Store.setBuildActive(false)
	end
end

local function withFlag(flags: { [string]: boolean }, name: string, on: boolean): { [string]: boolean }
	local updated = table.clone(flags)
	updated[name] = on
	return updated
end

function Store.setUnlocked(id: string, unlocked: boolean)
	Store.unlocks(withFlag(Store.unlocks(), id, unlocked))
end

-- Everything the player has unlocked, with the tiers and the levels.
function Store.setUnlocks(
	unlocks: { [string]: boolean },
	tiers: { [string]: number },
	upgrades: { [string]: number },
	tracks: { [string]: number }
)
	Store.unlocks(table.freeze(unlocks))
	Store.tiers(table.freeze(tiers))
	Store.upgrades(table.freeze(upgrades))
	Store.tracks(table.freeze(tracks))
end

function Store.setDot(name: string, shown: boolean)
	Store.dots(withFlag(Store.dots(), name, shown))
end

function Store.setCodex(found: number, total: number)
	Store.codex(table.freeze({ found = found, total = total }))
end

function Store.setCodexBook(book: Codex.State)
	Store.codexBook(table.freeze(book))
end

-- How many Codex entries have been found and not claimed.
function Store.unclaimed(): number
	return #Codex.unclaimed(Store.codexBook())
end

-- Opens the Collection at an item: its page says how to get it.
function Store.openCodex(item: string?)
	Store.codexFocus(item)
	Store.openScreen("codex")
end

local lastShown = 0

function Store.setDiscovery(item: string?, variant: string?, more: number?)
	if item and variant then
		lastShown += 1
		Store.discovery(table.freeze({ id = lastShown, item = item, variant = variant, more = more or 0 }))
	else
		Store.discovery(nil)
	end
end

function Store.setReveal(variant: string?, item: string?)
	if variant then
		lastShown += 1
		Store.reveal(table.freeze({ id = lastShown, variant = variant, item = item }))
	else
		Store.reveal(nil)
	end
end

-- Whether a rare find has the player's attention: its reveal is on, or the camera is taken to it.
function Store.finding(): boolean
	return Store.reveal() ~= nil or Store.looking() ~= nil
end

-- Whether the HUD is put away: in a cinematic, and while the camera is taken to a find.
function Store.hudAway(): boolean
	return Store.cinematic() ~= nil or Store.looking() ~= nil
end

function Store.setLook(variant: string?, still: NoticeQueue.Still?)
	if variant then
		lastShown += 1
		Store.look(table.freeze({ id = lastShown, variant = variant, still = still }))
	else
		Store.look(nil)
	end
end

-- Flashes the screen, unless the player's Visual FX level leaves flashes out.
function Store.flashScreen(color: Color3, strength: number)
	if not Comfort.flashes() then
		return
	end
	lastShown += 1
	Store.flash(table.freeze({ id = lastShown, color = color, strength = strength }))
end

function Store.landSpark()
	Store.sparksLanded(Store.sparksLanded() + 1)
end

function Store.setEvent(event: Event?)
	Store.event(event)
	local tally = Store.eventTally()
	if tally and (event == nil or event.kind ~= tally.event) then
		-- Its total has been said in what it paid.
		Store.eventTally(nil)
	end
end

local lastEventCash = 0

-- Cash that the player's part in an event just earned them.
function Store.earnInEvent(event: string, cash: number, total: number)
	lastEventCash += 1
	Store.eventCash(table.freeze({ id = lastEventCash, event = event, cash = cash, total = total }))
	local running = Store.event()
	if total > 0 and running and running.kind == event then
		Store.eventTally(table.freeze({ event = event, total = total }))
	end
end

local TICKER_LINES = 3
local TICKER_SECONDS = 6
-- A banner is brief, however long it is asked to stay.
local BANNER_SECONDS = 2.6
local BANNER_MOST_SECONDS = 3.5
-- One waiting its turn gives up after this long: what it announces is old news by then.
local BANNER_STALE_SECONDS = 20
local lastLine = 0
local lastBanner = 0

-- Adds a line to the ticker, which goes after a while.
function Store.tick(text: string, icon: string, seconds: number?)
	lastLine += 1
	local id = lastLine
	local lines = table.clone(Store.ticker())
	table.insert(lines, table.freeze({ id = id, text = text, icon = icon }))
	while #lines > TICKER_LINES do
		table.remove(lines, 1)
	end
	Store.ticker(lines)
	task.delay(seconds or TICKER_SECONDS, function()
		local kept = {}
		for _, line in Store.ticker() do
			if line.id ~= id then
				table.insert(kept, line)
			end
		end
		Store.ticker(kept)
	end)
end

-- How often something waiting its turn looks again.
local REVEAL_WAIT_SECONDS = 0.3

-- Shows a banner across the top of the screen. `fill` is one of Theme.fills. One thing at a time: it waits for a rare
-- find's reveal, a card for something new, or the banner before it to be over.
function Store.showBanner(title: string, text: string, icon: string, fill: string, seconds: number?, askedAt: number?)
	local asked = askedAt or os.clock()
	local isBusy = Store.finding()
		or Store.moment() ~= nil
		or Store.discovery() ~= nil
		or Store.banner() ~= nil
		or Store.cinematic() ~= nil
	if isBusy then
		if os.clock() - asked < BANNER_STALE_SECONDS then
			task.delay(REVEAL_WAIT_SECONDS, Store.showBanner, title, text, icon, fill, seconds, asked)
		end
		return
	end
	lastBanner += 1
	local id = lastBanner
	Store.banner(table.freeze({ id = id, title = title, text = text, icon = icon, fill = fill }))
	task.delay(math.min(seconds or BANNER_SECONDS, BANNER_MOST_SECONDS), function()
		local banner = Store.banner()
		if banner and banner.id == id then
			Store.banner(nil)
		end
	end)
end

-- Throws coins from a point on the screen to the cash, or with an icon and an anchor, that icon to that anchor.
function Store.throwCoins(from: Vector2, count: number, icon: string?, to: string?)
	Store.coins(table.freeze({ from = from, count = Comfort.particles(count), icon = icon, to = to }))
end

function Store.setVault(vault: Vault?)
	Store.vault(if vault then table.freeze(vault) else nil)
end

function Store.setLoaded()
	Store.loaded(true)
end

local lastMoment = 0
local moments: { Moment } = {}
-- How long the first of them has, once it has been up: see NoticeTurn.Time.
local momentTime: { id: number, time: NoticeTurn.Time }? = nil
-- Goes up each time a moment is put up or taken down early, so that its timer can tell it's not the one it put up.
local momentTurn = 0

-- Set while the first moment has been taken down and is about to leave the queue.
local leaving = false

local showNextMoment: () -> ()
-- Whether a toast is up where it can be seen, and whether a card for a find or a reward is waiting its turn: the toasts
-- and the cards take turns at the bottom of the screen, one thing at a time (see the toasts and the summaries below).
local toastVisible: () -> boolean

-- Says a moment in the notices instead of on its card.
local function sayMoment(moment: Moment)
	Store.toast(
		Text.fill(Strings.hud.cardLine, { title = moment.title, name = moment.name }),
		"success",
		moment.icons[1]
	)
	if moment.note then
		Store.toast(moment.note, "success", "sparks")
	end
end

-- Takes down a moment, if it's the one that's showing.
local function endMoment(id: number)
	local moment = moments[1]
	if moment == nil or moment.id ~= id or Store.moment() == nil then
		return
	end
	Store.moment(nil)
	momentTurn += 1
	momentTime = nil
	leaving = true
	task.delay(MOMENT_GAP_SECONDS, function()
		table.remove(moments, 1)
		leaving = false
		showNextMoment()
	end)
end

function showNextMoment()
	local moment = moments[1]
	if moment == nil then
		return
	end
	local route = CardRoute.of({ building = Store.buildActive(), revealing = Store.finding() })
	local isBusy = Store.screen() ~= nil
		or Store.cinematic() ~= nil
		or route == "wait"
		or Store.finaleReward() ~= nil
		or Store.vault() ~= nil
		or Store.banner() ~= nil
		or (route ~= "lane" and toastVisible())
	if isBusy then
		-- Not over whatever they're looking at, a rare find's moment, the finale's reward, or the Vault waiting to be
		-- claimed; and not while a banner or a toast is up: one thing at a time.
		task.delay(MOMENT_GAP_SECONDS, showNextMoment)
	elseif route == "lane" then
		-- Building: a line in the notices, not over what's being built.
		table.remove(moments, 1)
		sayMoment(moment)
		task.delay(MOMENT_GAP_SECONDS, showNextMoment)
	else
		Store.moment(moment)
		momentTurn += 1
		local turn = momentTurn
		local known = momentTime
		local time = if known and known.id == moment.id then known.time else NoticeTurn.time(MOMENT_SECONDS)
		momentTime = { id = moment.id, time = time }
		local since = stopwatch()
		local function step()
			if turn ~= momentTurn then
				return
			end
			-- Its time runs only while it has the place: not while a warning has stepped in front of it, a rare find's
			-- reveal is on or a prompt is up. It comes back after one of those once: see NoticeTurn.interrupt.
			local hasPlace = Vide.untrack(Store.noticeSlot) == "moment"
			if NoticeTurn.pass(time, since(), hasPlace, true, Vide.untrack(Store.finding)) then
				endMoment(moment.id)
			else
				task.delay(MOMENT_STEP_SECONDS, step)
			end
		end
		task.delay(MOMENT_STEP_SECONDS, step)
	end
end

-- Shows something new, once everything before it has had its turn.
function Store.celebrate(title: string, name: string, icons: { string }, note: string?, kind: string?)
	lastMoment += 1
	local moment: Moment =
		{ id = lastMoment, title = title, name = name, icons = table.freeze(icons), note = note, kind = kind }
	table.insert(moments, table.freeze(moment))
	if #moments == 1 then
		showNextMoment()
	else
		moments =
			MomentQueue.collapse(moments :: any, Store.moment() ~= nil or leaving, Strings.orders.unlockCard.many) :: any
	end
end

-- Whether the unlock card up is over once something takes its place: it has been seen for long enough, or came back
-- once already.
local function momentIsOver(moment: Moment): boolean
	return momentTime ~= nil and momentTime.id == moment.id and NoticeTurn.interrupt(momentTime.time)
end

-- The card that's up, if there is one, goes into the notices instead, unless it has been seen: build mode has opened.
function Store.laneMoment()
	local moment = Store.moment()
	if moment == nil then
		return
	end
	if not momentIsOver(moment) then
		sayMoment(moment)
	end
	endMoment(moment.id)
end

function Store.dismissMoment()
	local moment = Store.moment()
	if moment then
		endMoment(moment.id)
	end
end

function Store.setGuide(guide: Guide?, anchor: string?)
	local before = Store.guide()
	if
		(before == nil) ~= (guide == nil)
		or (
			before
			and guide
			and (
				before.text ~= guide.text
				or before.action ~= guide.action
				or before.part ~= guide.part
				or before.upgrade ~= guide.upgrade
			)
		)
	then
		Store.guide(if guide then table.freeze(guide) else nil)
	end
	Store.guideAnchor(anchor)
end

-- Whether the title or the arrival on joining still has the screen.
function Store.opening(): boolean
	local cinematic = Store.cinematic()
	return cinematic ~= nil and cinematic.stage == "title"
end

-- Waits until the title and the arrival are over, for what would take the camera or the screen from them.
function Store.waitForOpening()
	while Vide.untrack(Store.opening) do
		task.wait(0.1)
	end
end

-- Toasts for when the cinematic is over.
type Said = {
	text: string,
	tone: ToastTone?,
	icon: string?,
	variant: string?,
	still: NoticeQueue.Still?,
	seconds: number?,
}
local heldToasts: { Said } = {}

-- Takes down the toast showing for a cinematic. What waits has its turn after it: nothing is dropped.
local clearToasts: () -> ()

function Store.setCinematic(cinematic: Cinematic?)
	if cinematic then
		if Store.cinematic() == nil then
			clearToasts()
		end
		Store.setBuildActive(false)
		Store.screen(nil)
	end
	Store.cinematic(if cinematic then table.freeze(cinematic) else nil)
	if cinematic == nil then
		local waiting = heldToasts
		heldToasts = {}
		for _, toast in waiting do
			Store.toast(toast.text, toast.tone, toast.icon, toast.variant, toast.still, toast.seconds)
		end
	end
end

function Store.setFinale(finale: Finale?)
	if finale == nil then
		Store.finaleSkipped(false)
	end
	Store.finale(if finale then table.freeze(finale) else nil)
end

-- Skips the finale, once it can be.
function Store.skipFinale()
	local finale = Store.finale()
	if finale and finale.canSkip then
		Store.finaleSkipped(true)
	end
end

local lastReward = 0

-- Shows what the finale gave for a while, or until it's put away.
function Store.showFinaleReward(sparks: number, tier: number, seconds: number)
	lastReward += 1
	local id = lastReward
	Store.finaleReward(table.freeze({ id = id, sparks = sparks, tier = tier }))
	task.delay(seconds, function()
		local reward = Store.finaleReward()
		if reward and reward.id == id then
			Store.finaleReward(nil)
		end
	end)
end

function Store.dismissFinaleReward()
	Store.finaleReward(nil)
end

function Store.landCoin()
	Store.coinsLanded(Store.coinsLanded() + 1)
end

function Store.landBag()
	Store.bagLanded(Store.bagLanded() + 1)
end

function Store.setInputMode(mode: InputMode)
	Store.inputMode(mode)
end

function Store.openScreen(screen: Screen)
	-- The build menu is part of build mode.
	if screen == "build" then
		Store.buildActive(true)
	else
		Store.setBuildActive(false)
		Store.lastScreen(screen)
	end
	Store.setDot(screen, false)
	Store.screen(screen)
	local moment = Store.moment()
	if moment and momentIsOver(moment) then
		endMoment(moment.id)
	elseif moment then
		-- Not over the screen: it has its turn again once the screen is closed.
		Store.moment(nil)
		momentTurn += 1
		task.delay(MOMENT_GAP_SECONDS, showNextMoment)
	end
end

-- Opens the Shop at what something buys: "sparks".
function Store.openShopAt(focus: string)
	Store.shopFocus(focus)
	Store.openScreen("shop")
end

-- Opens the list of a layer's Core Quests.
function Store.openQuests(layer: number)
	Store.questsLayer(layer)
	Store.openScreen("quests")
end

function Store.closeScreen()
	Store.screen(nil)
end

-- Opens a screen, or closes it if it's the one that's open.
function Store.toggleScreen(screen: Screen)
	if Store.screen() == screen then
		Store.closeScreen()
	else
		Store.openScreen(screen)
	end
end

-- The toasts, one at a time: see NoticeQueue.
local notices = NoticeQueue.new()
-- Goes up each time the toast showing gets a new time to go, so that an older timer can tell it has been replaced.
local toastTurn = 0
-- When the toast showing came up, and when it is due to go.
local toastShownAt = 0
local toastDue = 0
-- Whether the toasts are waiting for room on the screen, and so stay up until they get it.
local toastsHeld = false
-- The toasts and the cards for finds and rewards take tickets from the same count: first come, first shown.
local lastTicket = 0
local function takeTicket(): number
	lastTicket += 1
	return lastTicket
end

local showNextToast: () -> ()
local watchToast: () -> ()
-- Goes up each time the toast showing has something new to be true or not: it has come up, or was said again.
local toastSaid = source(0)
-- Whether showNextToast will look again soon, as it does while a card has the place at the bottom.
local toastRetrying = false

-- Whether a card has the toasts' place at the bottom of the screen now: a find's or a reward's, or one for something
-- new. Not under an open screen or a cinematic, where a toast goes along the top. See Lane.cardKind.
local function cardShown(): boolean
	if Store.cinematic() ~= nil or Store.screen() ~= nil then
		return false
	end
	if not Store.buildActive() and (Store.moment() ~= nil or Store.discovery() ~= nil) then
		return true
	end
	return Store.summary() ~= nil and not Store.summaryCovered()
end

function toastVisible(): boolean
	return notices.showing ~= nil and not toastsHeld
end

-- How many cards wait for the same place, which shortens a toast's time when there are many.
local summariesWaiting: () -> number
-- The first toast and the first card waiting, for NoticeOrder.
local function toastHead(): NoticeOrder.Head?
	local first = notices.waiting[1]
	return if first then { ticket = first.ticket, urgent = NoticeQueue.urgent(first) } else nil
end
local cardHead: () -> NoticeOrder.Head?

local function publishToast()
	local showing = notices.showing
	if showing == nil then
		Store.toasts({})
		return
	end
	Store.toasts({
		[showing.id] = table.freeze({
			id = showing.id,
			text = showing.text,
			tone = showing.tone :: ToastTone,
			icon = showing.icon,
			count = showing.count,
			variant = showing.variant,
		}),
	})
end

-- `stale` is for one that went because it no longer held, rather than because its time was up.
local function endToast(id: number, stale: boolean?)
	local showing = notices.showing
	if showing == nil or showing.id ~= id then
		return
	end
	NoticeQueue.finish(notices, if stale then nil else os.clock())
	toastTurn += 1
	publishToast()
	task.delay(NoticeQueue.GAP_SECONDS, showNextToast)
end

-- Takes the toast showing down after a while, unless it gets a new time to go first.
local function endToastIn(seconds: number)
	local showing = notices.showing
	if showing == nil then
		return
	end
	toastTurn += 1
	toastDue = os.clock() + seconds
	local turn, id = toastTurn, showing.id
	task.delay(seconds, function()
		if turn == toastTurn and not toastsHeld then
			endToast(id)
		end
	end)
end

function showNextToast()
	if notices.showing ~= nil or Store.cinematic() ~= nil or #notices.waiting == 0 then
		return
	end
	local head = toastHead() :: NoticeOrder.Head
	-- Under an open screen a toast goes along the top, so it doesn't wait for the cards, which wait for the screen.
	local card = if Store.screen() ~= nil then nil else cardHead()
	if not NoticeOrder.toastGoes(head, card, cardShown()) then
		-- A card has the place, or came first: the toast waits its turn. A warning doesn't wait.
		if not toastRetrying then
			toastRetrying = true
			task.delay(NoticeQueue.GAP_SECONDS, function()
				toastRetrying = false
				showNextToast()
			end)
		end
		return
	end
	if NoticeQueue.next(notices) then
		toastShownAt = os.clock()
		publishToast()
		endToastIn(NoticeQueue.seconds(notices, summariesWaiting()))
		toastSaid(Vide.untrack(toastSaid) + 1)
		watchToast()
	end
end

function clearToasts()
	for _, waiting in notices.waiting do
		table.insert(heldToasts, {
			text = waiting.text,
			tone = waiting.tone :: ToastTone,
			icon = waiting.icon,
			variant = waiting.variant,
			still = waiting.still,
			seconds = waiting.seconds,
		})
	end
	NoticeQueue.clear(notices)
	toastTurn += 1
	publishToast()
end

function Store.dismissToast(id: number)
	endToast(id)
end

-- How often the toast showing is asked whether it is still true, for what the Store can't tell of, such as a clock.
local STILL_SECONDS = 0.1
local toastWatched = false

-- Looks at the toast showing until it goes, if it can stop being true.
function watchToast()
	if toastWatched then
		return
	end
	toastWatched = true
	local function look()
		local showing = notices.showing
		if showing == nil or showing.still == nil then
			toastWatched = false
			return
		end
		if not NoticeQueue.holds(showing) then
			endToast(showing.id, true)
		end
		task.delay(STILL_SECONDS, look)
	end
	task.delay(STILL_SECONDS, look)
end

-- Takes down the toast showing once it is no longer true. Call it in one Vide effect, which runs it again each time
-- another toast comes up or something in the Store that its `still` reads changes: so it goes in that same frame.
function Store.dropStaleToast()
	-- Not Store.toasts, which taking it down changes.
	toastSaid()
	local showing = notices.showing
	if showing and not NoticeQueue.holds(showing) then
		Vide.untrack(function()
			endToast(showing.id, true)
			return nil
		end)
	end
end

-- Keeps the toast up while there's no room to show it, such as under a card on a small screen. Once there is, it gets
-- its full time again.
function Store.holdToasts(held: boolean)
	if held == toastsHeld then
		return
	end
	toastsHeld = held
	if not held then
		toastShownAt = os.clock()
		endToastIn(NoticeQueue.seconds(notices, summariesWaiting()))
	end
end

-- Says something in the notices for a few seconds. One shows at a time and the rest wait their turn, in line with the
-- cards for finds and rewards; saying the same thing again counts up on the one that says it. Nothing is dropped: when
-- many wait, each has less time. A warning goes at once. `variant` is for a rare find's, which looks like its variant.
-- `still` says whether it is still true, for one that can stop being so while it waits or shows, such as a quest to
-- claim: it is looked at when the toast's turn comes, and while it shows. `seconds` is for one with more to read than
-- most: it stays that long, though others wait.
function Store.toast(
	text: string,
	tone: ToastTone?,
	icon: string?,
	variant: string?,
	still: NoticeQueue.Still?,
	seconds: number?
)
	if Store.cinematic() then
		table.insert(
			heldToasts,
			{ text = text, tone = tone, icon = icon, variant = variant, still = still, seconds = seconds }
		)
		return
	end
	local added, cut = NoticeQueue.add(notices, {
		text = text,
		tone = tone or "info",
		icon = icon,
		variant = variant,
		ticket = takeTicket(),
		still = still,
		seconds = seconds,
	}, os.clock())
	if added == "bumped" then
		publishToast()
		endToastIn(NoticeQueue.seconds(notices, summariesWaiting()))
		toastSaid(Vide.untrack(toastSaid) + 1)
		watchToast()
	elseif added == "queued" then
		if notices.showing == nil then
			showNextToast()
		elseif cut and toastsHeld then
			-- The toast up is out of sight, held under a card: it steps back into line behind the warning, which shows now.
			NoticeQueue.stepAside(notices)
			toastTurn += 1
			publishToast()
			showNextToast()
		elseif not toastsHeld and (tone == "warning" or not NoticeQueue.isRepeat(notices)) then
			-- The one showing makes way sooner now that something waits behind it, and at once for a warning. A refusal
			-- said again and again keeps its time, unless this is another refusal.
			local now = os.clock()
			local wanted = if cut
				then NoticeQueue.CUT_SECONDS
				else math.max(
					toastShownAt + math.max(NoticeQueue.BUSY_SECONDS, notices.showing.seconds or 0) - now,
					NoticeQueue.CUT_SECONDS
				)
			if now + wanted < toastDue then
				endToastIn(wanted)
			end
		end
	end
end

-- What was just earned ------------------------------------------------------------------------------------------------

-- How long a summary stays in sight, unless it's tapped away. Time under an open screen or a cinematic doesn't count,
-- nor does time the player is away (see Presence), so what came while they were gone waits for them.
local SUMMARY_SECONDS = 7
-- A rare find's card is quicker: it is up while the camera looks at the find.
local FIND_SECONDS = 4.5
-- Past this many waiting, toasts included, each card is up for this share of its time.
local MOST_WAITING = NoticeQueue.MOST_WAITING
local BUSY_SHARE = 0.5
local SUMMARY_GAP_SECONDS = 0.4
local SUMMARY_STEP_SECONDS = 0.1
local summaries: { Summary } = {}
local lastSummary = 0
local summaryTurn = 0
-- How long each card that has been up has left, by its id: see NoticeTurn.Time.
local summaryTimes: { [number]: NoticeTurn.Time } = {}
-- Whether showNextSummary will look again soon, as it does while a toast is up.
local summaryRetrying = false

function summariesWaiting(): number
	return if Store.summary() ~= nil then #summaries - 1 else #summaries
end

-- A card waits for the toast that is up, but a Golden or better goes at once, while the camera is on its find: the
-- toast steps aside and has its time again after it.
local function goesAtOnce(summary: Summary): boolean
	return summary.variant ~= nil and summary.variant ~= "shiny"
end

function cardHead(): NoticeOrder.Head?
	local first = summaries[if Store.summary() ~= nil then 2 else 1]
	return if first then { ticket = first.ticket or 0, urgent = goesAtOnce(first) } else nil
end

-- Whether the card that's up is out of sight for now, and its time stands still: under an open screen or a cinematic,
-- the big words of a rare find, or while a card for something new has the same place at the bottom. A Golden's card shows
-- while the camera is on it.
function Store.summaryCovered(): boolean
	local summary = Store.summary()
	return NoticeTurn.summaryCovered({
		screen = Store.screen() ~= nil,
		cinematic = Store.cinematic() ~= nil,
		reveal = Store.finding(),
		words = Store.reveal() ~= nil,
		prompt = Store.finaleReward() ~= nil or Store.vault() ~= nil,
		moment = Store.moment() ~= nil,
		discovery = Store.discovery() ~= nil,
		find = summary ~= nil and summary.variant ~= nil,
	})
end

-- How long a card is up. One for several finds has more to read, and no camera to go with.
local function summaryTime(summary: Summary): number
	local seconds = if summary.variant and not summary.mixed then FIND_SECONDS else SUMMARY_SECONDS
	-- Nothing is dropped, so when many wait each has less time.
	return if #summaries - 1 + #notices.waiting > MOST_WAITING then seconds * BUSY_SHARE else seconds
end

local function showNextSummary()
	local summary = summaries[1]
	if summary == nil or Store.summary() ~= nil then
		return
	end
	if
		not NoticeOrder.cardGoes(cardHead() :: NoticeOrder.Head, toastHead(), toastVisible(), Store.discovery() ~= nil)
	then
		-- One thing at a time at the bottom: it has its turn once the toast or the card for something new is down, and
		-- after any toast that came first.
		if not summaryRetrying then
			summaryRetrying = true
			task.delay(SUMMARY_STEP_SECONDS, function()
				summaryRetrying = false
				showNextSummary()
			end)
		end
		return
	end
	Store.summary(summary)
	summaryTurn += 1
	local turn = summaryTurn
	summaryTimes[summary.id] = summaryTimes[summary.id] or NoticeTurn.time(summaryTime(summary))
	local since = stopwatch()
	local function step()
		if turn ~= summaryTurn then
			return
		end
		-- Its time starts when it shows, and only runs while the player is there. Something else in the notices' place
		-- interrupts it, and it comes back from that once: see NoticeTurn.interrupt.
		local up = Vide.untrack(Store.summary) :: Summary
		local hasPlace = Vide.untrack(Store.noticeSlot) == "summary" and not Vide.untrack(Store.summaryCovered)
		local forFind = Vide.untrack(Store.finding)
		if NoticeTurn.pass(summaryTimes[up.id], since(), hasPlace, Vide.untrack(Store.here), forFind) then
			Store.dismissSummary()
		else
			task.delay(SUMMARY_STEP_SECONDS, step)
		end
	end
	task.delay(SUMMARY_STEP_SECONDS, step)
end

-- Says what was just earned, once everything before it has had its turn: a title, an icon, and each amount with its
-- icon.
function Store.showSummary(title: string, icon: string, parts: { SummaryPart })
	lastSummary += 1
	table.insert(
		summaries,
		table.freeze({
			id = lastSummary,
			title = title,
			icon = icon,
			parts = table.freeze(parts),
			ticket = takeTicket(),
		})
	)
	showNextSummary()
end

-- What a card for several finds says: a run of Shiny finds counts them, and any other names the best of them, with how
-- many more there were under it.
local function sayFinds(card: FindFold.Card)
	local count = card.count or 1
	if not card.mixed then
		local words = (Strings.variants :: any)[card.variant]
		card.title = Text.fill(Strings.reveals.findMany, { count = count, variant = words and words.name or "" })
		return
	end
	local more = if card.away then Strings.reveals.moreAway else Strings.reveals.more
	card.parts = table.freeze({ table.freeze({ text = Text.fill(more, { count = count - 1 }) }) })
end

-- Names a rare find on the card at the bottom of the screen, for one that the player hasn't been told of in big words. A
-- Golden or better goes at once, while the camera is on it: ahead of anything waiting, and a card that is up makes way
-- and has its turn again after it. A Shiny waits its turn. Finds that would pile up, such as while the player is away,
-- share a card: see FindFold. `item` is the find's item, when it is known.
function Store.showFind(variant: string, item: string?, title: string, multiplier: string)
	lastSummary += 1
	local variantDef = Lookup.variants[variant]
	local itemDef = if item then Lookup.items[item] else nil
	local find: Summary = table.freeze({
		id = lastSummary,
		title = title,
		icon = item or "sparkle",
		parts = table.freeze({ table.freeze({ icon = "coin", text = multiplier }) }),
		variant = variant,
		item = item,
		ticket = takeTicket(),
		rank = if variantDef then variantDef.multiplier else 0,
		worth = if itemDef then itemDef.value else 0,
		away = not Vide.untrack(Store.here),
	})
	local up = Store.summary()
	local time = if up then summaryTimes[up.id] else nil
	local change = FindFold.add(summaries :: { any }, up ~= nil, find :: any, sayFinds)
	if change == "changed" then
		-- What is up says more now, so it has its time again. It may be under the new find's id.
		local changed = summaries[1]
		if up and time then
			summaryTimes[up.id] = nil
			NoticeTurn.renew(time, summaryTime(changed))
			summaryTimes[changed.id] = time
		end
		Store.summary(changed)
		return
	elseif change == "aside" and up then
		-- It is next in line, to come back for the time it has left.
		if time and NoticeTurn.stepAside(time) then
			table.remove(summaries, 2)
			summaryTimes[up.id] = nil
		end
		Store.summary(nil)
		summaryTurn += 1
	end
	showNextSummary()
end

function Store.dismissSummary()
	local summary = Store.summary()
	if summary == nil then
		return
	end
	summaryTimes[summary.id] = nil
	table.remove(summaries, 1)
	Store.summary(nil)
	summaryTurn += 1
	task.delay(SUMMARY_GAP_SECONDS, showNextSummary)
end

return Store
