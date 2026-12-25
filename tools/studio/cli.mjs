#!/usr/bin/env node
// Controls Roblox Studio from the command line. See README.md for the commands.

import { existsSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
	TOLERANCE,
	describe,
	describeBuried,
	describeCrowded,
	describeCovered,
	describeCuts,
	describeSpills,
	findBuried,
	findCrowded,
	findCovered,
	findCuts,
	findFaults,
	findSpills,
	lastingSpills,
	read,
} from "./align.mjs";
import { StudioError, sleep } from "./client.mjs";
import { describeFaint, findFaint } from "./contrast.mjs";
import { LeftAloneError, leaveOwnersStudioAlone } from "./desktop.mjs";
import { runHold, stopHold } from "./hold.mjs";
import { saveImage } from "./image.mjs";
import { keyActions, mouseActions, navigationTarget } from "./input.mjs";
import {
	DONE_SCRIPT,
	SCREENS,
	SIZES,
	describePhone,
	findPhoneFaults,
	lastingFaults,
	measureScript,
	screenScript,
} from "./phone.mjs";
import { runMultiplayerTest } from "./multiplayer.mjs";
import { killStudio, moveWindow } from "./process.mjs";
import { StudioSession, startOn } from "./session.mjs";

const USAGE = `usage: node tools/studio/cli.mjs <command> [--studio <id|name>] [--timeout <ms>]

  studios                                 list connected Studios (JSON)
  state                                   play mode and available datamodels
  hold [--stop]                           keep the connection open (other commands start this themselves)
  exec [--dm Edit|Server|Client] (--file <path> | --code "..." | -)
  play start [--title] | stop            start skips the title on joining unless --title
  console [--tail N] [--grep <regex>]
  capture --out <file> [--dm Edit|Server|Client] [--camera x,y,z --look x,y,z]
  key <shorthand | JSON | @file>          key press E     key hold W 1500 then press Space
  mouse <shorthand | JSON | @file>        mouse click 400 300     mouse click LocalPlayer.PlayerGui.Hud.Button
  navigate <x> <y> <z> | <path> [--speed N]
  open <path.rbxl>                        stop Studio and start it again on this place (nothing is saved)
  close                                   stop Studio (nothing is saved)
  save
  window park | status                    where Studio's window is; park gives a hidden one its size again
  call <tool> [<JSON> | @file | -]        call any Studio tool
  tools                                   list Studio's tools
  test-multiplayer --players N [--args <JSON | @file>] [--title]
  align [--tolerance <px>] [--out <file.json>]  list icons and labels off their centre line, and outlines cut off
  contrast [--out <file.json>]            list text and icons hard to see against what is behind them
  phone [screen,screen...] [--size WxH] [--now]  list buttons and words too small on a phone, on each screen

While a Studio is on the owner's screen, only studios, state, tools, console and window status do anything. The rest
leave it alone and exit with code 4.

Details: tools/studio/README.md`;

const VALUE_FLAGS = new Set(
	"studio timeout dm file code tail grep out camera look speed players args tolerance size".split(" ").map((name) => `--${name}`),
);
// How long `phone` waits before it looks again at a screen with something wrong.
const SETTLE_MS = 1000;
const SWITCHES = new Set(["--stop", "--discard", "--help", "--title", "--now"]);

class UsageError extends Error {}

function parse(argv) {
	const words = [];
	const flags = {};
	for (let i = 0; i < argv.length; i++) {
		const [name, inline] = argv[i].startsWith("--") ? argv[i].split(/=(.*)/s) : [null];
		if (name === null) words.push(argv[i]);
		else if (SWITCHES.has(name)) flags[name.slice(2)] = true;
		else if (!VALUE_FLAGS.has(name)) throw new UsageError(`Unknown option ${name}.`);
		else if (inline !== undefined) flags[name.slice(2)] = inline;
		else if (i + 1 < argv.length) flags[name.slice(2)] = argv[++i];
		else throw new UsageError(`${name} needs a value.`);
	}
	return { words, flags };
}

function readText(file) {
	if (file === "-") return readFileSync(0, "utf8");
	if (!existsSync(file)) throw new StudioError(`${path.resolve(file)} does not exist.`);
	return readFileSync(file, "utf8").replace(/^﻿/, "");
}

/** Reads JSON given inline, as @file, or as - for stdin. */
function readJson(value) {
	const text = value === "-" ? readText("-") : value.startsWith("@") ? readText(value.slice(1)) : value;
	try {
		return JSON.parse(text);
	} catch (error) {
		throw new StudioError(`Not valid JSON (${error.message}). If the shell ate the quotes, pass '@file' instead.`);
	}
}

function positiveNumber(value, name) {
	const number = Number(value);
	if (!(number > 0)) throw new UsageError(`${name} must be a positive number.`);
	return number;
}

function vector(value, name) {
	const parts = value.split(",").map(Number);
	if (parts.length !== 3 || parts.some(Number.isNaN)) throw new UsageError(`${name} must be x,y,z.`);
	return parts;
}

function datamodel(value) {
	const match = ["Edit", "Server", "Client"].find((name) => name.toLowerCase() === value.toLowerCase());
	if (!match) throw new UsageError("--dm must be Edit, Server or Client.");
	return match;
}

const actionList = (words, shorthand) =>
	/^(\[|@|-$)/.test(words[0] ?? "") ? readJson(words[0]) : shorthand(words);

// Tells the playtest's clients to skip the title on joining (see src/client/opening/Opening.luau). The server can
// take a moment to answer after the mode changes.
async function skipTitle(session) {
	const deadline = Date.now() + 15000;
	let last = null;
	while (Date.now() < deadline) {
		try {
			await session.luau('workspace:SetAttribute("SkipTitle", true)', "Server");
			return "Title skipped.";
		} catch (error) {
			last = error;
			await new Promise((resolve) => setTimeout(resolve, 500));
		}
	}
	throw new StudioError(`Could not skip the title: ${last?.message ?? "no answer"}`);
}

// A command does nothing while a Studio is on the owner's screen, unless it says it only reads. One with connect:
// false has no session to see to that, so it checks for itself.
const commands = {
	studios: {
		reads: true,
		select: false,
		run: async (session) => console.log(JSON.stringify(await session.client.studios(), null, 2)),
	},

	state: { reads: true, run: async (session) => console.log((await session.tool("get_studio_state")).text) },

	tools: {
		reads: true,
		select: false,
		run: async (session) => console.log((await session.client.toolNames()).sort().join("\n")),
	},

	exec: {
		run: async (session, words, flags) => {
			const file = words[0] === "-" ? "-" : flags.file;
			if ((file === undefined) === (flags.code === undefined)) {
				throw new UsageError("exec needs --file <path>, --code <luau> or - for stdin.");
			}
			const code = flags.code ?? readText(file);
			console.log(await session.luau(code, datamodel(flags.dm ?? "Edit")));
		},
	},

	play: {
		run: async (session, [action], flags) => {
			if (action !== "start" && action !== "stop") throw new UsageError("play needs start or stop.");
			console.log(await session.setPlaying(action === "start"));
			// Tests and captures start in play, not on the title. --title keeps it, to test the title itself.
			if (action === "start" && !flags.title) console.log(await skipTitle(session));
		},
	},

	console: {
		reads: true,
		run: async (session, words, flags) => {
			let lines = (await session.tool("get_console_output")).text.split(/\r?\n/);
			if (flags.grep !== undefined) {
				const pattern = new RegExp(flags.grep, "i");
				lines = lines.filter((line) => pattern.test(line));
			}
			if (flags.tail !== undefined) lines = lines.slice(-positiveNumber(flags.tail, "--tail"));
			if (lines.length > 0) console.log(lines.join("\n"));
		},
	},

	capture: {
		run: async (session, words, flags) => {
			if (!flags.out) throw new UsageError("capture needs --out <file>.");
			if ((flags.camera === undefined) !== (flags.look === undefined)) {
				throw new UsageError("--camera and --look go together.");
			}
			// Studio wants to know whose view to capture: the player's in a playtest, the editor's otherwise.
			const playing = /Available DataModels:[^\n]*Client/.test((await session.tool("get_studio_state")).text);
			const result = await session.tool("screen_capture", {
				capture_id: "ScreenCapture_1",
				datamodel_type: datamodel(flags.dm ?? (playing ? "Client" : "Edit")),
				...(flags.camera && {
					camera_position: vector(flags.camera, "--camera"),
					look_at_position: vector(flags.look, "--look"),
				}),
			});
			if (result.images.length === 0) throw new StudioError(`Studio returned no image. ${result.text}`);
			console.log(saveImage(result.images[0], flags.out));
		},
	},

	key: {
		run: async (session, words, flags) => {
			const actions = actionList(words, keyActions);
			const result = await session.tool("user_keyboard_input", {
				actions,
				datamodel_type: datamodel(flags.dm ?? "Client"),
			});
			console.log(result.text);
		},
	},

	mouse: {
		run: async (session, words, flags) => {
			const actions = actionList(words, mouseActions);
			const result = await session.tool("user_mouse_input", {
				actions,
				datamodel_type: datamodel(flags.dm ?? "Client"),
			});
			console.log(result.text);
		},
	},

	navigate: {
		run: async (session, words, flags) => {
			const result = await session.tool("character_navigation", {
				...navigationTarget(words),
				datamodel_type: "Client",
				...(flags.speed && { speed_multiplier: positiveNumber(flags.speed, "--speed") }),
			});
			console.log(result.text);
		},
	},

	// A place is never closed from inside Studio, which can bring up its "Save changes?" prompt: see process.mjs.
	open: {
		connect: false,
		run: async (session, [file], flags) => {
			if (!file) throw new UsageError("open needs the path of a .rbxl file.");
			if (!existsSync(file)) throw new StudioError(`${path.resolve(file)} does not exist.`);
			const opened = await startOn(path.resolve(file), {
				...(flags.timeout && { callTimeoutMs: positiveNumber(flags.timeout, "--timeout") }),
			});
			await opened.close();
			console.log(`Opened ${path.resolve(file)}`);
		},
	},

	close: {
		connect: false,
		run: async () => console.log((await killStudio()) > 0 ? "Stopped Studio." : "Studio was not running."),
	},

	window: {
		connect: false,
		run: async (session, [action]) => {
			if (action !== "park" && action !== "status") throw new UsageError("window needs park or status.");
			if (action === "park") await leaveOwnersStudioAlone();
			console.log(moveWindow(action));
		},
	},

	save: { run: async (session) => console.log((await session.tool("save_place")).text) },

	call: {
		run: async (session, [tool, json]) => {
			if (!tool) throw new UsageError("call needs a tool name. List them with: tools");
			if (tool === "close_place" || tool === "open_place") {
				throw new UsageError(`${tool} can leave Studio stuck on its "Save changes?" prompt. Use open or close.`);
			}
			const result = await session.tool(tool, json === undefined ? {} : readJson(json));
			if (result.text) console.log(result.text);
			result.images.forEach((image, i) => console.log(saveImage(image, `${tool}-${Date.now()}-${i}.png`)));
		},
	},

	align: {
		run: async (session, words, flags) => {
			const script = readFileSync(fileURLToPath(new URL("./align.luau", import.meta.url)), "utf8");
			const measured = read(await session.luau(script, "Client"));
			if (flags.out) writeFileSync(flags.out, JSON.stringify(measured, null, "\t"));
			const tolerance = flags.tolerance === undefined ? TOLERANCE : positiveNumber(flags.tolerance, "--tolerance");
			const result = findFaults(measured, tolerance);
			console.log(describe(result));
			const cuts = findCuts(measured);
			console.log(describeCuts(cuts, measured.outlines));
			const covered = findCovered(measured);
			console.log(describeCovered(covered, measured.outlines));
			const buried = findBuried(measured);
			console.log(describeBuried(buried, measured.badges));
			const crowded = findCrowded(measured);
			console.log(describeCrowded(crowded, measured.buttons));
			let spills = findSpills(measured);
			if (spills.length > 0) {
				// Once more, once whatever was popping up has had time to stop.
				await sleep(SETTLE_MS);
				spills = lastingSpills(spills, findSpills(read(await session.luau(script, "Client"))));
			}
			console.log(describeSpills(spills, measured.spills));
			if (result.faults.length + cuts.length + covered.length + buried.length + crowded.length + spills.length > 0) process.exitCode = 1;
		},
	},

	phone: {
		run: async (session, [asked], flags) => {
			const script = readFileSync(fileURLToPath(new URL("./phone.luau", import.meta.url)), "utf8");
			const names = asked === undefined ? Object.keys(SCREENS) : asked.split(",");
			const unknown = names.filter((name) => !Object.hasOwn(SCREENS, name));
			if (unknown.length > 0) {
				throw new UsageError(`No screen called ${unknown.join(", ")}. Screens: ${Object.keys(SCREENS).join(", ")}`);
			}
			const sizes = flags.size === undefined ? SIZES : [flags.size.split("x").map((side) => positiveNumber(side, "--size"))];
			if (sizes[0].length !== 2) throw new UsageError("--size needs a width and a height, such as 667x375.");
			const measured = {};
			const measure = async (title, size) => {
				const look = async () => JSON.parse(await session.luau(measureScript(script, size), "Client"));
				let seen = await look();
				let faults = findPhoneFaults(seen);
				if (faults.length > 0) {
					// Once more, once whatever was moving has had time to stop.
					await sleep(SETTLE_MS);
					seen = await look();
					faults = lastingFaults(faults, findPhoneFaults(seen));
				}
				measured[title] = seen;
				console.log(`== ${title}\n${describePhone(faults, seen)}`);
				if (faults.length > 0) process.exitCode = 1;
			};
			for (const size of sizes) {
				if (flags.now) {
					await measure(`now ${size.join("x")}`, size);
					continue;
				}
				for (const name of names) {
					await session.luau(screenScript(size, SCREENS[name]), "Server");
					await measure(`${name} ${size.join("x")}`, size);
				}
			}
			if (!flags.now) await session.luau(DONE_SCRIPT, "Server");
			if (flags.out) writeFileSync(flags.out, JSON.stringify(measured, null, "\t"));
		},
	},

	contrast: {
		run: async (session, words, flags) => {
			const script = readFileSync(fileURLToPath(new URL("./contrast.luau", import.meta.url)), "utf8");
			const pieces = Number(await session.luau(script, "Client"));
			if (!pieces) throw new StudioError("Nothing was measured.");
			let measured = "";
			for (let i = 1; i <= pieces; i++) {
				measured += await session.luau(`return game:GetService("ReplicatedStorage").ContrastMeasured["${i}"].Value`, "Client");
			}
			await session.luau('game:GetService("ReplicatedStorage").ContrastMeasured:Destroy()', "Client");
			if (flags.out) writeFileSync(flags.out, measured);
			const result = findFaint(JSON.parse(measured));
			console.log(describeFaint(result));
			if (result.faults.length > 0) process.exitCode = 1;
		},
	},

	"test-multiplayer": {
		run: async (session, words, flags) => {
			if (!flags.players) throw new UsageError("test-multiplayer needs --players N.");
			const players = Math.floor(positiveNumber(flags.players, "--players"));
			const args = flags.args === undefined ? {} : readJson(flags.args);
			const testMs = flags.timeout === undefined ? undefined : positiveNumber(flags.timeout, "--timeout");
			const result = await runMultiplayerTest(session, players, args, { title: flags.title, testMs });
			console.log(JSON.stringify(result, null, 2));
		},
	},
};

async function main() {
	const { words, flags } = parse(process.argv.slice(2));
	const name = words.shift();
	if (!name || name === "help" || flags.help) return console.log(USAGE);

	if (name === "hold") {
		if (!flags.stop) return runHold(console.log);
		const pid = await stopHold();
		return console.log(pid ? `Stopped the hold process (pid ${pid}).` : "No hold process was running.");
	}

	const command = Object.hasOwn(commands, name) ? commands[name] : null;
	if (!command) throw new UsageError(`Unknown command "${name}".`);
	if (command.connect === false) return command.run(null, words, flags);
	const session = await StudioSession.open({
		studio: flags.studio,
		select: command.select !== false,
		ownersToo: command.reads === true,
		// For a multiplayer test it is the longest the test may take, not one call.
		...(flags.timeout && name !== "test-multiplayer" && { callTimeoutMs: positiveNumber(flags.timeout, "--timeout") }),
	});
	try {
		await command.run(session, words, flags);
	} finally {
		await session.close();
	}
}

try {
	await main();
} catch (error) {
	if (error instanceof UsageError) {
		console.error(`${error.message}\n\n${USAGE}`);
		process.exitCode = 2;
	} else if (error instanceof LeftAloneError) {
		console.error(error.message);
		process.exitCode = error.exitCode;
	} else if (error instanceof StudioError) {
		console.error(`error: ${error.message}`);
		process.exitCode = 1;
	} else {
		throw error;
	}
}
