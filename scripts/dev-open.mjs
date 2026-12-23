// Builds the place and opens it in Studio. Options: --force, --show
//
// Studio is stopped and started again on the new build, with its window off screen and muted. It is never asked to
// close a place, because that can bring up its "Save changes?" prompt, and a close request that met that prompt has
// hung Studio and frozen the PC (see tools/studio/process.mjs). Stopping Studio loses whatever was open, so this only
// does it when nothing can be lost: an earlier build of this place, or a new place nobody has put anything in.
// --force skips that check.
//
// --show is for the owner: Studio ends up on the main screen with its sound on, instead of off screen and muted.

import path from "node:path";

import { isRunning, studioPids } from "../tools/studio/process.mjs";
import { StudioSession, startOn } from "../tools/studio/session.mjs";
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

// Throws if stopping Studio could lose someone's work.
async function checkNothingToLose() {
	// A hung Studio can't be saved by anyone, and is about to be killed anyway.
	if (!isRunning() || studioPids({ onlyHung: true }).length > 0) return;
	let session;
	try {
		// A Studio that another session started a moment ago may still be loading, and that takes longer on a busy PC.
		session = await StudioSession.open({ select: false, waitMs: 60000 });
	} catch {
		throw new ScriptError(
			"Studio is running but not connected, so what it has open can't be checked. Close it, or pass --force to stop it.",
		);
	}
	try {
		for (const studio of await session.client.studios()) {
			// The server and clients of a multiplayer test have no name, and a Studio between places has nothing open.
			if (!studio.name || studio.mode === "Unavailable") continue;
			const isOurs = studio.file !== undefined && path.basename(studio.file) === path.basename(PLACE);
			const isUntitled = studio.file === undefined && studio.persistedToCloud === false;
			if (!isOurs && !isUntitled) {
				throw new ScriptError(`Studio has "${studio.name}" open. Close it first; this script won't risk its changes.`);
			}
			if (isUntitled) {
				if (studio.mode !== "Edit") {
					throw new ScriptError("Studio is playtesting an unsaved place. Stop the playtest and save or close it first.");
				}
				session.studio = studio;
				const work = await session.luau(FIND_WORK);
				if (work !== "nil") {
					throw new ScriptError(`Studio has an unsaved place with something in it (${work}). Save or close it first.`);
				}
			}
		}
	} finally {
		await session.close();
	}
}

await main(async () => {
	buildPlace();
	if (!process.argv.includes("--force")) await checkNothingToLose();
	const session = await startOn(PLACE, { show: process.argv.includes("--show") });
	await session.close();
	console.log(`Opened ${PLACE}`);
});
