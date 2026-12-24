--!strict
-- The item a Sorter is set to floats over it, so that a factory can be read at a glance: over every Sorter on the
-- floor in build mode, and otherwise over the ones the player is standing near. A Sorter with no filter has none. The
-- tags are kept for next time.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Eye = require(script.Parent.Parent.factory.Eye)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Icon = require("../ui/components/Icon")
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Theme = require("../ui/Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local FrameProbe = require("../FrameProbe")

local SorterTags = {}

local ART = Visuals.sorterTag
local CHECK_SECONDS = 0.2
-- How far over the top of the Sorter it floats.
local LIFT = 1.4
-- No more than this many at once.
local MOST = 24
-- "Any rare" has no item to show.
local ANY_RARE_ICON = "sparkle"

type Tag = { gui: BillboardGui, anchor: Attachment, icon: (name: string?) -> string }

local folder: Folder? = nil
local tags: { Tag } = {}
local shown = 0

-- The tag at an index, made if it's new. `name` is the first icon it shows.
local function tagAt(index: number, name: string): Tag
	local found = tags[index]
	if found then
		return found
	end
	if folder == nil then
		local made = Instance.new("Folder")
		made.Name = "SorterTags"
		made.Parent = workspace
		folder = made
	end
	local anchor = Instance.new("Attachment")
	anchor.Name = "SorterTag"
	anchor.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "SorterTag"
	gui.LightInfluence = 0
	gui.MaxDistance = ART.buildStuds
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Adornee = anchor
	gui.Size = UDim2.fromScale(ART.studs, ART.studs)
	local backing = Instance.new("Frame")
	backing.Name = "Backing"
	backing.Size = UDim2.fromScale(1, 1)
	backing.BackgroundColor3 = Theme.colors.track
	backing.BackgroundTransparency = 0.2
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = backing
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.white
	stroke.Thickness = 2
	stroke.Parent = backing
	backing.Parent = gui
	gui.Parent = folder
	-- Drawn again only when it changes, and Vide takes the old drawing away. Mounting a new Icon each time left every one
	-- before it in the tag.
	local icon = Vide.source(name)
	Vide.mount(function()
		return Icon({
			name = icon,
			size = 64,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.82, 0.82),
		})
	end, backing)
	local made: Tag = { gui = gui, anchor = anchor, icon = icon }
	tags[index] = made
	return made
end

local function iconOf(config: number): string?
	if config == Settings.ANY_VARIANT then
		return ANY_RARE_ICON
	end
	return Settings.filterId(config)
end

local function update()
	local plotIndex = SimClient.localPlot()
	local view = if plotIndex then FactoryView.view(plotIndex) else nil
	local building = Store.buildActive()
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	local count = 0
	if view then
		for _, sorter in view.buildings do
			if count >= MOST then
				break
			end
			if sorter.kind == "sorter" and sorter.floor == Eye.floor and not sorter.drawn.destroyed then
				local icon = iconOf(sorter.config)
				local near = root ~= nil and (root.Position - sorter.centre).Magnitude <= ART.nearStuds
				local inView = building and (Eye.position - sorter.centre).Magnitude <= ART.buildStuds
				if icon and (near or inView) then
					count += 1
					local tag = tagAt(count, icon)
					tag.icon(icon)
					local drawn = sorter.drawn
					tag.anchor.WorldPosition = (drawn.origin * CFrame.new(0, drawn.height + LIFT, 0)).Position
					tag.gui.Enabled = true
				end
			end
		end
	end
	for index = count + 1, shown do
		tags[index].gui.Enabled = false
	end
	shown = count
end

function SorterTags.start()
	local elapsed = 0
	RunService.Heartbeat:Connect(FrameProbe.wrap("play.SorterTags", function(dt)
		elapsed += dt
		if elapsed >= CHECK_SECONDS then
			elapsed = 0
			update()
		end
	end))
end

-- How many are showing, for tests.
function SorterTags.count(): number
	return shown
end

return SorterTags
