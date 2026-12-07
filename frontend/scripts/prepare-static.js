const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

const frontendRoot = path.resolve(__dirname, "..");
const outputDirectory = path.join(frontendRoot, "dist");

fs.mkdirSync(outputDirectory, { recursive: true });

for (const fileName of [
  "index.html",
  "style.css",
  "favicon.ico",
  "manifest.webmanifest",
  "service-worker.js",
  "icon.svg"
]) {
  fs.copyFileSync(
    path.join(frontendRoot, fileName),
    path.join(outputDirectory, fileName)
  );
}

const iconDirectory = path.join(outputDirectory, "icons");
fs.mkdirSync(iconDirectory, { recursive: true });
writePngIcon(path.join(iconDirectory, "icon-192.png"), 192);
writePngIcon(path.join(iconDirectory, "icon-512.png"), 512);
writePngIcon(path.join(outputDirectory, "apple-touch-icon.png"), 180);

const shellAssets = [
  "index.html",
  "style.css",
  "bundle.js",
  "manifest.webmanifest",
  "favicon.ico",
  "icon.svg",
  "apple-touch-icon.png",
  "icons/icon-192.png",
  "icons/icon-512.png"
];
const cacheHash = crypto.createHash("sha256");
for (const fileName of shellAssets) {
  cacheHash.update(fileName);
  cacheHash.update(fs.readFileSync(path.join(outputDirectory, fileName)));
}

const serviceWorkerSource = fs.readFileSync(
  path.join(frontendRoot, "service-worker.js"),
  "utf8"
);
cacheHash.update(serviceWorkerSource);
const cacheName = `volunteer-app-shell-${cacheHash.digest("hex").slice(0, 12)}`;
const versionedServiceWorker = serviceWorkerSource.replace(
  /const SHELL_CACHE = "volunteer-app-shell-[^"]+";/,
  `const SHELL_CACHE = "${cacheName}";`
);
fs.writeFileSync(
  path.join(outputDirectory, "service-worker.js"),
  versionedServiceWorker
);

function writePngIcon(filePath, size) {
  const rowLength = size * 4 + 1;
  const pixels = Buffer.alloc(rowLength * size);
  const background = [37, 121, 107, 255];
  const white = [255, 255, 255, 255];
  const orange = [243, 164, 59, 255];
  const radius = size * 0.22;

  for (let y = 0; y < size; y++) {
    const rowStart = y * rowLength;
    for (let x = 0; x < size; x++) {
      const cornerX = x < radius ? radius : x >= size - radius ? size - radius : x;
      const cornerY = y < radius ? radius : y >= size - radius ? size - radius : y;
      const inRoundedSquare =
        Math.hypot(x - cornerX, y - cornerY) <= radius;
      const inRoof = pointInTriangle(
        x,
        y,
        size * 0.16,
        size * 0.45,
        size * 0.5,
        size * 0.17,
        size * 0.84,
        size * 0.45
      );
      const inHouse = x >= size * 0.27 && x <= size * 0.73
        && y >= size * 0.42 && y <= size * 0.82;
      const inDoor = x >= size * 0.42 && x <= size * 0.58
        && y >= size * 0.58 && y <= size * 0.82;
      const color = !inRoundedSquare
        ? [0, 0, 0, 0]
        : inDoor
          ? orange
          : inRoof || inHouse
            ? white
            : background;
      const pixelOffset = rowStart + 1 + x * 4;
      pixels.set(color, pixelOffset);
    }
  }

  const png = Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    pngChunk("IHDR", Buffer.from([
      size >>> 24, size >>> 16 & 255, size >>> 8 & 255, size & 255,
      size >>> 24, size >>> 16 & 255, size >>> 8 & 255, size & 255,
      8, 6, 0, 0, 0
    ])),
    pngChunk("IDAT", require("zlib").deflateSync(pixels)),
    pngChunk("IEND", Buffer.alloc(0))
  ]);
  fs.writeFileSync(filePath, png);
}

function pointInTriangle(px, py, ax, ay, bx, by, cx, cy) {
  const first = (px - bx) * (ay - by) - (ax - bx) * (py - by);
  const second = (px - cx) * (by - cy) - (bx - cx) * (py - cy);
  const third = (px - ax) * (cy - ay) - (cx - ax) * (py - ay);
  const hasNegative = first < 0 || second < 0 || third < 0;
  const hasPositive = first > 0 || second > 0 || third > 0;
  return !(hasNegative && hasPositive);
}

function pngChunk(type, data) {
  const typeBuffer = Buffer.from(type);
  const lengthBuffer = Buffer.alloc(4);
  lengthBuffer.writeUInt32BE(data.length);
  const crcBuffer = Buffer.alloc(4);
  crcBuffer.writeUInt32BE(crc32(Buffer.concat([typeBuffer, data])));
  return Buffer.concat([lengthBuffer, typeBuffer, data, crcBuffer]);
}

function crc32(buffer) {
  let crc = 0xffffffff;
  for (const byte of buffer) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit++) {
      crc = crc & 1 ? 0xedb88320 ^ (crc >>> 1) : crc >>> 1;
    }
  }
  return (crc ^ 0xffffffff) >>> 0;
}
