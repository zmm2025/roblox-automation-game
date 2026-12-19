// Talks to Roblox Studio through its built-in MCP server: newline-delimited JSON-RPC over the stdio of the proxy that
// %LOCALAPPDATA%\Roblox\mcp.bat starts.

import { spawn, spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import path from "node:path";

const PROTOCOL = "2025-06-18";

export class StudioError extends Error {}

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function launcherPath() {
	if (process.platform !== "win32") throw new StudioError("The Studio CLI only supports Windows.");
	const launcher = path.join(process.env.LOCALAPPDATA ?? "", "Roblox", "mcp.bat");
	if (!existsSync(launcher)) {
		throw new StudioError(
			`${launcher} is missing. In Studio, open Assistant > Manage MCP Servers and turn on "Enable Studio as MCP server".`,
		);
	}
	return launcher;
}

export class StudioClient {
	#child;
	#buffer = "";
	#pending = new Map();
	#nextId = 1;
	#closed = null;

	/** Starts a proxy and completes the MCP handshake. */
	static async start(timeoutMs = 20000) {
		const client = new StudioClient();
		try {
			await client.request(
				"initialize",
				{
					protocolVersion: PROTOCOL,
					capabilities: {},
					clientInfo: { name: "deepbelt-studio-cli", version: "1.0.0" },
				},
				timeoutMs,
			);
		} catch (error) {
			client.close();
			throw error;
		}
		client.#write({ jsonrpc: "2.0", method: "notifications/initialized" });
		return client;
	}

	constructor() {
		// Quoted by hand, because cmd.exe has its own quoting rules and the path can hold spaces.
		this.#child = spawn("cmd.exe", ["/d", "/s", "/c", `""${launcherPath()}""`], {
			windowsVerbatimArguments: true,
			stdio: ["pipe", "pipe", "ignore"],
			windowsHide: true,
		});
		this.#child.stdout.setEncoding("utf8");
		this.#child.stdout.on("data", (chunk) => this.#read(chunk));
		this.#child.stdin.on("error", () => {});
		this.#child.on("error", (error) => this.#fail(new StudioError(`Could not start the Studio proxy: ${error.message}`)));
		this.#child.on("exit", (code) => this.#fail(new StudioError(`The Studio proxy exited (code ${code}).`)));
	}

	get closed() {
		return this.#closed !== null;
	}

	#fail(error) {
		this.#closed ??= error;
		for (const { reject } of this.#pending.values()) reject(error);
		this.#pending.clear();
	}

	#read(chunk) {
		this.#buffer += chunk;
		let end;
		while ((end = this.#buffer.indexOf("\n")) >= 0) {
			const line = this.#buffer.slice(0, end).trim();
			this.#buffer = this.#buffer.slice(end + 1);
			let message;
			try {
				message = JSON.parse(line);
			} catch {
				continue;
			}
			const waiting = this.#pending.get(message.id);
			if (!waiting) continue;
			this.#pending.delete(message.id);
			if (message.error) waiting.reject(new StudioError(message.error.message ?? JSON.stringify(message.error)));
			else waiting.resolve(message.result);
		}
	}

	#write(message) {
		this.#child.stdin.write(JSON.stringify(message) + "\n");
	}

	request(method, params = {}, timeoutMs = 120000) {
		if (this.#closed) return Promise.reject(this.#closed);
		const id = this.#nextId++;
		return new Promise((resolve, reject) => {
			const timer = setTimeout(() => {
				this.#pending.delete(id);
				const error = new StudioError(`Studio did not answer ${params.name ?? method} within ${timeoutMs / 1000} s.`);
				error.timedOut = true;
				reject(error);
			}, timeoutMs);
			const settle = (fn) => (value) => {
				clearTimeout(timer);
				fn(value);
			};
			this.#pending.set(id, { resolve: settle(resolve), reject: settle(reject) });
			this.#write({ jsonrpc: "2.0", id, method, params });
		});
	}

	/** Calls a tool. Resolves to { text, images: [{ mimeType, data }], isError }. */
	async tool(name, args = {}, timeoutMs = 120000) {
		const result = await this.request("tools/call", { name, arguments: args }, timeoutMs);
		const content = result.content ?? [];
		return {
			text: content
				.filter((part) => part.type !== "image")
				.map((part) => (part.type === "text" ? part.text : JSON.stringify(part)))
				.join("\n"),
			images: content
				.filter((part) => part.type === "image")
				.map((part) => ({ mimeType: part.mimeType ?? "image/png", data: Buffer.from(part.data, "base64") })),
			isError: result.isError === true,
		};
	}

	/** Like tool(), but a tool that reports an error throws. */
	async toolOk(name, args, timeoutMs) {
		const result = await this.tool(name, args, timeoutMs);
		if (result.isError) throw new StudioError(result.text || `${name} failed.`);
		return result;
	}

	async studios(timeoutMs = 20000) {
		const { text } = await this.toolOk("list_roblox_studios", {}, timeoutMs);
		try {
			return JSON.parse(text).studios ?? [];
		} catch {
			return [];
		}
	}

	async toolNames() {
		const result = await this.request("tools/list", {}, 20000);
		return (result.tools ?? []).map((tool) => tool.name);
	}

	close() {
		this.#closed ??= new StudioError("The Studio client was closed.");
		const child = this.#child;
		child.stdout.destroy();
		child.stdin.end();
		// Ending stdin normally stops the proxy. If not, kill it by its tree, since cmd.exe doesn't take it along.
		return new Promise((resolve) => {
			if (child.exitCode !== null) return resolve();
			const timer = setTimeout(() => {
				spawnSync("taskkill", ["/pid", String(child.pid), "/t", "/f"], { stdio: "ignore", windowsHide: true });
				resolve();
			}, 1500);
			child.once("exit", () => {
				clearTimeout(timer);
				resolve();
			});
		});
	}
}
