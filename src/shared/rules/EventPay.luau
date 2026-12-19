--!strict
-- Who is paid what when a server event ends, and what they are told. Pure, so the tests run it under Lune.
--
-- Gold Rush and Overdrive pay everyone who was there. The others pay those who took part: mined a meteor, or hit the
-- Giant Geode. Whoever already got the Giant Geode's prize when it cracked has been paid, so gets nothing more.
--   EventPay.atEnd({ kind = "giantGeode", cracked = false, sparks = 5, present = here, takers = hit, prized = {} })
--     --> { [player] = { sparks = 5, escaped = true } } for each player who hit it

export type Pay = {
	sparks: number,
	-- The Giant Geode ran out of time before it cracked.
	escaped: boolean,
}

export type Ending<K> = {
	kind: string,
	-- Whether the Giant Geode cracked.
	cracked: boolean,
	-- Sparks for taking part.
	sparks: number,
	present: { [K]: any },
	takers: { [K]: any },
	-- Those paid when it cracked.
	prized: { [K]: any },
}

local Types = require("../sim/Types")
local Wallet = require("./Wallet")

local EventPay = {}

-- The events that everyone who is there takes part in.
EventPay.EVERYONE = table.freeze({ goldRush = true, overdrive = true })

function EventPay.atEnd<K>(ending: Ending<K>): { [K]: Pay }
	local paid: { [K]: Pay } = {}
	if ending.sparks <= 0 then
		return paid
	end
	local escaped = ending.kind == "giantGeode" and not ending.cracked
	local who: { [K]: any } = ending.takers
	if EventPay.EVERYONE[ending.kind] then
		who = ending.present
	end
	for key in pairs(who) do
		if ending.present[key] ~= nil and not ending.prized[key] then
			paid[key] = { sparks = ending.sparks, escaped = escaped }
		end
	end
	return paid
end

-- The part of a sale's cash that an event's things earned: the share of what was sold that came from the event, by
-- value, in whole dollars. A bag that holds meteor ore with ore mined at home pays the meteor's part to the event.
--   EventPay.share(100, { ore = { plain = 3 } }, { ore = { plain = 4 } })  --> 75
function EventPay.share(cash: number, fromEvent: Types.Counts, sold: Types.Counts): number
	if cash <= 0 or next(fromEvent) == nil then
		return 0
	end
	local part = Wallet.value(fromEvent)
	local whole = Wallet.value(sold)
	if whole <= 0 then
		return 0
	end
	return math.min(cash, cash * math.min(part, whole) // whole)
end

return EventPay
