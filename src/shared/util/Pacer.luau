--!strict
-- Spreads long work over frames.
--   local pause = Pacer.new(0.004)
--   for _, thing in things do
--       work(thing)
--       pause()  -- waits for the next frame once this one has had its share
--   end

local Pacer = {}

function Pacer.new(seconds: number): () -> ()
	local start = os.clock()
	return function()
		if os.clock() - start >= seconds then
			task.wait()
			start = os.clock()
		end
	end
end

return Pacer
