// Builds the place and opens it in the connected Studio. Options: --studio <id|name>
//
// Closes what is open first, but only when nothing can be lost: an earlier build of this place, or a new place nobody
// has put anything in.

import path from "node:path";

import { StudioSession } from "../tools/studio/session.mjs";
import { PLACE, ScriptError, buildPlace, main } from "./lib.mjs";

// Returns the full name of something added to a new place, or nil.
const FIND_WORK = `
local expected = { Baseplate = "Part", SpawnLocation = "SpawnLocation", Camera = "Camera", Terrain = "Terrain" }
for _, child in workspace:GetChildren() do
	if expected[child.Name] ~= child.ClassName or #child:GetChildren() > 1 then
		return child:GetFullName()
	end
end
for _, name in { "ReplicatedFirst", "ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterGui", "StarterPack" } do
	local child = game:GetService(name):GetChildren()[1]
	if child then
		return child:GetFullName()
	end
end
for _, container in game:GetService("StarterPlayer"):GetChildren() do
	if container:GetChildren()[1] then
		return container:GetChildren()[1]:GetFullName()
	end
end
return nil`;

async function closeCurrent(session) {
	const current = await session.refresh();
	if (!current || current.mode === "Unavailable") return;
	const isOurs = current.file !== undefined && path.basename(current.file) === path.basename(PLACE);
	const isUntitled = current.file === undefined && current.persistedToCloud === false;
	if (!isOurs && !isUntitled) {
		throw new ScriptError(`Studio has "${current.name}" open. Close it first; this script won't risk its changes.`);
	}
	if (current.mode !== "Edit") await session.setPlaying(false);
	if (isUntitled) {
		const work = await session.luau(FIND_WORK);
		if (work !== "nil") {
			throw new ScriptError(`Studio has an unsaved place with something in it (${work}). Save or close it first.`);
		}
	}
	await session.closePlace({ discard: true });
}

await main(async () => {
	const at = process.argv.indexOf("--studio");
	buildPlace();
	const session = await StudioSession.open({ studio: at > 0 ? process.argv[at + 1] : undefined });
	try {
		await closeCurrent(session);
		// Closing can save the old place over the file just built (see closePlace), so build it again.
		buildPlace();
		await session.openPlace(PLACE);
		console.log(`Opened ${PLACE}`);
	} finally {
		await session.close();
	}
});
