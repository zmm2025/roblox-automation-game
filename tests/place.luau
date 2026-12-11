--!strict
-- Runs the game's server and clients under Lune, joined by a pretend network, so tests can check that they keep in
-- step. Only what the simulation's scripts use of Roblox is here: there's no 3D world.
--
--	local session = place.start({ latency = 0.1 })
--	local player = session:join()
--	session:run(5)
--	player.client("src/client/sim/SimClient").stats()

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")

local FRAME_SECONDS = 1 / 60

local place = {}

-- Signals -------------------------------------------------------------------------------------------------------------

local Signal = {}
Signal.__index = Signal

type Signal = { handlers: { (...any) -> () }, Connect: any, Fire: any }

local function newSignal(): Signal
	return setmetatable({ handlers = {} }, Signal) :: any
end

function Signal.Connect(self: Signal, handler: (...any) -> ())
	table.insert(self.handlers, handler)
	return {
		Disconnect = function()
			local at = table.find(self.handlers, handler)
			if at then
				table.remove(self.handlers, at)
			end
		end,
	}
end

function Signal.Fire(self: Signal, ...: any)
	for _, handler in table.clone(self.handlers) do
		handler(...)
	end
end

-- Scripts -------------------------------------------------------------------------------------------------------------

-- Where default.project.json puts each folder.
local FOLDERS: { [string]: { [string]: string } } = {
	ReplicatedStorage = {
		Shared = "src/shared",
		Packages = "Packages",
	},
	ServerScriptService = { Server = "src/server" },
}

-- Every file and folder that can be required: true for a file. Found up front, because looking for one can yield, which
-- an __index function may not.
local paths: { [string]: boolean } = {}

local function scan(folder: string)
	paths[folder] = false
	for _, entry in fs.readDir(folder) do
		local path = `{folder}/{entry}`
		if fs.isDir(path) then
			scan(path)
		else
			paths[path] = true
		end
	end
end

for _, folder in { "src", "Packages", "build/net" } do
	scan(folder)
end

-- A file or folder, looking like the Instance it becomes.
local function newNode(path: string, parent: any?): any
	local children: { [string]: any } = {}
	local methods: { [string]: any } = { Path = path, Parent = parent }
	local function find(_, name: string): any
		if children[name] == nil then
			for _, ending in { "", ".luau", ".lua" } do
				local file = `{path}/{name}{ending}`
				if paths[file] ~= nil then
					children[name] = newNode(file, nil)
					break
				end
			end
		end
		return children[name]
	end
	methods.FindFirstChild = find
	methods.WaitForChild = find
	return setmetatable(methods, {
		__index = function(_, name: string)
			return find(nil, name)
		end,
	})
end

local function fileOf(path: string): string
	for _, ending in { "", ".luau", ".lua", "/init.luau" } do
		if paths[path .. ending] then
			return path .. ending
		end
	end
	error(`there is no script at {path}`)
end

-- A path like src/shared/sim/../content/Items, without the dots.
local function tidy(path: string): string
	local parts = {}
	for part in string.gmatch(path, "[^/]+") do
		if part == ".." then
			table.remove(parts)
		elseif part ~= "." then
			table.insert(parts, part)
		end
	end
	return table.concat(parts, "/")
end

local function folderOf(path: string): string
	return string.match(path, "^(.*)/[^/]*$") or ""
end

-- Returns a function that requires a script by its path. Each loader has its own copy of every module, with `globals`
-- on top of the usual ones. `stubs` stand in for modules.
local function loader(globals: { [string]: any }, stubs: { [string]: any }?): (path: string) -> any
	local loaded: { [string]: any } = {}
	local load

	local function requireFrom(from: string, target: any): any
		if type(target) == "string" then
			return load(`{folderOf(from)}/{target}`)
		end
		return load(target.Path)
	end

	function load(path: string): any
		local file = fileOf(tidy(path))
		local stub = stubs and stubs[file]
		if stub then
			return stub
		end
		local result = loaded[file]
		if result == nil then
			local environment = table.clone(globals)
			local folder = newNode(folderOf(file))
			folder.Parent = newNode(folderOf(folderOf(file)))
			environment.script = newNode(file, folder)
			environment.require = function(target)
				return requireFrom(file, target)
			end
			result = luau.load(fs.readFile(file), { debugName = file, environment = environment })()
			loaded[file] = result
		end
		return result
	end

	return load
end

-- The globals for one side of the game. `services` are the ones it uses, and what is in them.
local function globalsFor(services: { [string]: any }, workspace: any, now: () -> number): { [string]: any }
	for service, folders in FOLDERS do
		local found = services[service] or {}
		services[service] = found
		for name, path in folders do
			found[name] = newNode(path)
		end
		found.FindFirstChild = function(_, name: string)
			return found[name]
		end
		found.WaitForChild = found.FindFirstChild
	end
	return {
		game = {
			GetService = function(_, name: string)
				return services[name]
			end,
		},
		workspace = workspace,
		os = setmetatable({ clock = now }, { __index = os :: any }),
		task = task,
		_G = {},
		warn = function(...)
			print("warning:", ...)
		end,
	}
end

-- Loads modules that don't need the rest of the game running.
place.load = loader(globalsFor({}, {}, os.clock))

-- The game ------------------------------------------------------------------------------------------------------------

export type Options = {
	-- How long a message takes to arrive, in seconds.
	latency: number?,
	-- The most extra time one can take.
	jitter: number?,
	-- Runs the rest of the game's rules too: cash, quests, the pickaxe and so on.
	play: boolean?,
	-- Everyone is friends with everyone.
	friends: boolean?,
}

type Message = { at: number, deliver: () -> () }

export type Player = {
	UserId: number,
	Name: string,
	-- Requires a script on the player's client.
	client: (path: string) -> any,
	-- Where the client's camera is, as a Position.
	camera: any,
	-- Where they stand: Character.PrimaryPart.Position is a Position.
	Character: any,
	Parent: any,
	SetAttribute: any,
	IsFriendsWithAsync: any,
	heartbeat: any,
	reliableFrom: number,
	reliableTo: number,
}

local Session = {}
Session.__index = Session

export type Session = typeof(setmetatable(
	{} :: {
		now: number,
		options: Options,
		messages: { Message },
		players: { Player },
		-- Requires a script on the server.
		server: (path: string) -> any,
		-- Opens plots to players.
		plots: any,
		heartbeat: any,
		playersService: any,
		-- Messages and bytes sent to clients, and the largest message.
		sent: { messages: number, bytes: number, largest: number },
		toServer: any,
		toServerUnreliable: any,
		toClient: { [Player]: { reliable: any, unreliable: any } },
		rng: () -> number,
	},
	Session
))

local function delivery(session: Session): number
	return session.now + (session.options.latency or 0) + session.rng() * (session.options.jitter or 0)
end

local function post(session: Session, at: number, deliver: () -> ())
	table.insert(session.messages, { at = at, deliver = deliver })
end

-- Starts the server.
function place.start(options: Options?): Session
	local seed = 7
	local session: Session = setmetatable({
		now = 0,
		options = options or {} :: Options,
		messages = {},
		players = {},
		server = nil :: any,
		plots = nil :: any,
		heartbeat = newSignal(),
		playersService = nil :: any,
		sent = { messages = 0, bytes = 0, largest = 0 },
		toServer = newSignal(),
		toServerUnreliable = newSignal(),
		toClient = {},
		rng = function()
			seed = seed * 16807 % 2147483647
			return seed / 2147483647
		end,
	}, Session) :: any

	local function remote(reliable: boolean): any
		local function send(player: Player, data: buffer, instances: any)
			local size = buffer.len(data)
			local sent = session.sent
			sent.messages += 1
			sent.bytes += size
			sent.largest = math.max(sent.largest, size)
			local at = delivery(session)
			if reliable then
				-- Never ahead of an earlier one.
				at = math.max(at, player.reliableTo)
				player.reliableTo = at
			end
			post(session, at, function()
				local ends = session.toClient[player]
				if ends then
					(if reliable then ends.reliable else ends.unreliable):Fire(data, instances)
				end
			end)
		end
		return {
			OnServerEvent = if reliable then session.toServer else session.toServerUnreliable,
			FireClient = function(_, player: Player, data: buffer, instances: any)
				send(player, data, instances)
			end,
			FireAllClients = function(_, data: buffer, instances: any)
				for _, player in session.players do
					send(player, data, instances)
				end
			end,
		}
	end

	local players = {
		PlayerAdded = newSignal(),
		PlayerRemoving = newSignal(),
		GetPlayers = function()
			return table.clone(session.players)
		end,
	}
	session.playersService = players

	local owners: { [number]: Player } = {}
	local unlocked: { [number]: number } = {}
	local plotService
	plotService = {
		ownerChanged = newSignal(),
		floorUnlocked = newSignal(),
		getUnlocked = function(index: number)
			return unlocked[index] or 1
		end,
		getOwner = function(index: number): Player?
			return owners[index]
		end,
		getPlot = function(player: Player): number?
			for index, owner in owners do
				if owner == player then
					return index
				end
			end
			return nil
		end,
		unlockFloor = function(index: number, floor: number)
			for opened = (unlocked[index] or 1) + 1, floor do
				unlocked[index] = opened
				plotService.floorUnlocked:Fire(index, opened)
			end
		end,
		setOwner = function(index: number, player: Player?)
			owners[index] = player :: any
			unlocked[index] = nil :: any
			plotService.ownerChanged:Fire(index, player)
		end,
	}
	session.plots = plotService

	local function now(): number
		return session.now
	end
	local globals = globalsFor({
		Players = players,
		RunService = {
			Heartbeat = session.heartbeat,
			IsRunning = function()
				return true
			end,
			IsServer = function()
				return true
			end,
		},
		ReplicatedStorage = {
			BLINK_RELIABLE_REMOTE = remote(true),
			BLINK_UNRELIABLE_REMOTE = remote(false),
		},
		ServerScriptService = { Net = { Path = "build/net/Server.luau" } },
	}, {
		GetServerTimeNow = now,
	}, now)
	session.server = loader(globals, { ["src/server/world/PlotService.luau"] = plotService })

	local simService = session.server("src/server/sim/SimService")
	local services = { simService }
	if session.options.play then
		for _, name in { "EconomyService", "ProgressService", "MiningService", "LuckService", "PlayerData" } do
			table.insert(services, session.server(`src/server/play/{name}`))
		end
	end
	for _, service in services do
		service.init()
	end
	for _, service in services do
		service.start()
	end
	return session
end

-- Adds a player, who gets the first free plot, and starts their client.
function Session.join(self: Session): Player
	local id = 0
	for _, other in self.players do
		id = math.max(id, other.UserId)
	end
	local player: Player = {
		UserId = id + 1,
		Name = `Player{id + 1}`,
		client = nil :: any,
		camera = { X = 0, Y = 0, Z = 0 },
		Character = nil,
		Parent = self.playersService,
		SetAttribute = function() end,
		IsFriendsWithAsync = function()
			return self.options.friends == true
		end,
		heartbeat = newSignal(),
		reliableFrom = 0,
		reliableTo = 0,
	}
	local reliable, unreliable = newSignal(), newSignal()
	self.toClient[player] = { reliable = reliable, unreliable = unreliable }

	local function now(): number
		return self.now
	end
	local function remote(event: any, isReliable: boolean): any
		return {
			OnClientEvent = event,
			FireServer = function(_, data: buffer, instances: any)
				local at = delivery(self)
				if isReliable then
					at = math.max(at, player.reliableFrom)
					player.reliableFrom = at
				end
				post(self, at, function()
					if self.toClient[player] then
						self.toServer:Fire(player, data, instances)
					end
				end)
			end,
		}
	end
	local globals = globalsFor({
		Players = { LocalPlayer = player },
		RunService = {
			Heartbeat = player.heartbeat,
			IsRunning = function()
				return true
			end,
			IsClient = function()
				return true
			end,
		},
		ReplicatedStorage = {
			Net = { Path = "build/net/Client.luau" },
			BLINK_RELIABLE_REMOTE = remote(reliable, true),
			BLINK_UNRELIABLE_REMOTE = remote(unreliable, false),
		},
	}, {
		GetServerTimeNow = now,
		CurrentCamera = setmetatable({}, {
			__index = function()
				return { Position = player.camera }
			end,
		}),
	}, now)
	player.client = loader(globals)

	local simClient = player.client("src/client/sim/SimClient")
	local buildClient = player.client("src/client/sim/BuildClient")
	simClient.init()
	buildClient.init()
	simClient.start()
	buildClient.start()

	table.insert(self.players, player)
	self.playersService.PlayerAdded:Fire(player)
	local index = 1
	while self.server("src/server/sim/SimService").world().plots[index] do
		index += 1
	end
	self.plots.setOwner(index, player)
	return player
end

-- Takes a player out of the game.
function Session.leave(self: Session, player: Player)
	self.playersService.PlayerRemoving:Fire(player)
	local index = self.plots.getPlot(player)
	self.plots.setOwner(index, nil)
	table.remove(self.players, table.find(self.players, player) :: number)
	self.toClient[player] = nil
end

-- Runs the game for some seconds. `everyFrame` is called after each frame.
function Session.run(self: Session, seconds: number, everyFrame: (() -> ())?)
	local finish = self.now + seconds
	while self.now < finish do
		self.now += FRAME_SECONDS
		local due = {}
		for i = #self.messages, 1, -1 do
			if self.messages[i].at <= self.now then
				table.insert(due, 1, table.remove(self.messages, i) :: Message)
			end
		end
		table.sort(due, function(a, b)
			return a.at < b.at
		end)
		for _, message in due do
			message.deliver()
		end
		self.heartbeat:Fire(FRAME_SECONDS)
		for _, player in self.players do
			player.heartbeat:Fire(FRAME_SECONDS)
		end
		if everyFrame then
			everyFrame()
		end
	end
end

return place
