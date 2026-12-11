// Reads and writes PNG files, as far as the icons need: 8 bits per channel with transparency, and not interlaced.

import { crc32, deflateSync, inflateSync } from "node:zlib";

import { ScriptError } from "../lib.mjs";

const SIGNATURE = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
const CHANNELS = 4;
const RGBA = 6;
const PAETH = 4;

function paeth(left, up, upLeft) {
	const guess = left + up - upLeft;
	const [a, b, c] = [left, up, upLeft].map((value) => Math.abs(guess - value));
	return a <= b && a <= c ? left : b <= c ? up : upLeft;
}

// What each of PNG's filters predicts a byte to be, from its neighbours.
const PREDICT = [() => 0, (left) => left, (_, up) => up, (left, up) => (left + up) >> 1, paeth];

/** Returns { width, height, pixels }, where pixels is red, green, blue and alpha for each pixel, row by row. */
export function decodePng(file, name) {
	const fail = (problem) => {
		throw new ScriptError(`${name} ${problem}`);
	};
	if (!file.subarray(0, 8).equals(SIGNATURE)) fail("isn't a PNG file.");
	let header = null;
	const data = [];
	for (let at = 8; at + 8 <= file.length; ) {
		const length = file.readUInt32BE(at);
		const type = file.toString("latin1", at + 4, at + 8);
		const body = file.subarray(at + 8, at + 8 + length);
		if (type === "IHDR") header = body;
		else if (type === "IDAT") data.push(body);
		at += length + 12;
	}
	if (header?.length !== 13) fail("isn't a valid PNG file.");
	if (header[8] !== 8 || header[9] !== RGBA || header[12] !== 0) {
		fail("has to be a PNG with 8-bit RGBA colour and no interlacing.");
	}
	const width = header.readUInt32BE(0);
	const height = header.readUInt32BE(4);
	const stride = width * CHANNELS;
	const raw = inflateSync(Buffer.concat(data));
	if (raw.length !== height * (stride + 1)) fail("isn't a valid PNG file.");

	const pixels = Buffer.alloc(height * stride);
	for (let y = 0; y < height; y++) {
		const start = y * (stride + 1);
		const predict = PREDICT[raw[start]] ?? fail("isn't a valid PNG file.");
		for (let x = 0; x < stride; x++) {
			const at = y * stride + x;
			const left = x >= CHANNELS ? pixels[at - CHANNELS] : 0;
			const up = y > 0 ? pixels[at - stride] : 0;
			const upLeft = x >= CHANNELS && y > 0 ? pixels[at - stride - CHANNELS] : 0;
			pixels[at] = raw[start + 1 + x] + predict(left, up, upLeft);
		}
	}
	return { width, height, pixels };
}

function chunk(type, body) {
	const content = Buffer.concat([Buffer.from(type, "latin1"), body]);
	const result = Buffer.alloc(content.length + 8);
	result.writeUInt32BE(body.length, 0);
	content.copy(result, 4);
	result.writeUInt32BE(crc32(content), content.length + 4);
	return result;
}

export function encodePng({ width, height, pixels }) {
	const header = Buffer.alloc(13);
	header.writeUInt32BE(width, 0);
	header.writeUInt32BE(height, 4);
	header[8] = 8;
	header[9] = RGBA;

	const stride = width * CHANNELS;
	const raw = Buffer.alloc(height * (stride + 1));
	for (let y = 0; y < height; y++) {
		const start = y * (stride + 1);
		raw[start] = PAETH;
		for (let x = 0; x < stride; x++) {
			const at = y * stride + x;
			const left = x >= CHANNELS ? pixels[at - CHANNELS] : 0;
			const up = y > 0 ? pixels[at - stride] : 0;
			const upLeft = x >= CHANNELS && y > 0 ? pixels[at - stride - CHANNELS] : 0;
			raw[start + 1 + x] = pixels[at] - paeth(left, up, upLeft);
		}
	}
	const data = deflateSync(raw, { level: 9 });
	return Buffer.concat([SIGNATURE, chunk("IHDR", header), chunk("IDAT", data), chunk("IEND", Buffer.alloc(0))]);
}
