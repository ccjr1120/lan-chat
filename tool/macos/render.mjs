// RESVG_MODULE=/path/to/@resvg/resvg-js (2.6.2) node tool/macos/render.mjs
import { createRequire } from 'node:module';
import { readFileSync, writeFileSync } from 'node:fs';
const { Resvg } = createRequire(import.meta.url)(process.env.RESVG_MODULE);
const svg = readFileSync(new URL('lan.svg', import.meta.url));
for (const width of [16, 32, 64, 128, 256, 512, 1024]) {
  const png = new Resvg(svg, { fitTo: { mode: 'width', value: width } }).render().asPng();
  writeFileSync(`macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_${width}.png`, png);
  if (width === 256) writeFileSync('assets/lan.png', png);
}
