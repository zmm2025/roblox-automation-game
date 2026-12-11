// Uploads files to Roblox as private assets, through the Open Cloud Assets API.

import { readFileSync } from "node:fs";

import { sleep } from "../../tools/studio/client.mjs";
import { ScriptError } from "../lib.mjs";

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

async function startUpload(key, { assetType, displayName, description, fileName, contentType, data }) {
	const details = {
		assetType,
		displayName,
		description,
		// expectedPrice makes Roblox refuse the upload rather than charge for it.
		creationContext: { creator: { userId: CREATOR_USER_ID }, expectedPrice: 0 },
	};
	const form = () => {
		const body = new FormData();
		body.set("request", JSON.stringify(details));
		body.set("fileContent", new Blob([data], { type: contentType }), fileName);
		return body;
	};
	const { operationId, path: operationPath } = await request(key, `${API}/assets`, { method: "POST", form });
	const id = operationId ?? operationPath?.split("/").pop();
	if (!id) throw new ScriptError(`Roblox didn't say which operation is uploading ${displayName}.`);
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

/**
 * Uploads files one at a time. Each is { name, operationId, details, save }: details() gives what to upload, as
 * { assetType, displayName, description, fileName, contentType, data }, and save(result) records how far it got.
 *
 * The result is { operationId } once the upload starts, { assetId } once it finishes, or {} if Roblox refuses it. The
 * operation is saved before waiting for it, and passed back in next time, so a run that is cut short doesn't upload the
 * file again.
 */
export async function uploadFiles(files) {
	const key = readKey();
	for (const [i, { name, operationId, details, save }] of files.entries()) {
		if (i > 0) await sleep(PAUSE_MS);
		console.log(`Uploading ${name} (${i + 1} of ${files.length})`);
		let operation = operationId;
		if (!operation) {
			operation = await startUpload(key, details());
			save({ operationId: operation });
		}
		let result;
		try {
			result = await finishUpload(key, name, operation);
		} catch (error) {
			if (/^Roblox refused/.test(error.message)) save({});
			throw error;
		}
		save({ assetId: result.assetId });
		console.log(`  asset ${result.assetId}${result.moderation ? `, moderation: ${result.moderation}` : ""}`);
	}
}
