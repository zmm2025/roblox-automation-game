--!strict
-- Fills in the {placeholders} in a string from content/Strings.

local Text = {}

-- Text.fill("Sell {count}x {item}", { count = 5, item = "Geode" }) -> "Sell 5x Geode". Placeholders with no value stay.
-- "{count} {count:hit|hits}" has a word for one and a word for any other count: "1 hit", "5 hits".
-- "a {item}" is "an" before a name that starts with a vowel: "a Prism Ore rock", "an Emberstone rock".
function Text.fill(template: string, values: { [string]: string | number }): string
	local said = string.gsub(template, "%f[%w][Aa] {%w+}", function(words: string): string
		local value = values[string.sub(words, 4, -2)]
		local isVowel = type(value) == "string" and string.find(value, "^[AEIOUaeiou]") ~= nil
		return if isVowel then string.sub(words, 1, 1) .. "n" .. string.sub(words, 2) else words
	end)
	return (
		string.gsub(said, "{(%w+[^{}]*)}", function(gap)
			local value = values[gap]
			if value ~= nil then
				return tostring(value)
			end
			local name, one, many = string.match(gap, "^(%w+):([^|]*)|([^|]*)$")
			local count = if name then values[name] else nil
			if count == nil or one == nil or many == nil then
				return `\{{gap}}`
			end
			return if tostring(count) == "1" then one else many
		end)
	)
end

return Text
