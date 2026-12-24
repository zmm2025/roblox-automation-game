--!strict
-- For how long a refusal over the price is worth saying. The server can refuse something before the client knows what the
-- last thing bought has cost: its answer comes at once, and the new cash and price a moment later. So the refusal is
-- believed, whatever the cash on the screen says, until more has come than there was. Pure, so the tests run it under
-- Lune.
--   Store.toast(text, "warning", "cross", nil, Refusal.tooDear(Store.cash, function()
--       return Store.cash() >= price
--   end))

local Refusal = {}

-- Whether it is still too dear. `wallet` is the cash or Sparks there are now, and `isEnough` whether they cover the price
-- as it is now.
function Refusal.tooDear(wallet: () -> number, isEnough: () -> boolean): () -> boolean
	-- The least there has been since: what was bought just before may not be paid for yet.
	local least = wallet()
	return function(): boolean
		local has = wallet()
		least = math.min(least, has)
		-- Both are read each time, so that an effect follows both.
		local enough = isEnough()
		return has <= least or not enough
	end
end

return Refusal
