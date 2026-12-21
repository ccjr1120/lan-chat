// CANVAS_MODULE=/path/to/@napi-rs/canvas (0.1.80) node tool/mascot/render_icons.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { deflateSync } from 'node:zlib';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const modulePath = process.env.CANVAS_MODULE;
if (!modulePath) {
  console.error('CANVAS_MODULE is required (path to @napi-rs/canvas).');
  process.exit(1);
}
const { createCanvas, loadImage } = createRequire(import.meta.url)(resolve(modulePath));

const portrait = await loadImage(join(ROOT, 'tool/portrait.png'));

// ---------------------------------------------------------------- PNG 编码
const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([len, body, crc]);
}

// rgba：canvas getImageData 的非预乘 RGBA；alpha=false 时输出 RGB（color type 2）。
function encodePng(width, height, rgba, alpha) {
  const channels = alpha ? 4 : 3;
  const raw = Buffer.alloc((width * channels + 1) * height);
  let o = 0;
  for (let y = 0; y < height; y++) {
    raw[o++] = 0;
    for (let x = 0; x < width; x++) {
      const i = (y * width + x) * 4;
      raw[o++] = rgba[i];
      raw[o++] = rgba[i + 1];
      raw[o++] = rgba[i + 2];
      if (alpha) raw[o++] = rgba[i + 3];
    }
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = alpha ? 6 : 2;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

function render(px, kind) {
  const ctx = createCanvas(px, px).getContext('2d');
  const inset = kind === 'mac' ? Math.round(px * .1) : 0;
  const side = px - 2 * inset;
  if (kind !== 'full') {
    ctx.roundRect(inset, inset, side, side, side * .22);
    ctx.clip();
  }
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(portrait, inset, inset, side, side);
  const { data } = ctx.getImageData(0, 0, px, px);
  return encodePng(px, px, data, kind !== 'full');
}

function write(rel, px, kind) {
  writeFileSync(join(ROOT, rel), render(px, kind));
  console.log('wrote', rel, `${px}x${px}`);
}

for (const px of [16, 32, 64, 128, 256, 512, 1024]) {
  write(`macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_${px}.png`, px, 'mac');
}
write('assets/lan.png', 256, 'plate');
const page = join(ROOT, 'assets/web/index.html');
const favicon = render(80, 'plate').toString('base64');
writeFileSync(page, readFileSync(page, 'utf8').replace(
  /(<link id="favicon"[^>]*base64,)[^"]+/, (_, prefix) => prefix + favicon));

// Android
for (const [dir, px] of [['mdpi', 48], ['hdpi', 72], ['xhdpi', 96], ['xxhdpi', 144], ['xxxhdpi', 192]]) {
  write(`android/app/src/main/res/mipmap-${dir}/ic_launcher.png`, px, 'plate');
}

// iOS：按 Contents.json 计算像素尺寸。
const iosDir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
const iosImages = JSON.parse(readFileSync(join(ROOT, iosDir, 'Contents.json'), 'utf8')).images;
const iosDone = new Set();
for (const image of iosImages) {
  if (!image.filename || iosDone.has(image.filename)) continue;
  iosDone.add(image.filename);
  const px = Math.round(parseFloat(image.size) * parseFloat(image.scale));
  write(`${iosDir}/${image.filename}`, px, 'full');
}

// Windows：多尺寸 PNG 封装为 ICO（Vista+ 支持 PNG 条目），与 Android 同为圆角底板、透明背景。
function encodeIco(pngs) {
  const header = Buffer.alloc(6);
  header.writeUInt16LE(0, 0);
  header.writeUInt16LE(1, 2);
  header.writeUInt16LE(pngs.length, 4);
  const entries = [];
  let offset = 6 + 16 * pngs.length;
  for (const { px, png } of pngs) {
    const e = Buffer.alloc(16);
    e[0] = px >= 256 ? 0 : px;
    e[1] = px >= 256 ? 0 : px;
    e.writeUInt16LE(1, 4);
    e.writeUInt16LE(32, 6);
    e.writeUInt32LE(png.length, 8);
    e.writeUInt32LE(offset, 12);
    offset += png.length;
    entries.push(e);
  }
  return Buffer.concat([header, ...entries, ...pngs.map((p) => p.png)]);
}
const winIcon = 'windows/runner/resources/app_icon.ico';
const winSizes = [16, 24, 32, 48, 64, 128, 256];
writeFileSync(join(ROOT, winIcon), encodeIco(winSizes.map((px) => ({ px, png: render(px, 'plate') }))));
console.log('wrote', winIcon, winSizes.join('/'));
