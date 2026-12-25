--!strict
-- A claim, from what the server says to what the two forms of the Core Quest's card show: they answer it in the same
-- frame, never go back to its Claim, and a notice about it goes with it. On the real HUD: see tests/uikit.

local QuestCard = require("../../../src/client/state/QuestCard")
local Strings = require("../../../src/shared/content/Strings")
local place = require("../../place")
local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local Upgrades = place.load("src/shared/rules/Upgrades")

local none = function() end
local FRAME = 1 / 60

describe("what the quest card is at", function()
	it("goes from the goal to the claim, and on a claim to the celebration", function()
		expect(QuestCard.phase(nil)).toBe("goal")
		expect(QuestCard.phase({})).toBe("goal")
		expect(QuestCard.phase({ claimable = true })).toBe("claim")
		expect(QuestCard.phase({ claimable = true }, "done")).toBe("done")
		expect(QuestCard.phase({ ready = true })).toBe("down")
		expect(QuestCard.phase({ recore = true, ready = false })).toBe("recore")
		-- The next one's goal first, where it is met already.
		expect(QuestCard.after({ claimable = true })).toBe("goal")
		expect(QuestCard.phase({ claimable = true }, "goal")).toBe("goal")
		expect(QuestCard.after({})).toBe(nil)
		expect(QuestCard.after({ ready = true })).toBe(nil)
	end)
end)

describe("a claim on the HUD", function()
	local ui: any, Store: any, gui: any
	local heard: { [string]: (any) -> () }
	local claims: number
	local sounds: { string }

	-- What the server says, in the order it says it.
	local function progress(quest: number, sold: number, count: number, met: boolean)
		heard.Progress({ layer = 1, quest = quest, sold = sold, count = count, coreCharge = 0, met = met, ready = 0 })
	end
	local function meet(quest: number, count: number)
		heard.Reward({ kind = "QuestMet", layer = 1, quest = quest })
		progress(quest, count, count, true)
	end
	-- Claims a quest, whose next one may be met already.
	local function claim(quest: number, nextIsMet: boolean)
		heard.Reward({ kind = "Quest", layer = 1, quest = quest, sparks = 3 })
		if nextIsMet then
			meet(quest + 1, 4)
		else
			progress(quest + 1, 0, 4, false)
		end
	end

	-- What the server says the player has unlocked, after this many Recores.
	local function unlocked(recores: number, has: { [string]: any }?)
		local message: { [string]: any } = {
			buildings = {},
			tiers = {},
			upgrades = {},
			tracks = {},
			codexLuck = false,
			codexFound = 0,
			codexTotal = 1,
			recipes = {},
			recores = recores,
			cleared = if recores > 0 then 4 else 0,
			recoreReady = false,
			beacon = 0,
			veinRate = 1,
		}
		for name, value in has or {} :: { [string]: any } do
			message[name] = value
		end
		heard.Unlocks(message)
	end

	local function start(building: boolean)
		heard, claims, sounds = {}, 0, {}
		local net = setmetatable({}, {
			__index = function(_, name: string)
				return {
					on = function(handler)
						heard[name] = handler
					end,
					fire = function()
						if name == "ClaimQuest" then
							claims += 1
						end
					end,
				}
			end,
		})
		ui = uikit.new({
			["build/net/Client.luau"] = net,
			["src/shared/Assets.luau"] = {
				has = function()
					return false
				end,
			},
			["src/client/factory/Pieces.luau"] = {},
			["src/client/factory/FactoryView.luau"] = {},
			["src/client/build/BuildMode.luau"] = { configure = none, rebuild = none },
			["src/client/guide/Guide.luau"] = { track = none },
			["src/client/juice/LookAt.luau"] = { skip = none },
			["src/client/juice/Breakthrough.luau"] = {},
			["src/client/juice/Finale.luau"] = {},
			["src/client/play/Reveals.luau"] = {},
			["src/client/play/Cues.luau"] = {
				play = function(name)
					table.insert(sounds, name)
				end,
			},
			["src/client/play/StuckLine.luau"] = { show = none },
			["src/client/ui/WorldLabels.luau"] = { setKeepOut = none },
		})
		Store = ui.load("src/client/state/Store")
		gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			local made = {}
			for _, view in { "hud/Hud", "hud/MomentCard", "hud/Notices" } do
				table.insert(made, ui.load(`src/client/ui/{view}`)())
			end
			return made
		end, gui)
		ui.services.RunService.IsStudio = function()
			return false
		end
		ui.load("src/client/play/PlayerState").start()
		Store.setLoaded()
		Store.setBuildActive(building)
		progress(2, 3, 4, false)
		ui.run(0.5)
	end

	local function named(parent: any, name: string): any
		for _, one in ui.inside(parent) do
			if one.Name == name then
				return one
			end
		end
		error(`no {name}`)
	end
	-- What one of the cards shows: its words, and whether its button is there.
	local function shows(card: string): string
		local at = named(gui, card)
		local words = named(at, "Title").Text
		return if named(at, "Claim").Visible then `{words} [{Strings.orders.claim}]` else words
	end
	local function hasClaim(said: string): boolean
		return string.find(said, Strings.orders.claim, 1, true) ~= nil
	end
	local CARDS = { "OrderCard", "OrderSlim" }
	local function toastText(): string?
		for _, toast in Store.toasts() do
			return toast.text
		end
		return nil
	end

	it("is answered by both forms in the same frame, for as long, and never goes back to the old Claim", function()
		start(true)
		meet(2, 4)
		ui.run(0.2)
		for _, card in CARDS do
			expect(hasClaim(shows(card))).toBe(true)
		end
		claim(2, false)
		local ended: { [string]: number } = {}
		for tick = 0, 180 do
			for _, card in CARDS do
				local said = shows(card)
				-- Not one frame with a button, from the claim on.
				expect(hasClaim(said)).toBe(false)
				if said ~= Strings.orders.complete and ended[card] == nil then
					ended[card] = tick * FRAME
				end
			end
			ui.run(FRAME)
		end
		expect(ended.OrderCard).toBe(ended.OrderSlim)
		expect(math.abs(ended.OrderCard - QuestCard.DONE_SECONDS) < 0.1).toBe(true)
	end)

	it("shows the next quest's own goal, full, before its Claim when that one is met already", function()
		start(true)
		meet(2, 4)
		ui.run(0.2)
		claim(2, true)
		local seen: { string } = {}
		for _ = 1, 240 do
			local said = shows("OrderSlim")
			if seen[#seen] ~= said then
				table.insert(seen, said)
			end
			expect(shows("OrderCard") == Strings.orders.complete).toBe(said == Strings.orders.complete)
			ui.run(FRAME)
		end
		expect(#seen).toBe(3)
		expect(seen[1]).toBe(Strings.orders.complete)
		expect(seen[2] ~= Strings.orders.complete).toBe(true)
		expect(hasClaim(seen[2])).toBe(false)
		expect(seen[3]).toBe(`{Strings.orders.met} [{Strings.orders.claim}]`)
	end)

	it("takes a second press on the same Claim for nothing, and the next quest's own press for a claim", function()
		start(true)
		local QuestLook = ui.load("src/client/ui/hud/QuestLook")
		local Quests = ui.load("src/client/play/Quests")
		local looked = 0
		local function press()
			QuestLook.press(function()
				looked += 1
			end)
		end
		press()
		expect(looked).toBe(1)
		meet(2, 4)
		press()
		expect(claims).toBe(1)
		claim(2, true)
		-- Twice a second, through the celebration and the next quest's goal, up to its Claim.
		local waited = 0
		while Store.questPhase() ~= "claim" do
			expect(waited < 5).toBe(true)
			press()
			-- And whatever else asks to claim it.
			Quests.claim()
			expect(claims).toBe(1)
			expect(looked).toBe(1)
			expect(QuestLook.tooltip()).toBe(nil)
			ui.run(0.45)
			waited += 0.45
		end
		expect(waited > QuestCard.DONE_SECONDS + QuestCard.GOAL_SECONDS - 0.1).toBe(true)
		press()
		expect(claims).toBe(2)
	end)

	it("says why a purchase was refused, though the cash and the price of the one before are not here yet", function()
		start(false)
		-- Enough for one level of Pickaxe Power, and not for two. Both answers come at once.
		local first = Upgrades.price({}, "pickaxe_power") :: any
		local second = Upgrades.price({ pickaxe_power = 2 }, "pickaxe_power") :: any
		Store.setCash(first.amount + 5)
		heard.UpgradeResult({ ok = true, id = "pickaxe_power", count = 1 })
		heard.UpgradeResult({ ok = false, id = "pickaxe_power", count = 0, reason = "CannotAfford" })
		ui.run(0.1)
		local words = Strings.build.reasons.cantAfford
		expect(toastText()).toBe(words)
		-- Then what it cost. It is still too dear.
		Store.setUnlocks({}, {}, { pickaxe_power = 2 }, {})
		ui.run(0.1)
		expect(toastText()).toBe(words)
		Store.setCash(5)
		ui.run(0.3)
		expect(toastText()).toBe(words)
		Store.setCash(second.amount - 1)
		ui.run(0.3)
		expect(toastText()).toBe(words)
		-- And now it isn't.
		Store.setCash(second.amount)
		ui.run(0.1)
		expect(toastText()).toBe(nil)
	end)

	it("takes its notice down the moment the quest is claimed", function()
		start(true)
		meet(2, 4)
		ui.run(0.5)
		expect(toastText()).toBe(Strings.orders.claimWhileBuilding)
		claim(2, false)
		expect(toastText()).toBe(nil)
	end)

	it("never says a quest can be claimed after it was, when the notice waited behind a card", function()
		start(true)
		Store.showFind("shiny", "sunstone_bar", "Shiny Sun Bar!", "10x cash")
		ui.run(0.5)
		meet(2, 4)
		ui.run(1)
		expect(toastText()).toBe(nil)
		claim(2, false)
		for _ = 1, 100 do
			ui.run(0.1)
			expect(toastText() ~= Strings.orders.claimWhileBuilding).toBe(true)
		end
	end)

	it("says so again for the next quest once its Claim is up, and not outside Build mode", function()
		start(true)
		meet(2, 4)
		ui.run(0.5)
		claim(2, true)
		local said: number? = nil
		for tick = 1, 100 do
			ui.run(0.1)
			if toastText() == Strings.orders.claimWhileBuilding then
				said = said or tick
				expect(Store.questPhase()).toBe("claim")
			end
		end
		expect(said ~= nil).toBe(true)

		start(false)
		meet(2, 4)
		ui.run(1)
		expect(toastText()).toBe(nil)
	end)

	-- The line under the goal on the full card, or nil when there is none.
	local function rewardLine(): string?
		local line = named(named(gui, "OrderCard"), "Reward")
		if not line.Visible then
			return nil
		end
		for _, one in ui.inside(line) do
			if one:IsA("TextLabel") and one.Text ~= "" then
				return one.Text
			end
		end
		return nil
	end
	local function count(list: { string }, name: string): number
		local found = 0
		for _, one in list do
			found += if one == name then 1 else 0
		end
		return found
	end
	local SPARKS = "+3 Sparks"
	local FORGE = "Unlocks Forge"

	it("says what a quest unlocks and shows its card the first time, and its Sparks when the player has it", function()
		start(false)
		unlocked(0)
		expect(rewardLine()).toBe(FORGE)
		meet(2, 4)
		ui.run(0.2)
		expect(rewardLine()).toBe(FORGE)
		claim(2, false)
		-- The server's word of what they have comes just after, and changes nothing on the card being celebrated.
		unlocked(0, { buildings = { "forge" } })
		expect(rewardLine()).toBe(FORGE)
		ui.run(1)
		expect(Store.moment() ~= nil).toBe(true)
		expect(Store.moment().name).toBe("Forge")

		-- The same quest after a Recore.
		start(false)
		local kept = { buildings = { "forge" } }
		unlocked(1, kept)
		expect(rewardLine()).toBe(SPARKS)
		sounds = {}
		meet(2, 4)
		ui.run(0.2)
		expect(rewardLine()).toBe(SPARKS)
		claim(2, false)
		unlocked(1, kept)
		expect(shows("OrderCard")).toBe(Strings.orders.complete)
		local said: string? = nil
		for _ = 1, 40 do
			ui.run(0.1)
			expect(Store.moment()).toBe(nil)
			said = said or toastText()
		end
		expect(said).toBe("Quest reward! +3 Sparks")
		expect(count(sounds, "QuestComplete")).toBe(1)
	end)

	it("says a quest that unlocks nothing pays its Sparks", function()
		start(false)
		unlocked(1)
		heard.Progress({ layer = 5, quest = 6, sold = 0, count = 3000, coreCharge = 0, met = false, ready = 0 })
		expect(rewardLine()).toBe(SPARKS)
	end)

	it("says the layer under is unlocked again, as a Recore shuts it", function()
		start(false)
		unlocked(1)
		heard.Progress({ layer = 1, quest = 9, sold = 0, count = 300, coreCharge = 0, met = false, ready = 0 })
		expect(rewardLine()).toBe("Unlocks Layer 2")
	end)
end)
