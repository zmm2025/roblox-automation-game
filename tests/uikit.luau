--!strict
-- Runs the client's own UI under Lune, on stand-ins for Instances that live and die as Roblox's do, so tests can count
-- what is left after something has been opened and closed a hundred times.
--
-- What Roblox keeps, and so what this keeps:
--	* An Instance lasts while a script refers to it or it is in something that lasts.
--	* A function connected to an Instance's event lasts as long as the Instance does, with everything it refers to, until
--	  it is disconnected or the Instance is destroyed. So an Instance whose own listener refers to it, or to something it
--	  is in, lasts for ever once it is only taken out of the game, not destroyed.
--
--	local ui = uikit.new()
--	local Screens = ui.load("src/client/ui/screens/Screens")
--	ui.run(1)
--	ui.count()

local place = require("./place")
local roblox = require("@lune/roblox") :: any

local FRAME_SECONDS = 1 / 60

local EVENTS: { [string]: boolean } = {}
for _, name in
	{
		"Activated",
		"AncestryChanged",
		"ChildAdded",
		"DescendantAdded",
		"Destroying",
		"InputBegan",
		"InputChanged",
		"InputEnded",
		"MouseEnter",
		"MouseLeave",
		"SelectionGained",
		"SelectionLost",
	}
do
	EVENTS[name] = true
end

-- What a property is before it is set, for those that are read. Any other is nil.
local DEFAULTS: { [string]: any } = {
	AbsoluteCanvasSize = roblox.Vector2.zero,
	AbsolutePosition = roblox.Vector2.zero,
	AbsoluteSize = roblox.Vector2.zero,
	AbsoluteWindowSize = roblox.Vector2.zero,
	CanvasPosition = roblox.Vector2.zero,
	Enabled = true,
	GuiState = roblox.Enum.GuiState.Idle,
	Rotation = 0,
	Scale = 1,
	Visible = true,
}

-- The Instance itself, which scripts only ever hold a handle to.
type Core = {
	class: string,
	properties: { [string]: any },
	parent: Core?,
	children: { Core },
	signals: { [string]: any },
	-- What was given to newInstance: it stays, whether or not anything refers to it.
	isRoot: boolean,
}

local uikit = {}

function uikit.new(stubs: { [string]: any }?): any
	local now = 0
	local sleepers: { { at: number, thread: thread } } = {}
	local function clock(): number
		return now
	end
	local virtualTask = place.parts.taskFor(clock, function(thread: thread, at: number)
		table.insert(sleepers, { at = at, thread = thread })
	end)

	-- Every Instance there is, and how many there have ever been.
	local alive: { [Core]: boolean } = {}
	local made = 0
	-- The handle scripts have to each, if any still has one.
	local handles: { [Core]: any } = setmetatable({}, { __mode = "v" }) :: any
	local cores: { [any]: Core } = setmetatable({}, { __mode = "k" }) :: any
	local signals: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local handleOf: (core: Core) -> any

	local function newSignal(): any
		local handlers: { [any]: (...any) -> () } = {}
		local signal = {}
		function signal.Connect(_, handler: (...any) -> ()): any
			local connection = { Connected = true }
			handlers[connection] = handler
			function connection.Disconnect()
				connection.Connected = false
				handlers[connection] = nil
			end
			return connection
		end
		function signal.Once(self, handler: (...any) -> ()): any
			local connection
			connection = signal.Connect(self, function(...)
				connection.Disconnect()
				handler(...)
			end)
			return connection
		end
		function signal.Fire(_, ...: any)
			for _, handler in table.clone(handlers) do
				place.parts.resume(coroutine.create(handler), ...)
			end
		end
		-- How many are connected.
		function signal.count(): number
			local count = 0
			for _ in handlers do
				count += 1
			end
			return count
		end
		function signal.clear()
			table.clear(handlers)
		end
		signals[signal] = true
		return signal
	end
	local function signalOf(core: Core, name: string): any
		local signal = core.signals[name]
		if signal == nil then
			signal = newSignal()
			core.signals[name] = signal
		end
		return signal
	end

	local function setParent(core: Core, parent: Core?)
		if core.parent == parent then
			return
		end
		assert(not core.properties.Destroyed, "the Parent of a destroyed Instance is locked")
		if core.parent then
			table.remove(core.parent.children, table.find(core.parent.children, core) :: number)
		end
		core.parent = parent
		if parent then
			table.insert(parent.children, core)
		end
	end

	local methods: { [string]: (core: Core, ...any) -> ...any } = {}
	function methods.Destroy(core: Core)
		setParent(core, nil)
		core.properties.Destroyed = true
		for _, signal in core.signals do
			signal.clear()
		end
		for _, child in table.clone(core.children) do
			methods.Destroy(child)
		end
	end
	function methods.GetChildren(core: Core): { any }
		local list = {}
		for _, child in core.children do
			table.insert(list, handleOf(child))
		end
		return list
	end
	function methods.GetDescendants(core: Core): { any }
		local list = {}
		local function add(from: Core)
			for _, child in from.children do
				table.insert(list, handleOf(child))
				add(child)
			end
		end
		add(core)
		return list
	end
	function methods.FindFirstChild(core: Core, name: string): any
		for _, child in core.children do
			if (child.properties.Name or child.class) == name then
				return handleOf(child)
			end
		end
		return nil
	end
	function methods.FindFirstChildOfClass(core: Core, class: string): any
		for _, child in core.children do
			if child.class == class then
				return handleOf(child)
			end
		end
		return nil
	end
	function methods.GetPropertyChangedSignal(core: Core, name: string): any
		return signalOf(core, `{name} changed`)
	end
	function methods.IsA(core: Core, class: string): boolean
		return core.class == class
			or (class == "GuiObject" and core.properties.Size ~= nil)
			or (class == "LayerCollector" and core.class == "ScreenGui")
			or (class == "BasePart" and core.class == "Part")
	end
	function methods.FindFirstAncestorWhichIsA(core: Core, class: string): any
		local at = core.parent
		while at do
			if methods.IsA(at, class) then
				return handleOf(at)
			end
			at = at.parent
		end
		return nil
	end
	function methods.IsDescendantOf(core: Core, other: any): boolean
		-- `game` is no Instance here: what is in it is what is in something that lasts.
		local top = cores[other]
		local at = core.parent
		while at do
			if at == top or (top == nil and at.isRoot) then
				return true
			end
			at = at.parent
		end
		return false
	end

	-- A ParticleEmitter's: nothing is drawn here.
	function methods.Emit() end

	function handleOf(core: Core): any
		local handle = handles[core]
		if handle then
			return handle
		end
		handle = newproxy(true)
		local meta = getmetatable(handle) :: any
		function meta.__index(_, key: string): any
			if key == "Parent" then
				return if core.parent then handleOf(core.parent) else nil
			elseif key == "ClassName" then
				return core.class
			elseif EVENTS[key] then
				return signalOf(core, key)
			end
			local method = methods[key]
			if method then
				return function(_, ...)
					return method(core, ...)
				end
			end
			local value = core.properties[key]
			if value ~= nil then
				return value
			end
			return if key == "Name" then core.class else DEFAULTS[key]
		end
		function meta.__newindex(_, key: string, value: any)
			if key == "Parent" then
				setParent(core, if value then cores[value] else nil)
				return
			end
			if core.properties[key] ~= value then
				core.properties[key] = value
				local changed = core.signals[`{key} changed`]
				if changed then
					changed:Fire()
				end
			end
		end
		handles[core] = handle
		cores[handle] = core
		return handle
	end

	local function newInstance(class: string, isRoot: boolean?): any
		local core: Core =
			{ class = class, properties = {}, parent = nil, children = {}, signals = {}, isRoot = isRoot == true }
		alive[core] = true
		made += 1
		return handleOf(core)
	end

	-- Waits for the garbage collector to go all the way round. Lune has no way to ask for it, but it runs as memory is
	-- used, and clears what nothing refers to out of weak tables.
	local function collect()
		for _ = 1, 2 do
			local canary: { any } = setmetatable({ {} }, { __mode = "v" }) :: any
			while canary[1] do
				local used = table.create(10_000, 0)
				table.clear(used)
			end
		end
	end

	-- Lets go of every Instance that Roblox would.
	local function settle()
		local freed = true
		while freed do
			freed = false
			collect()
			local gone = {}
			for core in alive do
				if core.parent == nil and not core.isRoot and handles[core] == nil then
					table.insert(gone, core)
				end
			end
			for _, core in gone do
				freed = true
				alive[core] = nil
				table.clear(core.signals)
				for _, child in core.children do
					child.parent = nil
				end
				table.clear(core.children)
			end
		end
	end

	local heartbeat, preRender = newSignal(), newSignal()
	-- GuiService's, made as they are asked for.
	local guiChanges: { [string]: any } = {}
	local remote = {
		OnClientEvent = newSignal(),
		FireServer = function() end,
	}
	-- Each instance's tags. Never what keeps one from being collected.
	local tags: { [any]: { [string]: boolean } } = setmetatable({}, { __mode = "k" }) :: any
	local services: { [string]: any } = {
		CollectionService = {
			AddTag = function(_, instance: any, tag: string)
				tags[instance] = tags[instance] or {}
				tags[instance][tag] = true
			end,
			HasTag = function(_, instance: any, tag: string): boolean
				return tags[instance] ~= nil and tags[instance][tag] == true
			end,
		},
		GuiService = {
			GetPropertyChangedSignal = function(_, name: string)
				guiChanges[name] = guiChanges[name] or newSignal()
				return guiChanges[name]
			end,
		},
		HttpService = {},
		Players = { LocalPlayer = {} },
		ReplicatedStorage = {
			Net = { Path = "build/net/Client.luau" },
			BLINK_RELIABLE_REMOTE = remote,
			BLINK_UNRELIABLE_REMOTE = remote,
		},
		RunService = {
			Heartbeat = heartbeat,
			PreRender = preRender,
			IsStudio = function()
				return true
			end,
			IsRunning = function()
				return true
			end,
			IsClient = function()
				return true
			end,
		},
		SoundService = {},
		TextService = {
			GetTextSize = function(_, text: string, size: number): any
				return roblox.Vector2.new(#text * size / 2, size)
			end,
		},
		-- A tween is over as soon as it starts.
		TweenService = {
			Create = function(_, instance: any, _: any, goal: { [string]: any })
				local completed = newSignal()
				return {
					Completed = completed,
					Cancel = function() end,
					Play = function()
						for key, value in goal do
							instance[key] = value
						end
						completed:Fire(roblox.Enum.PlaybackState.Completed)
					end,
				}
			end,
		},
		UserInputService = {
			InputBegan = newSignal(),
			InputEnded = newSignal(),
			GetStringForKeyCode = function()
				return "B"
			end,
			GetImageForKeyCode = function()
				return ""
			end,
			GetMouseLocation = function()
				return roblox.Vector2.zero
			end,
		},
	}
	local terrain = newInstance("Terrain", true)
	local workspace = newInstance("Workspace", true)
	workspace.Terrain = terrain
	local globals = place.parts.globalsFor(services, workspace, clock, virtualTask)
	for _, name in
		{
			"CFrame",
			"ColorSequence",
			"ColorSequenceKeypoint",
			"Font",
			"NumberRange",
			"NumberSequence",
			"NumberSequenceKeypoint",
			"Rect",
			"UDim",
			"UDim2",
			"Vector2",
			"Vector3",
		}
	do
		globals[name] = roblox[name]
	end
	globals.TweenInfo = {
		new = function(seconds: number?)
			return { Time = seconds or 1 }
		end,
	}
	globals.RaycastParams = {
		new = function()
			return {}
		end,
	}
	globals.Instance = { new = newInstance }
	-- Always the middle: nothing here is about what chance gives.
	globals.Random = {
		new = function()
			return {
				NextNumber = function(_, low: number?, high: number?): number
					return ((low or 0) + (high or 1)) / 2
				end,
				NextInteger = function(_, low: number, high: number): number
					return (low + high) // 2
				end,
			}
		end,
	}
	globals.debug = setmetatable({
		profilebegin = function() end,
		profileend = function() end,
	}, { __index = debug :: any })
	globals.typeof = function(value: any): string
		if cores[value] then
			return "Instance"
		elseif signals[value] then
			return "RBXScriptSignal"
		end
		return typeof(value)
	end

	local ui = {
		services = services,
		load = place.parts.loader(globals, stubs),
		newInstance = newInstance,
		newSignal = newSignal,
		-- Waits until everything that nothing refers to has gone out of weak tables.
		collect = collect,
		workspace = workspace,
	}

	-- Runs the UI for some seconds.
	function ui.run(seconds: number)
		local finish = now + seconds
		while now < finish do
			now += FRAME_SECONDS
			for index = #sleepers, 1, -1 do
				local sleeper = sleepers[index]
				if sleeper.at <= now then
					table.remove(sleepers, index)
					if coroutine.status(sleeper.thread) == "suspended" then
						place.parts.resume(sleeper.thread)
					end
				end
			end
			heartbeat:Fire(FRAME_SECONDS)
			preRender:Fire(FRAME_SECONDS)
		end
	end

	-- How many Instances there are, once everything that nothing keeps has gone.
	function ui.count(): number
		settle()
		local count = 0
		for _ in alive do
			count += 1
		end
		return count
	end

	-- How many Instances have been made so far, whether or not they are still there.
	function ui.made(): number
		return made
	end

	-- How many functions listen to what outlives every window: each frame, the player's input and GuiService. One that a
	-- closed window leaves behind goes on running, even if it keeps no Instance.
	function ui.listeners(): number
		local count = 0
		for _, signal in
			{ heartbeat, preRender, services.UserInputService.InputBegan, services.UserInputService.InputEnded }
		do
			count += signal.count()
		end
		for _, signal in guiChanges do
			count += signal.count()
		end
		return count
	end

	-- Everything inside something, as handles.
	function ui.inside(instance: any): { any }
		local list = {}
		local function add(core: Core)
			for _, child in core.children do
				table.insert(list, handleOf(child))
				add(child)
			end
		end
		add(cores[instance])
		return list
	end

	return ui
end

return uikit
