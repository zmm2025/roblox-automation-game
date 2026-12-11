--!strict
-- Moments that should be heard. Nothing plays a sound for them yet.
--
--   "Swing"          the pickaxe, whatever it hits
--   "Hit"            it hit ore
--   "Crack"          it hit a geode that needs more
--   "Gem"            a geode came apart
--   "BagFull"        it hit something, but there's no room
--   "SellBag"        the backpack was sold
--   "QuestComplete", "Unlock", "Breakthrough", "Discovery", "Variant"
--   "Bought"         an upgrade
--   "Refused"        something that can't be bought
--   "VaultOpen", "VaultFull", "VaultClaim"   the Offline Vault: its door, the end of the count, and the cash
--
-- FactoryView.cue has the ones for buildings.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Packages.Signal)

local Cues = {}

-- Fires with (name, position). There's no position for what happens on the screen.
Cues.played = Signal.new() :: any

function Cues.play(name: string, position: Vector3?)
	Cues.played:Fire(name, position)
end

return Cues
