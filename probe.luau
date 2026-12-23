local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local src = fs.readFile("src/client/ui/Icons.luau")
local Icons = luau.load(src, { debugName = "Icons", environment = { Color3 = roblox.Color3 } })()
local names = {}
for name in string.gmatch(src, 'add%("([%w_]+)"') do table.insert(names, name) end
for name in string.gmatch(src, '\n\t([%w_]+) = {') do table.insert(names, name) end
local O = 6
for _, name in names do
  local x0,y0,x1,y1 = math.huge, math.huge, -math.huge, -math.huge
  local n = 0
  for _, s in Icons.get(name) do
    if s.kind ~= "text" then
      n += 1
      local r = math.min(s.corner, 0.5) * math.min(s.width, s.height)
      local a = math.rad(s.rotation)
      local c, sn = math.abs(math.cos(a)), math.abs(math.sin(a))
      local hx = c*(s.width/2-r) + sn*(s.height/2-r) + r + O
      local hy = sn*(s.width/2-r) + c*(s.height/2-r) + r + O
      x0 = math.min(x0, s.x-hx); x1 = math.max(x1, s.x+hx); y0 = math.min(y0, s.y-hy); y1 = math.max(y1, s.y+hy)
    end
  end
  if n > 0 then
    local cx, cy = (x0+x1)/2, (y0+y1)/2
    local flag = (math.abs(cx-50) > 2 or math.abs(cy-50) > 2) and "OFF" or "  "
    local out = (x0 < 0 or y0 < 0 or x1 > 100 or y1 > 100) and "OUT" or "   "
    print(string.format("%s %s %-16s cx %6.1f cy %6.1f  x %6.1f..%6.1f y %6.1f..%6.1f", flag, out, name, cx, cy, x0, x1, y0, y1))
  else print("text-only", name) end
end
