// Connects to a running Studio: keeps the connection held open, waits for Studio, and picks which one to use.

import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";

import { StudioClient, StudioError, sleep } from "./client.mjs";
import { ensureHold } from "./hold.mjs";

const describe = (studios) => studios.map((studio) => `  ${studio.id}  ${studio.name ?? "(no place open)"}`).join("\n");

function choose(studios, wanted) {
	if (wanted === undefined) {
		if (studios.length === 1) return studios[0];
		// The server and clients of a multiplayer test connect too, without a place name.
		const named = studios.filter((studio) => studio.name);
		if (named.length === 1) return named[0];
		throw new StudioError(`Several Studios are connected. Pick one with --studio <id|name>:\n${describe(studios)}`);
	}
	const exact = studios.filter((studio) => studio.id === wanted || studio.name === wanted);
	const matches =
		exact.length > 0 ? exact : studios.filter((studio) => studio.name?.toLowerCase().includes(wanted.toLowerCase()));
	if (matches.length === 1) return matches[0];
	const problem = matches.length === 0 ? "No connected Studio matches" : "Several Studios match";
	throw new StudioError(`${problem} "${wanted}". Connected:\n${describe(studios)}`);
}

export class StudioSession {
	constructor(client, callTimeoutMs) {
		this.client = client;
		this.callTimeoutMs = callTimeoutMs;
		this.studio = null;
	}

	/** Connects, waiting up to waitMs for a Studio. Pass select: false to leave this.studio unset. */
	static async open({ studio, select = true, waitMs = 30000, callTimeoutMs = 120000 } = {}) {
		await ensureHold();
		const session = new StudioSession(await StudioClient.start(), callTimeoutMs);
		try {
			const studios = await session.waitForStudios(waitMs);
			if (select) session.studio = choose(studios, studio);
		} catch (error) {
			await session.close();
			throw error;
		}
		return session;
	}

	async waitForStudios(waitMs = 30000) {
		const deadline = Date.now() + waitMs;
		for (;;) {
			const studios = await this.client.studios();
			if (studios.length > 0) return studios;
			if (Date.now() > deadline) {
				throw new StudioError(
					`No Roblox Studio connected within ${waitMs / 1000} s. Check that Studio is running and that ` +
						'Assistant > Manage MCP Servers > "Enable Studio as MCP server" is on.',
				);
			}
			await sleep(500);
		}
	}

	#args(args) {
		return { ...args, studio_id: this.studio.id };
	}

	/** Calls a tool on the chosen Studio, throwing if it reports an error. */
	tool(name, args = {}, timeoutMs = this.callTimeoutMs) {
		return this.client.toolOk(name, this.#args(args), timeoutMs);
	}

	/** Runs Luau and returns what it returned, as text. Only the first value comes back. */
	async luau(code, datamodel = "Edit", timeoutMs = this.callTimeoutMs) {
		return (await this.tool("execute_luau", { code, datamodel_type: datamodel }, timeoutMs)).text;
	}

	/** Reads the chosen Studio's entry again. Null if it is gone. */
	async refresh() {
		const studios = await this.client.studios();
		return studios.find((studio) => studio.id === this.studio.id) ?? null;
	}

	/** Starts or stops a playtest. Returns once Studio's mode has changed. */
	async setPlaying(playing) {
		const call = this.tool("start_stop_play", { is_start: playing });
		let failure = null;
		call.catch((error) => (failure = error));
		// The tool can answer before the switch finishes, and now and then never answers, so the mode decides.
		const deadline = Date.now() + 60000;
		while (Date.now() < deadline) {
			const mode = (await this.refresh())?.mode;
			if (mode && mode !== "Unavailable" && (mode !== "Edit") === playing) {
				await Promise.race([call.catch(() => {}), sleep(1000)]);
				return playing ? "Playing." : "Stopped.";
			}
			if (failure) throw failure;
			await sleep(500);
		}
		throw new StudioError(`Studio did not ${playing ? "start" : "stop"} playing within 60 s.`);
	}

	/** Closing or opening a place can give Studio a new id, so this finds it again afterwards. */
	async #reselect(isOther) {
		for (let i = 0; i < 60; i++) {
			const candidates = (await this.client.studios()).filter((studio) => !isOther.has(studio.id));
			if (candidates.length > 0) {
				this.studio = candidates.find((studio) => studio.id === this.studio.id) ?? candidates[0];
				return;
			}
			await sleep(500);
		}
		throw new StudioError("Studio did not reconnect within 30 s.");
	}

	async #changePlace(tool, args) {
		const others = (await this.client.studios()).filter((studio) => studio.id !== this.studio.id);
		const result = await this.tool(tool, args);
		await this.#reselect(new Set(others.map((studio) => studio.id)));
		return result.text;
	}

	openPlace(file) {
		return this.#changePlace("open_place", { file_path: file });
	}

	/**
	 * Closes the place. Unsaved changes bring up Studio's save prompt, which blocks until someone answers it, unless
	 * discard is set: then the changes are thrown away.
	 */
	async closePlace({ discard = false } = {}) {
		if (!discard) return this.#changePlace("close_place", {});
		const script = fileURLToPath(new URL("./discard-prompt.ps1", import.meta.url));
		const prompt = spawn(
			"powershell.exe",
			["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", script, "-PlaceName", this.studio.name],
			{ stdio: "ignore", windowsHide: true },
		);
		prompt.on("error", () => {});
		try {
			return await this.#changePlace("close_place", {});
		} catch (error) {
			// Some Studio versions draw the prompt where the click can't reach it. Studio then gives up after a minute and
			// leaves the place open. Saving a place that came from a file answers the prompt, and loses nothing.
			const isStuck = error instanceof StudioError && /save_place|still open/i.test(error.message);
			if (!isStuck || this.studio.file === undefined) throw error;
			const others = (await this.client.studios()).filter((studio) => studio.id !== this.studio.id);
			await this.tool("save_place");
			// The close that was waiting on the prompt often goes through by itself now.
			for (let i = 0; i < 20; i++) {
				const current = await this.refresh();
				if (!current?.name) {
					await this.#reselect(new Set(others.map((studio) => studio.id)));
					return "Closed.";
				}
				await sleep(500);
			}
			return await this.#changePlace("close_place", {});
		} finally {
			prompt.kill();
		}
	}

	close() {
		return this.client.close();
	}
}
