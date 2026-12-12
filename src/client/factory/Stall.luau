--!strict
-- Why a drill or machine has stopped, in a word the player can act on. Pure, so the tests run it under Lune.
--   Stall.reason({ kind = "drill", status = "BlockedOutput", taken = false, sinceCraft = 0, sincePass = 999 })
--     --> "notConnected"

export type Reason = "notConnected" | "outputBlocked" | "noInput" | "needsItem" | "wrongItem"

export type Facts = {
	-- "drill", "machine" or anything else.
	kind: string,
	-- What the simulation says it is doing.
	status: string,
	-- Whether anything takes what comes out of it. Nil when it isn't known.
	taken: boolean?,
	-- Ticks since it last made something, and since it last passed on something it can't use.
	sinceCraft: number,
	sincePass: number,
}

local Stall = {}

-- How long a machine has to go without making anything before it says it needs something, in ticks: 10 a second.
Stall.IDLE_TICKS = 50
-- How long a machine has to go only passing other things through before it says what it needs.
Stall.PASSING_TICKS = 100

function Stall.reason(facts: Facts): Reason?
	if facts.kind ~= "drill" and facts.kind ~= "machine" then
		return nil
	end
	if facts.status == "BlockedOutput" then
		return if facts.taken == false then "notConnected" else "outputBlocked"
	end
	if facts.kind == "drill" or facts.status == "Working" then
		return nil
	end
	if facts.sinceCraft < Stall.IDLE_TICKS then
		return nil
	end
	if facts.sincePass < Stall.PASSING_TICKS and facts.sinceCraft >= Stall.PASSING_TICKS then
		return "needsItem"
	end
	if facts.status == "WrongItem" then
		return "wrongItem"
	end
	return "noInput"
end

return Stall
