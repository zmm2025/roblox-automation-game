--!strict
-- Keeps saves in memory until the server stops, for when there are no data stores: in Studio, with a place that isn't
-- published, and in tests. Follows the same rules as ProfileSaves.

local SaveTypes = require(script.Parent.SaveTypes)

-- An open save's owner. Its key in the Disk is what says which.
type Owner = {
	-- Saves it and lets go of it. Nil if its server has crashed.
	release: (() -> ())?,
}

type Entry = { data: any, owner: Owner? }

-- What the servers sharing some saves have in common. Servers of their own would each have one.
export type Disk = { [string]: Entry }

export type Options = {
	disk: Disk?,
	-- How often to save what is open.
	saveSeconds: number?,
}

local SAVE_SECONDS = 300
-- How often to look again for a save that another server has, and how long before taking it anyway.
local RETRY_SECONDS = 5
local STEAL_SECONDS = 45

local MemorySaves = {}

-- A copy, as it would come back from a data store. Errors if it couldn't be kept in one.
local function copy(value: any, where: string): any
	local kind = type(value)
	if kind == "number" then
		assert(value == value and math.abs(value) ~= math.huge, `{where} isn't an ordinary number`)
		return value
	elseif kind ~= "table" then
		assert(kind == "string" or kind == "boolean", `{where} is a {kind}, which can't be saved`)
		return value
	end
	local result = {}
	local count = 0
	for key, item in value do
		count += 1
		result[key] = copy(item, `{where}.{key}`)
	end
	-- Either a list with no gaps, or string keys only.
	for key in value do
		local fits = if #value > 0 then type(key) == "number" and key <= count else type(key) == "string"
		assert(fits and (#value == 0 or #value == count), `{where} has keys that can't be saved`)
	end
	return result
end

function MemorySaves.new(options: Options?): SaveTypes.Keeper
	local settings = options or {} :: Options
	local disk: Disk = settings.disk or {}

	-- The save once no other server has it. Nil if it isn't wanted any more.
	local function wait(key: string, isWanted: () -> boolean): Entry?
		local since = os.clock()
		while isWanted() do
			local entry = disk[key]
			if entry == nil then
				entry = { data = {}, owner = nil }
				disk[key] = entry
			end
			local owner = entry.owner
			if owner and owner.release then
				owner.release()
			end
			if entry.owner == nil or os.clock() - since >= STEAL_SECONDS then
				return entry
			end
			task.wait(RETRY_SECONDS)
		end
		return nil
	end

	local function open(userId: number, hooks: SaveTypes.Hooks, isWanted: () -> boolean): SaveTypes.Session?
		local entry = wait(`Player_{userId}`, isWanted)
		if entry == nil then
			return nil
		end

		local owner: Owner = {}
		local session: SaveTypes.Session
		local isOpen = true

		local function write()
			hooks.saving()
			-- Another server may have taken it.
			if entry.owner == owner then
				entry.data = copy(session.data, "a save")
			end
		end

		local function finish()
			if not isOpen then
				return
			end
			isOpen = false
			local ok, problem = pcall(write)
			if entry.owner == owner then
				entry.owner = nil
			end
			hooks.ended()
			if not ok then
				warn(`[Deepbelt] couldn't save: {problem}`)
			end
		end

		session = {
			data = copy(entry.data, "a save"),
			save = function()
				if not isOpen then
					return
				elseif entry.owner ~= owner then
					finish()
				else
					write()
				end
			end,
			finish = finish,
		}
		owner.release = finish
		entry.owner = owner

		task.spawn(function()
			while true do
				task.wait(settings.saveSeconds or SAVE_SECONDS)
				if not isOpen then
					break
				end
				session.save()
			end
		end)
		return session
	end

	return { name = "memory", open = open }
end

return MemorySaves
