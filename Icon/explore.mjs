// Variant explorer for the mac-d app icon. Writes variants/<name>.svg
import { writeFileSync, mkdirSync } from "node:fs";

const CX = 512, CY = 512, A = 412, N = 5, STEPS = 600;
const squircle = () => {
  const pts = [];
  for (let i = 0; i <= STEPS; i++) {
    const t = (i / STEPS) * Math.PI * 2;
    const c = Math.cos(t), s = Math.sin(t);
    pts.push(`${(CX + A * Math.sign(c) * Math.abs(c) ** (2 / N)).toFixed(2)} ${(CY + A * Math.sign(s) * Math.abs(s) ** (2 / N)).toFixed(2)}`);
  }
  return "M" + pts.join("L") + "Z";
};
const SQ = squircle();

const SX = 270, SY = 190, SW = 484, SH = 644, R = 46, CUT = 132;
const RX = SX + SW, BY = SY + SH, KX = RX - CUT, KY = SY + CUT;
const SHEET = [
  `M${SX + R} ${SY}`, `H${KX}`, `L${RX} ${KY}`, `V${BY - R}`,
  `Q${RX} ${BY} ${RX - R} ${BY}`, `H${SX + R}`, `Q${SX} ${BY} ${SX} ${BY - R}`,
  `V${SY + R}`, `Q${SX} ${SY} ${SX + R} ${SY}`, "Z",
].join(" ");
const FOLD = `M${KX} ${SY}L${RX} ${KY}L${KX} ${KY}Z`;

const defs = `
  <linearGradient id="body" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#2B2E36"/><stop offset="0.55" stop-color="#171A1F"/><stop offset="1" stop-color="#0A0B0E"/>
  </linearGradient>
  <radialGradient id="glow" cx="0.5" cy="0.1" r="0.78">
    <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.15"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
  </radialGradient>
  <linearGradient id="paper" x1="0" y1="0" x2="0.22" y2="1">
    <stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#F0ECE2"/>
  </linearGradient>
  <linearGradient id="foldShade" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#D9D2C1"/><stop offset="1" stop-color="#F0ECE1"/>
  </linearGradient>
  <linearGradient id="amber" gradientUnits="userSpaceOnUse" x1="512" y1="440" x2="512" y2="800">
    <stop offset="0" stop-color="#FFCB63"/><stop offset="1" stop-color="#F5860F"/>
  </linearGradient>
  <filter id="sheetShadow" x="-30%" y="-30%" width="160%" height="170%">
    <feDropShadow dx="0" dy="20" stdDeviation="26" flood-color="#000000" flood-opacity="0.45"/>
  </filter>
  <filter id="markShadow" x="-45%" y="-45%" width="190%" height="190%">
    <feDropShadow dx="0" dy="7" stdDeviation="9" flood-color="#B45E00" flood-opacity="0.3"/>
  </filter>
  <clipPath id="clip"><path d="${SQ}"/></clipPath>`;

const wrap = (body) => `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <defs>${defs}</defs>
  <path d="${SQ}" fill="url(#body)"/>
  <g clip-path="url(#clip)"><rect x="100" y="100" width="824" height="824" fill="url(#glow)"/></g>
  <path d="${SQ}" fill="none" stroke="#FFFFFF" stroke-opacity="0.10" stroke-width="3"/>
  <g filter="url(#sheetShadow)">
    <path d="${SHEET}" fill="url(#paper)"/>
    <path d="${FOLD}" fill="url(#foldShade)"/>
    <path d="M${KX} ${SY}L${RX} ${KY}" stroke="#C6BEA9" stroke-opacity="0.75" stroke-width="3"/>
  </g>
  ${body}
</svg>
`;

const lines = (ys, widths, opacities = [0.26, 0.21, 0.16, 0.16]) => `
  <g fill="#1A1C21">${ys.map((y, i) => `<rect x="336" y="${y}" width="${widths[i]}" height="26" rx="13" opacity="${opacities[i]}"/>`).join("")}</g>`;

// A — restrained markdown mark, no separate baseline bar
const VA = wrap(`
  ${lines([292, 348, 404, 460], [360, 360, 240, 360], [0.24, 0.19, 0.14, 0.17])}
  <g filter="url(#markShadow)" stroke="url(#amber)" stroke-width="46" stroke-linecap="round" stroke-linejoin="round" fill="none">
    <path d="M512 560V690"/>
    <path d="M452 638L512 698L572 638"/>
  </g>
  <rect x="392" y="744" width="240" height="30" rx="15" fill="url(#amber)" opacity="0.92"/>`);

// B — markdown logo badge drawn as an outline on the sheet
const VB = wrap(`
  ${lines([286, 336, 386], [360, 360, 250], [0.24, 0.19, 0.14])}
  <rect x="366" y="452" width="292" height="292" rx="72" fill="none" stroke="url(#amber)" stroke-width="34" opacity="0.95"/>
  <g filter="url(#markShadow)" stroke="url(#amber)" stroke-width="34" stroke-linecap="round" stroke-linejoin="round" fill="none">
    <path d="M512 508V636"/>
    <path d="M468 596L512 640L556 596"/>
  </g>
  <rect x="452" y="684" width="120" height="30" rx="15" fill="url(#amber)"/>`);

// C — md monogram
const VC = wrap(`
  ${lines([288, 336], [360, 250], [0.2, 0.14])}
  <g filter="url(#markShadow)" stroke="url(#amber)" stroke-width="44" stroke-linecap="round" fill="none" stroke-linejoin="round">
    <path d="M330 716V604a52 52 0 0 1 104 0V716"/>
    <path d="M434 604a52 52 0 0 1 104 0V716"/>
    <path d="M690 560V716"/>
    <circle cx="618" cy="656" r="62"/>
  </g>`);

mkdirSync(new URL("./variants/", import.meta.url), { recursive: true });
for (const [name, svg] of Object.entries({ A: VA, B: VB, C: VC })) {
  writeFileSync(new URL(`./variants/${name}.svg`, import.meta.url), svg);
}
console.log("wrote variants");
