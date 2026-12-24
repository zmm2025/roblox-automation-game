--!strict
-- Puts the "!" on the Shop button when there is something in the Shop for the player: see ShopMark. The button is out of
-- sight in Build mode, so it waits until they leave.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Nudges = require("../state/Nudges")
local ShopMark = require("./ShopMark")
local Store = require("../state/Store")
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)

local ShopWatch = {}

local LOOK_SECONDS = 0.25

local mark = ShopMark.new()

local function offers(): { ShopMark.Offer }
	local list: { ShopMark.Offer } = {}
	local levels = Store.upgrades()
	local progress = { tracks = Store.tracks() } :: any
	local funds = { cash = Store.cash(), sparks = Store.sparks() }
	for id in levels do
		local price = Upgrades.price(levels, id)
		if price and Upgrades.isOnSale(levels, id, progress) then
			table.insert(list, {
				id = id,
				level = levels[id] + 1,
				currency = price.currency,
				price = price.amount,
				canPay = Upgrades.canBuy(levels, id, funds, progress),
			})
		end
	end
	return list
end

local function look()
	local isCalm = Store.screen() == nil
		and not Store.buildActive()
		and Store.cinematic() == nil
		and Store.tip() == nil
		and Nudges.left() == 0
	local comesUp = ShopMark.step(mark, {
		now = os.clock(),
		cash = Store.cash(),
		offers = offers(),
		isOpen = Store.screen() == "shop",
		isUp = Store.dots().shop == true,
		isCalm = isCalm,
	})
	if comesUp then
		Store.setDot("shop", true)
		Nudges.said()
	end
end

-- A quest has put something on sale.
function ShopWatch.unlocked()
	ShopMark.unlock(mark)
end

function ShopWatch.start()
	task.spawn(function()
		while true do
			look()
			task.wait(LOOK_SECONDS)
		end
	end)
end

return ShopWatch
