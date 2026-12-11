--!strict
-- Helpers for component props. A component's own props start with a lower-case letter. Anything else goes on to the
-- Instance it creates: Roblox properties, events and children.

local Props = {}

-- Adds the Roblox properties in `props` to `into`, replacing what's there, and returns it.
function Props.forward(props: { [any]: any }, into: { [any]: any }): any
	for key, value in props do
		if type(key) == "string" and string.match(key, "^%u") then
			into[key] = value
		end
	end
	return into
end

-- The children in `props`, as one nested child.
function Props.children(props: { [any]: any }): { any }
	local children = {}
	for key, child in props do
		if type(key) == "number" then
			table.insert(children, child)
		end
	end
	return children
end

return Props
