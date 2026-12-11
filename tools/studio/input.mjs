// Turns command-line shorthands into the action lists Studio's input tools take.

import { StudioError } from "./client.mjs";

const MAX_WAIT_MS = 10000;
const DIGITS = ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"];
const KEY_NAMES = {
	enter: "Return",
	esc: "Escape",
	shift: "LeftShift",
	ctrl: "LeftControl",
	control: "LeftControl",
	alt: "LeftAlt",
};

function keyCode(name) {
	if (name === undefined) throw new StudioError("Missing a key name.");
	if (/^[0-9]$/.test(name)) return DIGITS[Number(name)];
	return KEY_NAMES[name.toLowerCase()] ?? name[0].toUpperCase() + name.slice(1);
}

function number(value, what) {
	const parsed = Number(value);
	if (value === undefined || value === "" || !Number.isFinite(parsed)) {
		throw new StudioError(`Expected a number for ${what}, got ${value ?? "nothing"}.`);
	}
	return parsed;
}

// Studio allows at most 10 s in one wait.
function wait(value) {
	let left = number(value, "milliseconds");
	const steps = [];
	do {
		steps.push({ action: "wait", wait_time_ms: Math.min(left, MAX_WAIT_MS) });
		left -= MAX_WAIT_MS;
	} while (left > 0);
	return steps;
}

/** Splits words at "then", so one command can do several things in order. */
function sequence(words, step) {
	const steps = [[]];
	for (const word of words) {
		if (word === "then") steps.push([]);
		else steps.at(-1).push(word);
	}
	return steps.flatMap(([verb, ...args]) => step(verb, args));
}

export function keyActions(words) {
	return sequence(words, (verb, args) => {
		const key_code = ["press", "down", "up", "hold"].includes(verb) ? keyCode(args[0]) : undefined;
		switch (verb) {
			case "press":
				return [{ action: "keyPress", key_code }];
			case "down":
				return [{ action: "keyDown", key_code }];
			case "up":
				return [{ action: "keyUp", key_code }];
			case "hold":
				return [{ action: "keyDown", key_code }, ...wait(args[1] ?? 500), { action: "keyUp", key_code }];
			case "type":
				return [{ action: "textInput", text_inputs: args.join(" ") }];
			case "wait":
				return wait(args[0]);
			default:
				throw new StudioError(`Unknown key action "${verb ?? ""}". Use press, down, up, hold, type or wait.`);
		}
	});
}

const isNumber = (value) => value !== undefined && value !== "" && Number.isFinite(Number(value));

/** Reads a leading "X Y" or instance path. Returns the position and the words after it. */
function position(args) {
	if (isNumber(args[0])) return [{ x: number(args[0], "x"), y: number(args[1], "y") }, args.slice(2)];
	if (args[0] && !["left", "right"].includes(args[0])) return [{ instance_path: args[0] }, args.slice(1)];
	return [{}, args];
}

export function mouseActions(words) {
	return sequence(words, (verb, args) => {
		switch (verb) {
			case "move":
				return [{ action: "moveTo", ...position(args)[0] }];
			case "click":
			case "down":
			case "up": {
				const [at, rest] = position(args);
				const action = { click: "mouseButtonClick", down: "mouseButtonDown", up: "mouseButtonUp" }[verb];
				return [{ action, mouse_button: rest[0] ?? "left", ...at }];
			}
			case "drag": {
				const [from, rest] = position(args);
				const [to, [mouse_button = "left"]] = position(rest);
				return [
					{ action: "moveTo", ...from },
					{ action: "mouseButtonDown", mouse_button, ...from },
					...wait(100),
					{ action: "moveTo", ...to },
					...wait(100),
					{ action: "mouseButtonUp", mouse_button, ...to },
				];
			}
			case "scroll": {
				const action = args[0] === "down" ? "scrollDown" : "scrollUp";
				return Array.from({ length: isNumber(args[1]) ? Number(args[1]) : 1 }, () => ({ action }));
			}
			case "wait":
				return wait(args[0]);
			default:
				throw new StudioError(`Unknown mouse action "${verb ?? ""}". Use move, click, down, up, drag, scroll or wait.`);
		}
	});
}

export function navigationTarget(args) {
	if (!isNumber(args[0])) {
		if (!args[0]) throw new StudioError("navigate needs X Y Z or an instance path.");
		return { instance_path: args[0] };
	}
	return { x: number(args[0], "x"), y: number(args[1], "y"), z: number(args[2], "z") };
}
