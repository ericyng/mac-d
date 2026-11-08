// mac-d app icon generator.
// Emits mac-d.svg: a macOS-grid squircle (1024 canvas, 824 content square,
// superellipse n=5) with a folded paper note and an amber markdown mark.
import { writeFileSync } from "node:fs";

const CX = 512, CY = 512, A = 412, N = 5, STEPS = 720;
const squircle = () => {
  const pts = [];
  for (let i = 0; i <= STEPS; i++) {
    const t = (i / STEPS) * Math.PI * 2;
    const c = Math.cos(t), s = Math.sin(t);
    const x = CX + A * Math.sign(c) * Math.abs(c) ** (2 / N);
    const y = CY + A * Math.sign(s) * Math.abs(s) ** (2 / N);
    pts.push(`${x.toFixed(2)} ${y.toFixed(2)}`);
  }
  return "M" + pts.join("L") + "Z";
};
const SQ = squircle();

// Paper sheet, top-right corner folded.
const SX = 270, SY = 190, SW = 484, SH = 644, R = 46, CUT = 132;
const RX = SX + SW, BY = SY + SH, KX = RX - CUT, KY = SY + CUT;
const SHEET = [
  `M${SX + R} ${SY}`, `H${KX}`, `L${RX} ${KY}`, `V${BY - R}`,
  `Q${RX} ${BY} ${RX - R} ${BY}`, `H${SX + R}`, `Q${SX} ${BY} ${SX} ${BY - R}`,
  `V${SY + R}`, `Q${SX} ${SY} ${SX + R} ${SY}`, "Z",
].join(" ");

const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <title>mac-d</title>
  <desc>A folded note with a markdown mark, for the mac-d md notes app.</desc>
  <defs>
    <linearGradient id="body" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#2C2F37"/>
      <stop offset="0.55" stop-color="#171A1F"/>
      <stop offset="1" stop-color="#0A0B0E"/>
    </linearGradient>
    <radialGradient id="glow" cx="0.5" cy="0.08" r="0.8">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.16"/>
      <stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="paper" x1="0" y1="0" x2="0.22" y2="1">
      <stop offset="0" stop-color="#FFFFFF"/>
      <stop offset="1" stop-color="#EFEBE0"/>
    </linearGradient>
    <linearGradient id="fold" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#D7D0BE"/>
      <stop offset="0.75" stop-color="#EFEBE0"/>
    </linearGradient>
    <!-- userSpaceOnUse: the arrow stem has a zero-width bbox and would not paint
         with an objectBoundingBox gradient -->
    <linearGradient id="amber" gradientUnits="userSpaceOnUse" x1="512" y1="450" x2="512" y2="780">
      <stop offset="0" stop-color="#FFC95F"/>
      <stop offset="1" stop-color="#F08A12"/>
    </linearGradient>
    <filter id="sheetShadow" x="-30%" y="-30%" width="160%" height="170%">
      <feDropShadow dx="0" dy="20" stdDeviation="26" flood-color="#000000" flood-opacity="0.45"/>
    </filter>
    <filter id="markShadow" x="-50%" y="-50%" width="200%" height="200%">
      <feDropShadow dx="0" dy="6" stdDeviation="8" flood-color="#B45E00" flood-opacity="0.28"/>
    </filter>
    <clipPath id="squircleClip"><path d="${SQ}"/></clipPath>
  </defs>

  <path d="${SQ}" fill="url(#body)"/>
  <g clip-path="url(#squircleClip)">
    <rect x="100" y="100" width="824" height="824" fill="url(#glow)"/>
  </g>
  <path d="${SQ}" fill="none" stroke="#FFFFFF" stroke-opacity="0.10" stroke-width="3"/>

  <g filter="url(#sheetShadow)">
    <path d="${SHEET}" fill="url(#paper)"/>
    <path d="M${KX} ${SY}L${RX} ${KY}L${KX} ${KY}Z" fill="url(#fold)"/>
    <path d="M${KX} ${SY}L${RX} ${KY}" stroke="#C4BCA6" stroke-opacity="0.8" stroke-width="3"/>
  </g>

  <!-- note lines -->
  <g fill="#1A1C21">
    <rect x="336" y="304" width="358" height="28" rx="14" opacity="0.26"/>
    <rect x="336" y="362" width="358" height="28" rx="14" opacity="0.21"/>
    <rect x="336" y="420" width="248" height="28" rx="14" opacity="0.15"/>
  </g>

  <!-- markdown mark -->
  <g filter="url(#markShadow)" stroke="url(#amber)" stroke-width="52" stroke-linecap="round" stroke-linejoin="round" fill="none">
    <path d="M512 520V656"/>
    <path d="M452 598L512 658L572 598"/>
  </g>
  <rect x="442" y="734" width="140" height="32" rx="16" fill="url(#amber)"/>
</svg>
`;

writeFileSync(new URL("./mac-d.svg", import.meta.url), svg);
console.log("wrote mac-d.svg");
