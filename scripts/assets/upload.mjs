// Uploads the kits' FBX files to Roblox as private Model assets.

import { readFileSync } from "node:fs";
import path from "node:path";

import { uploadFiles } from "./cloud.mjs";
import { readLock, readSources, writeLock } from "./kits.mjs";

const describe = ({ name, kit, file }) => ({
	assetType: "Model",
	displayName: `Deepbelt ${kit} ${name}`,
	description: `3D model of ${name.replaceAll("_", " ")} for the Deepbelt game.`,
	fileName: path.basename(file),
	contentType: "model/fbx",
	data: readFileSync(file),
});

export async function uploadMeshes() {
	const sources = readSources();
	const lock = readLock();
	const isDone = (source) => lock[source.name]?.sha256 === source.sha256 && lock[source.name].assetId;
	const pending = sources.filter((source) => !isDone(source));
	for (const source of sources.filter(isDone)) lock[source.name].kit = source.kit;

	const names = new Set(sources.map((source) => source.name));
	for (const name of Object.keys(lock)) {
		if (!names.has(name)) {
			console.log(`Dropped ${name} from the lock file, because it has no source any more.`);
			delete lock[name];
		}
	}
	writeLock(lock);

	if (pending.length === 0) return console.log("Uploads: nothing new.");
	await uploadFiles(
		pending.map((source) => {
			const { name, kit, sha256 } = source;
			return {
				name,
				operationId: lock[name]?.sha256 === sha256 ? lock[name].operationId : undefined,
				details: () => describe(source),
				save: (result) => {
					lock[name] = { kit, sha256, ...result };
					writeLock(lock);
				},
			};
		}),
	);
}
