// Reads the meshes of uploaded models back through the running Studio. Nothing is put in the place that is open there.

import { StudioSession } from "../../tools/studio/session.mjs";
import { ScriptError } from "../lib.mjs";
import { readLock, readSources, writeLock } from "./kits.mjs";

const readParts = (assetId) => `
local HttpService = game:GetService("HttpService")
local objects = game:GetObjects("rbxassetid://${assetId}")
local parts = {}
for _, object in objects do
	for _, part in { object, table.unpack(object:GetDescendants()) } do
		if part:IsA("MeshPart") then
			table.insert(parts, {
				name = part.Name,
				meshId = part.MeshId,
				size = { part.Size.X, part.Size.Y, part.Size.Z },
				cframe = { part.CFrame:GetComponents() },
			})
		end
	end
end
for _, object in objects do
	object:Destroy()
end
return HttpService:JSONEncode(parts)`;

// Studio works in 32-bit floats, so the digits after these are noise. Adding 0 turns -0 into 0.
const round = (value) => Math.round(value * 1e5) / 1e5 + 0;

async function readAsset(session, name, assetId) {
	const text = await session.luau(readParts(assetId));
	let parts;
	try {
		parts = JSON.parse(text);
	} catch {
		throw new ScriptError(`Studio could not read ${name} (asset ${assetId}): ${text}`);
	}
	if (!(parts.length > 0)) throw new ScriptError(`${name} (asset ${assetId}) has no meshes in it.`);
	for (const part of parts) {
		if (!/^rbxassetid:\/\/\d+$/.test(part.meshId)) {
			throw new ScriptError(`${name}.${part.name} has no mesh yet. Try again in a minute.`);
		}
	}
	return parts
		.map(({ name, meshId, size, cframe }) => ({ name, meshId, size: size.map(round), cframe: cframe.map(round) }))
		.sort((a, b) => (a.name < b.name ? -1 : 1));
}

export async function importMeshes() {
	const lock = readLock();
	const pending = readSources().filter(({ name, sha256 }) => {
		const entry = lock[name];
		return entry?.assetId && entry.sha256 === sha256 && !entry.parts;
	});
	if (pending.length === 0) return console.log("Imports: nothing new.");
	const session = await StudioSession.open();
	try {
		for (const { name } of pending) {
			lock[name].parts = await readAsset(session, name, lock[name].assetId);
			writeLock(lock);
			console.log(`Imported ${name}: ${lock[name].parts.map((part) => part.name).join(", ")}`);
		}
	} finally {
		await session.close();
	}
}
