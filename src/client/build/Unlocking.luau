--!strict
-- What to say when something is still locked: what unlocks it, in a few words. Pure, so that it can be tested.
--   Unlocking.words({ typeId = "drill", tier = 2 }, 1, 7)          -- "Unlocks with Quest 8", for someone on quest 7
--   Unlocking.words({ typeId = "assembler", tier = 1 }, 1, 7)      -- "Unlocks on Layer 3"

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)

local reasons = Strings.build.reasons

-- A building at a Level, or an upgrade in the Shop at a level.
export type Locked = { typeId: string, tier: number } | { track: string, level: number }

local Unlocking = {}

-- The quest that unlocks it: its layer and number. Nil when none does.
function Unlocking.quest(locked: Locked): (number?, number?)
	local what: any = locked
	for layer, quests in Content.quests do
		for number, quest in quests do
			for _, unlock: any in quest.unlocks do
				local isIt = if what.track
					then unlock.kind == "track" and unlock.id == what.track and unlock.level >= what.level
					elseif what.tier > 1 then unlock.kind == "tier"
						and unlock.id == what.typeId
						and unlock.tier >= what.tier
					else unlock.kind == "building" and unlock.id == what.typeId
				if isIt then
					return layer, number
				end
			end
		end
	end
	return nil, nil
end

-- What to say of it to a player on a layer's quest.
function Unlocking.words(locked: Locked, layer: number, number: number): string
	local onLayer, quest = Unlocking.quest(locked)
	if onLayer == layer and quest and quest >= number then
		return Text.fill(reasons.lockedQuest, { quest = quest })
	elseif onLayer and onLayer > layer then
		return Text.fill(reasons.lockedLayer, { layer = onLayer })
	end
	return reasons.locked
end

return Unlocking
