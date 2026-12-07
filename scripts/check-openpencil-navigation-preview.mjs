import { execFile } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { promisify } from 'node:util';
import { scanActionAlignment } from './openpencil-action-alignment.mjs';
import { navigationGrids, navigationRows } from './openpencil-navigation-layout.mjs';

const [imagePath, renderer = 'browser', designPath = new URL('../designs/main.op', import.meta.url),
  boardId = 'component-area-navigation'] = process.argv.slice(2);
if (!imagePath || !['browser', 'cli'].includes(renderer)) {
  throw new Error('Usage: node scripts/check-openpencil-navigation-preview.mjs <1x board PNG> [browser|cli] [design.op] [board-id]');
}

const design = JSON.parse(readFileSync(designPath, 'utf8'));
const board = design.pages.flatMap(page => page.children).find(node => node.id === boardId);
if (!board) throw new Error(`Missing the ${boardId} board`);

const magick = promisify(execFile);
const { stdout: dimensions } = await magick('magick', ['identify', '-ping', '-format', '%w %h', imagePath]);
const [width, height] = dimensions.trim().split(/\s+/).map(Number);
const padding = width - board.width;
// OpenPencil CLI can include the 1 px board outline in its export bounds.
if (padding !== height - board.height || !(renderer === 'cli' ? [0, 1] : [0]).includes(padding)) {
  throw new Error(`Export the full ${board.name} board at 1×; received ${width} × ${height}`);
}
const { stdout: pixels } = await magick('magick', [imagePath, '-alpha', 'off', '-depth', '8', 'rgb:-'], {
  encoding: 'buffer', maxBuffer: width * height * 3 + 1024,
});
const nodes = new Map();
function indexDesign(node) {
  nodes.set(node.id, node);
  node.children?.forEach(indexDesign);
}
for (const page of design.pages) page.children.forEach(indexDesign);

function inkBounds(origin, left, top, right, bottom) {
  const x = origin.x + left;
  const y = origin.y + top;
  const farX = origin.x + right;
  const farY = origin.y + bottom;
  if (x < 0 || y < 0 || farX >= width || farY > height) return null;
  const background = (y * width + farX) * 3;
  let minX = farX;
  let minY = farY;
  let maxX = x - 1;
  let maxY = y - 1;
  for (let py = y; py < farY; py++) {
    for (let px = x; px < farX; px++) {
      const offset = (py * width + px) * 3;
      const difference = Math.max(
        Math.abs(pixels[offset] - pixels[background]),
        Math.abs(pixels[offset + 1] - pixels[background + 1]),
        Math.abs(pixels[offset + 2] - pixels[background + 2]),
      );
      if (difference < 45) continue; // Ignore the antialiasing fringe and the flat selected surface.
      minX = Math.min(minX, px);
      minY = Math.min(minY, py);
      maxX = Math.max(maxX, px);
      maxY = Math.max(maxY, py);
    }
  }
  if (maxX < minX) return null;
  return { left: minX - origin.x, x: (minX + maxX + 1) / 2 - origin.x, y: (minY + maxY + 1) / 2 - origin.y };
}

const issues = [];
function within(actual, expected, tolerance, path) {
  if (!Number.isFinite(actual)) issues.push(`${path} — no visible pixels`);
  else if (Math.abs(actual - expected) > tolerance) {
    issues.push(`${path} — ${actual.toFixed(1)} px, expected ${expected.toFixed(1)} ± ${tolerance} px`);
  }
}

function actionInk(box, y, heightOfAction) {
  const left = Math.floor(box.x);
  const right = Math.ceil(box.x + box.width);
  const top = Math.floor(y + 3);
  const bottom = Math.ceil(y + heightOfAction - 3);
  if (left < 0 || right > width || top < 0 || bottom > height || right <= left || bottom <= top) return null;
  const colors = new Map();
  for (let row = top; row < bottom; row++) {
    for (let column = left; column < right; column++) {
      const color = pixels.readUIntBE((row * width + column) * 3, 3);
      colors.set(color, (colors.get(color) ?? 0) + 1);
    }
  }
  let background;
  let frequency = 0;
  for (const [color, count] of colors) {
    if (count > frequency) {
      background = color;
      frequency = count;
    }
  }
  if (frequency < (right - left) * (bottom - top) / 2) return null;
  const tone = [background >> 16, (background >> 8) & 255, background & 255];
  let minY = bottom;
  let maxY = top - 1;
  for (let row = top; row < bottom; row++) {
    for (let column = left; column < right; column++) {
      const i = (row * width + column) * 3;
      if (Math.max(...tone.map((channel, index) => Math.abs(pixels[i + index] - channel))) < 45) continue;
      minY = Math.min(minY, row);
      maxY = Math.max(maxY, row);
    }
  }
  return minY <= maxY ? (minY + maxY + 1) / 2 : null;
}

const navigationSamples = [];
let maxRowOffset = 0;
let maxBrandOffset = 0;
let measuredActions = 0;
scanActionAlignment(board, nodes, (action, _, sample) => {
  if (!sample) return;
  const { origin, label, icons } = sample;
  const labelCenter = actionInk(label, origin.y, action.node.height);
  const iconCenters = icons.map(icon => actionInk(icon, origin.y, action.node.height));
  if (labelCenter === null || iconCenters.some(center => center === null)) return;
  measuredActions++;
  for (const center of iconCenters) {
    within(labelCenter - origin.y, center - origin.y, 1.5, `${action.path} / icon and label ink center`);
    maxRowOffset = Math.max(maxRowOffset, Math.abs(center - labelCenter));
  }
}, ({ node }, _children, path, _offsets, placement) => {
  const grid = navigationGrids.get(node.sourceId ?? node.id);
  if (!grid || !placement || !Number.isFinite(placement.x) || !Number.isFinite(placement.y) ||
      placement.x >= width || placement.y >= height || placement.x + node.width <= 0 || placement.y + node.height <= 0) return;
  navigationSamples.push({ node, path, origin: { x: Math.round(placement.x), y: Math.round(placement.y) }, grid });
});

for (const { node, path: samplePath, origin, grid } of navigationSamples) {
  const { iconX, labelX: textX, closeX, brandY } = grid;
  for (const [index, { icon: glyph, label, frame }] of navigationRows(node).entries()) {
    const centerY = grid.firstY + index * grid.pitch;
    const path = `${samplePath} / ${label?.content ?? glyph?.name ?? frame?.name}`;
    const icon = inkBounds(origin, iconX - 11, centerY - 16, iconX + 11, centerY + 16);
    within(icon?.x, iconX, 1, `${path} icon column`);
    within(icon?.y, centerY, 1, `${path} icon center`);
    if (textX === undefined) continue;
    const labelInk = inkBounds(origin, textX - 2, centerY - 16, textX + 76, centerY + 16);
    within(labelInk?.left, textX, 2, `${path} label column`);
    // The native exporter and embedded web viewer use different font metrics.
    within(labelInk?.y, icon?.y ?? centerY, renderer === 'cli' ? 2.5 : 1, `${path} label center`);
    if (labelInk && icon) maxRowOffset = Math.max(maxRowOffset, Math.abs(labelInk.y - icon.y));
  }
  if (brandY === undefined) continue;
  const mark = inkBounds(origin, iconX - 17, 12, iconX + 17, 52);
  within(mark?.x, iconX, 1, `${samplePath} brand column`);
  within(mark?.y, brandY, 1, `${samplePath} brand center`);
  if (textX !== undefined) {
    const wordmark = inkBounds(origin, textX - 2, 14, textX + 118, 53);
    within(wordmark?.left, textX, 2, `${samplePath} wordmark column`);
    within(wordmark?.y, mark?.y ?? brandY, 1.5, `${samplePath} wordmark center`);
    if (wordmark && mark) maxBrandOffset = Math.max(maxBrandOffset, Math.abs(wordmark.y - mark.y));
  }
  if (closeX !== undefined) {
    const close = inkBounds(origin, closeX - 10, 20, closeX + 10, 44);
    within(close?.y, mark?.y ?? brandY, 1.5, `${samplePath} close button center`);
  }
}

if (issues.length) {
  console.error(issues.join('\n'));
  console.error(`${issues.length} rendered alignment issue(s) in the ${renderer} preview.`);
  process.exitCode = 1;
} else {
  const brandResult = navigationSamples.some(({ grid }) => grid.brandY !== undefined) ? ` Largest logo–wordmark offset: ${maxBrandOffset} px.` : '';
  console.log(`${renderer} preview passed for ${measuredActions} icon and label rows and ${navigationSamples.length} navigation samples. Largest icon–label offset: ${maxRowOffset} px.${brandResult}`);
}
