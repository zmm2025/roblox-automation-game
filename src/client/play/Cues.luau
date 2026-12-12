--!strict
-- Moments that should be heard. content/Sounds says what each sounds like; a name that isn't there is silent.
--
--   "Swing"          the pickaxe, whatever it hits
--   "Hit"            it hit ore
--   "Crack"          it hit a geode that needs more
--   "Gem"            a geode came apart
--   "BagFull"        it hit something, but there's no room
--   "SellBag"        the backpack was sold
--   "QuestComplete", "Unlock", "Breakthrough"
--   "Discovery"      a new Codex card is stamped
--   "Variant", "Golden", "RareMoment"   a Shiny, a Golden, and a Prismatic or Voidheart, as each comes into view
--   "RareSale"       a Prismatic or Voidheart sold
--   "CodexSelect", "CodexClaim", "CodexClaimAll"   picking an item in the Codex, and claiming one or all
--   "Bought"         an upgrade
--   "Refused"        something that can't be bought
--   "VaultOpen", "VaultFull", "VaultClaim"   the Offline Vault: its door, the end of the count, and the cash
--
-- Layers 4 to 6:
--   "TubeLaunch", "TubeCatch"   an item goes into a Tube Launcher, and drops out of its Tube Catcher
--   "PowerUp"        the power meter rises a step; climbs if they come quickly
--   "PowerSurge"     power reaches the cap for the first time
--   "SorterClick"    a Sorter's filter or a tube's colour is changed
--   "RecoreCharge"   the first press of the Recore button; climbs if they come quickly
--   "Recore"         the reset: lift-off, then the implosion 3.5 s in
--   "Finale"         the Star Beacon lights, the biggest sound in the game
--   "BlueprintBuild" a blueprint floor is put back
--
-- Hyper Veins, Rush Quests and the server's events:
--   "VeinSpawn"      a Hyper Vein appeared on the player's plot
--   "VeinHit"        a hit on a Hyper Vein; climbs towards the fifth
--   "Overcharge"     the fifth hit: the floor runs 3x
--   "Helped"         someone else hit the player's Hyper Vein
--   "RushOffer", "RushWin"   a Rush Quest came up, and was done in time. Missing one is silent.
--   "EventStart"     a server event began
--   "OverdriveCharge" Overdrive powers up before it starts
--   "MeteorLand"     a meteor hit the ground
--   "GeodeCrack"     the Giant Geode came apart
--   "Ticker"         a line in the ticker about someone's rare find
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
