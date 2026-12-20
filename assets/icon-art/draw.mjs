// Draws the flat interface icons as SVG and renders each to assets/source/icons/icon_<name>.png with headless Edge.
//
//   node assets/icon-art/draw.mjs            renders every icon here
//   node assets/icon-art/draw.mjs sparks     renders the ones named
//
// Every icon here has the same look: a thick dark outline around the whole silhouette, flat saturated fills, one
// highlight and one shade, all on a 256 x 256 canvas with about 12 px of room around the art. Then upload them with
// `node scripts/assets.mjs icons`.

import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { decodePng, encodePng } from "../../scripts/assets/png.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ICONS = path.join(HERE, "..", "source", "icons");
const SIZE = 256;

const INK = "#150A2B";
// The outline is twice this wide, half of it outside the shape.
const OUTLINE = 22;

const round = (value) => Math.round(value * 10) / 10;

// A point at `radius` from the centre, `degrees` clockwise from straight up.
function polar(cx, cy, radius, degrees) {
	const angle = (degrees * Math.PI) / 180;
	return [round(cx + radius * Math.sin(angle)), round(cy - radius * Math.cos(angle))];
}

// A star with `points` tips alternating between the radii in `tips`, and valleys at `valley`.
function starPath(cx, cy, points, tips, valley, turn = 0) {
	const corners = [];
	for (let i = 0; i < points * 2; i++) {
		const radius = i % 2 === 0 ? tips[(i / 2) % tips.length] : valley;
		corners.push(polar(cx, cy, radius, turn + (i * 180) / points));
	}
	return `M${corners.map(([x, y]) => `${x} ${y}`).join(" L")} Z`;
}

// Draws `shape` (SVG elements without fills) as a dark outline behind everything else.
const outline = (shape, width = OUTLINE) =>
	`<g fill="${INK}" stroke="${INK}" stroke-width="${width}" stroke-linejoin="round" stroke-linecap="round">${shape}</g>`;

const svg = (body) =>
	`<svg xmlns="http://www.w3.org/2000/svg" width="${SIZE}" height="${SIZE}" viewBox="0 0 ${SIZE} ${SIZE}">${body}</svg>`;

// Clips that keep the top-left and the bottom-right of the canvas, for the highlight and the shade.
const LIGHT_CLIP = `<clipPath id="light"><path d="M0 0 H256 L0 256 Z"/></clipPath>`;
const SHADE_CLIP = `<clipPath id="shade"><path d="M256 0 V256 H0 Z"/></clipPath>`;

// The Sparks currency: one fat four-point star shard in electric blue, lit from the top left.
function sparks() {
	const c = 128;
	const tip = { n: [c, 14], e: [234, c], s: [c, 242], w: [22, c] };
	const bend = 38;
	const star = `M${tip.n} Q${c + bend} ${c - bend} ${tip.e} Q${c + bend} ${c + bend} ${tip.s} Q${c - bend} ${c + bend} ${tip.w} Q${c - bend} ${c - bend} ${tip.n} Z`;
	const nw = `M${c} ${c} L${tip.w} Q${c - bend} ${c - bend} ${tip.n} Z`;
	const se = `M${c} ${c} L${tip.e} Q${c + bend} ${c + bend} ${tip.s} Z`;
	return svg(`
		${outline(`<path d="${star}"/>`)}
		<path d="${star}" fill="#4A9BFF"/>
		<path d="${nw}" fill="#A8F0FF"/>
		<path d="${se}" fill="#2563E8"/>
		<path d="M${c - 22} ${c - 44} l10 -14 l10 14 l-10 14 Z" fill="#FFFFFF"/>`);
}

// The Sparkling variant mark: an eight-ray starburst. Drawn in greys so the game can tint it to the variant's colour
// (white becomes the colour exactly).
function sparkle() {
	const c = 128;
	const burst = starPath(c, c, 8, [118, 84], 48);
	return svg(`
		<defs>${LIGHT_CLIP}${SHADE_CLIP}</defs>
		${outline(`<path d="${burst}"/>`)}
		<path d="${burst}" fill="#F0F0F0"/>
		<path d="${burst}" fill="#FFFFFF" clip-path="url(#light)"/>
		<path d="${burst}" fill="#D4D4D4" clip-path="url(#shade)"/>`);
}

// The Shop: a little storefront under a striped awning.
function shop() {
	const body = `<rect x="44" y="96" width="168" height="134" rx="12"/>`;
	const stripes = 5;
	const [left, right, top, bottom] = [22, 234, 34, 96];
	const step = (right - left) / stripes;
	const awning = `M${left} ${top + 12} Q${left} ${top} ${left + 12} ${top} H${right - 12} Q${right} ${top} ${right} ${top + 12} V${bottom}${Array.from(
		{ length: stripes },
		(_, i) => ` A${step / 2} ${step / 2 - 4} 0 0 1 ${round(right - (i + 1) * step)} ${bottom}`,
	).join("")} Z`;
	const stripe = (i) => {
		const x = left + i * step;
		return `<path d="M${round(x)} ${top} H${round(x + step)} V${bottom} A${step / 2} ${step / 2 - 4} 0 0 1 ${round(x)} ${bottom} Z" fill="${i % 2 === 0 ? "#FF4757" : "#FFFFFF"}"/>`;
	};
	return svg(`
		<defs><clipPath id="awning"><path d="${awning}"/></clipPath></defs>
		${outline(`${body}<path d="${awning}"/>`)}
		<rect x="44" y="96" width="168" height="134" rx="12" fill="#FFF3D6"/>
		<rect x="186" y="96" width="26" height="134" rx="12" fill="#F2C98E"/>
		<rect x="186" y="96" width="14" height="134" fill="#F2C98E"/>
		<rect x="44" y="96" width="168" height="24" fill="#F2C98E"/>
		<g clip-path="url(#awning)">${Array.from({ length: stripes }, (_, i) => stripe(i)).join("")}
			<rect x="${left}" y="${top}" width="${right - left}" height="14" fill="#FFFFFF" opacity="0.45"/>
			<rect x="${left}" y="${bottom - 4}" width="${right - left}" height="30" fill="#000000" opacity="0.12"/>
		</g>
		<rect x="62" y="138" width="62" height="52" rx="8" fill="${INK}"/>
		<rect x="68" y="144" width="50" height="40" rx="5" fill="#4DE8FF"/>
		<path d="M74 178 L98 148 H110 L86 178 Z" fill="#FFFFFF" opacity="0.85"/>
		<rect x="136" y="134" width="58" height="96" rx="9" fill="${INK}"/>
		<rect x="142" y="140" width="46" height="90" rx="5" fill="#A45CFF"/>
		<rect x="168" y="140" width="20" height="90" fill="#7A35D9"/>
		<circle cx="176" cy="188" r="7" fill="#FFC931" stroke="${INK}" stroke-width="3"/>`);
}

// Recore: the gold Core with its glowing cyan window, held by four jaws, inside a loop arrow.
function recore() {
	const c = 128;
	const radius = 90;
	const width = 32;
	const from = 40;
	const to = 300;
	const [x1, y1] = polar(c, c, radius, from);
	const [x2, y2] = polar(c, c, radius, to);
	const arc = `M${x1} ${y1} A${radius} ${radius} 0 1 1 ${x2} ${y2}`;
	const base = to - 6;
	const head = [
		polar(c, c, radius - width * 1.2, base),
		polar(c, c, radius + width * 1.2, base),
		polar(c, c, radius + 2, base + 54),
	];
	const headPath = `M${head.map(([x, y]) => `${x} ${y}`).join(" L")} Z`;
	return svg(`
		<defs>${LIGHT_CLIP}${SHADE_CLIP}</defs>
		${outline(`<path d="${arc}" fill="none" stroke-width="${width + OUTLINE}"/><path d="${headPath}"/>`)}
		<path d="${arc}" fill="none" stroke="#FFFFFF" stroke-width="${width}" stroke-linecap="round"/>
		<path d="${arc}" fill="none" stroke="#D9D2F0" stroke-width="${width}" stroke-linecap="round" clip-path="url(#shade)"/>
		<path d="${headPath}" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="4" stroke-linejoin="round"/>
		${coreDrill(1.08)}`);
}

// The Core Drill, face on: a gold casing with the cyan window, over bands narrowing to the drill tip. Centred, and
// `scale` times its size inside the Recore loop.
function coreDrill(scale) {
	const casing = `<rect x="92" y="66" width="72" height="66" rx="16"/>`;
	const bands = `<rect x="100" y="128" width="56" height="22" rx="6"/><rect x="110" y="146" width="36" height="20" rx="6"/>`;
	const tip = `<path d="M116 162 H140 L128 190 Z"/>`;
	return `<g transform="translate(128 128) scale(${scale}) translate(-128 -128)">
		${outline(`${casing}${bands}${tip}`, 18)}
		<g fill="#B6CBE0">${tip}</g>
		<g fill="#596686">${bands}</g>
		<rect x="110" y="146" width="36" height="20" rx="6" fill="#B6CBE0"/>
		<g fill="#FFC931">${casing}</g>
		<rect x="140" y="66" width="24" height="66" rx="16" fill="#E78A19"/>
		<rect x="140" y="66" width="12" height="66" fill="#E78A19"/>
		<rect x="100" y="72" width="34" height="8" rx="4" fill="#FFE7A1"/>
		<rect x="104" y="84" width="48" height="38" rx="10" fill="${INK}"/>
		<rect x="110" y="90" width="36" height="26" rx="7" fill="#3DE0FF"/>
		<path d="M116 112 L132 92 H140 L124 112 Z" fill="#FFFFFF" opacity="0.85"/>
		</g>`;
}

// The Core, alone: the Core Drill face on, as the depth gauge and a finished quest show it.
function core() {
	return svg(coreDrill(1.72));
}

// Core Boost: a gold coin seen face on, with a green arrow up out of it.
function coreBoost() {
	const [cx, cy, r] = [118, 140, 94];
	const arrow = "M186 18 L240 84 H210 V170 H162 V84 H132 Z";
	return svg(`
		<defs><clipPath id="coin"><circle cx="${cx}" cy="${cy}" r="${r}"/></clipPath></defs>
		${outline(`<circle cx="${cx}" cy="${cy}" r="${r}"/><path d="${arrow}"/>`)}
		<circle cx="${cx}" cy="${cy}" r="${r}" fill="#FFC931"/>
		<g clip-path="url(#coin)"><circle cx="${cx + 22}" cy="${cy + 22}" r="${r}" fill="#E78A19"/></g>
		<circle cx="${cx}" cy="${cy}" r="${r - 6}" fill="none"/>
		<circle cx="${cx}" cy="${cy}" r="${r - 22}" fill="#FFC931"/>
		<path d="M${cx - 50} ${cy - 46} A70 70 0 0 1 ${cx + 30} ${cy - 66}" fill="none" stroke="#FFE7A1" stroke-width="12" stroke-linecap="round"/>
		<text x="${cx}" y="${cy + 30}" font-family="Arial Black, Arial, sans-serif" font-weight="900" font-size="100" text-anchor="middle" fill="#E78A19">$</text>
		${outline(`<path d="${arrow}"/>`, 12)}
		<path d="${arrow}" fill="#43E56B"/>
		<path d="M186 18 L240 84 H210 V170 H186 Z" fill="#1FA845"/>
		<path d="M186 30 L150 76 H160 L186 44 Z" fill="#B6FFC6"/>`);
}

// A mark the game tints (a rarity or variant symbol): one shape in greys, lit from the top left. White becomes the
// colour it is shown in.
function tinted(shape) {
	return svg(`
		<defs>${LIGHT_CLIP}${SHADE_CLIP}</defs>
		${outline(shape)}
		<g fill="#F0F0F0">${shape}</g>
		<g fill="#FFFFFF" clip-path="url(#light)">${shape}</g>
		<g fill="#D4D4D4" clip-path="url(#shade)">${shape}</g>`);
}

const markCircle = () => tinted(`<circle cx="128" cy="128" r="92"/>`);
const markTriangle = () => tinted(`<path d="M128 30 L232 212 H24 Z"/>`);
const markDiamond = () => tinted(`<path d="M128 18 L226 128 L128 238 L30 128 Z"/>`);
const markHexagon = () => tinted(`<path d="${starPath(128, 128, 3, [108], 108, 0)}"/>`);
const markStar = () => tinted(`<path d="${starPath(128, 136, 5, [118], 52)}"/>`);
const markBurst = () => tinted(`<path d="${starPath(128, 128, 12, [116], 82)}"/>`);
const markHeart = () =>
	tinted(`<path d="M128 228 C70 186 22 148 22 96 C22 58 50 32 84 32 C104 32 120 44 128 60 C136 44 152 32 172 32 C206 32 234 58 234 96 C234 148 186 186 128 228 Z"/>`);

// Pickaxe Power: a steel pick on a wooden handle, the handle down to the right.
function pickaxe() {
	const handle = `<rect x="114" y="70" width="28" height="172" rx="13"/>`;
	const head = `<path d="M18 118 Q128 -28 238 118 Q128 64 18 118 Z"/>`;
	const collar = `<rect x="104" y="62" width="48" height="40" rx="10"/>`;
	return svg(`
		<g transform="translate(128 128) rotate(-40) scale(0.9) translate(-128 -128)">
		${outline(`${handle}${head}${collar}`)}
		<g fill="#C9813F">${handle}</g>
		<rect x="128" y="70" width="14" height="172" rx="7" fill="#8E5426"/>
		<rect x="119" y="104" width="7" height="120" rx="3.5" fill="#E9A86A"/>
		<g fill="#B9C3E6">${head}</g>
		<path d="M34 112 Q128 76 222 112 Q128 66 34 112 Z" fill="#6E7AA8"/>
		<path d="M44 92 Q128 6 212 92 Q128 26 44 92 Z" fill="#F4F0FF"/>
		<g fill="#FFC931">${collar}</g>
		<rect x="136" y="62" width="16" height="40" rx="8" fill="#E78A19"/>
		</g>`);
}

// Belt Speed: a belt seen from above with two gold chevrons running up it, between teal rails.
function beltSpeed() {
	const deck = `<rect x="44" y="20" width="168" height="216" rx="22"/>`;
	const chevron = (y) => `M64 ${y + 50} L128 ${y} L192 ${y + 50} L192 ${y + 86} L128 ${y + 36} L64 ${y + 86} Z`;
	return svg(`
		${outline(deck)}
		<g fill="#3A3358">${deck}</g>
		<rect x="44" y="20" width="26" height="216" rx="13" fill="#19D3C5"/>
		<rect x="186" y="20" width="26" height="216" rx="13" fill="#0E9C92"/>
		<rect x="50" y="34" width="9" height="188" rx="4.5" fill="#9CFFF5"/>
		${outline(`<path d="${chevron(44)}"/><path d="${chevron(122)}"/>`, 12)}
		<path d="${chevron(44)}" fill="#FFD23D"/>
		<path d="${chevron(122)}" fill="#FFD23D"/>
		<path d="M128 44 L192 94 L192 130 L128 80 Z" fill="#E78A19"/>
		<path d="M128 122 L192 172 L192 208 L128 158 Z" fill="#E78A19"/>
		<path d="M70 92 L128 48 L128 60 L70 104 Z" fill="#FFF1A8"/>`);
}

// Power: a fat lightning bolt.
function power() {
	const bolt = "M160 12 L56 144 H118 L92 244 L204 102 H140 L176 12 Z";
	return svg(`
		<defs>${LIGHT_CLIP}${SHADE_CLIP}</defs>
		${outline(`<path d="${bolt}"/>`)}
		<path d="${bolt}" fill="#FFC931"/>
		<path d="${bolt}" fill="#FFE070" clip-path="url(#light)"/>
		<path d="${bolt}" fill="#F29A1F" clip-path="url(#shade)"/>`);
}

// The Star Beacon: a gold star over a teal pillar on a stepped base.
function starBeacon() {
	const pillar = `<rect x="98" y="128" width="60" height="84" rx="10"/><rect x="58" y="200" width="140" height="38" rx="12"/>`;
	const star = starPath(128, 82, 5, [74], 32);
	return svg(`
		<defs>${LIGHT_CLIP}${SHADE_CLIP}</defs>
		${outline(`${pillar}<path d="${star}"/>`)}
		<g fill="#19D3C5">${pillar}</g>
		<rect x="132" y="128" width="26" height="84" rx="10" fill="#0E9C92"/>
		<rect x="58" y="218" width="140" height="20" rx="10" fill="#514665"/>
		<rect x="58" y="200" width="140" height="22" rx="11" fill="#7A6E92"/>
		<path d="${star}" fill="#FFC931"/>
		<path d="${star}" fill="#FFE070" clip-path="url(#light)"/>
		<path d="${star}" fill="#E78A19" clip-path="url(#shade)"/>`);
}

// Travel between layers: a lift cabin with an arrow up and an arrow down.
function travel() {
	const cabin = `<rect x="34" y="22" width="188" height="212" rx="28"/>`;
	const up = "M90 66 L130 118 H106 V170 H74 V118 H50 Z";
	const down = "M166 190 L206 138 H182 V86 H150 V138 H126 Z";
	return svg(`
		${outline(cabin)}
		<g fill="#2B9CFF">${cabin}</g>
		<rect x="128" y="22" width="94" height="212" rx="28" fill="#1C6FD6"/>
		<rect x="128" y="22" width="40" height="212" fill="#1C6FD6"/>
		<rect x="48" y="34" width="160" height="14" rx="7" fill="#8FD6FF"/>
		${outline(`<path d="${up}"/><path d="${down}"/>`, 12)}
		<path d="${up}" fill="#FFD23D"/>
		<path d="${down}" fill="#FFFFFF"/>`);
}

// A stuck line: a belt seen from above with a red stop badge on it.
function stuck() {
	const deck = `<rect x="14" y="70" width="200" height="116" rx="20"/>`;
	const chevron = "M60 100 L104 128 L60 156 L60 136 L78 128 L60 120 Z";
	return svg(`
		${outline(deck)}
		<g fill="#3A3358">${deck}</g>
		<rect x="14" y="70" width="200" height="22" rx="11" fill="#19D3C5"/>
		<rect x="14" y="164" width="200" height="22" rx="11" fill="#0E9C92"/>
		<path d="${chevron}" fill="#FFD23D"/>
		<path d="M118 100 L162 128 L118 156 L118 136 L136 128 L118 120 Z" fill="#FFD23D"/>
		${outline(`<circle cx="190" cy="74" r="52"/>`)}
		<circle cx="190" cy="74" r="52" fill="#FF4D5E"/>
		<path d="M190 22 A52 52 0 0 1 242 74 A52 52 0 0 1 190 126 A60 60 0 0 0 190 22 Z" fill="#C61F3B"/>
		<rect x="181" y="42" width="18" height="40" rx="9" fill="#FFFFFF"/>
		<circle cx="190" cy="100" r="10" fill="#FFFFFF"/>`);
}

// The six layers, for the layer travel buttons: each layer's own sign in its colour.

// Layer 1, Sunstone Caves: three sun-yellow crystals standing on a rock shelf.
function layer1() {
	const shelf = `<rect x="20" y="178" width="216" height="56" rx="22"/>`;
	const crystal = (x, top, w) => `M${x - w} 182 V${top + w} L${x} ${top} L${x + w} ${top + w} V182 Z`;
	const crystals = [crystal(80, 86, 30), crystal(136, 30, 36), crystal(190, 104, 26)];
	return svg(`
		${outline(`${shelf}${crystals.map((d) => `<path d="${d}"/>`).join("")}`)}
		${crystals.map((d) => `<path d="${d}" fill="#FFC82E"/>`).join("")}
		<path d="M136 30 L172 66 V182 H136 Z" fill="#E8961A"/>
		<path d="M80 86 L110 116 V182 H80 Z" fill="#E8961A"/>
		<path d="M190 104 L216 130 V182 H190 Z" fill="#E8961A"/>
		<path d="M118 70 L136 52 V150 L118 160 Z" fill="#FFF1A8"/>
		<rect x="20" y="178" width="216" height="56" rx="22" fill="#6A2BD9"/>
		<rect x="20" y="206" width="216" height="28" rx="14" fill="#4A1BA3"/>`);
}

// Layer 2, the fungal cave: a glowing mint mushroom with spots.
function layer2() {
	const cap = "M20 134 Q20 30 128 26 Q236 30 236 134 Q236 150 218 150 H38 Q20 150 20 134 Z";
	const stalk = `<rect x="94" y="140" width="68" height="94" rx="26"/>`;
	return svg(`
		<defs>${LIGHT_CLIP}${SHADE_CLIP}</defs>
		${outline(`<path d="${cap}"/>${stalk}`)}
		<g fill="#FFF3D6">${stalk}</g>
		<rect x="136" y="140" width="26" height="94" rx="13" fill="#E3CFA6"/>
		<path d="${cap}" fill="#3FE0A8"/>
		<path d="${cap}" fill="#8BFFD2" clip-path="url(#light)"/>
		<path d="${cap}" fill="#18B884" clip-path="url(#shade)"/>
		<circle cx="84" cy="88" r="18" fill="#FFFFFF"/>
		<circle cx="160" cy="70" r="14" fill="#FFFFFF"/>
		<circle cx="190" cy="116" r="11" fill="#FFFFFF"/>`);
}

// Layer 3, the crystal cave: a prism, one face lit and one in shade.
function layer3() {
	const prism = "M128 18 L232 206 L128 240 L24 206 Z";
	return svg(`
		${outline(`<path d="${prism}"/>`)}
		<path d="M128 18 L128 240 L24 206 Z" fill="#7FEFFF"/>
		<path d="M128 18 L232 206 L128 240 Z" fill="#2E8BFF"/>
		<path d="M128 18 L128 240" stroke="#1A4FC2" stroke-width="6"/>
		<path d="M110 70 L72 170 L90 176 Z" fill="#FFFFFF" opacity="0.9"/>
		<path d="M150 120 L196 196 L176 202 Z" fill="#FF6FC8" opacity="0.85"/>`);
}

// Layer 4, Magma Falls: a drop of lava.
function layer4() {
	const drop = "M128 14 Q206 112 206 162 A78 78 0 0 1 50 162 Q50 112 128 14 Z";
	return svg(`
		<defs>${LIGHT_CLIP}${SHADE_CLIP}</defs>
		${outline(`<path d="${drop}"/>`)}
		<path d="${drop}" fill="#FF6A1A"/>
		<path d="${drop}" fill="#FFB03A" clip-path="url(#light)"/>
		<path d="${drop}" fill="#D9341F" clip-path="url(#shade)"/>
		<path d="M92 150 Q92 118 116 88" stroke="#FFF1A8" stroke-width="16" stroke-linecap="round" fill="none"/>
		<circle cx="150" cy="190" r="12" fill="#FFD93B"/>`);
}

// Layer 5, the Storm Vault: a lightning bolt out of a storm cloud. Not the power icon, which is a bolt alone.
function layer5() {
	const cloud = "M48 118 A40 40 0 0 1 80 60 A52 52 0 0 1 176 52 A42 42 0 0 1 214 116 Q214 136 194 136 H66 Q48 136 48 118 Z";
	const bolt = "M140 112 L88 186 H124 L106 244 L170 160 H134 L156 112 Z";
	return svg(`
		${outline(`<path d="${cloud}"/><path d="${bolt}"/>`)}
		<path d="${cloud}" fill="#A45CFF"/>
		<path d="M66 136 H194 Q214 136 214 116 Q214 128 192 128 H70 Q52 128 48 118 Q48 136 66 136 Z" fill="#6E2FD0"/>
		<path d="M86 66 A50 50 0 0 1 150 50" stroke="#D6B8FF" stroke-width="12" stroke-linecap="round" fill="none"/>
		<path d="${bolt}" fill="#F4FF3B"/>
		<path d="M140 112 L156 112 L134 160 L124 160 Z" fill="#FFFFFF" opacity="0.8"/>`);
}

// Layer 6, the starry deep: a magenta star with two small twinkles.
function layer6() {
	const star = starPath(118, 140, 5, [106], 46);
	const twinkle = (x, y, r) => `M${x} ${y - r} Q${x + 4} ${y - 4} ${x + r} ${y} Q${x + 4} ${y + 4} ${x} ${y + r} Q${x - 4} ${y + 4} ${x - r} ${y} Q${x - 4} ${y - 4} ${x} ${y - r} Z`;
	const twinkles = [twinkle(212, 46, 32), twinkle(222, 196, 20)];
	return svg(`
		<defs>${LIGHT_CLIP}${SHADE_CLIP}</defs>
		${outline(`<path d="${star}"/>${twinkles.map((d) => `<path d="${d}"/>`).join("")}`, 16)}
		<path d="${star}" fill="#FF45E0"/>
		<path d="${star}" fill="#FF9BF2" clip-path="url(#light)"/>
		<path d="${star}" fill="#C21FB0" clip-path="url(#shade)"/>
		${twinkles.map((d) => `<path d="${d}" fill="#DFFFF2"/>`).join("")}`);
}

const DRAW = {
	sparks,
	sparkle,
	shop,
	recore,
	core_boost: coreBoost,
	core,
	pickaxe,
	belt_speed: beltSpeed,
	power,
	star_beacon: starBeacon,
	travel,
	stuck,
	mark_circle: markCircle,
	mark_triangle: markTriangle,
	mark_diamond: markDiamond,
	mark_hexagon: markHexagon,
	mark_star: markStar,
	mark_burst: markBurst,
	mark_heart: markHeart,
	layer_1: layer1,
	layer_2: layer2,
	layer_3: layer3,
	layer_4: layer4,
	layer_5: layer5,
	layer_6: layer6,
};

function edge() {
	const candidates = [
		"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
		"C:/Program Files/Microsoft/Edge/Application/msedge.exe",
	];
	const found = candidates.find((file) => existsSync(file));
	if (!found) throw new Error("Couldn't find Microsoft Edge to render the icons with.");
	return found;
}

function render(name, text, browser, scratch) {
	const source = path.join(scratch, `${name}.svg`);
	const shot = path.join(scratch, `${name}.png`);
	writeFileSync(source, text);
	execFileSync(
		browser,
		[
			"--headless=new",
			"--disable-gpu",
			"--no-first-run",
			"--hide-scrollbars",
			`--user-data-dir=${path.join(scratch, "edge")}`,
			"--default-background-color=00000000",
			`--window-size=${SIZE},${SIZE}`,
			`--screenshot=${shot}`,
			`file:///${source.replaceAll("\\", "/")}`,
		],
		{ stdio: "ignore" },
	);
	// Written again so every icon is plain 8-bit RGBA, as the sprite sheet packer reads it.
	const image = decodePng(readFileSync(shot), `${name}.png`);
	writeFileSync(path.join(ICONS, `icon_${name}.png`), encodePng(image));
	writeFileSync(path.join(HERE, `${name}.svg`), text);
}

const names = process.argv.length > 2 ? process.argv.slice(2) : Object.keys(DRAW);
const browser = edge();
const scratch = mkdtempSync(path.join(os.tmpdir(), "icon-art-"));
try {
	for (const name of names) {
		if (!DRAW[name]) throw new Error(`No icon called ${name}. Icons: ${Object.keys(DRAW).join(", ")}`);
		render(name, DRAW[name](), browser, scratch);
		console.log(`icon_${name}.png`);
	}
} finally {
	rmSync(scratch, { recursive: true, force: true });
}
