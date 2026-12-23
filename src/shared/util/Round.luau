--!strict
-- Round numbers for prices, so that none looks oddly exact.

local Round = {}

-- A price of 1,000 or more, to two significant figures: 65,100 becomes 65,000, and 1,155,000 becomes 1,200,000. Less
-- than 1,000 stays as it is.
function Round.price(amount: number): number
	if amount < 1_000 then
		return amount
	end
	local unit = 1
	while amount >= unit * 100 do
		unit *= 10
	end
	return math.floor(amount / unit + 0.5) * unit
end

-- Like price, but never up: 1,882 becomes 1,800. For what is paid out, so rounding never adds to it.
function Round.down(amount: number): number
	if amount < 1_000 then
		return amount
	end
	local unit = 1
	while amount >= unit * 100 do
		unit *= 10
	end
	return (amount // unit) * unit
end

-- Whether a price is round already: under 1,000, or two significant figures.
function Round.isRound(amount: number): boolean
	return Round.price(amount) == amount
end

return Round
