// Reads Luau source into a tree, as far as the contrast check needs: every statement and expression, with types left
// out. Each node knows its `parent` and `line`, and each name knows the local, parameter or function it stands for
// (`def`), which knows every place that uses it (`refs`).

const KEYWORDS = new Set(
	"and break do else elseif end false for function if in local nil not or repeat return then true until while".split(" "),
);
const SYMBOLS =
	/^(\.\.\.|\/\/=|\.\.=|::|->|\/\/|\.\.|==|~=|<=|>=|\+=|-=|\*=|\/=|%=|\^=|[-+*/%^#<>=(){}[\];:,.?|&@])/;
const COMPOUND = new Set(["+=", "-=", "*=", "/=", "//=", "%=", "^=", "..="]);
const BINARY = {
	or: [1, 2],
	and: [3, 4],
	"<": [5, 6],
	">": [5, 6],
	"<=": [5, 6],
	">=": [5, 6],
	"~=": [5, 6],
	"==": [5, 6],
	"..": [10, 9],
	"+": [11, 12],
	"-": [11, 12],
	"*": [13, 14],
	"/": [13, 14],
	"//": [13, 14],
	"%": [13, 14],
	"^": [18, 17],
};
const UNARY = 15;

function tokenise(source) {
	const tokens = [];
	let at = 0;
	let line = 1;
	const push = (type, value) => tokens.push({ type, value, line });
	const long = (from) => {
		const open = /^\[(=*)\[/.exec(source.slice(from, from + 16));
		if (!open) return -1;
		const close = source.indexOf(`]${open[1]}]`, from);
		return close < 0 ? source.length : close + open[1].length + 2;
	};
	// Where the quote that opens at `from` closes. A template string can hold more strings, between { and }.
	const quoted = (from) => {
		const quote = source[from];
		let depth = 0;
		for (let i = from + 1; i < source.length; i++) {
			if (source[i] === "\\") i++;
			else if (depth === 0 && source[i] === quote) return i;
			else if (quote === "`" && source[i] === "{") depth++;
			else if (depth > 0 && source[i] === "}") depth--;
			else if (depth > 0 && "\"'`".includes(source[i])) i = quoted(i);
		}
		return source.length;
	};
	const skipTo = (end) => {
		for (; at < end; at++) if (source[at] === "\n") line++;
	};
	while (at < source.length) {
		const char = source[at];
		if (/\s/.test(char)) skipTo(at + 1);
		else if (source.startsWith("--", at)) {
			const end = long(at + 2);
			const newline = source.indexOf("\n", at);
			skipTo(end >= 0 ? end : newline < 0 ? source.length : newline);
		} else if (char === '"' || char === "'" || char === "`") {
			const end = quoted(at);
			push(char === "`" ? "template" : "string", source.slice(at + 1, end));
			skipTo(end + 1);
		} else if (char === "[" && long(at) >= 0) {
			const end = long(at);
			push("string", source.slice(at + 2, end - 2));
			skipTo(end);
		} else if (/[A-Za-z_]/.test(char)) {
			const word = /^\w+/.exec(source.slice(at))[0];
			push(KEYWORDS.has(word) ? word : "name", word);
			at += word.length;
		} else if (/\d/.test(char) || (char === "." && /\d/.test(source[at + 1] ?? ""))) {
			const digits = /^(0[xX][\da-fA-F_]+|0[bB][01_]+|[\d_]*\.?[\d_]*(?:[eE][+-]?\d+)?)/.exec(source.slice(at))[0];
			push("number", Number(digits.replaceAll("_", "")));
			at += digits.length;
		} else {
			const symbol = SYMBOLS.exec(source.slice(at, at + 3))?.[0];
			if (!symbol) throw new Error(`line ${line}: unexpected ${char}`);
			push(symbol, symbol);
			at += symbol.length;
		}
	}
	push("end of file", null);
	return tokens;
}

/** Reads a script. Returns { body, returns }: its statements, and what it returns. */
export function parse(source, file = "script") {
	const tokens = tokenise(source);
	let at = 0;
	const peek = (ahead = 0) => tokens[Math.min(at + ahead, tokens.length - 1)];
	const is = (type) => peek().type === type;
	const fail = (wanted) => {
		throw new Error(`${file}:${peek().line}: expected ${wanted}, found ${peek().value ?? peek().type}`);
	};
	const take = (type) => (is(type) ? tokens[at++] : fail(type));
	const accept = (type) => (is(type) ? tokens[at++] : null);
	const word = (value) => is("name") && peek().value === value;
	const node = (kind, line, fields) => ({ kind, line, ...fields });

	// Types: read past, never kept.
	function skipGroup(open, close) {
		take(open);
		for (let depth = 1; depth > 0; at++) {
			if (is("end of file")) fail(close);
			if (is(open)) depth++;
			else if (is(close)) depth--;
		}
	}
	function skipType() {
		accept("|") ?? accept("&");
		do {
			if (is("{")) skipGroup("{", "}");
			else if (is("(") || is("<")) {
				if (is("<")) skipGroup("<", ">");
				skipGroup("(", ")");
				if (accept("->")) skipType();
			} else if (is("...")) {
				at++;
				skipType();
			} else if (is("string") || is("nil") || is("true") || is("false")) at++;
			else {
				const name = take("name").value;
				if (name === "typeof" && is("(")) skipGroup("(", ")");
				while (accept(".")) take("name");
				if (is("<")) skipGroup("<", ">");
				if (accept("...")) break;
			}
			while (accept("?"));
		} while (accept("|") ?? accept("&"));
	}

	// Expressions.
	function functionBody(line, name) {
		if (is("<")) skipGroup("<", ">");
		take("(");
		const params = [];
		while (!is(")")) {
			if (accept("...")) {
				if (accept(":")) skipType();
			} else {
				params.push(node("param", peek().line, { name: take("name").value }));
				if (accept(":")) skipType();
			}
			if (!accept(",")) break;
		}
		take(")");
		if (accept(":")) skipType();
		const body = block("end");
		take("end");
		return node("function", line, { name, params, body });
	}
	function table() {
		const line = take("{").line;
		const items = [];
		while (!is("}")) {
			const start = peek().line;
			if (is("[")) {
				at++;
				const key = expression();
				take("]");
				take("=");
				items.push(node("item", start, { key, value: expression() }));
			} else if (is("name") && peek(1).type === "=") {
				const name = take("name").value;
				at++;
				items.push(node("item", start, { name, value: expression() }));
			} else items.push(node("item", start, { value: expression() }));
			if (!accept(",") && !accept(";")) break;
		}
		take("}");
		return node("table", line, { items });
	}
	function callArguments() {
		if (is("{")) return [table()];
		if (is("string") || is("template")) return [node("string", peek().line, { value: tokens[at++].value })];
		take("(");
		const args = [];
		while (!is(")")) {
			args.push(expression());
			if (!accept(",")) break;
		}
		take(")");
		return args;
	}
	function suffixed() {
		const line = peek().line;
		let result;
		if (accept("(")) {
			result = expression();
			take(")");
		} else result = node("name", line, { name: take("name").value });
		for (;;) {
			const here = peek().line;
			if (accept(".")) result = node("index", here, { object: result, name: take("name").value });
			else if (accept("[")) {
				result = node("index", here, { object: result, key: expression() });
				take("]");
			} else if (accept(":")) {
				const name = take("name").value;
				result = node("call", line, { method: name, object: result, args: callArguments() });
			} else if (is("(") || is("{") || is("string") || is("template")) {
				result = node("call", line, { callee: result, args: callArguments() });
			} else return result;
		}
	}
	function simple() {
		const { type, value, line } = peek();
		if (type === "number" || type === "string" || type === "template") {
			at++;
			return node(type, line, { value });
		}
		if (type === "nil" || type === "true" || type === "false" || type === "...") {
			at++;
			return node(type === "..." ? "varargs" : "constant", line, { value: { nil: null, true: true, false: false }[type] });
		}
		if (type === "{") return table();
		if (type === "function") {
			at++;
			return functionBody(line, null);
		}
		if (type === "if") {
			at++;
			const clauses = [];
			do {
				const condition = expression();
				take("then");
				clauses.push({ condition, value: expression() });
			} while (accept("elseif"));
			take("else");
			return node("choice", line, { clauses, otherwise: expression() });
		}
		return suffixed();
	}
	function expression(least = 0) {
		const { type, line } = peek();
		let left;
		if (type === "not" || type === "-" || type === "#") {
			at++;
			left = node("unary", line, { operator: type, operand: expression(UNARY) });
		} else {
			left = simple();
			while (accept("::")) skipType();
		}
		while (BINARY[peek().type] && BINARY[peek().type][0] >= least) {
			const operator = tokens[at++].type;
			left = node("binary", line, { operator, left, right: expression(BINARY[operator][1]) });
		}
		return left;
	}
	function expressions() {
		const list = [expression()];
		while (accept(",")) list.push(expression());
		return list;
	}

	// Statements.
	function block(...ends) {
		const statements = [];
		while (!ends.includes(peek().type)) {
			if (is("end of file")) fail(ends[0]);
			const made = statement();
			if (made) statements.push(made);
		}
		return statements;
	}
	function statement() {
		const { type, line } = peek();
		if (accept(";")) return null;
		if (word("export") && peek(1).value === "type") at++;
		if (word("type") && peek(1).type === "name") {
			at += 2;
			if (is("<")) skipGroup("<", ">");
			take("=");
			skipType();
			return null;
		}
		if (word("continue") && peek(1).type !== "=" && peek(1).type !== "(") {
			at++;
			return node("jump", line, {});
		}
		if (accept("break")) return node("jump", line, {});
		if (accept("local")) {
			if (accept("function")) {
				const name = take("name").value;
				return node("local", line, { names: [name], values: [functionBody(line, name)], isFunction: true });
			}
			const names = [];
			do {
				names.push(take("name").value);
				if (accept(":")) skipType();
			} while (accept(","));
			return node("local", line, { names, values: accept("=") ? expressions() : [] });
		}
		if (accept("function")) {
			let target = node("name", line, { name: take("name").value });
			while (is(".") || is(":")) {
				at++;
				target = node("index", line, { object: target, name: take("name").value });
			}
			return node("assign", line, { targets: [target], values: [functionBody(line, target.name)] });
		}
		if (accept("if")) {
			const clauses = [];
			let otherwise = null;
			do {
				const condition = expression();
				take("then");
				clauses.push({ condition, body: block("elseif", "else", "end") });
			} while (accept("elseif"));
			if (accept("else")) otherwise = block("end");
			take("end");
			return node("if", line, { clauses, otherwise });
		}
		if (accept("while")) {
			const condition = expression();
			take("do");
			const body = block("end");
			take("end");
			return node("loop", line, { names: [], values: [condition], body });
		}
		if (accept("repeat")) {
			const body = block("until");
			take("until");
			return node("loop", line, { names: [], values: [expression()], body });
		}
		if (accept("for")) {
			const names = [];
			do {
				names.push(take("name").value);
				if (accept(":")) skipType();
			} while (accept(","));
			const counts = Boolean(accept("="));
			if (!counts) take("in");
			const values = expressions();
			take("do");
			const body = block("end");
			take("end");
			return node("loop", line, { names, values, counts, body });
		}
		if (accept("do")) {
			const body = block("end");
			take("end");
			return node("loop", line, { names: [], values: [], body });
		}
		if (type === "return") {
			at++;
			const done = ["end", "else", "elseif", "until", "end of file", ";"].includes(peek().type);
			const values = done ? [] : expressions();
			accept(";");
			return node("return", line, { values });
		}
		const first = suffixed();
		if (is("=") || is(",")) {
			const targets = [first];
			while (accept(",")) targets.push(suffixed());
			take("=");
			return node("assign", line, { targets, values: expressions() });
		}
		if (COMPOUND.has(peek().type)) {
			at++;
			return node("assign", line, { targets: [first], values: [expression()], compound: true });
		}
		return node("do", line, { value: first });
	}

	const body = block("end of file");
	const script = node("script", 1, { body, file });
	link(script);
	return script;
}

/** Everything directly inside a node, in order. */
export function* inside(node) {
	for (const key of ["callee", "object", "key", "value", "operand", "left", "right", "condition"]) {
		if (node[key] && typeof node[key] === "object" && node[key].kind) yield node[key];
	}
	for (const key of ["targets", "values", "args", "items", "params"]) yield* node[key] ?? [];
	for (const clause of node.clauses ?? []) {
		yield clause.condition;
		if (Array.isArray(clause.body)) yield* clause.body;
		else yield clause.value;
	}
	if (Array.isArray(node.otherwise)) yield* node.otherwise;
	else if (node.otherwise) yield node.otherwise;
	if (Array.isArray(node.body)) yield* node.body;
}

export function* everything(node) {
	yield node;
	for (const child of inside(node)) yield* everything(child);
}

// Gives every node its parent, and every name what it stands for.
function link(script) {
	const define = (scope, name, fields) => {
		const def = { name, refs: [], assigned: [], fields: new Map(), script, ...fields };
		scope.names.set(name, def);
		return def;
	};
	const find = (scope, name) => {
		for (let at = scope; at; at = at.outer) if (at.names.has(name)) return at.names.get(name);
		return null;
	};
	const newScope = (outer) => ({ names: new Map(), outer });
	const visitAll = (nodes, parent, scope) => {
		for (const child of nodes) visit(child, parent, scope);
	};
	function visit(node, parent, scope) {
		node.parent = parent;
		node.script = script;
		if (node.kind === "name") {
			node.def = find(scope, node.name);
			node.def?.refs.push(node);
		} else if (node.kind === "function") {
			const own = newScope(scope);
			for (const [index, param] of node.params.entries()) {
				param.parent = node;
				param.def = define(own, param.name, { type: "param", owner: node, index });
			}
			visitAll(node.body, node, own);
		} else if (node.kind === "local") {
			// A local function can call itself; any other local can't see itself in its own value.
			const add = () =>
				node.names.map((name, index) => define(scope, name, { type: "local", value: node.values[index] ?? null, node }));
			if (node.isFunction) node.defs = add();
			visitAll(node.values, node, scope);
			if (!node.isFunction) node.defs = add();
		} else if (node.kind === "if" || node.kind === "choice") {
			for (const clause of node.clauses) {
				visit(clause.condition, node, scope);
				if (node.kind === "if") visitAll(clause.body, node, newScope(scope));
				else visit(clause.value, node, scope);
			}
			if (node.kind === "if") visitAll(node.otherwise ?? [], node, newScope(scope));
			else visit(node.otherwise, node, scope);
		} else if (node.kind === "loop") {
			visitAll(node.values, node, scope);
			const own = newScope(scope);
			node.defs = node.names.map((name, index) => define(own, name, { type: "loop", node, index }));
			visitAll(node.body, node, own);
		} else {
			visitAll(inside(node), node, scope);
			if (node.kind === "assign") {
				for (const [index, target] of node.targets.entries()) {
					const value = node.values[index] ?? null;
					if (!value) continue;
					if (target.kind === "name") target.def?.assigned.push(value);
					else if (target.kind === "index" && target.object.kind === "name" && target.name) {
						const fields = target.object.def?.fields;
						if (fields) fields.set(target.name, [...(fields.get(target.name) ?? []), value]);
					}
				}
			}
		}
	}
	script.names = newScope(null);
	visitAll(script.body, script, script.names);
}
