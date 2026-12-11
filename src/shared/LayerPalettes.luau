--!strict
-- The colours and lighting of each layer. Colours are "#rrggbb", so this also runs outside Roblox.

export type Lighting = {
	ambient: string,
	outdoorAmbient: string,
	brightness: number,
	exposure: number,
	-- The haze between the camera and the far side of the shaft.
	haze: string,
	hazeDecay: string,
	hazeDensity: number,
	tint: string,
	saturation: number,
	contrast: number,
	bloom: number,
}

export type Palette = {
	-- Surfaces, dark to light.
	rock: string,
	wall: string,
	floor: string,
	-- Emissive.
	glow: string,
	accent: string,
	accent2: string,
	lighting: Lighting,
}

local LayerPalettes: { Palette } = {
	-- Sunstone Caves
	{
		rock = "#47259a",
		wall = "#6b35c9",
		floor = "#7d5fd0",
		glow = "#ffb81f",
		accent = "#2fe0ff",
		accent2 = "#ff8a2b",
		lighting = {
			ambient = "#7864a5",
			outdoorAmbient = "#8c7db9",
			brightness = 2,
			exposure = 0.2,
			haze = "#7a4be0",
			hazeDecay = "#4a2aa8",
			hazeDensity = 0.28,
			tint = "#fff4e6",
			saturation = 0.2,
			contrast = 0.1,
			bloom = 0.5,
		},
	},
	-- Glowcap Hollow
	{
		rock = "#0f5a66",
		wall = "#148a8c",
		floor = "#2f9c94",
		glow = "#3dffa8",
		accent = "#ff5fd0",
		accent2 = "#a8ff5c",
		lighting = {
			ambient = "#5f9c9c",
			outdoorAmbient = "#6fb0a8",
			brightness = 1.6,
			exposure = 0.2,
			haze = "#12a39a",
			hazeDecay = "#0a6a78",
			hazeDensity = 0.28,
			tint = "#ecfff6",
			saturation = 0.22,
			contrast = 0.1,
			bloom = 0.5,
		},
	},
	-- Prism Rift
	{
		rock = "#1c2fa8",
		wall = "#2748de",
		floor = "#4563d8",
		glow = "#38e4ff",
		accent = "#ff3f9e",
		accent2 = "#b98cff",
		lighting = {
			ambient = "#6272bd",
			outdoorAmbient = "#7080cc",
			brightness = 1.6,
			exposure = 0.2,
			haze = "#2a56f0",
			hazeDecay = "#1a2fb0",
			hazeDensity = 0.28,
			tint = "#eef3ff",
			saturation = 0.24,
			contrast = 0.12,
			bloom = 0.55,
		},
	},
	-- Magma Falls
	{
		rock = "#6e1230",
		wall = "#a11a36",
		floor = "#a83c4e",
		glow = "#ff5a14",
		accent = "#ffe034",
		accent2 = "#ff2e5a",
		lighting = {
			ambient = "#a86a6a",
			outdoorAmbient = "#b87468",
			brightness = 1.6,
			exposure = 0.15,
			haze = "#d8301c",
			hazeDecay = "#8c1230",
			hazeDensity = 0.3,
			tint = "#fff0e4",
			saturation = 0.2,
			contrast = 0.12,
			bloom = 0.55,
		},
	},
	-- Storm Vault
	{
		rock = "#211a7a",
		wall = "#3423b4",
		floor = "#4a42b8",
		glow = "#fff03a",
		accent = "#f4f6ff",
		accent2 = "#9a5cff",
		lighting = {
			ambient = "#6a62b4",
			outdoorAmbient = "#746cc0",
			brightness = 1.5,
			exposure = 0.15,
			haze = "#3a28c8",
			hazeDecay = "#20168c",
			hazeDensity = 0.3,
			tint = "#f6f4ff",
			saturation = 0.22,
			contrast = 0.14,
			bloom = 0.55,
		},
	},
	-- Star Core
	{
		rock = "#130c36",
		wall = "#1f1450",
		floor = "#33266e",
		glow = "#fff2c4",
		accent = "#ff4df0",
		accent2 = "#3df0ff",
		lighting = {
			ambient = "#5a4f8c",
			outdoorAmbient = "#62569a",
			brightness = 1.4,
			exposure = 0.1,
			haze = "#1c1050",
			hazeDecay = "#3a1870",
			hazeDensity = 0.24,
			tint = "#fffaf0",
			saturation = 0.28,
			contrast = 0.16,
			bloom = 0.65,
		},
	},
}

return LayerPalettes
