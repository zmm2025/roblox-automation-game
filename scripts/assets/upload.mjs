// Uploads FBX files to Roblox as private Model assets, through the Open Cloud Assets API.

import { readFileSync } from "node:fs";
import path from "node:path";

import { sleep } from "../../tools/studio/client.mjs";
import { ScriptError } from "../lib.mjs";
import { readLock, readSources, writeLock } from "./kits.mjs";

const API = "https://apis.roblox.com/assets/v1";
const CREATOR_USER_ID = "15969748";
const PAUSE_MS = 2000; // Between uploads.
const ATTEMPTS = 5;
const MAX_WAIT_MS = 60000;
const PROCESSING_TIMEOUT_MS = 5 * 60000;

function readKey() {
	const file = process.env.ROBLOX_ASSETS_KEY_FILE;
	if (!file) {
		throw new ScriptError("Set ROBLOX_ASSETS_KEY_FILE to the path of a file holding the Open Cloud API key.");
	}
	let key;
	try {
		key = readFileSync(file, "utf8").trim();
	} catch (error) {
		throw new ScriptError(`Could not read the file ROBLOX_ASSETS_KEY_FILE points at (${error.code}).`);
	}
	// fetch quotes a malformed header value in its error, so it must never see one.
	if (!/^[\x21-\x7e]+$/.test(key)) throw new ScriptError("The file ROBLOX_ASSETS_KEY_FILE points at doesn't hold a key.");
	return key;
}

/** Sends a request, retrying while Roblox is busy. Returns the parsed response. */
async function request(key, url, { method = "GET", form } = {}) {
	for (let attempt = 1; ; attempt++) {
		let response = null;
		let problem;
		let waitMs = 2000 * 2 ** attempt;
		try {
			response = await fetch(url, {
				method,
				// The form is rebuilt for each attempt, because sending it uses it up.
				body: form?.(),
				headers: { "x-api-key": key },
				// A redirect could carry the key to another host.
				redirect: "error",
				signal: AbortSignal.timeout(120000),
			});
			const text = await response.text();
			if (response.ok) return JSON.parse(text);
			problem = `${response.status} ${text.slice(0, 500)}`.replaceAll(key, "(key)");
		} catch (error) {
			problem = `${error.name}: ${error.message}`.replaceAll(key, "(key)");
		}
		const mayPass = response === null || response.status === 429 || response.status >= 500;
		const retryAfter = Number(response?.headers.get("retry-after"));
		if (retryAfter > 0) waitMs = retryAfter * 1000;
		if (!mayPass || attempt === ATTEMPTS || waitMs > MAX_WAIT_MS) {
			throw new ScriptError(`${method} ${url} failed: ${problem}`);
		}
		console.log(`  Roblox is busy (${response?.status ?? "no answer"}). Trying again in ${waitMs / 1000} s.`);
		await sleep(waitMs);
	}
}

async function startUpload(key, source) {
	const name = `Deepbelt ${source.kit} ${source.name}`;
	const details = {
		assetType: "Model",
		displayName: name,
		description: `3D model of ${source.name.replaceAll("_", " ")} for the Deepbelt game.`,
		// expectedPrice makes Roblox refuse the upload rather than charge for it.
		creationContext: { creator: { userId: CREATOR_USER_ID }, expectedPrice: 0 },
	};
	const form = () => {
		const data = new FormData();
		data.set("request", JSON.stringify(details));
		data.set("fileContent", new Blob([readFileSync(source.file)], { type: "model/fbx" }), path.basename(source.file));
		return data;
	};
	const { operationId, path: operationPath } = await request(key, `${API}/assets`, { method: "POST", form });
	const id = operationId ?? operationPath?.split("/").pop();
	if (!id) throw new ScriptError(`Roblox didn't say which operation is uploading ${source.name}.`);
	return id;
}

/** Waits for an upload and returns its asset id. */
async function finishUpload(key, name, operationId) {
	const deadline = Date.now() + PROCESSING_TIMEOUT_MS;
	for (let waitMs = 2000; Date.now() < deadline; waitMs = Math.min(waitMs * 1.5, 10000)) {
		await sleep(waitMs);
		const operation = await request(key, `${API}/operations/${encodeURIComponent(operationId)}`);
		if (!operation.done) continue;
		if (operation.error) {
			throw new ScriptError(`Roblox refused ${name}: ${JSON.stringify(operation.error).replaceAll(key, "(key)")}`);
		}
		const { assetId, moderationResult } = operation.response ?? {};
		const moderation = moderationResult?.moderationState ?? "";
		if (/reject/i.test(moderation)) throw new ScriptError(`Moderation rejected ${name} (asset ${assetId}). Stopping.`);
		if (!/^\d+$/.test(assetId ?? "")) throw new ScriptError(`Roblox gave no asset id for ${name}.`);
		return { assetId, moderation };
	}
	throw new ScriptError(`Roblox is still processing ${name}. Run this again later to carry on.`);
}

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
	const key = readKey();
	for (const [i, source] of pending.entries()) {
		if (i > 0) await sleep(PAUSE_MS);
		const { name, kit, sha256 } = source;
		console.log(`Uploading ${name} (${i + 1} of ${pending.length})`);
		// The operation is saved before waiting for it, so a run that is cut short doesn't upload the file again.
		if (lock[name]?.sha256 !== sha256) {
			lock[name] = { kit, sha256, operationId: await startUpload(key, source) };
			writeLock(lock);
		}
		let result;
		try {
			result = await finishUpload(key, name, lock[name].operationId);
		} catch (error) {
			if (/^Roblox refused/.test(error.message)) {
				delete lock[name];
				writeLock(lock);
			}
			throw error;
		}
		lock[name] = { kit, sha256, assetId: result.assetId };
		writeLock(lock);
		console.log(`  asset ${result.assetId}${result.moderation ? `, moderation: ${result.moderation}` : ""}`);
	}
}
