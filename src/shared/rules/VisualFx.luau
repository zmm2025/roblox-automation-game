--!strict
-- How much the screen does at each Visual FX level. Full is everything. Reduced takes out screen shake, flashes and
-- freezes, and halves particles and confetti. Minimal is for players who feel sick with motion: the camera also stays
-- with the player (as with Roblox's own reduced-motion setting), and there are only a few particles and no confetti.

export type Level = {
	-- Screen shake, as a share of what it would be.
	shake: number,
	-- Whether the screen flashes for big moments.
	flashes: boolean,
	-- Whether the world slows down or freezes for a moment.
	freezes: boolean,
	-- Particles and confetti, as shares of what they would be.
	particles: number,
	confetti: number,
	-- Whether the camera stays still: no pushes, cinematics or sweeping moves.
	still: boolean,
}

local VisualFx = {}

VisualFx.FULL = 1
VisualFx.REDUCED = 2
VisualFx.MINIMAL = 3

-- In the order of the levels.
VisualFx.NAMES = { "full", "reduced", "minimal" }

local LEVELS: { Level } = {
	table.freeze({ shake = 1, flashes = true, freezes = true, particles = 1, confetti = 1, still = false }),
	table.freeze({ shake = 0, flashes = false, freezes = false, particles = 0.5, confetti = 0.5, still = false }),
	table.freeze({ shake = 0, flashes = false, freezes = false, particles = 0.2, confetti = 0, still = true }),
}

function VisualFx.of(level: number): Level
	return LEVELS[math.clamp(level, 1, #LEVELS)]
end

-- How many of `count` particles to make at a level: never all gone at a level that keeps any.
function VisualFx.particles(level: number, count: number): number
	local share = VisualFx.of(level).particles
	if count <= 0 or share <= 0 then
		return 0
	end
	return math.max(math.floor(count * share + 0.5), 1)
end

return VisualFx
