--!strict
-- Everything the HUD shows. The UI reads the sources; whoever knows the real values calls the setters. Nothing in here
-- talks to the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage.Packages.Vide)

local source = Vide.source

export type Order = {
	-- How to word it: an entry in Strings.orders.
	titleKey: "sell" | "sellTag",
	-- The item to sell, or the tag for "sellTag".
	itemId: string,
	progress: number,
	goal: number,
	-- What it unlocks: a building id, a building and tier ("drill_mk2"), or a layer ("layer_2").
	rewardKey: string?,
	-- Finished, and waiting for the player to set off the breakthrough.
	ready: boolean?,
}

export type Tool = "place" | "remove" | "move" | "upgrade"

export type HotbarSlot = { buildingId: string, cost: number, unlocked: boolean }

-- With no kind, secondsLeft counts down to the next event.
export type Event = { kind: string?, secondsLeft: number }

export type ToastTone = "info" | "success" | "rare" | "warning"

export type Toast = {
	id: number,
	text: string,
	tone: ToastTone,
	-- An Icon name.
	icon: string?,
	-- How many times it has been shown in a row.
	count: number,
}

export type InputMode = "mouse" | "gamepad" | "touch"

-- Something new, to show big for a moment.
export type Moment = {
	id: number,
	title: string,
	name: string,
	-- An Icon name.
	icon: string,
	-- The layer that has opened, if that's what it is.
	layer: number?,
}

-- Coins flying to the cash, from a point on the screen in pixels.
export type Coins = { from: Vector2, count: number }

export type Screen = "shop" | "codex" | "recore" | "settings" | "more" | "recipes"

local MAX_TOASTS = 2
local TOAST_SECONDS = 3.5
local MOMENT_SECONDS = 2.4
-- Between two moments.
local MOMENT_GAP_SECONDS = 0.3

local Store = {
	cash = source(0),
	cashPerSecond = source(0),
	sparks = source(0),
	shards = source(0),

	currentFloor = source(1),
	deepestFloor = source(1),
	-- The Core Drill's charge towards the next breakthrough, 0 to 1.
	coreCharge = source(0),

	order = source(nil :: Order?),
	-- Goes up by one each time an order is completed.
	ordersCompleted = source(0),

	backpack = source({ count = 0, capacity = 10 }),

	buildActive = source(false),
	buildTool = source("place" :: Tool),
	-- The selected hotbar slot, or nil.
	buildSlot = source(nil :: number?),
	hotbar = source({} :: { HotbarSlot }),

	-- What the player has unlocked, by building or feature id.
	unlocks = source({} :: { [string]: boolean }),
	-- The highest tier unlocked of each building that has had one. The rest are at 1.
	tiers = source({} :: { [string]: number }),
	-- The level of each upgrade, by its id in content/Upgrades.
	upgrades = source({} :: { [string]: number }),
	-- The highest level on sale of each upgrade that a quest has put on sale.
	tracks = source({} :: { [string]: number }),
	-- Left rail buttons with something new behind them.
	dots = source({} :: { [string]: boolean }),
	codex = source({ found = 0, total = 0 }),

	event = source(nil :: Event?),
	toasts = source({} :: { [number]: Toast }),
	moment = source(nil :: Moment?),
	coins = source(nil :: Coins?),

	screen = source(nil :: Screen?),
	-- What the menu key opens.
	lastScreen = source("shop" :: Screen),

	inputMode = source("mouse" :: InputMode),
}

function Store.setCash(amount: number)
	Store.cash(amount)
end

function Store.setCashPerSecond(amount: number)
	Store.cashPerSecond(amount)
end

function Store.setCurrencies(sparks: number, shards: number)
	Store.sparks(sparks)
	Store.shards(shards)
end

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

-- Plays the order's celebration. Set the next order afterwards.
function Store.completeOrder()
	Store.ordersCompleted(Store.ordersCompleted() + 1)
end

function Store.setBackpack(count: number, capacity: number)
	Store.backpack(table.freeze({ count = count, capacity = capacity }))
end

function Store.setBuildActive(active: boolean)
	if active then
		Store.screen(nil)
	end
	Store.buildActive(active)
	if not active then
		Store.buildTool("place")
		Store.buildSlot(nil)
	end
end

function Store.toggleBuild()
	Store.setBuildActive(not Store.buildActive())
end

function Store.setBuildTool(tool: Tool)
	Store.buildTool(tool)
	if tool ~= "place" then
		Store.buildSlot(nil)
	end
end

-- Turns a tool on, or back off if it's the one in use.
function Store.toggleBuildTool(tool: Tool)
	Store.setBuildTool(if Store.buildTool() == tool then "place" else tool)
end

function Store.setHotbar(slots: { HotbarSlot })
	Store.hotbar(slots)
end

-- Selects a hotbar slot, or deselects with nil. Does nothing for a locked or empty slot.
function Store.selectSlot(index: number?)
	if index ~= nil then
		local slot = Store.hotbar()[index]
		if slot == nil or not slot.unlocked then
			return
		end
		Store.buildTool("place")
	end
	Store.buildSlot(index)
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

-- Steps back once: puts the tool away, then deselects, then leaves build mode.
function Store.cancelBuild()
	if Store.buildTool() ~= "place" then
		Store.setBuildTool("place")
	elseif Store.buildSlot() ~= nil then
		Store.selectSlot(nil)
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

function Store.setEvent(event: Event?)
	Store.event(event)
end

-- Throws coins from a point on the screen to the cash.
function Store.throwCoins(from: Vector2, count: number)
	Store.coins(table.freeze({ from = from, count = count }))
end

local lastMoment = 0
local moments: { Moment } = {}

local function showNextMoment()
	local moment = moments[1]
	if moment == nil then
		return
	end
	Store.moment(moment)
	task.delay(MOMENT_SECONDS, function()
		Store.moment(nil)
		task.wait(MOMENT_GAP_SECONDS)
		table.remove(moments, 1)
		showNextMoment()
	end)
end

-- Shows something new, once everything before it has had its turn.
function Store.celebrate(title: string, name: string, icon: string, layer: number?)
	lastMoment += 1
	table.insert(moments, table.freeze({ id = lastMoment, title = title, name = name, icon = icon, layer = layer }))
	if #moments == 1 then
		showNextMoment()
	end
end

function Store.setInputMode(mode: InputMode)
	Store.inputMode(mode)
end

function Store.openScreen(screen: Screen)
	Store.setBuildActive(false)
	Store.lastScreen(screen)
	Store.setDot(screen, false)
	Store.screen(screen)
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

local lastToast = 0
local expiry: { [number]: number } = {}

function Store.dismissToast(id: number)
	expiry[id] = nil
	if Store.toasts()[id] then
		local toasts = table.clone(Store.toasts())
		toasts[id] = nil
		Store.toasts(toasts)
	end
end

local function dismissLater(id: number)
	local due = os.clock() + TOAST_SECONDS
	expiry[id] = due
	task.delay(TOAST_SECONDS, function()
		if expiry[id] == due then
			Store.dismissToast(id)
		end
	end)
end

-- Shows a toast for a few seconds. Repeating one that's still showing counts up instead of adding another.
function Store.toast(text: string, tone: ToastTone?, icon: string?)
	local toasts = table.clone(Store.toasts())
	local oldest, count = math.huge, 0
	for id, toast in toasts do
		if toast.text == text then
			local updated = table.clone(toast)
			updated.count += 1
			toasts[id] = table.freeze(updated)
			Store.toasts(toasts)
			dismissLater(id)
			return
		end
		oldest = math.min(oldest, id)
		count += 1
	end
	if count >= MAX_TOASTS then
		toasts[oldest] = nil
		expiry[oldest] = nil
	end

	lastToast += 1
	toasts[lastToast] = table.freeze({
		id = lastToast,
		text = text,
		tone = tone or "info" :: ToastTone,
		icon = icon,
		count = 1,
	})
	Store.toasts(toasts)
	dismissLater(lastToast)
end

return Store
