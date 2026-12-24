--!strict
-- A simulated player (tools/balance/bot.luau) on the first layers, with the game's own mark on the Shop button
-- (play/ShopWatch) and tips (guide/Advice, state/Tips) running beside them on the same clock. It writes down when each
-- comes up, and how long the player went with cash for something and nothing having said so. What the quest asks for is
-- simplified: a quest with steps asks for something until its goal starts to count, or for a goal to have something,
-- until it is met.

local Bot = require("../../../tools/balance/bot")
local place = require("../../place")

local nudged = {}

export type Said = { time: number, what: string, quest: string, cash: number }
export type Gap = { start: number, seconds: number, what: string }
export type Played = {
	said: { Said },
	-- Stretches out of Build mode, from layer 1's quest 4 on, with cash for something that nothing had said, and in all
	-- modes.
	gaps: { Gap },
	seconds: number,
	-- How long the mark was up, and how many times the Shop was opened.
	marked: number,
	opened: number,
}

-- `opensAfter` is how long after the mark comes up the player opens the Shop, on top of when they buy there. Without
-- it, only when they buy. One who `neverShops` buys nothing there: to them nothing is on sale.
export type Options = {
	persona: string,
	seed: number,
	lastLayer: number,
	opensAfter: number?,
	neverShops: boolean?,
}

local LOOK_TICKS = 5
local SHOP_SECONDS = 4
local FIRST_QUEST = 4

function nudged.play(options: Options): Played
	local bot: any = Bot.new(options.persona, options.seed, options.lastLayer)

	-- The game's client, on the bot's clock.
	local sleepers: { { thread: thread, at: number } } = {}
	local function clock(): number
		return bot:now()
	end
	local told: { [string]: boolean } = {}
	local load = place.loadWith({
		now = clock,
		services = {
			RunService = { Heartbeat = place.parts.newSignal() },
			UserInputService = {},
			Players = {},
			SoundService = {},
		},
		globals = {
			task = place.parts.taskFor(clock, function(thread: thread, at: number)
				table.insert(sleepers, { thread = thread, at = at })
			end),
			-- Vide only asks these when it makes something on screen, which nothing here does.
			typeof = typeof,
			Instance = {},
		},
		stubs = {
			["src/client/state/Remembered.luau"] = {
				isTold = function(id: string): boolean
					return told[id] == true
				end,
				tell = function(id: string)
					told[id] = true
				end,
			},
		},
	})
	local Store = load("src/client/state/Store")
	local Tips = load("src/client/state/Tips")
	local Nudges = load("src/client/state/Nudges")
	local Advice = load("src/client/guide/Advice")
	local ShopWatch = load("src/client/play/ShopWatch")
	local Progress = load("src/shared/rules/Progress")
	local Upgrades = load("src/shared/rules/Upgrades")
	ShopWatch.start()

	local played: Played = { said = {}, gaps = {}, seconds = 0, marked = 0, opened = 0 }
	local advice = Advice.new()
	local tracks: { [string]: number } = {}
	local purchases, shopUntil, opensAt = 0, 0, nil :: number?
	local wasMarked, lastTip = false, nil :: string?
	local shownKey: string? = nil
	-- What nothing has said yet that can be paid for, and since when.
	local waits: { [string]: number } = {}
	local covered: { [string]: boolean } = {}
	local ticks = 0

	local function questName(): string
		local active = Progress.active(bot.progress)
		return if active then `{active.layer}.{active.number}` else "-"
	end

	local function note(what: string)
		table.insert(played.said, { time = clock(), what = what, quest = questName(), cash = bot.wallet.cash })
	end

	local function isAsked(): boolean
		local active = Progress.active(bot.progress)
		if active == nil or active.met then
			return false
		end
		local quests = load("src/shared/content/Content").quests
		return quests[active.layer][active.number].steps ~= nil and (active.goal.kind == "have" or active.sold == 0)
	end

	local function wake()
		for index = #sleepers, 1, -1 do
			local sleeper = sleepers[index]
			if sleeper.at <= clock() + 1e-6 then
				table.remove(sleepers, index)
				if coroutine.status(sleeper.thread) == "suspended" then
					place.parts.resume(sleeper.thread)
				end
			end
		end
	end

	local function look()
		local now = clock()
		-- What the server would have told the client.
		Store.cash(bot.wallet.cash)
		Store.sparks(bot.wallet.sparks)
		Store.upgrades(table.clone(bot.levels))
		Store.tracks(table.clone(tracks))
		-- Someone who waits for cash has put the Build bar away.
		local isBuilding = bot.isBuilding and bot.waiting == nil
		Store.buildActive(isBuilding)

		-- The Shop: open for a moment around what they buy there, and when they go and see what the mark is for.
		local bought = bot.report.purchases
		while purchases < #bought do
			purchases += 1
			if bought[purchases].floor == 0 then
				shopUntil = now + SHOP_SECONDS
			end
		end
		if opensAt and now >= opensAt then
			opensAt = nil
			shopUntil = now + SHOP_SECONDS
		end
		local isOpen = now < shopUntil
		if isOpen ~= (Store.screen() == "shop") then
			if isOpen then
				played.opened += 1
				Store.openScreen("shop")
			else
				Store.closeScreen()
			end
		end
		Store.noticeSlot(if Store.tip() and not isOpen then "tip" else nil)

		-- The guide's tips, as Guide has them.
		local built = {}
		for _, building in bot.world:layout(1) do
			Advice.add(built, building.typeId, building.floor, building.tier or 1)
		end
		local facts = {
			cash = bot.wallet.cash,
			built = built,
			tiers = bot.progress.tiers,
			levels = bot.levels,
			tracks = tracks,
			deepest = bot.progress.deepest,
		}
		local wants, done = Advice.wants(facts)
		for _, key in done do
			if not told[key] then
				Tips.done(key)
			end
		end
		local isQuiet = not isAsked() and not isOpen and not isBuilding and Store.tip() == nil and Nudges.left() == 0
		local want = Advice.pick(advice, now, isQuiet, wants, Tips.isOver)
		local key = want and want.key
		if key ~= shownKey then
			if shownKey then
				Tips.hide(shownKey)
			end
			shownKey = key
		end
		if want then
			Tips.show(want.words, { name = want.name or "", part = want.name or "" }, nil, want.key)
		end

		-- What came up.
		local isMarked = Store.dots().shop == true
		if isMarked and not wasMarked then
			note("mark")
			local after = options.opensAfter
			opensAt = if after then now + after else nil
		elseif not isMarked then
			opensAt = nil
		end
		wasMarked = isMarked
		played.marked += if isMarked then LOOK_TICKS / 10 else 0
		local tip = Store.tip()
		local tipId = tip and tip.id
		if tipId ~= lastTip then
			lastTip = tipId
			if tipId then
				note(tipId)
			end
		end

		-- What can be paid for that nothing has said: the mark and the open Shop say it for all of the upgrades.
		local open: { [string]: boolean } = {}
		local funds = { cash = bot.wallet.cash, sparks = 0 }
		for id, level in bot.levels do
			if Upgrades.canBuy(bot.levels, id, funds, { tracks = tracks }) then
				local name = `{id} {level + 1}`
				open[name] = true
				if isMarked or isOpen or tipId == `shop_upgrade_{id}` then
					covered[name] = true
				end
			end
		end
		for _, one in wants do
			if one.words == "upgrade_part" then
				open[one.key] = true
				if told[one.key] or tipId == one.key then
					covered[one.key] = true
				end
			end
		end
		local active = Progress.active(bot.progress)
		local isPast = bot.progress.deepest > 1 or (active and active.number >= FIRST_QUEST)
		for name in open do
			if isPast and not covered[name] and not isBuilding then
				waits[name] = (waits[name] or 0) + LOOK_TICKS / 10
			end
		end
		for name, seconds in waits do
			if covered[name] or not open[name] then
				waits[name] = nil
				table.insert(played.gaps, { start = now, seconds = seconds, what = name })
			end
		end
	end

	local step = bot.world.step
	bot.world.step = function(world: any)
		step(world)
		ticks += 1
		for id, level in bot.progress.tracks do
			if tracks[id] ~= level then
				tracks[id] = level
				ShopWatch.unlocked()
			end
		end
		if options.neverShops then
			table.clear(bot.progress.tracks)
		end
		wake()
		if ticks % LOOK_TICKS == 0 then
			look()
		end
	end
	bot:play()
	for name, seconds in waits do
		table.insert(played.gaps, { start = clock(), seconds = seconds, what = name })
	end
	played.seconds = clock()
	return played
end

-- The longest stretch, and the least time between one thing said and the next.
function nudged.worst(played: Played): (Gap?, number)
	local longest: Gap? = nil
	for _, gap in played.gaps do
		if longest == nil or gap.seconds > longest.seconds then
			longest = gap
		end
	end
	local closest = math.huge
	for index = 2, #played.said do
		closest = math.min(closest, played.said[index].time - played.said[index - 1].time)
	end
	return longest, closest
end

-- When each came up, a line for each.
function nudged.list(played: Played): string
	local lines: { string } = {}
	for _, one in played.said do
		local at = `{one.time // 60}:{string.format("%02d", one.time // 1 % 60)}`
		table.insert(lines, `{at}  quest {one.quest}  {one.what}  (${math.floor(one.cash)})`)
	end
	return table.concat(lines, "\n")
end

return nudged
