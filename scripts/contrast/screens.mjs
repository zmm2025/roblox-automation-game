// Works out, from the source alone, what every text and icon of the UI is drawn on. It starts at each one and follows
// it outwards, as the code hands it on: into the table of children it sits in, out of the function that returns it to
// each place that calls it, through a component's children to the frame that holds them, until a ScreenGui. On the way
// it notes every fill it meets. Then it works out the colours, with every way each `if` can go: two colours that need
// opposite answers to the same question never count as a pair.
//
// It reads the code, so it can't know what only the running game does (a colour from the server, a name built at run
// time). Those are left out and counted: `align` and `contrast` in tools/studio see them for real.

import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";

import { ROOT } from "../lib.mjs";
import { fromHex, lerp, over } from "./colour.mjs";
import { everything, parse } from "./luau.mjs";

const UNKNOWN = Symbol("unknown");
const MOST_WAYS = 64;
const DEEPEST = 60;
const FARTHEST = 500;

const WORLD = [
	[1, 1, 1],
	[0, 0, 0],
];

const isColour = (value) => Array.isArray(value);

/** The folders whose code is read, and what they are in ReplicatedStorage. */
const FOLDERS = ["src/client", "src/shared"];

function luauFiles(folder) {
	return readdirSync(folder, { withFileTypes: true }).flatMap((entry) => {
		const file = path.join(folder, entry.name);
		if (entry.isDirectory()) return luauFiles(file);
		return entry.name.endsWith(".luau") ? [file] : [];
	});
}

/** The source of every script of the client and what it shares, by its path from the repo's root. */
export function readSources() {
	const sources = new Map();
	for (const file of FOLDERS.flatMap((folder) => luauFiles(path.join(ROOT, folder)))) {
		sources.set(path.relative(ROOT, file).replaceAll("\\", "/"), readFileSync(file, "utf8"));
	}
	return sources;
}

// An expression, written out: two that read the same ask the same thing.
function text(node) {
	switch (node.kind) {
		case "name":
			return node.name;
		case "string":
			return JSON.stringify(node.value);
		case "number":
		case "constant":
			return String(node.value);
		case "index":
			return `${text(node.object)}.${node.name ?? text(node.key)}`;
		case "call": {
			const callee = node.method ? `${text(node.object)}:${node.method}` : text(node.callee);
			return `${callee}(${node.args.map(text).join(",")})`;
		}
		case "binary":
			return `(${text(node.left)}${node.operator}${text(node.right)})`;
		case "unary":
			return `${node.operator} ${text(node.operand)}`;
		default:
			return `${node.kind}@${node.line}`;
	}
}

export class Screens {
	constructor(sources) {
		this.steps = 0;
		this.lastStep = Infinity;
		this.scripts = new Map();
		for (const [file, source] of sources) {
			const script = parse(source, file);
			script.lines = source.split(/\r?\n/);
			this.scripts.set(file, script);
		}
		// The locals whose values are being worked out.
		this.busy = new Set();
		// Goes up each time a value is lost: a loop over a list the code doesn't show, or more ways than are followed.
		// What asked for the value says "not known" as well then, so nothing goes missing without a trace.
		this.lost = 0;
		// Every call followed that hands on something a text or icon is in.
		this.hopped = new Set();
		// Every name that stands for a script, by the script.
		this.importers = new Map();
		for (const script of this.scripts.values()) {
			script.calls = [];
			for (const node of everything(script)) {
				if (node.kind === "call") script.calls.push(node);
				if (node.kind !== "local") continue;
				for (const def of node.defs) {
					const target = def.value && this.required(def.value);
					if (target) this.importers.set(target, [...(this.importers.get(target) ?? []), def]);
				}
			}
		}
	}

	/** The script a `require(...)` gives, or null. */
	required(node) {
		if (node.kind !== "call" || node.callee?.kind !== "name" || node.callee.name !== "require") return null;
		const [target] = node.args;
		const folder = path.posix.dirname(node.script.file);
		if (target?.kind === "string") return this.scripts.get(`${path.posix.join(folder, target.value)}.luau`) ?? null;
		const parts = [];
		let at = target;
		for (; at?.kind === "index" && at.name; at = at.object) parts.unshift(at.name);
		if (at?.kind !== "name") return null;
		if (at.name === "ReplicatedStorage" && parts[0] === "Shared") parts[0] = "src/shared";
		else if (at.name === "script") {
			parts.unshift(node.script.file.replace(/\.luau$/, ""));
			while (parts[1] === "Parent") parts.splice(0, 2, path.posix.dirname(parts[0]));
		} else return null;
		return this.scripts.get(`${parts.join("/")}.luau`) ?? null;
	}

	/** What a script returns, as an expression. */
	returned(script) {
		return script.body.findLast((node) => node.kind === "return")?.values[0] ?? null;
	}

	// Conditions -------------------------------------------------------------------------------------------------------
	// What is known on one way through the code: the answer to each question asked, by how the question reads. An answer
	// is { is: value }, { truthy: true or false } or { not: [values] }. A question made of others, such as "a and b",
	// keeps its node, to be asked again once more is known about them.

	/** `known` with one more answer, or null if that contradicts it. */
	assume(known, node, truth) {
		if (known === null) return null;
		if (node.kind === "constant") return Boolean(node.value) === truth ? known : null;
		if (node.kind === "unary" && node.operator === "not") return this.assume(known, node.operand, !truth);
		if (node.kind === "binary") {
			const { operator, left, right } = node;
			if ((operator === "and" && truth) || (operator === "or" && !truth)) {
				return this.assume(this.assume(known, left, truth), right, truth);
			}
			if (operator === "and" || operator === "or") return this.answer(known, question(node), { truthy: truth, node });
			if (operator === "==" || operator === "~=") {
				const value = text(right);
				return this.answer(known, question(left), (operator === "==") === truth ? { is: value } : { not: [value] });
			}
		}
		// A question with a name of its own, such as `locked()`, is also the question it asks.
		const asks = node.kind === "call" && node.callee?.kind === "name" && node.args.length === 0 && asked(node.callee.def?.value);
		return this.answer(asks ? this.assume(known, asks, truth) : known, question(node), { truthy: truth });
	}

	answer(known, key, given) {
		if (known === null) return null;
		const before = known.get(key);
		if (before && !agree(before, given)) return null;
		if (before && (before.is !== undefined || given.not)) return known;
		const now = new Map(known).set(key, given);
		for (const { node, truthy } of now.values()) if (node && this.settled(now, node) === !truthy) return null;
		return now;
	}

	/** The answer to a question that follows from what is known, or null. */
	settled(known, node) {
		if (node.kind === "unary" && node.operator === "not") {
			const answer = this.settled(known, node.operand);
			return answer === null ? null : !answer;
		}
		if (node.kind === "binary" && (node.operator === "and" || node.operator === "or")) {
			const stops = node.operator === "or";
			const [left, right] = [this.settled(known, node.left), this.settled(known, node.right)];
			if (left === stops || right === stops) return stops;
			return left === null || right === null ? null : !stops;
		}
		const isEqual = node.kind === "binary" && (node.operator === "==" || node.operator === "~=");
		const before = known.get(question(isEqual ? node.left : node));
		if (!before) return null;
		if (!isEqual) return before.truthy ?? (before.is === undefined ? null : !FALSY.includes(before.is));
		const value = text(node.right);
		if (before.is === value) return node.operator === "==";
		return agree(before, { is: value }) ? null : node.operator !== "==";
	}

	/** `known` once an element is on show, by its `Visible`, or null if it can't be. */
	shown(props, known) {
		return this.source(props, "Visible").reduce((when, { node }) => {
			if (when === null) return null;
			const [last] = node.kind === "function" && node.body.length === 1 ? node.body : [];
			if (last?.kind === "return") return this.assume(when, last.values[0], true);
			if (node.kind !== "name") return when;
			return this.assume(when, { kind: "call", callee: node, args: [], script: node.script, line: node.line }, true);
		}, known);
	}

	/** What two sets of answers say together, or null if they contradict each other. */
	both(a, b) {
		let all = a;
		for (const [key, given] of b) {
			if (all.get(key) !== given) all = this.answer(all, key, given);
			if (all === null) return null;
		}
		return all;
	}

	/** `known`, with every `if` that a statement is inside of in its function. */
	within(known, node) {
		let at = node;
		for (; at.parent && at.kind !== "function"; at = at.parent) {
			if (at.parent.kind !== "if") continue;
			const clause = at.parent.clauses.findIndex(({ body }) => body.includes(at));
			const taken = clause < 0 ? at.parent.clauses.length : clause;
			for (const [index, { condition }] of at.parent.clauses.entries()) {
				if (index <= taken) known = this.assume(known, condition, index === taken);
			}
		}
		return known;
	}

	// Values -----------------------------------------------------------------------------------------------------------
	// A value is a number, string, boolean or null; a colour; a table, with the frame its fields are worked out in; a
	// function, likewise; { global } for something of Roblox's; or UNKNOWN. A frame holds what the parameters stand for.

	/** Every value an expression can have: [{ value, known }]. */
	values(node, frame, known = new Map(), depth = 0) {
		if (depth > DEEPEST) return [{ value: UNKNOWN, known }];
		if (++this.steps > this.lastStep) {
			this.lose();
			return [{ value: UNKNOWN, known }];
		}
		const found = this.work(node, frame, known, depth + 1);
		if (found.length < 2) return found;
		const seen = new Set();
		return found
			.filter(({ value, known: answers }) => {
				const said = isColour(value) ? value.join() : value === null || typeof value !== "object" ? String(value) : null;
				if (said === null) return true;
				const key = `${typeof value}${said}${written(answers)}`;
				return !seen.has(key) && seen.add(key);
			})
			.filter((_, index) => index < MOST_WAYS || this.lose());
	}

	/** What `make` gives when it may take `most` steps: past that, every value it asks for isn't known. */
	allow(most, make) {
		const { lastStep } = this;
		this.lastStep = Math.min(lastStep, this.steps + most);
		const made = make();
		this.lastStep = lastStep;
		return made;
	}

	/** Notes that a value was lost. */
	lose() {
		this.lost++;
		return false;
	}

	/** The values of what a statement gives a name or a field, on the ways that reach the statement. */
	valuesWithin(node, frame, known, depth = 0) {
		const now = node.parent?.kind === "assign" ? this.within(known, node.parent) : known;
		return now === null ? [] : this.values(node, frame, now, depth);
	}

	work(node, frame, known, depth) {
		const one = (value) => [{ value, known }];
		const each = (from, next) => from.flatMap(({ value, known: answers }) => next(value, answers));
		switch (node.kind) {
			case "number":
			case "string":
			case "constant":
				return one(node.value);
			case "table":
				return one({ table: node, frame });
			case "function":
				return one({ run: node, frame });
			case "name":
				return this.nameValues(node, frame, known, depth);
			case "index":
				return each(this.values(node.object, frame, known, depth), (object, answers) => {
					if (node.name) return this.field(object, node.name, answers, depth);
					return each(this.values(node.key, frame, answers, depth), (key, now) => {
						if (typeof key === "string" || typeof key === "number") return this.field(object, key, now, depth);
						return this.anyField(object, `${node.script.file}|${text(node)}`, now, depth);
					});
				});
			case "call":
				return this.callValues(node, frame, known, depth);
			case "choice": {
				const found = [];
				let rest = known;
				for (const { condition, value } of node.clauses) {
					const truth = this.truth(condition, frame, rest, depth);
					if (truth !== false) {
						const now = this.assume(rest, condition, true);
						if (now) found.push(...this.values(value, frame, now, depth));
					}
					rest = truth === true ? null : this.assume(rest, condition, false);
					if (rest === null) return found;
				}
				return [...found, ...this.values(node.otherwise, frame, rest, depth)];
			}
			case "binary":
				return this.binaryValues(node, frame, known, depth);
			case "unary":
				return each(this.values(node.operand, frame, known, depth), (value, answers) => {
					if (value === UNKNOWN) return [{ value, known: answers }];
					if (node.operator === "not") return [{ value: value === null || value === false, known: answers }];
					return [{ value: node.operator === "-" && typeof value === "number" ? -value : UNKNOWN, known: answers }];
				});
			default:
				return one(UNKNOWN);
		}
	}

	/** true or false when that is certain, and null otherwise. */
	truth(node, frame, known, depth) {
		const { lost } = this;
		const answers = new Set(
			this.values(node, frame, known, depth).map(({ value }) => (value === UNKNOWN ? null : value !== null && value !== false)),
		);
		// A question without an answer goes both ways, so nothing is lost by it.
		const isWhole = this.lost === lost;
		this.lost = lost;
		return isWhole && answers.size === 1 ? [...answers][0] : null;
	}

	nameValues(node, frame, known, depth) {
		const { def } = node;
		if (!def) return [{ value: { global: node.name }, known }];
		if (def.type === "param") {
			const bound = lookup(def, frame);
			if (!bound) return [{ value: UNKNOWN, known }];
			return bound.node ? this.values(bound.node, bound.frame, known, depth) : [{ value: null, known }];
		}
		if (def.type === "loop") {
			const list = def.node.counts ? null : def.node.values[0];
			if (!list) return [{ value: UNKNOWN, known }];
			return this.values(list, frame, known, depth).flatMap(({ value, known: answers }) => {
				const items = [...this.entries(value), ...this.inserted(value)];
				if (items.length === 0 && value !== null) this.lose();
				return items.flatMap(([key, item]) => {
					const now = this.answer(answers, `loop ${def.node.script.file}:${def.node.line}`, { is: String(key) });
					if (now === null) return [];
					return def.index === 0 ? [{ value: key, known: now }] : this.values(item, value.frame, now, depth);
				});
			});
		}
		const script = def.value && this.required(def.value);
		if (script) {
			const result = this.returned(script);
			return result ? this.values(result, null, known, depth) : [{ value: UNKNOWN, known }];
		}
		const sources = [def.value, ...def.assigned].filter(Boolean);
		// A local that is given a new value made from its old one can be anything by then.
		if (sources.length === 0 || this.busy.has(def)) return [{ value: UNKNOWN, known }];
		if (sources.length > 1) this.busy.add(def);
		const found = sources.flatMap((source) =>
			this.valuesWithin(source, frame, known, depth).map(({ value, known: answers }) => ({
				// A table keeps the local that holds it, for the fields the code adds later.
				value: value?.table === source ? { ...value, def } : value,
				known: answers,
			})),
		);
		if (sources.length > 1) this.busy.delete(def);
		return found;
	}

	entries(value) {
		if (!value?.table) return [];
		let index = 0;
		return value.table.items.map((item) => [item.name ?? (item.key ? text(item.key) : ++index), item.value]);
	}

	/** What `table.insert` adds to a local's table, as entries after its own. */
	inserted(value) {
		return (value?.def?.refs ?? [])
			.filter((ref) => ref.parent.kind === "call" && !ref.parent.method && text(ref.parent.callee) === "table.insert")
			.filter((ref) => ref.parent.args[0] === ref)
			.map((ref, index) => [`+${index + 1}`, ref.parent.args.at(-1)]);
	}

	field(object, key, known, depth) {
		if (object?.global) return [{ value: { global: `${object.global}.${key}` }, known }];
		// The code never gets this far with nothing there: a way that says so contradicts itself.
		if (object === null) return [];
		if (!object?.table) return [{ value: UNKNOWN, known }];
		const found = this.source(object, key);
		if (found.length === 0) return [{ value: object.open ? UNKNOWN : null, known }];
		return found.flatMap(({ node, frame }) => this.valuesWithin(node, frame, known, depth));
	}

	/** Where a table's field gets its value: [{ node, frame }]. */
	source(object, key) {
		for (const above of object.above ?? []) {
			const found = /^[A-Z]/.test(key) ? this.source(above, key) : [];
			if (found.length > 0) return found;
		}
		const moved = this.animated(object, key);
		if (moved.length > 0) return moved;
		const entry = this.entries(object).findLast(([name]) => name === key || name === JSON.stringify(key));
		const later = object.def?.fields.get(key) ?? [];
		return [...(entry ? [entry[1]] : []), ...later].map((node) => ({ node, frame: object.frame }));
	}

	/** What a `Motion.animate({ ... })` among an element's children gives a property, which it sets from the start. */
	animated(object, key) {
		return (object.table?.items ?? [])
			.filter(({ name, value }) => !name && value.kind === "call" && !value.method && text(value.callee) === "Motion.animate")
			.flatMap(({ value }) => (value.args[0]?.kind === "table" ? value.args[0].items : []))
			.filter(({ name }) => name === key)
			.map(({ value }) => ({ node: value, frame: object.frame }));
	}

	anyField(object, asking, known, depth) {
		const entries = this.entries(object);
		if (entries.length === 0) return [{ value: UNKNOWN, known }];
		return entries.flatMap(([key, node]) => {
			const now = this.answer(known, asking, { is: String(key) });
			return now ? this.values(node, object.frame, now, depth) : [];
		});
	}

	callValues(node, frame, known, depth) {
		const unknown = [{ value: UNKNOWN, known }];
		const args = () => node.args.map((arg) => this.values(arg, frame, known, depth)[0]?.value ?? UNKNOWN);
		if (node.method) {
			if (node.method !== "Lerp") return unknown;
			return this.values(node.object, frame, known, depth).flatMap(({ value, known: answers }) => {
				const [to, share] = args();
				const mixed = isColour(value) && isColour(to) && typeof share === "number" ? lerp(value, to, share) : UNKNOWN;
				return [{ value: mixed, known: answers }];
			});
		}
		const name = text(node.callee);
		if (name === "Props.forward") {
			// The component's own table, with the Roblox properties it was given on top.
			const above = this.values(node.args[0], frame, known, depth).map(({ value }) => value);
			return this.values(node.args[1], frame, known, depth).map(({ value, known: answers }) => ({
				value: value?.table ? { ...value, above: above.filter((given) => given?.table) } : value,
				known: answers,
			}));
		}
		if (name === "Vide.derive" || name === "table.freeze" || name === "table.clone") {
			return this.values(node.args[0], frame, known, depth);
		}
		const target = name === "Vide.untrack" ? node.args[0] : node.callee;
		return this.values(target, frame, known, depth).flatMap(({ value, known: answers }) => {
			if (value?.global) {
				// Every value each argument can have, such as each colour of a list that a loop goes over.
				const ways = node.args.reduce(
					(before, arg) =>
						before.flatMap(({ given, known: now }) => {
							const found = this.values(arg, frame, now, depth);
							return (found.length > 0 ? found : [{ value: UNKNOWN, known: now }]).map((one) => ({ given: [...given, one.value], known: one.known }));
						}),
					[{ given: [], known: answers }],
				);
				return ways.map(({ given, known: now }) => ({ value: builtIn(value.global, given), known: now }));
			}
			if (!value?.run) return [{ value: UNKNOWN, known: answers }];
			const inner = { binds: new Map(), outer: value.frame };
			for (const [index, param] of value.run.params.entries()) {
				inner.binds.set(param.def, { node: name === "Vide.untrack" ? null : (node.args[index] ?? null), frame });
			}
			return this.results(value.run.body, inner, answers, depth).found;
		});
	}

	/** What a function's statements return, and what is known when they run to their end (null if they never do). */
	results(body, frame, known, depth) {
		const found = [];
		for (const statement of body) {
			if (statement.kind === "return") {
				if (statement.values.length === 0) found.push({ value: null, known });
				else found.push(...this.values(statement.values[0], frame, known, depth));
				return { found, known: null };
			}
			if (statement.kind === "loop") found.push(...this.results(statement.body, frame, known, depth).found);
			if (statement.kind !== "if") continue;
			let rest = known;
			let falls = false;
			for (const { condition, body: inside } of statement.clauses) {
				const truth = rest === null ? false : this.truth(condition, frame, rest, depth);
				const now = truth === false ? null : this.assume(rest, condition, true);
				if (now) {
					const result = this.results(inside, frame, now, depth);
					found.push(...result.found);
					falls ||= result.known !== null;
				}
				if (rest !== null) rest = truth === true ? null : this.assume(rest, condition, false);
			}
			if (statement.otherwise && rest !== null) {
				const result = this.results(statement.otherwise, frame, rest, depth);
				found.push(...result.found);
				rest = result.known;
			}
			// More than one way past it: what they have in common is what was known before.
			if (falls) continue;
			if (rest === null) return { found, known: null };
			known = rest;
		}
		return { found, known };
	}

	binaryValues(node, frame, known, depth) {
		const { operator, left, right } = node;
		return this.values(left, frame, known, depth).flatMap(({ value: a, known: answers }) => {
			if (operator === "or" || operator === "and") {
				const stops = operator === "or";
				const given = { value: a, known: answers };
				if (a !== UNKNOWN) {
					const holds = a !== null && a !== false;
					return holds === stops ? [given] : this.values(right, frame, answers, depth);
				}
				// A value that isn't known might be there or not, and each way says which.
				const [there, not] = [this.assume(answers, left, true), this.assume(answers, left, false)];
				const next = stops ? not : there;
				const stopped = stops ? { value: a, known: there } : { value: null, known: not };
				return [...(stopped.known ? [stopped] : []), ...(next ? this.values(right, frame, next, depth) : [])];
			}
			return this.values(right, frame, answers, depth).map(({ value: b, known: now }) => ({
				value: compute(operator, a, b),
				known: now,
			}));
		});
	}

	// Following an element outwards -------------------------------------------------------------------------------------

	/**
	 * Calls `arrive` for every way the element that `call` makes gets to a ScreenGui, with what it passes: `holders`,
	 * each { call, frame, className }, from the inside out. `made` is every call that hands it on before the first
	 * holder, `start` the frame the element's own properties are worked out in, and `component` the function it is made in.
	 */
	follow(call, arrive) {
		const frame = { binds: new Map(), outer: null };
		let component = call;
		while (component.kind !== "function" && component.parent) component = component.parent;
		const state = { known: new Map(), holders: [], made: [call], hops: [call], depth: 0, arrive, steps: new Set(), start: frame, component };
		this.hand(call, frame, state, { at: [] });
	}

	// `as.at`: where the element sits in what is handed on, from the inside out: [] for the element itself, [null] for a
	// list of children with it in, ["view", "shop"] for a table whose `shop.view` it is. "*" is a field that isn't known.
	// `as.run`: the function that is handed on and would return it.
	hand(node, frame, state, as) {
		const step = `${idOf(frame)}|${idOf(node)}|${as.at}`;
		if (state.known === null || state.steps.has(step)) return;
		if (state.depth > FARTHEST) throw new Error(`Too many steps outwards from ${node.script.file}:${node.line}`);
		state = { ...state, depth: state.depth + 1, steps: new Set(state.steps).add(step) };
		// Put in another element by its Parent property, here or later.
		if (as.at.length === 0 && node.kind === "call") {
			const props = node.args[0]?.kind === "table" ? node.args[0].items : [];
			this.handParent(props.find((item) => item.name === "Parent")?.value, frame, state);
		}
		const { parent } = node;
		const last = as.at.at(-1);
		// In one more table, or list. A list in a list of children is still children.
		const put = (field) => ({ ...as, at: field === null && last === null ? as.at : [...as.at, field] });
		const taken = { ...as, at: as.at.slice(0, -1) };
		switch (parent.kind) {
			case "item":
				if (parent.key === node) return;
				return this.hand(parent.parent, frame, state, put(parent.name ?? (parent.key ? "*" : null)));
			case "choice": {
				let { known } = state;
				for (const { condition, value } of parent.clauses) {
					if (condition === node) return;
					if (value === node) return this.hand(parent, frame, { ...state, known: this.assume(known, condition, true) }, as);
					known = this.assume(known, condition, false);
				}
				return this.hand(parent, frame, { ...state, known }, as);
			}
			case "binary":
				if (parent.operator === "or" || (parent.operator === "and" && parent.right === node)) this.hand(parent, frame, state, as);
				return;
			case "local": {
				const def = parent.defs[parent.values.indexOf(node)];
				if (as.at.length === 0) for (const later of def?.fields.get("Parent") ?? []) this.handParent(later, frame, state);
				return this.handRefs(def, frame, state, as);
			}
			case "assign": {
				const target = parent.targets[parent.values.indexOf(node)];
				state = { ...state, known: this.within(state.known, parent) };
				if (target?.kind === "name") this.handRefs(target.def, frame, state, as);
				else if (target?.object?.kind === "name") {
					this.handRefs(target.object.def, frame, state, put(target.name ?? "*"));
				}
				return;
			}
			case "loop":
				// Looped over: what is in it is the loop's second name.
				if (last === undefined || parent.values[0] !== node) return;
				return this.handRefs(parent.defs[1], frame, state, taken);
			case "return":
				return this.handResult(parent, frame, state, as);
			case "call":
				return this.handCall(parent, node, frame, state, as);
			case "index":
				if (as.at.length === 0 && parent.name === "Parent" && parent.parent.targets?.includes(parent)) {
					return this.handParent(parent.parent.values[0], frame, state);
				}
				if (parent.object !== node || last === undefined || last === null) return;
				if (last === "*" || !parent.name || parent.name === last) this.hand(parent, frame, state, taken);
				return;
			default:
		}
	}

	handParent(parent, frame, state) {
		if (parent?.kind !== "name") return;
		const holder = [parent.def?.value, ...(parent.def?.assigned ?? [])].find((made) => made?.kind === "call");
		const className = holder && classOf(holder);
		if (!className) return;
		this.hand(holder, frame, { ...state, holders: [...state.holders, { call: holder, frame, className }] }, { at: [] });
	}

	handRefs(def, frame, state, as) {
		if (!def) return;
		for (const ref of def.refs) {
			if (ref.parent.kind === "assign" && ref.parent.targets.includes(ref)) continue;
			this.hand(ref, frame, state, as);
		}
		// Handed out of the script by what it returns.
		if (this.returned(def.script)?.def === def) this.handOut(def.script, frame, state, as);
	}

	handOut(script, frame, state, as) {
		for (const def of this.importers.get(script) ?? []) for (const ref of def.refs) this.hand(ref, frame, state, as);
	}

	// Returned from a function: to wherever it is called.
	handResult(statement, frame, state, as) {
		let known = this.within(state.known, statement);
		let at = statement;
		while (at.parent.kind !== "function" && at.parent.kind !== "script") at = at.parent;
		const owner = at.parent;
		if (owner.kind === "script") return this.handOut(owner, frame, state, as);
		// Any earlier `if ... then return` was not taken.
		for (const before of owner.body) {
			if (before === at) break;
			if (before.kind !== "if" || before.otherwise) continue;
			for (const { condition, body } of before.clauses) {
				if (body.at(-1)?.kind === "return") known = this.assume(known, condition, false);
			}
		}
		state = { ...state, known };
		if (frame.owner === owner) return this.hand(frame.back, frame.outer, state, as);
		this.hand(owner, frame, state, { ...as, run: owner });
	}

	handCall(call, node, frame, state, as) {
		if (call.callee === node) {
			// The function is called here, so what it returns is here.
			const { run } = as;
			if (!run) return this.hand(call, frame, state, as);
			// Called again further out, as a frame in a frame is, its parameters stand for something else there.
			const again = run.params.some((param) => frame.binds.has(param.def));
			const holder = again ? { binds: new Map(), outer: null } : frame;
			if (again) frame.outer = holder;
			else for (const [index, { def }] of run.params.entries()) frame.binds.set(def, { node: call.args[index] ?? null, frame });
			const made = state.holders.length === 0 ? [...state.made, call] : state.made;
			this.hopped.add(call);
			this.hand(call, holder, { ...state, made, hops: [...state.hops, call] }, { at: as.at });
			if (again) frame.outer = null;
			else for (const { def } of run.params) frame.binds.delete(def);
			return;
		}
		const index = call.args.indexOf(node);
		if (index < 0 || call.method) return;
		const name = text(call.callee);
		const isChild = as.at.length === 1 && as.at[0] === null;
		if (name === "table.insert") {
			if (index !== call.args.length - 1 || call.args[0].kind !== "name") return;
			const reached = { ...state, known: this.within(state.known, call) };
			return this.handRefs(call.args[0].def, frame, reached, { ...as, at: isChild ? as.at : [...as.at, null] });
		}
		if (name === "Props.forward") return index === 1 ? this.hand(call, frame, state, as) : undefined;
		if (name === "Props.children") return isChild ? this.hand(call, frame, state, { at: [] }) : undefined;
		if (name === "Vide.action" || name === "Vide.effect") return;
		// Mounted on something the UI doesn't draw, such as a board in the world.
		if (name === "Vide.mount") return as.run && as.at.length === 0 ? state.arrive(state) : undefined;
		const className = classOf(call);
		if (className) {
			if (!isChild) return;
			const holders = [...state.holders, { call, frame, className }];
			if (/^(Screen|Surface|Billboard)Gui$/.test(className)) return state.arrive({ ...state, holders });
			return this.hand(call, frame, { ...state, holders }, { at: [] });
		}
		const targets = this.values(call.callee, frame, state.known).filter(({ value }) => value?.run);
		if (targets.length === 0) return as.at.length === 0 || as.run ? this.hand(call, frame, state, { at: [] }) : undefined;
		for (const { value } of targets) {
			const param = value.run.params[index];
			if (!param) continue;
			const inner = { binds: new Map(), outer: frame, owner: value.run, back: call };
			for (const [at, { def }] of value.run.params.entries()) inner.binds.set(def, { node: call.args[at] ?? null, frame });
			this.handRefs(param.def, inner, state, as);
		}
	}

	// What an element draws -------------------------------------------------------------------------------------------

	/** The tables an element is made from: [{ value, known }]. */
	propsOf(call, frame, known) {
		return this.values(call.args[0], frame, known).filter(({ value }) => value?.table);
	}

	/** Every child in a table: [{ call, frame, known }], out of every list and `if`. */
	childrenOf(table, known, depth = 0) {
		if (depth > 6) return [];
		const from = (node, frame, answers) => {
			if (answers === null || !node) return [];
			if (node.kind === "table") return this.childrenOf({ table: node, frame }, answers, depth + 1);
			if (node.kind === "choice") {
				let rest = answers;
				const found = [];
				for (const { condition, value } of node.clauses) {
					const truth = rest === null ? false : this.truth(condition, frame, rest, 0);
					if (truth !== false) found.push(...from(value, frame, this.assume(rest, condition, true)));
					if (rest !== null) rest = truth === true ? null : this.assume(rest, condition, false);
				}
				return [...found, ...from(node.otherwise, frame, rest)];
			}
			return node.kind === "call" ? [{ call: node, frame, known: answers }] : [];
		};
		const inserted = (table.def?.refs ?? [])
			.filter(({ parent }) => parent.kind === "call" && !parent.method && text(parent.callee) === "table.insert")
			.map(({ parent }) => ({ node: parent.args.at(-1), when: this.within(known, parent) }));
		const plain = table.table.items.filter((item) => !item.name && !item.key).map((item) => ({ node: item.value, when: known }));
		return [...plain, ...inserted].flatMap(({ node, when }) => from(node, table.frame, when));
	}

	/** What a frame draws behind its children: [{ stops, alpha, known }], with alpha 0 for nothing and stops null if unknown. */
	fillsOf(call, frame, known) {
		const { lost } = this;
		const fills = this.fillsWithin(call, frame, known);
		return this.lost > lost ? [...fills, { stops: null, alpha: 0.5, known }] : fills;
	}

	fillsWithin(call, frame, known) {
		return this.propsOf(call, frame, known).flatMap(({ value: props, known: answers }) => {
			const given = (name) => this.source(props, name).length > 0;
			// A property that is given but has no value here is on a way that contradicts itself: it is dropped.
			const alphas = given("BackgroundTransparency")
				? this.property(props, "BackgroundTransparency", answers)
				: [{ value: 0, known: answers }];
			return alphas.flatMap(({ value: hidden, known: now }) => {
				if (typeof hidden !== "number") return [{ stops: null, alpha: 0.5, known: now }];
				const alpha = 1 - hidden;
				if (alpha <= 0) return [{ stops: [], alpha: 0, known: now }];
				const children = this.childrenOf(props, now);
				// A gradient of its own making, not one of the theme's fills, is left to the check in Studio.
				if (children.some((child) => classOf(child.call) === "UIGradient")) return [{ stops: null, alpha, known: now }];
				const gradients = children.filter((child) => text(child.call.callee ?? child.call) === "Shape.fill");
				const found = gradients.flatMap((child) =>
					this.called(child.call.args[0], child.frame, child.known).flatMap(({ value, known: then }) => this.stopsOf(value, then)),
				);
				if (gradients.length > 0) return found.map((fill) => ({ ...fill, alpha }));
				if (!given("BackgroundColor3")) return [{ stops: [], alpha: 0, known: now }];
				return this.property(props, "BackgroundColor3", now).map(({ value, known: then }) => ({ stops: isColour(value) ? [value] : null, alpha, known: then }));
			});
		});
	}

	/** A Theme.Fill's two colours. */
	stopsOf(fill, known) {
		if (!fill?.table) return [{ stops: null, known }];
		return this.field(fill, "top", known, 0).flatMap(({ value: top, known: now }) =>
			this.field(fill, "bottom", now, 0).map(({ value: bottom, known: then }) => ({
				stops: isColour(top) && isColour(bottom) ? [top, bottom] : null,
				known: then,
			})),
		);
	}

	/** An expression's values, and those of the function it is, if it is one: a property can be given either way. */
	called(node, frame, known) {
		return this.valuesWithin(node, frame, known).flatMap(({ value, known: answers }) => {
			if (!value?.run) return [{ value, known: answers }];
			const { found } = this.results(value.run.body, { binds: new Map(), outer: value.frame }, answers, 0);
			return found.flatMap((result) =>
				result.value?.run
					? this.results(result.value.run.body, { binds: new Map(), outer: result.value.frame }, result.known, 0).found
					: [result],
			);
		});
	}

	property(props, name, known) {
		const { lost } = this;
		const found = this.allow(MOST_STEPS, () => this.source(props, name).flatMap(({ node, frame }) => this.called(node, frame, known)));
		if (this.lost > lost) found.push({ value: UNKNOWN, known });
		return found;
	}

	/**
	 * The ways something can be over the fill of an element beside it, such as words over a progress bar: [{ holders,
	 * known }], with that element put in between. Those a layout keeps apart, that are drawn on top of it, or that can't
	 * overlap it by the sizes and places in the code, don't count. A fill the code doesn't show isn't known here either.
	 */
	beside(way) {
		const ways = [];
		const own = new Set(way.hops);
		for (const [index, holder] of way.holders.entries()) {
			if (/Gui$/.test(holder.className)) break;
			const inside = index === 0 ? { call: way.made[0], frame: way.start } : way.holders[index - 1];
			own.add(inside.call);
			// Nothing beside a solid element, or further out, shows through it.
			const isSolid = ({ stops, alpha }) => alpha === 1 && stops?.length > 0;
			const fills = index === 0 ? [] : this.fillsOf(inside.call, inside.frame, way.known);
			if (fills.length > 0 && fills.every(isSolid)) break;
			for (const { value: props, known } of this.propsOf(holder.call, holder.frame, way.known)) {
				const children = this.childrenOf(props, known);
				if (children.some(({ call }) => /^UI(List|Grid|Page|Table)Layout$/.test(classOf(call) ?? ""))) continue;
				const at = children.findIndex(({ call }) => own.has(call) || text(call.callee ?? call) === "Props.children");
				if (at < 0) continue;
				const [mine] = this.propsOf(inside.call, inside.frame, known);
				const seen = mine ? this.shown(mine.value, known) : known;
				if (seen === null) continue;
				const level = mine ? this.number(mine.value, "ZIndex", seen) : 1;
				const sizes = this.sizesOf(props, seen);
				for (const [order, child] of children.entries()) {
					if (order === at || own.has(child.call)) continue;
					const answers = this.both(seen, child.known);
					for (const one of answers ? this.drawnBy(child.call, child.frame, answers) : []) {
						const [its] = this.propsOf(one.call, one.frame, one.known);
						if (!its) continue;
						one.known = this.shown(its.value, one.known);
						if (one.known === null) continue;
						const above = this.number(its.value, "ZIndex", one.known);
						if (above > level || (above === level && order > at)) continue;
						if (mine && this.isApart(mine.value, its.value, sizes, one.known)) continue;
						for (const { chain, known: when } of this.fillsUnder(one, 0)) {
							ways.push({ holders: [...way.holders.slice(0, index), ...chain, ...way.holders.slice(index)], known: when });
						}
					}
				}
			}
		}
		return ways;
	}

	/** A number property that has one value, or 1. */
	number(props, name, known) {
		const found = this.property(props, name, known);
		return found.length === 1 && typeof found[0].value === "number" ? found[0].value : 1;
	}

	/** The element a call makes, through the components that make it: [{ call, frame, known, className }]. */
	drawnBy(call, frame, known, depth = 0) {
		const className = classOf(call);
		if (className) return [{ call, frame, known, className }];
		if (depth > 6 || call.method) return [];
		return this.values(call.callee, frame, known).flatMap(({ value, known: answers }) => {
			const given = value?.run?.body.at(-1);
			const made = given?.kind === "return" ? given.values[0] : null;
			if (made?.kind !== "call") return [];
			const inner = { binds: new Map(), outer: value.frame };
			for (const [index, param] of value.run.params.entries()) inner.binds.set(param.def, { node: call.args[index] ?? null, frame });
			return this.drawnBy(made, inner, answers, depth + 1);
		});
	}

	/** An element and the frames in it that have a fill, each with what holds it: [{ chain, known }], inside out. */
	fillsUnder(element, depth, outer = []) {
		if (depth > 3 || !/^(Frame|CanvasGroup|TextButton)$/.test(element.className)) return [];
		const chain = [element, ...outer];
		return this.propsOf(element.call, element.frame, element.known).flatMap(({ value: props, known }) => {
			// The shine that Shape.luau puts on a button isn't counted: `contrast` in tools/studio, which sees it, is what
			// finds a mark too faint for a button's light top.
			const isShine = element.call.script.file === SHAPE;
			const own = !isShine && this.fillsOf(element.call, element.frame, known).some(({ stops, alpha }) => alpha > 0 && stops?.length !== 0);
			const inner = this.childrenOf(props, known).flatMap((child) => {
				const answers = this.both(known, child.known);
				if (!answers || !classOf(child.call)) return [];
				return this.fillsUnder({ ...child, known: answers, className: classOf(child.call) }, depth + 1, chain);
			});
			return own ? [{ chain, known }, ...inner] : inner;
		});
	}

	/** The sizes a frame could have on each axis: its own, where the code gives it in pixels, or some to try. */
	sizesOf(props, known) {
		const found = this.source(props, "Size").flatMap(({ node, frame }) => (node.kind === "function" ? [] : this.values(node, frame, known)));
		const parts = found.length === 1 ? found[0].value?.parts : null;
		return [0, 1].map((axis) => (parts && parts[axis * 2] === 0 && parts[axis * 2 + 1] > 0 ? [parts[axis * 2 + 1]] : FRAME_SIZES));
	}

	/** Whether two elements in one frame can't overlap at any of the `sizes` it could have. */
	isApart(a, b, sizes, known) {
		const [one, two] = [this.reach(a, known), this.reach(b, known)];
		if (!one || !two) return false;
		return one.every((mine) =>
			two.every((its) =>
				[0, 1].some((axis) =>
					sizes[axis].every((size) => {
						const [[from, to], [start, end]] = [mine[axis](size), its[axis](size)];
						return to <= start || end <= from;
					}),
				),
			),
		);
	}

	/** Every way an element could reach across each axis of its frame, by the frame's size, or null if the code doesn't say. */
	reach(props, known) {
		const read = (name, least) => {
			const sources = this.source(props, name);
			if (sources.length === 0) return [least];
			// One that is moved about could be anywhere.
			if (sources.some(({ node }) => node.parent?.parent?.kind === "call" && text(node.parent.parent.callee) === "Motion.animate")) return null;
			const found = this.allow(PLACE_STEPS, () => this.property(props, name, known));
			return found.length <= MOST_PLACES && found.every(({ value }) => value?.parts) ? found.map(({ value }) => value.parts) : null;
		};
		const [sizes, positions, anchors] = [read("Size", [0, 0, 0, 0]), read("Position", [0, 0, 0, 0]), read("AnchorPoint", [0, 0])];
		if (!sizes || !positions || !anchors || this.source(props, "AutomaticSize").length > 0) return null;
		const ways = sizes.flatMap((size) => positions.flatMap((position) => anchors.map((anchor) => ({ size, position, anchor }))));
		return ways.map(({ size, position, anchor }) =>
			[0, 1].map((axis) => (frame) => {
				const long = size[axis * 2] * frame + size[axis * 2 + 1];
				const from = position[axis * 2] * frame + position[axis * 2 + 1] - anchor[axis] * long;
				return [from, from + long];
			}),
		);
	}

	/** The groups that fade what they hold: [{ holder, alpha, known }], for the holders whose GroupTransparency is known. */
	fades(holders, known) {
		return holders.flatMap((holder, index) =>
			/Gui$/.test(holder.className)
				? []
				: this.propsOf(holder.call, holder.frame, known).flatMap(({ value: props, known: answers }) =>
						this.property(props, "GroupTransparency", answers)
							// Hidden altogether at 1.
							.filter(({ value }) => typeof value === "number" && value > 0 && value < 1)
							.map(({ value, known: now }) => ({ outside: holders.slice(index + 1), alpha: 1 - value, known: now })),
					),
		);
	}

	/**
	 * Every set of colours that can be behind what `holders` hold: [{ behind, known }]. `behind` is null over the 3D
	 * world, and undefined when it can't be worked out.
	 */
	backdrops(holders, known) {
		let ways = [{ layers: [], known, done: false }];
		for (const holder of holders) {
			if (/Gui$/.test(holder.className)) break;
			ways = ways.flatMap((way) => {
				if (way.done) return [way];
				return this.fillsOf(holder.call, holder.frame, way.known).map((fill) => {
					if (fill.alpha === 0) return { ...way, known: fill.known };
					return { layers: [...way.layers, fill], known: fill.known, done: fill.alpha >= 1 };
				});
			});
			if (ways.length > MOST_WAYS) {
				ways = [...ways.slice(0, MOST_WAYS), { layers: [{ stops: null, alpha: 1 }], known, done: true }];
			}
		}
		return ways.map(({ layers, known: answers, done }) => {
			if (layers.some((layer) => layer.stops === null)) return { behind: undefined, known: answers };
			if (layers.length === 0) return { behind: null, known: answers };
			// The world can be any colour, so what is see-through all the way is judged over the lightest and the darkest.
			let behind = done ? layers.at(-1).stops : WORLD;
			for (const { stops, alpha } of (done ? layers.slice(0, -1) : layers).reverse()) {
				behind = stops.flatMap((stop) => behind.map((under) => over(stop, under, alpha)));
			}
			return { behind, known: answers };
		});
	}
}

// The sizes a frame is tried at, to tell whether two things in it overlap: one that holds things side by side is at least
// this wide or high.
const FRAME_SIZES = [160, 320, 640, 1280];
// More ways than this to place an element, or more steps to work it out, and it is taken to be anywhere.
const MOST_PLACES = 8;
const PLACE_STEPS = 2000;
// A property that takes more steps than this to work out is one that isn't known. It keeps code with a great many ways
// through it, all of them multiplied, from taking all day.
const MOST_STEPS = 500000;

const SHAPE = "src/client/ui/components/Shape.luau";

const FALSY = ["null", "false"];
const question = (node) => `${node.script.file}|${text(node)}`;

/** Whether two answers to one question can both be so. */
function agree(a, b) {
	if (a.is !== undefined && b.is !== undefined) return a.is === b.is;
	if (a.is === undefined && b.is !== undefined) return agree(b, a);
	if (a.is !== undefined) return b.not ? !b.not.includes(a.is) : b.truthy !== FALSY.includes(a.is);
	return a.truthy === undefined || b.truthy === undefined || a.truthy === b.truthy;
}

/** What a function that only answers a question asks: the one thing it returns, after any locals. */
function asked(run) {
	if (run?.kind !== "function" || run.params.length > 0) return null;
	const last = run.body.at(-1);
	return last?.kind === "return" && run.body.slice(0, -1).every((node) => node.kind === "local") ? last.values[0] : null;
}

// What is known, written out. A set of answers never changes once it is made, so it is written only once.
const writtenOut = new WeakMap();
function written(known) {
	if (!writtenOut.has(known)) writtenOut.set(known, [...known].map(([name, { is, truthy, not }]) => name + is + truthy + not).join());
	return writtenOut.get(known);
}

const ids = new WeakMap();
let idsGiven = 0;
function idOf(object) {
	if (!ids.has(object)) ids.set(object, ++idsGiven);
	return ids.get(object);
}

function lookup(def, frame) {
	for (let at = frame, turns = 0; at && turns < 200; at = at.outer, turns++) {
		if (at.binds.has(def)) return at.binds.get(def);
	}
	return null;
}

/** The class that `New("Class")({ ... })` makes, or null for any other call. */
export function classOf(call) {
	const made = call.callee;
	if (made?.kind !== "call" || made.callee?.kind !== "name" || made.callee.name !== "New") return null;
	const [name] = made.args;
	// One of two classes, such as a CanvasGroup that fades what is locked: any holds children as a Frame does.
	return name?.kind === "string" ? name.value : "Frame";
}

function compute(operator, a, b) {
	if (operator === "==" || operator === "~=") {
		const plain = (value) => value === null || ["string", "number", "boolean"].includes(typeof value);
		if (a?.table && b?.table) return (a.table === b.table) === (operator === "==");
		if ((a === null && b !== UNKNOWN) || (b === null && a !== UNKNOWN)) return (a === b) === (operator === "==");
		return plain(a) && plain(b) ? (a === b) === (operator === "==") : UNKNOWN;
	}
	if (typeof a !== "number" || typeof b !== "number") return UNKNOWN;
	const results = {
		"+": a + b,
		"-": a - b,
		"*": a * b,
		"/": a / b,
		"//": Math.floor(a / b),
		"%": a - Math.floor(a / b) * b,
		"^": a ** b,
		"<": a < b,
		">": a > b,
		"<=": a <= b,
		">=": a >= b,
	};
	return results[operator] ?? UNKNOWN;
}

// The few functions of Roblox's and Luau's that colours and sizes go through. Where a size isn't known, the least it
// can be is taken, so a doubt never hides a fault.
function builtIn(name, args) {
	const numbers = args.filter((arg) => typeof arg === "number");
	const all = numbers.length === args.length;
	switch (name) {
		case "Color3.fromHex":
			return typeof args[0] === "string" ? fromHex(args[0]) : UNKNOWN;
		case "Color3.new":
			return all ? [0, 1, 2].map((i) => args[i] ?? 0) : UNKNOWN;
		case "Color3.fromRGB":
			return all ? [0, 1, 2].map((i) => (args[i] ?? 0) / 255) : UNKNOWN;
		// Sizes and places, as [scale, offset, scale, offset] and [x, y].
		case "UDim2.new":
			return all && args.length === 4 ? { parts: args } : UNKNOWN;
		case "UDim2.fromScale":
			return all ? { parts: [args[0], 0, args[1], 0] } : UNKNOWN;
		case "UDim2.fromOffset":
			return all ? { parts: [0, args[0], 0, args[1]] } : UNKNOWN;
		case "Vector2.new":
			return all ? { parts: [args[0] ?? 0, args[1] ?? 0] } : UNKNOWN;
		case "math.max":
			return numbers.length > 0 ? Math.max(...numbers) : UNKNOWN;
		case "math.min":
			return all ? Math.min(...numbers) : UNKNOWN;
		case "math.clamp":
			return typeof args[0] === "number" ? Math.min(Math.max(args[0], args[1]), args[2]) : args[1];
		case "math.floor":
			return all ? Math.floor(args[0]) : UNKNOWN;
		case "math.ceil":
			return all ? Math.ceil(args[0]) : UNKNOWN;
		case "type":
			if (args[0] === UNKNOWN) return UNKNOWN;
			if (args[0] === null) return "nil";
			if (args[0]?.run) return "function";
			return args[0]?.table ? "table" : typeof args[0];
		default:
			return UNKNOWN;
	}
}

export { UNKNOWN, isColour, text };
