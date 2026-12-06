// Renders the Schulpult brand assets (SVG sources + PNGs) into assets/brand/ and web/.
//
//   node tool/brand/render_brand.cjs
//   dart run flutter_launcher_icons
//
// The geometry mirrors lib/core/widgets/units_logo.dart (UnitsLogo painter):
// an "S" built from timetable tiles on a 5×5 grid, indigo → violet plate.
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const root = path.resolve(__dirname, '..', '..');
const brandDir = path.join(root, 'assets', 'brand');
const webDir = path.join(root, 'web');

const INDIGO = '#4F46E5';
const VIOLET = '#7C3AED';
const PATTERN = [
  [0, 1, 1, 1, 1],
  [1, 0, 0, 0, 0],
  [0, 1, 1, 1, 0],
  [0, 0, 0, 0, 1],
  [1, 1, 1, 1, 0],
];

const f = (n) => Number(n.toFixed(2));

function defs() {
  return `<defs>
    <linearGradient id="plate" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="${INDIGO}"/>
      <stop offset="1" stop-color="${VIOLET}"/>
    </linearGradient>
    <linearGradient id="shine" x1="0" y1="0" x2="0" y2="0.5">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.18"/>
      <stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
    </linearGradient>
  </defs>`;
}

/** Tiles of the monogram inside a square of side `area` starting at `inset`. */
function tiles(size, areaShare, { ghosts = true, color = '#FFFFFF' } = {}) {
  const area = size * areaShare;
  const inset = (size - area) / 2;
  const n = 5;
  const gap = area * 0.06;
  const cell = (area - gap * (n - 1)) / n;
  const r = cell * 0.28;
  const out = [];
  for (let row = 0; row < n; row++) {
    for (let col = 0; col < n; col++) {
      const on = PATTERN[row][col] === 1;
      if (!on && !ghosts) continue;
      out.push(
        `<rect x="${f(inset + col * (cell + gap))}" y="${f(inset + row * (cell + gap))}" ` +
          `width="${f(cell)}" height="${f(cell)}" rx="${f(r)}" fill="${color}"` +
          (on ? '' : ' fill-opacity="0.16"') +
          '/>',
      );
    }
  }
  return out.join('\n  ');
}

function svg(size, body) {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${size} ${size}">
  ${defs()}
  ${body}
</svg>
`;
}

const S = 1024;
const sources = {
  // Rounded app mark (legacy launcher, desktop, favicon).
  'units_logo.svg': svg(
    S,
    `<rect width="${S}" height="${S}" rx="${S * 0.26}" fill="url(#plate)"/>
  <rect width="${S}" height="${S}" rx="${S * 0.26}" fill="url(#shine)"/>
  ${tiles(S, 0.6)}`,
  ),
  // Android adaptive icon layers (108dp canvas, 66dp safe circle).
  'units_logo_background.svg': svg(
    S,
    `<rect width="${S}" height="${S}" fill="url(#plate)"/>
  <rect width="${S}" height="${S}" fill="url(#shine)"/>`,
  ),
  'units_logo_foreground.svg': svg(S, tiles(S, 0.42)),
  'units_logo_monochrome.svg': svg(S, tiles(S, 0.42, { ghosts: false })),
  // Full-bleed variant for maskable web icons (safe zone = 80 % circle).
  'units_logo_maskable.svg': svg(
    S,
    `<rect width="${S}" height="${S}" fill="url(#plate)"/>
  <rect width="${S}" height="${S}" fill="url(#shine)"/>
  ${tiles(S, 0.46)}`,
  ),
};

const renders = [
  ['units_logo.svg', path.join(brandDir, 'app_icon.png'), 1024],
  ['units_logo_background.svg', path.join(brandDir, 'app_icon_background.png'), 1024],
  ['units_logo_foreground.svg', path.join(brandDir, 'app_icon_foreground.png'), 1024],
  ['units_logo_monochrome.svg', path.join(brandDir, 'app_icon_monochrome.png'), 1024],
  ['units_logo.svg', path.join(webDir, 'favicon.png'), 64],
  ['units_logo.svg', path.join(webDir, 'icons', 'Icon-192.png'), 192],
  ['units_logo.svg', path.join(webDir, 'icons', 'Icon-512.png'), 512],
  ['units_logo_maskable.svg', path.join(webDir, 'icons', 'Icon-maskable-192.png'), 192],
  ['units_logo_maskable.svg', path.join(webDir, 'icons', 'Icon-maskable-512.png'), 512],
  ['units_logo.svg', path.join(root, 'packaging', 'linux', 'dev.nairolf.schulpult.png'), 256],
  ['units_logo.svg', path.join(root, 'apps', 'wear', 'assets', 'logo.png'), 192],
];

(async () => {
  fs.mkdirSync(brandDir, { recursive: true });
  fs.mkdirSync(path.join(webDir, 'icons'), { recursive: true });
  for (const [name, content] of Object.entries(sources)) {
    fs.writeFileSync(path.join(brandDir, name), content);
  }
  const browser = await chromium.launch();
  const page = await browser.newPage({ deviceScaleFactor: 1 });
  for (const [source, target, px] of renders) {
    const markup = sources[source].replace(/width="1024" height="1024"/, `width="${px}" height="${px}"`);
    await page.setViewportSize({ width: px, height: px });
    await page.setContent(
      `<html><body style="margin:0;background:transparent">${markup}</body></html>`,
    );
    await page.screenshot({ path: target, omitBackground: true, clip: { x: 0, y: 0, width: px, height: px } });
    console.log('rendered', path.relative(root, target));
  }
  await browser.close();
})();
