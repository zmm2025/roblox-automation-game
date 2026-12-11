--!strict
-- How loud a player wants each kind of sound, in steps from 0 (silent) to STEPS. Saved with their settings.

export type Volumes = {
	music: number,
	effects: number,
	machines: number,
	-- Silences everything, and keeps the steps for when it's turned off again.
	muted: boolean,
}

export type Group = "music" | "effects" | "machines"

local Volumes = {
	STEPS = 10,
	GROUPS = { "music", "effects", "machines" } :: { Group },
}

local DEFAULT: Volumes = table.freeze({ music = 6, effects = 8, machines = 6, muted = false })

function Volumes.new(): Volumes
	return table.clone(DEFAULT)
end

local function step(value: any, default: number): number
	if type(value) ~= "number" or value ~= value then
		return default
	end
	return math.clamp(math.floor(value + 0.5), 0, Volumes.STEPS)
end

-- Makes anything into volumes that can be used: what a client sends, or what was saved. What's missing or wrong is the
-- default.
function Volumes.clean(raw: any): Volumes
	local from = if type(raw) == "table" then raw else {}
	return {
		music = step(from.music, DEFAULT.music),
		effects = step(from.effects, DEFAULT.effects),
		machines = step(from.machines, DEFAULT.machines),
		muted = if type(from.muted) == "boolean" then from.muted else DEFAULT.muted,
	}
end

-- Puts them in a player's saved settings, which hold other things too.
function Volumes.write(settings: { [string]: any }, volumes: Volumes)
	local clean = Volumes.clean(volumes)
	settings.music = clean.music
	settings.effects = clean.effects
	settings.machines = clean.machines
	settings.muted = clean.muted
end

-- How loud a group is, from 0 to 1.
function Volumes.level(volumes: Volumes, group: Group): number
	if volumes.muted then
		return 0
	end
	return (volumes :: any)[group] / Volumes.STEPS
end

-- The same volumes, with one group a step louder or quieter.
function Volumes.nudge(volumes: Volumes, group: Group, by: number): Volumes
	local changed: any = table.clone(volumes)
	changed[group] = math.clamp(changed[group] + by, 0, Volumes.STEPS)
	return changed
end

function Volumes.equal(a: Volumes, b: Volumes): boolean
	return a.music == b.music and a.effects == b.effects and a.machines == b.machines and a.muted == b.muted
end

return Volumes
