--!strict
-- Adds up what is sold in each place, so that a fast factory shows a few big numbers rather than a blur of small ones.
-- No Roblox APIs, so the tests run it under Lune.

type Till = { cash: number, sales: number, shownAt: number }

export type Tills = {
	-- The least time between two pops of one till.
	every: number,
	-- The most pops in a second, from all of them.
	most: number,
	tills: { [any]: Till },
	-- When the latest pops were.
	shown: { number },
}

export type Pop = {
	key: any,
	cash: number,
	-- How many sales it adds up.
	sales: number,
}

local Tills = {}

function Tills.new(every: number, most: number): Tills
	return { every = every, most = most, tills = {}, shown = {} }
end

-- Adds a sale to the till called `key`.
function Tills.add(self: Tills, key: any, cash: number)
	local till = self.tills[key]
	if till == nil then
		till = { cash = 0, sales = 0, shownAt = -math.huge }
		self.tills[key] = till
	end
	till.cash += cash
	till.sales += 1
end

-- What to show now, with the most cash first, and empties those tills. The rest keep adding up.
function Tills.take(self: Tills, now: number): { Pop }
	local ready: { Pop } = {}
	for key, till in self.tills do
		if till.sales > 0 and now - till.shownAt >= self.every then
			table.insert(ready, { key = key, cash = till.cash, sales = till.sales })
		end
	end
	if #ready == 0 then
		return ready
	end
	for index = #self.shown, 1, -1 do
		if now - self.shown[index] >= 1 then
			table.remove(self.shown, index)
		end
	end
	-- Whatever has waited longest breaks ties, so that none of them starve.
	table.sort(ready, function(a, b)
		if a.cash ~= b.cash then
			return a.cash > b.cash
		end
		return self.tills[a.key].shownAt < self.tills[b.key].shownAt
	end)
	for index = #ready, math.max(self.most - #self.shown, 0) + 1, -1 do
		ready[index] = nil
	end
	for _, pop in ready do
		local till = self.tills[pop.key]
		till.cash, till.sales, till.shownAt = 0, 0, now
		table.insert(self.shown, now)
	end
	return ready
end

return Tills
