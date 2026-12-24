--!strict
--# selene: allow(mixed_table)
-- The title on joining: the game's name, big and gold over the shaft, a belt of finds rolling under it, one line that
-- says what you do, and Play. Play says it's loading until the player's things have arrived. Everything fades away as
-- the camera sweeps down to the player's plot. opening/Opening shows it.
--   TitleView { phase = phaseSource, dark = darkSource, onPlay = fn }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Button = require("./components/Button")
local Comfort = require("../state/Comfort")
local Icon = require("./components/Icon")
local KeyHint = require("./components/KeyHint")
local Kit = require(ReplicatedStorage.Shared.Kit)
local Label = require("./components/Label")
local Motion = require("./Motion")
local New = require("./New")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("./Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local Viewport = require("./Viewport")

export type Props = {
	-- One of opening/Flow's phases.
	phase: () -> string,
	-- How dark the screen is, from 0 to 1, for a cut.
	dark: () -> number,
	onPlay: () -> (),
}

-- How long it takes to fade away once Play is pressed.
local LEAVE = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ARRIVE = TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- The belt under the name: its slats and what rides on it, and how fast.
local SLATS = 18
local RIDERS = { "sunstone_ore", "sunstone_bar", "glowglass", "gem_rare", "prism_ore", "gem_legendary" }
local BELT_SPEED = 70
-- Pairs of letters to pull together, as a share of the text size: separate labels don't kern. Each letter is as wide as
-- its drawn text plus this, so the next starts that much nearer. The L's foot slides under the T's bar, but stops short of
-- its stem, so the two keep the same dark outline between them as every other pair.
local KERNING: { [string]: number } = { LT = -0.08, LY = -0.15, TA = -0.1, AT = -0.1 }
-- Sparkles drifting up the screen: how many, and the slowest and quickest rise in seconds.
local SPARKLES = 18
local RISE_SLOWEST, RISE_QUICKEST = 11, 6

type Sizes = {
	logo: Vector2,
	belt: Vector2,
	rider: number,
	tagline: number,
	button: Vector2,
	buttonText: number,
}

local REGULAR: Sizes = {
	logo = Vector2.new(820, 190),
	belt = Vector2.new(600, 30),
	rider = 40,
	tagline = 36,
	button = Vector2.new(300, 92),
	buttonText = 46,
}

local COMPACT: Sizes = {
	logo = Vector2.new(560, 130),
	belt = Vector2.new(420, 22),
	rider = 30,
	tagline = 26,
	button = Vector2.new(230, 70),
	buttonText = 34,
}

-- Fades from `color` at an edge of the screen to nothing, for the words to read over the world.
local function shade(atTop: boolean): any
	return New("Frame")({
		Name = if atTop then "ShadeTop" else "ShadeBottom",
		AnchorPoint = Vector2.new(0.5, if atTop then 1 else 0),
		Position = UDim2.fromScale(0.5, if atTop then 0.62 else 0.5),
		-- Past the edges of the safe area too.
		Size = UDim2.fromScale(3, 2),
		BackgroundColor3 = Theme.colors.backdrop,
		BorderSizePixel = 0,
		New("UIGradient")({
			Rotation = if atTop then 90 else -90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(0.62, 0.55),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
end

-- The name, built from text: gold, chunky letters with a deep shadow, each a little tilted, bobbing in a slow wave.
-- One label a letter, as one label this big spaces its letters unevenly.
local function Logo(sizes: Sizes): any
	local text = string.upper(Strings.game.title)
	local textSize = math.floor(sizes.logo.Y * 0.78)
	local scale: UIScale = New("UIScale")({ Scale = if Comfort.still() then 1 else 0.6 })
	Motion.tween(scale, ARRIVE, { Scale = 1 })
	local letters: { Frame } = {}
	local row: Frame = New("Frame")({
		Name = "Letters",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, -math.floor(textSize * 0.02)),
		}),
	})
	for index = 1, utf8.len(text) or #text do
		local character = string.sub(text, utf8.offset(text, index) or index, (utf8.offset(text, index + 1) or 0) - 1)
		local after =
			string.sub(text, (utf8.offset(text, index + 1) or #text + 1), (utf8.offset(text, index + 2) or 0) - 1)
		local kern = math.floor((KERNING[character .. after] or 0) * textSize)
		local letter: Frame = New("Frame")({
			Name = `Letter{index}`,
			LayoutOrder = index,
			BackgroundTransparency = 1,
			AutomaticSize = if kern ~= 0 then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Rotation = if index % 2 == 0 then 3 else -3,
			-- contrast: a drop shadow behind the letter, which is read by its own outline.
			Label({
				Name = "Shadow",
				Text = character,
				size = textSize,
				stroke = 0,
				color = Theme.colors.ink,
				TextTransparency = 0.15,
				AnchorPoint = Vector2.new(0, 0.5),
				-- offset: a drop shadow, drawn below the letter on purpose.
				Position = UDim2.new(0, 0, 0.5, math.floor(textSize * 0.08)),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
			}),
			Label({
				Name = "Face",
				Text = character,
				size = textSize,
				stroke = 7,
				gradient = { top = Theme.fills.gold.top, bottom = Theme.fills.orange.bottom },
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
			}),
		})
		if kern ~= 0 then
			-- Sized by hand to the drawn letter: a frame sized to its text won't shrink for a negative padding.
			local face = letter:FindFirstChild("Face") :: TextLabel
			local function fit()
				-- Drawn sizes include the logo's growing UIScale and the screen's: back to design pixels.
				local drawn = row.AbsoluteSize.Y / sizes.logo.Y
				if drawn <= 0 then
					return
				end
				letter.Size = UDim2.new(0, math.max(math.floor(face.AbsoluteSize.X / drawn) + kern, 0), 1, 0)
			end
			Vide.cleanup(face:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
			fit()
		end
		letter.Parent = row
		table.insert(letters, letter)
	end

	-- The wave: each letter rises and falls a little after the one before.
	local function place(clock: number)
		for index, letter in letters do
			local lift = math.sin(clock * 2.4 - index * 0.55) * textSize * 0.035
			for _, child in letter:GetChildren() do
				if child:IsA("GuiObject") then
					local base = if child.Name == "Shadow" then math.floor(textSize * 0.08) else 0
					child.Position = UDim2.new(child.Position.X.Scale, 0, child.Position.Y.Scale, base - lift)
				end
			end
		end
	end
	if not Comfort.still() then
		Vide.cleanup(RunService.PreRender:Connect(function()
			place(os.clock())
		end))
	end

	return New("Frame")({
		Name = "Logo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(sizes.logo.X, sizes.logo.Y),
		BackgroundTransparency = 1,
		scale,
		row,
	})
end

-- A short belt under the name, with finds riding along it.
local function Belt(sizes: Sizes): any
	local riders: { GuiObject } = {}
	-- Look slightly down across the front bearings. A distant camera keeps the two ends the same size.
	local camera = Instance.new("Camera")
	local focus = Vector3.new(0, 0.54, 0)
	camera.CFrame = CFrame.lookAt(focus + Vector3.new(0, 38, 100), focus)
	local height = sizes.belt.X * 2.6 / 33
	camera.FieldOfView = math.deg(2 * math.atan(1.3 / (camera.CFrame.Position - focus).Magnitude))
	local track: ViewportFrame = New("ViewportFrame")({
		Name = "Track",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(sizes.belt.X, height),
		CurrentCamera = camera,
		Ambient = Color3.fromRGB(205, 201, 232),
		LightColor = Color3.fromRGB(255, 240, 214),
		LightDirection = Vector3.new(0.45, -1, -0.6),
		camera,
	})
	local front = CFrame.Angles(0, math.pi, 0)
	Kit.place(track, Visuals.titleConveyor, front)
	local slats: { BasePart } = {}
	for index = 1, SLATS do
		local cleat = Kit.place(track, Visuals.titleCleat, front).Body
		cleat.Name = `Slat{index}`
		table.insert(slats, cleat)
	end
	local frame: Frame = New("Frame")({
		Name = "Belt",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromOffset(sizes.belt.X, sizes.belt.Y),
		BackgroundTransparency = 1,
		track,
	})
	for index, id in RIDERS do
		local rider = Icon({
			name = id,
			size = sizes.rider,
			Name = `Rider{index}`,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0, 0.35),
		})
		rider.Parent = frame
		table.insert(riders, rider)
	end

	local function place(clock: number)
		local moved = if Comfort.still() then 0 else clock * BELT_SPEED
		local width = sizes.belt.X
		for index, slat in slats do
			local x = ((index - 1) / SLATS * width + moved) % width
			-- Wrap down around the two end rollers rather than popping off the top.
			local along = (x / width - 0.5) * 33
			local axle = math.clamp(along, -15.36, 15.36)
			local angle = math.clamp((along - axle) / 0.49, -math.pi / 2, math.pi / 2)
			slat.CFrame = CFrame.new(axle, 0.54, 0) * CFrame.Angles(0, 0, -angle) * CFrame.new(0, 0.47, 0) * front
		end
		local gap = width / #riders
		for index, rider in riders do
			local x = ((index - 0.5) * gap + moved) % width
			-- They hop a little as they go, like the items on the belts.
			local hop = if Comfort.still() then 0 else math.abs(math.sin(clock * 5 + index)) * 3
			rider.Position = UDim2.new(0, x, 0.35, -hop)
		end
	end
	place(0)
	Vide.cleanup(RunService.PreRender:Connect(function()
		place(os.clock())
	end))
	return frame
end

-- Little diamonds in the layers' colours, drifting up.
local function Sparkles(): any
	local field: Frame = New("Frame")({
		Name = "Sparkles",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	})
	local random = Random.new(7)
	type Sparkle = { frame: Frame, x: number, start: number, rise: number, size: number, phase: number }
	local list: { Sparkle } = {}
	for index = 1, Comfort.particles(SPARKLES) do
		local layer = Theme.layers[(index - 1) % #Theme.layers + 1]
		local size = random:NextNumber(6, 14)
		local frame = New("Frame")({
			Name = `Sparkle{index}`,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			Rotation = 45,
			BorderSizePixel = 0,
			BackgroundColor3 = if index % 3 == 0 then layer.accent else layer.glow,
		})
		frame.Parent = field
		table.insert(list, {
			frame = frame,
			x = random:NextNumber(0.03, 0.97),
			start = random:NextNumber(0, 1),
			rise = random:NextNumber(RISE_QUICKEST, RISE_SLOWEST),
			size = size,
			phase = random:NextNumber(0, 2 * math.pi),
		})
	end
	local function place(clock: number)
		for _, sparkle in list do
			local y = 1.05 - ((sparkle.start + clock / sparkle.rise) % 1) * 1.1
			local sway = if Comfort.still() then 0 else math.sin(clock * 0.9 + sparkle.phase) * 0.012
			sparkle.frame.Position = UDim2.fromScale(sparkle.x + sway, y)
			sparkle.frame.BackgroundTransparency = 0.25 + 0.6 * (0.5 + 0.5 * math.sin(clock * 2.3 + sparkle.phase))
		end
	end
	place(0)
	if not Comfort.still() then
		Vide.cleanup(RunService.PreRender:Connect(function()
			place(os.clock())
		end))
	end
	return field
end

return function(props: Props): any
	local function ready(): boolean
		return props.phase() ~= "loading"
	end
	local function leaving(): boolean
		local phase = props.phase()
		return phase == "arriving" or phase == "playing"
	end

	-- Built again for the other layout when the screen changes.
	local function words(sizes: Sizes): any
		return New("Frame")({
			Name = "Words",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Logo(sizes),
			Belt(sizes),
			Label({
				Name = "Tagline",
				Text = Strings.opening.tagline,
				size = sizes.tagline,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.57),
				Size = UDim2.new(0.9, 0, 0, sizes.tagline * 1.3),
			}),
			Button({
				Name = "Play",
				label = function()
					return if ready() then Strings.opening.play else Strings.opening.loading
				end,
				kind = "primary",
				textSize = sizes.buttonText,
				disabled = function()
					return not ready() or leaving()
				end,
				breathe = function()
					return ready() and not leaving()
				end,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.78),
				Size = UDim2.fromOffset(sizes.button.X, sizes.button.Y),
				onActivated = props.onPlay,
				-- A on a gamepad, before the word. The keyboard's Enter and Space need no keycap.
				KeyHint({
					action = "Start",
					size = math.floor(sizes.buttonText * 1.1),
					gamepadOnly = true,
					still = true,
					LayoutOrder = -1,
				}),
			}),
		})
	end

	-- clip: as big as the screen, and nothing with an outline reaches its edge.
	local content: CanvasGroup = New("CanvasGroup")({
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		-- Over the shades, which would otherwise dim the name and the button along with the world.
		ZIndex = 2,
		GroupTransparency = 0,
		Sparkles(),
		Vide.switch(Viewport.compact)({
			[true] = function()
				return words(COMPACT)
			end,
			[false] = function()
				return words(REGULAR)
			end,
		}),
	})
	local grow: UIScale = New("UIScale")({ Scale = 1 })
	grow.Parent = content
	-- Outside the group, which would cut them off at the edge of the safe area and leave the top bar's strip bright.
	local shades: { Frame } = { shade(true), shade(false) }
	Vide.effect(function()
		if leaving() then
			TweenService:Create(content, LEAVE, { GroupTransparency = 1 }):Play()
			for _, each in shades do
				TweenService:Create(each, LEAVE, { BackgroundTransparency = 1 }):Play()
			end
			if not Comfort.still() then
				TweenService:Create(grow, LEAVE, { Scale = 1.15 }):Play()
			end
		end
	end)

	return New("Frame")({
		Name = "Title",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		-- Takes clicks and taps, so that nothing behind the title reacts to them.
		New("Frame")({
			Name = "Blocker",
			BackgroundTransparency = 1,
			Active = function()
				return not leaving()
			end,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(3, 3),
		}),
		shades,
		content,
		-- For a cut: the screen goes dark while the camera moves.
		New("Frame")({
			Name = "Dark",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(3, 3),
			BackgroundColor3 = Theme.colors.ink,
			BorderSizePixel = 0,
			ZIndex = 5,
			BackgroundTransparency = function()
				return 1 - props.dark()
			end,
		}),
	})
end
