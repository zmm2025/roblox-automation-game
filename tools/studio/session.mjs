// Connects to a running Studio: keeps the connection held open, waits for Studio, and picks which one to use.

import path from "node:path";

import { StudioClient, StudioError, sleep } from "./client.mjs";
import { LeftAloneError, OWNER_EXIT_CODE, OWNER_LINE, leaveOwnersStudioAlone } from "./desktop.mjs";
import { ensureHold } from "./hold.mjs";
import {
	LONGEST_SILENCE_MS,
	killStudio,
	launchStudio,
	markLoading,
	moveWindow,
	mute,
	unmute,
	pingStudio,
	watchForHang,
} from "./process.mjs";

/** The exit code of a command that had to kill a hung Studio. */
export const HUNG_EXIT_CODE = 3;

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
	#stopWatching;

	constructor(client, callTimeoutMs, { fresh = false, ownersToo = false } = {}) {
		this.client = client;
		this.callTimeoutMs = callTimeoutMs;
		this.ownersToo = ownersToo;
		this.studio = null;
		// Nothing here ever sits waiting on a hung Studio: it is killed, the lock is freed, and the command ends.
		this.#stopWatching = watchForHang((what) => this.#hung(what), {
			// The owner may open Studio in the middle of a command, which stops the hidden one it was using.
			onOwner: ownersToo ? null : () => this.#owners(fresh),
			ping: () => pingStudio(this.client, this.studio?.id),
			fresh,
		});
	}

	/**
	 * Connects, waiting up to waitMs for a Studio. Pass select: false to leave this.studio unset, and fresh: true for a
	 * Studio that was started a moment ago, so it gets its time to load before it can count as hung.
	 *
	 * Throws LeftAloneError if a Studio is on the owner's screen. ownersToo skips that. It is for commands that only
	 * read, and for the owner's own button.
	 */
	static async open({
		studio,
		select = true,
		waitMs = 30000,
		callTimeoutMs = 120000,
		fresh = false,
		ownersToo = false,
	} = {}) {
		if (!ownersToo) await leaveOwnersStudioAlone();
		await ensureHold();
		const session = new StudioSession(await StudioClient.start(), callTimeoutMs, { fresh, ownersToo });
		try {
			const studios = await session.waitForStudios(waitMs);
			if (select) session.studio = choose(studios, studio);
			// The one chosen may be the owner's, opened since the first look. After this no command can reach the owner's:
			// it goes to the Studio with the chosen id, and an id is never used again.
			if (!ownersToo) await leaveOwnersStudioAlone();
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
	async tool(name, args = {}, timeoutMs = this.callTimeoutMs) {
		try {
			return await this.client.toolOk(name, this.#args(args), timeoutMs);
		} catch (error) {
			if (error.timedOut) await this.#waitWhileSilent();
			throw error;
		}
	}

	// A call that timed out may only have been slow. A Studio that then cannot answer a trivial call either is stuck,
	// even if its window still answers Windows (a dialog waiting for a click does that). The watch decides which it is
	// and ends this command if it kills Studio, so this only keeps the command alive until Studio answers or that is
	// over. A command that may be looking at the owner's Studio just fails: that one is never killed.
	async #waitWhileSilent() {
		if (this.ownersToo) return;
		const until = Date.now() + LONGEST_SILENCE_MS;
		while (Date.now() < until && (await pingStudio(this.client, this.studio?.id)) === false);
	}

	async #owners(stopHidden) {
		console.error(OWNER_LINE);
		this.#stopWatching();
		this.client.close();
		// A Studio this command had just started would go on running unseen beside the owner's.
		if (stopHidden) await killStudio({ whose: "hidden" }).catch(() => {});
		process.exit(OWNER_EXIT_CODE);
	}

	#hung(what) {
		console.error(
			`error: ${what} Check the Studio lock: it was released unless its holder did the killing. ` +
				"When it is yours, start again with scripts/dev-open.mjs.",
		);
		this.#stopWatching();
		this.client.close();
		process.exit(HUNG_EXIT_CODE);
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
		// Starting a playtest loads the place twice over, and Studio may answer nothing while it does.
		if (playing) markLoading();
		const call = this.tool("start_stop_play", { is_start: playing });
		let failure = null;
		call.catch((error) => (failure = error));
		// The tool can answer before the switch finishes, and now and then never answers, so the mode decides.
		const waitMs = playing ? 120000 : 60000;
		const deadline = Date.now() + waitMs;
		while (Date.now() < deadline) {
			const mode = (await this.refresh())?.mode;
			if (mode && mode !== "Unavailable" && (mode !== "Edit") === playing) {
				await Promise.race([call.catch(() => {}), sleep(1000)]);
				return playing ? "Playing." : "Stopped.";
			}
			if (failure) throw failure;
			await sleep(500);
		}
		throw new StudioError(`Studio did not ${playing ? "start" : "stop"} playing within ${waitMs / 1000} s.`);
	}

	close() {
		this.#stopWatching();
		return this.client.close();
	}
}

// Studio reports only the name of a place file, not where it is. Only the Studio started here is running, so the name
// is enough.
const sameFile = (a, b) => path.basename(a).toLowerCase() === path.basename(b).toLowerCase();

/**
 * Stops any Studio that is running and starts a new one on a place file, muted and hidden. With `show`, it starts
 * the ordinary way instead, on screen and with its sound on, for the owner to use. Resolves to a session
 * on it once the place is open in Edit mode. Whatever was open is not saved: there is no "Save changes?" prompt to
 * answer this way, which is the point (see process.mjs).
 *
 * Without `show`, throws LeftAloneError and touches nothing if a Studio is on the owner's screen. With it, this is the
 * owner's own button and stops every Studio, a test's included.
 */
export async function startOn(file, { waitMs = 150000, callTimeoutMs, show = false } = {}) {
	await killStudio({ whose: show ? "everyone's" : "tests" });
	let session = null;
	try {
		await launchStudio(file, { show });
		session = await StudioSession.open({
			select: false,
			waitMs,
			fresh: true,
			ownersToo: show,
			...(callTimeoutMs && { callTimeoutMs }),
		});
		const deadline = Date.now() + waitMs;
		for (;;) {
			const opened = (await session.client.studios()).find(
				(studio) => studio.file !== undefined && sameFile(studio.file, file) && studio.mode === "Edit",
			);
			if (opened) {
				session.studio = opened;
				break;
			}
			if (Date.now() > deadline) throw new StudioError(`Studio did not open ${file} within ${waitMs / 1000} s.`);
			await sleep(500);
		}
		// Studio places itself again as it loads, and makes its audio session late.
		// The owner's Studio stays where it opened, unless it remembered a place that does not fit on a screen.
		moveWindow(show ? "rescue" : "park");
		if (!show) mute();
		// The owner may have opened Studio while this one was starting.
		if (!show) await leaveOwnersStudioAlone();
		return session;
	} catch (error) {
		await session?.close();
		if (error instanceof LeftAloneError) await killStudio({ whose: "hidden" }).catch(() => {});
		throw error;
	} finally {
		// Windows remembers a mute from the last test. Whatever went wrong since, the owner's Studio is on screen by now.
		if (show) await unmute();
	}
}
