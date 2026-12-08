// A gzipped tar archive (.tar.gz) in the POSIX ustar format, with every file
// in one folder, a fixed date, and owner and group 0, so the same files give
// the same archive. Enough for a handful of small files: names in ASCII, no
// links.

import { gunzipSync, gzipSync } from "node:zlib";

const BLOCK = 512;
const RECORD = 20 * BLOCK; // tar's usual record: the archive is a whole number
const MTIME = Date.UTC(2026, 0, 1) / 1000; // 1 January 2026
const GZIP_OS = 9; // the header's operating system byte
const GZIP_UNIX = 3; // one value on every host, Unix's

const octal = (n, width) => n.toString(8).padStart(width - 1, "0") + "\0";

function header(name, size, type) {
  if (!/^[\x21-\x7e]+$/.test(name) || name.length > 99) throw new Error(`tar: name ${JSON.stringify(name)} will not do`);
  const h = Buffer.alloc(BLOCK);
  h.write(name, 0, "ascii");
  h.write(octal(type === "5" ? 0o755 : 0o644, 8), 100, "ascii");
  h.write(octal(0, 8), 108, "ascii"); // owner
  h.write(octal(0, 8), 116, "ascii"); // group
  h.write(octal(size, 12), 124, "ascii");
  h.write(octal(MTIME, 12), 136, "ascii");
  h.fill(0x20, 148, 156); // the checksum, as spaces while it is summed
  h.write(type, 156, "ascii");
  h.write("ustar\0", 257, "ascii");
  h.write("00", 263, "ascii");
  const sum = h.reduce((a, b) => a + b, 0);
  h.write(octal(sum, 7) + " ", 148, "ascii");
  return h;
}

/** A .tar.gz of FILES, each { name, bytes }, in the order given, in folder DIR. */
export function tarGz(files, dir) {
  const parts = [header(`${dir}/`, 0, "5")];
  for (const { name, bytes } of files) {
    const data = Buffer.from(bytes);
    parts.push(header(`${dir}/${name}`, data.length, "0"), data, Buffer.alloc((BLOCK - (data.length % BLOCK)) % BLOCK));
  }
  parts.push(Buffer.alloc(2 * BLOCK)); // the end
  const length = parts.reduce((n, b) => n + b.length, 0);
  parts.push(Buffer.alloc((RECORD - (length % RECORD)) % RECORD));
  const gz = gzipSync(Buffer.concat(parts), { level: 9 });
  gz[GZIP_OS] = GZIP_UNIX;
  return new Uint8Array(gz);
}

/** The entries in a .tar.gz as tarGz makes: [{ name, type, bytes }]. */
export function untarGz(archive) {
  const tar = gunzipSync(archive);
  const entries = [];
  for (let at = 0; at + BLOCK <= tar.length; ) {
    const h = tar.subarray(at, at + BLOCK);
    if (h.every((b) => b === 0)) break;
    const name = h.toString("ascii", 0, 100).replace(/\0.*$/s, "");
    const size = parseInt(h.toString("ascii", 124, 136).replace(/\0.*$/s, ""), 8);
    const type = String.fromCharCode(h[156]);
    const sum = parseInt(h.toString("ascii", 148, 156), 8);
    const blank = Buffer.from(h);
    blank.fill(0x20, 148, 156);
    if (sum !== blank.reduce((a, b) => a + b, 0)) throw new Error(`tar: ${name}'s checksum is wrong`);
    entries.push({ name, type, bytes: new Uint8Array(tar.subarray(at + BLOCK, at + BLOCK + size)) });
    at += BLOCK + Math.ceil(size / BLOCK) * BLOCK;
  }
  return entries;
}
