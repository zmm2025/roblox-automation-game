--!strict
-- Runs the game's server and clients under Lune, joined by a pretend network, so tests can check that they keep in
-- step. Only what the simulation's scripts use of Roblox is here: there's no 3D world.
--
-- Time in it only passes in session:run, for the game's own waits too.
--
--	local session = place.start({ latency = 0.1 })
--	local player = session:join()
--	session:run(5)
--	player.client("src/client/sim/SimClient").stats()

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local luau = require("@lune/luau")
local task = require("@lune/task")

local FRAME_SECONDS = 1 / 60
-- What os.time says when a session's clock is at 0.
local EPOCH = 1_800_000_000
-- How many plots there are.
local PLOTS = 6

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

-- Runs something until it's done or it waits.
local function resume(thread: thread, ...: any)
	local ok, problem = coroutine.resume(thread, ...)
	if not ok then
		error(debug.traceback(thread, problem), 0)
	end
end

function Signal.Fire(self: Signal, ...: any)
	for _, handler in table.clone(self.handlers) do
		resume(coroutine.create(handler), ...)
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
	ServerStorage = { ServerPackages = "ServerPackages" },
}

-- Every file and folder that can be required: true for a file. Found up front, because looking for one can yield, which
-- an __index function may not.
local paths: { [string]: boolean } = {}
-- The source of every script, read up front too. Reading a file yields, and the game's code runs in coroutines that
-- this file resumes itself: a script first required inside one would hand control back half loaded, and Lune would
-- finish loading it whenever the read was done, by the clock on the wall. Then the rest of whatever required it ran at
-- a different point in the test each time, or after the test had finished.
local sources: { [string]: string } = {}

local function scan(folder: string)
	paths[folder] = false
	for _, entry in fs.readDir(folder) do
		local path = `{folder}/{entry}`
		if fs.isDir(path) then
			scan(path)
		else
			paths[path] = true
			if string.match(entry, "%.luau?$") then
				sources[path] = fs.readFile(path)
			end
		end
	end
end

for _, folder in { "src", "Packages", "ServerPackages", "build/net" } do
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
	for _, ending in { "", ".luau", ".lua", "/init.luau", "/ProfileStore.luau" } do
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

-- A script, in its folder, in every folder that one is in.
local function scriptAt(path: string): any
	local folder = folderOf(path)
	return newNode(path, if folder == "" then nil else scriptAt(folder))
end

-- Returns a function that requires a script by its path. Each loader has its own copy of every module, with `globals`
-- on top of the usual ones. `stubs` stand in for modules.
local function loader(globals: { [string]: any }, stubs: { [string]: any }?): (path: string) -> any
	local loaded: { [string]: any } = {}
	local load

	local function requireFrom(from: string, target: any): any
		if type(target) == "string" then
			-- @self is an init script's own folder.
			return load(`{folderOf(from)}/{(string.gsub(target, "^@self/", ""))}`)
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
			environment.script = scriptAt(file)
			environment.require = function(target)
				return requireFrom(file, target)
			end
			local source = assert(sources[file], `{file} isn't a script`)
			result = luau.load(source, { debugName = file, environment = environment })()
			loaded[file] = result
		end
		return result
	end

	return load
end

-- The task library, for a game whose time is `now`. `sleep` resumes a thread at a time.
local function taskFor(now: () -> number, sleep: (thread: thread, at: number) -> ()): any
	local function threadOf(target: any): thread
		return if type(target) == "thread" then target else coroutine.create(target)
	end
	local virtual = {}
	function virtual.spawn(target: any, ...: any): thread
		local thread = threadOf(target)
		resume(thread, ...)
		return thread
	end
	function virtual.wait(seconds: number?): number
		local start = now()
		sleep(coroutine.running(), start + (seconds or 0))
		coroutine.yield()
		return now() - start
	end
	function virtual.delay(seconds: number, target: any, ...: any): thread
		local arguments = table.pack(...)
		local thread = threadOf(target)
		local starter = coroutine.create(function()
			if coroutine.status(thread) == "suspended" then
				resume(thread, table.unpack(arguments, 1, arguments.n))
			end
		end)
		sleep(starter, now() + seconds)
		return thread
	end
	function virtual.defer(target: any, ...: any): thread
		return virtual.delay(0, target, ...)
	end
	virtual.cancel = task.cancel
	return virtual
end

-- Numbers between 0 and 1 from a seed, the same ones every run. A Park-Miller generator, which a double holds exactly.
local function numbersFrom(seed: number): () -> number
	local state = seed % 2147483646 + 1
	return function()
		state = state * 16807 % 2147483647
		return state / 2147483647
	end
end

-- A math library whose math.random gives the same numbers every run, from `seed`. Lune's own starts from a different
-- seed each time, which made the game's luck, events and mining different in every test run.
local function mathFrom(seed: number): any
	local next = numbersFrom(seed)
	local library = setmetatable({}, { __index = math :: any })
	function library.random(low: number?, high: number?): number
		local roll = next()
		if low == nil then
			return roll
		end
		local from, to = if high == nil then 1 else low, if high == nil then low else high :: number
		assert(from <= to, "math.random: interval is empty")
		return from + math.floor(roll * (to - from + 1))
	end
	function library.randomseed(newSeed: number)
		next = numbersFrom(newSeed)
	end
	return library
end

-- Labels like HttpService's, the same ones every run.
local function labelsFrom(seed: number): any
	local next = numbersFrom(seed)
	return {
		GenerateGUID = function()
			local label = string.gsub("xxxxxxxx-xxxx-4xxx-axxx-xxxxxxxxxxxx", "x", function()
				return string.format("%x", next() * 16 // 1)
			end)
			return label
		end,
	}
end

local EncodingService = {
	ComputeStringHash = function(_, input: string, algorithm: any): string
		assert(algorithm.Name == "Sha256", "only SHA-256 is here")
		return (
			string.gsub(serde.hash("sha256", input), "%x%x", function(byte)
				return string.char(tonumber(byte, 16) :: number)
			end)
		)
	end,
}

-- The globals for one side of the game. `services` are the ones it uses, and what is in them. `seed` starts math.random.
local function globalsFor(
	services: { [string]: any },
	workspace: any,
	now: () -> number,
	virtualTask: any?,
	seed: number?
): { [string]: any }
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
		os = setmetatable({
			clock = now,
			time = function()
				return EPOCH + now() // 1
			end,
		}, { __index = os :: any }),
		task = virtualTask or task,
		math = mathFrom(seed or 1),
		_G = {},
		-- For modules that only work colours out, such as the HUD's icons.
		Color3 = (roblox :: any).Color3,
		-- For modules that name keys and buttons, such as the input actions.
		Enum = (roblox :: any).Enum,
		warn = function(...)
			print("warning:", ...)
		end,
	}
end

-- Loads modules that don't need the rest of the game running.
place.load = loader(globalsFor({}, {}, os.clock))

-- The same for modules that use some of Roblox or of the game. `services` and `workspace` are what they find there,
-- `globals` go on top of the usual ones, and `stubs` stand in for modules, by file: "src/client/state/Store.luau".
-- Returns a function like place.load, with its own copy of every module.
function place.loadWith(options: {
	services: { [string]: any }?,
	workspace: any?,
	now: (() -> number)?,
	globals: { [string]: any }?,
	stubs: { [string]: any }?,
}): (path: string) -> any
	local globals = globalsFor(options.services or {}, options.workspace or {}, options.now or os.clock)
	for _, name in { "CFrame", "Vector2", "Vector3", "UDim", "UDim2" } do
		globals[name] = (roblox :: any)[name]
	end
	local extra: { [string]: any } = options.globals or {}
	for name, value in extra do
		globals[name] = value
	end
	return loader(globals, options.stubs)
end

-- What the rest of this file is made of, for tests that put together a client of their own. See tests/uikit.
place.parts = {
	loader = loader,
	globalsFor = globalsFor,
	taskFor = taskFor,
	newSignal = newSignal,
	resume = resume,
}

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
	-- The time to start at, in seconds.
	now: number?,
	-- What the saves in memory are kept in, for servers that share them. See MemorySaves.
	disk: any?,
	-- Keeps saves in these data stores instead, with ProfileStore. See tests/cloud.
	cloud: any?,
	-- How long a save in memory takes to come when a player joins, in seconds.
	loadSeconds: number?,
	-- The UserIds of players who are here before the server's scripts have started.
	early: { number }?,
	-- Leaves out the server's warnings.
	quiet: boolean?,
	-- Starts math.random on the server and each client. The same seed gives the same game every run.
	seed: number?,
	-- Starts what the server draws its secrets from: see Fresh. As `seed` if it isn't given.
	secret: number?,
	-- Stand-ins for modules on each client that draw things, by file: "src/client/factory/FactoryView.luau".
	clientStubs: { [string]: any }?,
	-- Adds to each client's services and globals before its scripts load, for ones that draw things.
	clientSetup: ((services: { [string]: any }, globals: { [string]: any }) -> ())?,
}

-- The services to run, in the same order as Main.server.
local SERVICES = {
	"FactoryService",
	"EconomyService",
	"OfflineService",
	"ProgressService",
	"RecoreService",
	"VeinService",
	"MiningService",
	"RushService",
	"EventService",
	"LuckService",
	"SettingsService",
	"PlayerData",
}

-- `order` keeps messages due at the same time in the order they were sent.
type Message = { at: number, order: number, deliver: () -> () }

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
	Kick: any,
	-- What they were told when they were made to leave.
	kicked: string?,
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
		-- How many messages have been sent.
		posted: number,
		-- Threads that are waiting.
		sleepers: { { at: number, thread: thread } },
		task: any,
		-- What to call when the server shuts down.
		closers: { () -> () },
		players: { Player },
		-- Whether the server's scripts have started.
		isOpen: boolean,
		-- Requires a script on the server.
		server: (path: string) -> any,
		-- Opens plots to players.
		plots: any,
		heartbeat: any,
		playersService: any,
		-- Messages and bytes sent to clients, and the largest message.
		sent: { messages: number, bytes: number, largest: number },
		-- Sees each message as it is sent to a client, if a test sets it.
		tap: ((player: Player, data: buffer) -> ())?,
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
	session.posted += 1
	table.insert(session.messages, { at = at, order = session.posted, deliver = deliver })
end

-- Starts the server.
function place.start(options: Options?): Session
	local seed = 7
	local session: Session = setmetatable({
		now = (options and options.now) or 0,
		options = options or {} :: Options,
		messages = {},
		posted = 0,
		sleepers = {},
		task = nil :: any,
		closers = {},
		players = {},
		isOpen = false,
		server = nil :: any,
		plots = nil :: any,
		heartbeat = newSignal(),
		playersService = nil :: any,
		sent = { messages = 0, bytes = 0, largest = 0 },
		tap = nil,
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
			if session.tap then
				session.tap(player, data)
			end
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
	local plotService: any
	plotService = {
		ownerChanged = newSignal(),
		floorUnlocked = newSignal(),
		getUnlocked = function(index: number)
			return unlocked[index] or 1
		end,
		getOwner = function(index: number): Player?
			-- As in the game, there is nothing to ask about any other plot.
			assert(index >= 1 and index <= PLOTS, "no such plot")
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
		unlockFloor = function(index: number, floor: number, _quiet: boolean?)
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
		assign = function(player: Player)
			if plotService.getPlot(player) == nil then
				local index = 1
				while owners[index] do
					index += 1
				end
				plotService.setOwner(index, player)
			end
		end,
		relock = function(index: number)
			unlocked[index] = 1
		end,
		sendHome = function() end,
		release = function(player: Player)
			local index = plotService.getPlot(player)
			if index then
				plotService.setOwner(index, nil)
			end
		end,
	}
	session.plots = plotService

	local function now(): number
		return session.now
	end
	session.task = taskFor(now, function(thread, at)
		table.insert(session.sleepers, { at = at, thread = thread })
	end)
	local cloud = session.options.cloud
	local services = {
		Players = players,
		RunService = {
			Heartbeat = session.heartbeat,
			IsStudio = function()
				return cloud == nil
			end,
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
		EncodingService = EncodingService,
		HttpService = labelsFrom(session.options.secret or session.options.seed or 1),
	} :: { [string]: any }
	local stubs: { [string]: any } = { ["src/server/world/PlotService.luau"] = plotService }
	if cloud then
		for name, service in cloud:services(session) do
			services[name] = service
		end
	else
		stubs["src/server/save/Saves.luau"] = {
			choose = function()
				local keeper = session.server("src/server/save/MemorySaves").new({ disk = session.options.disk })
				local open, seconds = keeper.open, session.options.loadSeconds
				if seconds then
					keeper.open = function(...)
						session.task.wait(seconds)
						return open(...)
					end
				end
				return keeper
			end,
		}
	end
	local globals = globalsFor(services, { GetServerTimeNow = now }, now, session.task, session.options.seed or 1)
	globals.print = function() end
	if session.options.quiet then
		globals.warn = globals.print
	end
	globals.game.GameId = if cloud then 1 else 0
	globals.game.PlaceId = 1
	globals.game.JobId = tostring(session)
	globals.game.BindToClose = function(_, closer)
		table.insert(session.closers, closer)
	end
	-- For ProfileStore's DataStoreOptions.
	globals.Instance = {
		new = function()
			return { SetExperimentalFeatures = function() end }
		end,
	}
	session.server = loader(globals, stubs)

	local scripts = { session.server("src/server/sim/SimService") }
	if session.options.play then
		for _, name in SERVICES do
			table.insert(scripts, session.server(`src/server/play/{name}`))
		end
	end
	local early: { number } = session.options.early or {}
	for _, userId in early do
		session:join(userId)
	end
	for _, service in scripts do
		service.init()
	end
	for _, service in scripts do
		service.start()
	end
	-- Plots are given out once everything has started.
	session.isOpen = true
	for _, player in session.players do
		plotService.assign(player)
	end
	return session
end

-- Adds a player, who gets the first free plot, and starts their client. They come back if it's with the UserId of one who
-- left.
function Session.join(self: Session, userId: number?): Player
	local id = userId or 0
	if userId == nil then
		for _, other in self.players do
			id = math.max(id, other.UserId)
		end
		id += 1
	end
	local player: Player
	player = {
		UserId = id,
		Name = `Player{id}`,
		client = nil :: any,
		camera = { X = 0, Y = 0, Z = 0 },
		Character = nil,
		Parent = self.playersService,
		SetAttribute = function() end,
		IsFriendsWithAsync = function()
			return self.options.friends == true
		end,
		Kick = function(_, message: string)
			player.kicked = message
			self.task.defer(function()
				self:leave(player)
			end)
		end,
		kicked = nil,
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
	local services: { [string]: any } = {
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
	}
	local globals = globalsFor(services, {
		GetServerTimeNow = now,
		CurrentCamera = setmetatable({}, {
			__index = function()
				return { Position = player.camera }
			end,
		}),
	}, now, self.task, (self.options.seed or 1) + id)
	if self.options.clientSetup then
		self.options.clientSetup(services, globals)
	end
	player.client = loader(globals, self.options.clientStubs)

	local simClient = player.client("src/client/sim/SimClient")
	local buildClient = player.client("src/client/sim/BuildClient")
	simClient.init()
	buildClient.init()
	simClient.start()
	buildClient.start()

	table.insert(self.players, player)
	self.playersService.PlayerAdded:Fire(player)
	if self.isOpen then
		self.plots.assign(player)
	end
	return player
end

-- Takes a player out of the game, if they're in it.
function Session.leave(self: Session, player: Player)
	local at = table.find(self.players, player)
	if at == nil then
		return
	end
	table.remove(self.players, at)
	self.playersService.PlayerRemoving:Fire(player)
	-- The services that do this may not be running.
	self.plots.release(player)
	player.Parent = nil
	self.toClient[player] = nil
end

-- Shuts the server down, taking up to this many seconds.
function Session.close(self: Session, seconds: number)
	for _, closer in self.closers do
		self.task.spawn(closer)
	end
	for _, player in table.clone(self.players) do
		self:leave(player)
	end
	self:run(seconds)
end

local function wake(self: Session)
	local due = {}
	for i = #self.sleepers, 1, -1 do
		if self.sleepers[i].at <= self.now then
			table.insert(due, 1, table.remove(self.sleepers, i) :: any)
		end
	end
	for _, sleeper in due do
		-- It may have been cancelled.
		if coroutine.status(sleeper.thread) == "suspended" then
			resume(sleeper.thread)
		end
	end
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
		-- table.sort isn't stable, so without `order` it could swap two messages sent in the same frame.
		table.sort(due, function(a, b)
			return if a.at == b.at then a.order < b.order else a.at < b.at
		end)
		for _, message in due do
			message.deliver()
		end
		wake(self)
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
