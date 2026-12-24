--!strict
-- Fills in the {placeholders} in a string from content/Strings.

local Text = {}

-- Text.fill("Sell {count}x {item}", { count = 5, item = "Geode" }) -> "Sell 5x Geode". Placeholders with no value stay.
-- "{count} {count:hit|hits}" has a word for one and a word for any other count: "1 hit", "5 hits".
function Text.fill(template: string, values: { [string]: string | number }): string
	return (
		string.gsub(template, "{(%w+)([^{}]*)}", function(name, words)
			local value = values[name]
			local one, many = string.match(words, "^:([^|]*)|([^|]*)$")
			if value == nil or (words ~= "" and one == nil) then
				return nil
			elseif one then
				return if tostring(value) == "1" then one else many
			end
			return tostring(value)
		end)
	)
end

return Text
