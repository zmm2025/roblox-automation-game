--!strict
-- What to play for each cue. All of these are placeholders that come with Roblox, until each cue gets a sound of its own.
-- A cue that isn't here is silent.

export type Layer = {
	id: string,
	volume: number,
	-- How fast it plays, which is how high it sounds.
	speed: number,
	-- Seconds after the cue.
	delay: number?,
	-- Stops it this long after it starts.
	length: number?,
}

export type Sound = {
	group: "Effects" | "Machines",
	layers: { Layer },
	-- Goes up a note each time, if it's again within a moment.
	climbs: boolean?,
	-- The least time between two of them.
	gap: number?,
	-- Keeps it at the same pitch. Otherwise it varies a little.
	steady: boolean?,
}

local TICK = "rbxasset://sounds/volume_slider.ogg"
local BOOM = "rbxasset://sounds/impact_explosion_03.mp3"
local THUD = "rbxasset://sounds/action_jump_land.mp3"
local HOP = "rbxasset://sounds/action_jump.mp3"
local SWOOSH = "rbxasset://sounds/action_get_up.mp3"
local SPLASH = "rbxasset://sounds/impact_water.mp3"
local WIND = "rbxasset://sounds/action_falling.ogg"

local function layer(id: string, volume: number, speed: number, delay: number?, length: number?): Layer
	return { id = id, volume = volume, speed = speed, delay = delay, length = length }
end

-- A run of ticks, each higher than the last.
local function arpeggio(volume: number, gap: number, speeds: { number }): { Layer }
	local layers: { Layer } = {}
	for index, speed in speeds do
		table.insert(layers, layer(TICK, volume, speed, (index - 1) * gap))
	end
	return layers
end

local function effect(layers: { Layer }, more: { [string]: any }?): Sound
	local sound: any = { group = "Effects", layers = layers }
	for key, value in (more or {}) :: { [string]: any } do
		sound[key] = value
	end
	return sound
end

-- A major chord going up.
local DO, MI, SOL, HIGH_DO, HIGH_MI = 1, 1.26, 1.5, 2, 2.52

local Sounds: { [string]: Sound } = {
	-- Mining and selling.
	Swing = effect({ layer(HOP, 0.12, 1.7) }),
	Hit = effect({ layer(THUD, 0.55, 1.5), layer(TICK, 0.35, 0.7) }),
	Crack = effect({ layer(THUD, 0.7, 1.1), layer(TICK, 0.4, 0.5) }),
	Gem = effect(arpeggio(0.5, 0.07, { DO, SOL, HIGH_DO, HIGH_MI })),
	BagFull = effect({ layer(TICK, 0.5, 0.6), layer(TICK, 0.5, 0.45, 0.12) }, { gap = 1, steady = true }),
	SellBag = effect({ layer(SPLASH, 0.18, 1.8), layer(TICK, 0.5, HIGH_DO), layer(TICK, 0.5, HIGH_MI, 0.08) }),
	Sale = effect({ layer(TICK, 0.32, 1) }, { climbs = true, gap = 0.08, steady = true }),
	Coin = effect({ layer(TICK, 0.22, 1.6) }, { climbs = true, gap = 0.04, steady = true }),

	-- Building.
	Place = effect({ layer(THUD, 0.5, 0.9), layer(TICK, 0.35, SOL, 0.05) }, { gap = 0.05 }),
	Remove = effect({ layer(HOP, 0.3, 0.8), layer(TICK, 0.25, 0.7) }, { gap = 0.05 }),
	Upgrade = effect({ layer(SWOOSH, 0.4, 1.3), table.unpack(arpeggio(0.45, 0.06, { MI, SOL, HIGH_DO })) }),
	Refused = effect({ layer(TICK, 0.5, 0.5), layer(TICK, 0.5, 0.4, 0.1) }, { gap = 0.2, steady = true }),

	-- Getting on.
	Step = effect({ layer(TICK, 0.25, SOL), layer(TICK, 0.25, HIGH_DO, 0.09) }, { steady = true }),
	QuestComplete = effect(arpeggio(0.6, 0.09, { DO, MI, SOL, HIGH_DO, SOL, HIGH_DO }), { steady = true }),
	Unlock = effect(
		{ layer(SWOOSH, 0.5, 0.9), table.unpack(arpeggio(0.55, 0.07, { SOL, HIGH_DO, HIGH_MI })) },
		{ steady = true }
	),
	Bought = effect(
		{ layer(SPLASH, 0.15, 1.6), table.unpack(arpeggio(0.5, 0.06, { DO, SOL, HIGH_DO })) },
		{ steady = true }
	),
	Discovery = effect(arpeggio(0.3, 0.08, { MI, HIGH_MI }), { steady = true }),
	Variant = effect(arpeggio(0.55, 0.06, { HIGH_DO, HIGH_MI, 3, 4, 3, 4 }), { steady = true }),

	-- The breakthrough.
	Rumble = effect({ layer(BOOM, 0.35, 0.35), layer(BOOM, 0.4, 0.3, 0.6) }, { steady = true }),
	Breakthrough = effect({ layer(BOOM, 1, 0.6), layer(BOOM, 0.7, 0.4, 0.15) }, { steady = true }),
	Ride = effect({ layer(WIND, 0.35, 0.9, 0, 3.2) }, { steady = true }),
	Arrive = effect(
		{ layer(BOOM, 0.6, 0.9), table.unpack(arpeggio(0.6, 0.1, { DO, MI, SOL, HIGH_DO, HIGH_MI })) },
		{ steady = true }
	),

	-- Layers 4 to 6.
	-- An item going into a tube.
	Whoosh = effect({ layer(SWOOSH, 0.25, 1.7) }, { gap = 0.12 }),
	-- Power reaching its most.
	Surge = effect(
		{ layer(BOOM, 0.5, 1.1), layer(SWOOSH, 0.5, 0.8), table.unpack(arpeggio(0.5, 0.06, { SOL, HIGH_DO, HIGH_MI })) },
		{ steady = true }
	),
	Recore = effect({ layer(BOOM, 0.9, 0.5), layer(WIND, 0.4, 0.7, 0.2, 2.4) }, { steady = true }),
	Finale = effect({
		layer(BOOM, 1, 0.5),
		layer(BOOM, 0.7, 0.8, 0.4),
		table.unpack(arpeggio(0.7, 0.12, { DO, MI, SOL, HIGH_DO, HIGH_MI, 3, 4, 3, 4 })),
	}, { steady = true }),
}

return Sounds
