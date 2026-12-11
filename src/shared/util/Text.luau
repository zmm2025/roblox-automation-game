--!strict
-- Fills in the {placeholders} in a string from content/Strings.

local Text = {}

-- Text.fill("Sell {count}x {item}", { count = 5, item = "Geode" }) -> "Sell 5x Geode". Placeholders with no value stay.
function Text.fill(template: string, values: { [string]: string | number }): string
	return (
		string.gsub(template, "{(%w+)}", function(name)
			local value = values[name]
			return if value == nil then `\{{name}}` else tostring(value)
		end)
	)
end

return Text
