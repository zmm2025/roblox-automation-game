--!strict
-- The curves that things move along. Each takes how far through it is, from 0 to 1. No Roblox APIs, so the tests run it
-- under Lune.

local Motion = {
	-- How long each one takes.
	POP_IN_SECONDS = 0.26,
	POP_OUT_SECONDS = 0.16,
	UPGRADE_SECONDS = 0.6,
	ITEM_OUT_SECONDS = 0.28,
	ITEM_IN_SECONDS = 0.2,
	RISE_SECONDS = 0.35,
}

-- The size of something being placed: 0.6, up past 1, and back to 1.
function Motion.popIn(t: number): number
	if t >= 1 then
		return 1
	elseif t < 0.6 then
		local rise = t / 0.6
		return 0.6 + 0.5 * (1 - (1 - rise) ^ 2)
	end
	local settle = (t - 0.6) / 0.4
	return 1.1 - 0.1 * settle * settle * (3 - 2 * settle)
end

-- Something being upgraded: its size, and how far round it has turned in radians. It sticks for an instant, then
-- swells and spins right round.
function Motion.upgrade(t: number): (number, number)
	if t < 0.1 then
		return 1.12, 0
	elseif t >= 1 then
		return 1, 0
	end
	local way = (t - 0.1) / 0.9
	local eased = 1 - (1 - way) ^ 3
	return 1.12 + 0.16 * math.sin(math.pi * way) - 0.12 * eased, 2 * math.pi * eased
end

-- The size of something being removed.
function Motion.popOut(t: number): number
	local left = 1 - math.min(t, 1)
	return math.max(left * (1 + 0.9 * t), 0.02)
end

-- The size of an item coming out of a machine.
function Motion.itemOut(t: number): number
	if t >= 1 then
		return 1
	end
	return 0.25 + 0.75 * (1 + 2.7 * (t - 1) ^ 3 + 1.7 * (t - 1) ^ 2)
end

-- The size of an item going into one.
function Motion.itemIn(t: number): number
	return 1 - 0.85 * math.min(t, 1) ^ 1.5
end

-- How far down the Geode Cracker's hammer is for how far through a craft it is: it lifts slowly, waits at the top, and
-- hits the bottom just as the craft finishes.
function Motion.hammer(t: number): number
	if t < 0.06 then
		return 1
	elseif t < 0.62 then
		local lift = (t - 0.06) / 0.56
		return 1 - lift * lift * (3 - 2 * lift)
	elseif t < 0.9 then
		return 0
	end
	return ((math.min(t, 1) - 0.9) / 0.1) ^ 2
end

-- How far up the copy of a find that has sold has come out of its seller: quickly, then slower.
function Motion.rise(t: number): number
	return 1 - (1 - math.clamp(t, 0, 1)) ^ 2
end

return Motion
