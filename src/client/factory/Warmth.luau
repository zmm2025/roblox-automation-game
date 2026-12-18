--!strict
-- A glow that warms up as things happen and cools off when they stop, for something that would otherwise flash every
-- time: the Core as items go in, say. Each kick adds heat, and the glow follows the heat smoothly, so a steady stream of
-- sales makes a steady glow that breathes a little instead of a strobe. No Roblox APIs, so the tests run it under Lune.

export type Warmth = {
	heat: number,
	-- How bright it is, from 0 to 1.
	level: number,
}

local Warmth = {}

-- How much heat one ordinary kick adds, how much goes each second, and how fast the glow follows it.
Warmth.KICK = 0.2
local COOL = 0.45
local FOLLOW = 3

function Warmth.new(): Warmth
	return { heat = 0, level = 0 }
end

-- Something happened. `size` is how much: 1 for an ordinary one.
function Warmth.kick(self: Warmth, size: number?)
	self.heat = math.min(self.heat + Warmth.KICK * (size or 1), 1)
end

-- Moves on by `dt` seconds and returns how bright it is now.
function Warmth.step(self: Warmth, dt: number): number
	self.heat = math.max(self.heat - COOL * dt, 0)
	self.level += (self.heat - self.level) * math.min(dt * FOLLOW, 1)
	if self.level < 0.002 and self.heat == 0 then
		self.level = 0
	end
	return self.level
end

-- How far through a slow breath a glow is at `clock`, from 0 to 1, one breath every `seconds`. Held halfway for players
-- who asked for less motion.
function Warmth.breath(clock: number, seconds: number, still: boolean): number
	if still then
		return 0.5
	end
	return 0.5 + 0.5 * math.sin(clock / seconds * 2 * math.pi)
end

return Warmth
