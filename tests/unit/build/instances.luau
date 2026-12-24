--!strict
-- Stand-ins for the Roblox instances that the client's code makes, as plain tables. The input ones work as Roblox's do:
-- an action's key does something only while its context is on, and turning a context off lets go of every key that is
-- held in it, as https://create.roblox.com/docs/reference/engine/classes/InputContext says of Enabled.

local instances = {}

local function nothing() end

function instances.signal(): any
	local handlers: { (...any) -> () } = {}
	local waiting: { thread } = {}
	return {
		Connect = function(_, handler: (...any) -> ())
			table.insert(handlers, handler)
			return {
				Disconnect = function()
					local at = table.find(handlers, handler)
					if at then
						table.remove(handlers, at)
					end
				end,
			}
		end,
		Once = nothing,
		Wait = function()
			table.insert(waiting, coroutine.running())
			return coroutine.yield()
		end,
		Fire = function(_, ...: any)
			for _, handler in table.clone(handlers) do
				handler(...)
			end
			local due = waiting
			waiting = {}
			for _, thread in due do
				local ok, problem = coroutine.resume(thread, ...)
				if not ok then
					error(debug.traceback(thread, problem), 0)
				end
			end
		end,
	}
end

-- Makes instances for one client. `later` runs something once the code that is running now is done, as Roblox does
-- with what listens to an event when SignalBehavior is Deferred. `isLate` says whether to.
function instances.new(later: (() -> ()) -> (), isLate: () -> boolean): any
	-- Every input action made, by the name of its context and then its own.
	local contexts: { any } = {}

	local function letGo(action: any)
		if action.isHeld then
			action.isHeld = false
			if isLate() then
				later(function()
					action.Released:Fire()
				end)
			else
				action.Released:Fire()
			end
		end
	end

	local function newContext(): any
		local isOn = true
		local context: any = { actions = {} }
		return setmetatable(context, {
			__index = function(_, key: string): any
				return if key == "Enabled" then isOn else nil
			end,
			__newindex = function(_, key: string, value: any)
				if key ~= "Enabled" then
					rawset(context, key, value)
					return
				end
				isOn = value
				if not value then
					for _, action in context.actions do
						letGo(action)
					end
				end
			end,
		})
	end

	local made = {}

	made.Instance = {
		new = function(className: string): any
			if className == "InputContext" then
				local context = newContext()
				table.insert(contexts, context)
				return context
			elseif className == "InputAction" then
				local action = { isHeld = false, Pressed = instances.signal(), Released = instances.signal() } :: any
				return setmetatable({}, {
					__index = action,
					__newindex = function(_, key: string, value: any)
						action[key] = value
						if key == "Parent" then
							table.insert(value.actions, action)
						end
					end,
				})
			end
			return { Emit = nothing, Destroy = nothing }
		end,
	}

	-- Presses the key of an action, in the first context that has it and is on. Does nothing when none is. One that is
	-- still down from before comes up first.
	function made.press(name: string)
		for _, context in contexts do
			for _, action in context.actions do
				if action.Name == name and context.Enabled then
					letGo(action)
					action.isHeld = true
					action.Pressed:Fire()
					return
				end
			end
		end
	end

	-- Lets go of it. Nothing hears of it if its context was turned off meanwhile, which let go of it already.
	function made.release(name: string)
		for _, context in contexts do
			for _, action in context.actions do
				if action.Name == name then
					letGo(action)
				end
			end
		end
	end

	return made
end

return instances
