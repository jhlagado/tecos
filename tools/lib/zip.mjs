// A zip archive with each file stored, not compressed, and a fixed date, so
// the same files always give the same bytes. Enough for a handful of small
// files: no ZIP64, no directories, names in ASCII.

const SIGNATURE = { local: 0x04034b50, central: 0x02014b50, end: 0x06054b50 };
const VERSION = 20; // 2.0: the version that reads stored files
const DOS_TIME = 0; // 00:00:00
const DOS_DATE = ((2026 - 1980) << 9) | (1 << 5) | 1; // 1 January 2026

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k += 1) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});

/** The CRC-32 a zip archive records for BYTES. */
export function crc32(bytes) {
  let c = 0xffffffff;
  for (const b of bytes) c = CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

/** A zip archive of FILES, each { name, bytes }, in the order given. */
export function zipStore(files) {
  const parts = [];
  const central = [];
  let offset = 0;
  for (const { name, bytes } of files) {
    if (!/^[\x21-\x7e]+$/.test(name)) throw new Error(`zip: name ${JSON.stringify(name)} is not plain ASCII`);
    const data = Uint8Array.from(bytes);
    const crc = crc32(data);
    const nameBytes = Buffer.from(name, "ascii");
    const local = Buffer.alloc(30);
    local.writeUInt32LE(SIGNATURE.local, 0);
    local.writeUInt16LE(VERSION, 4);
    local.writeUInt16LE(0, 6); // flags
    local.writeUInt16LE(0, 8); // stored
    local.writeUInt16LE(DOS_TIME, 10);
    local.writeUInt16LE(DOS_DATE, 12);
    local.writeUInt32LE(crc, 14);
    local.writeUInt32LE(data.length, 18); // compressed size
    local.writeUInt32LE(data.length, 22); // size
    local.writeUInt16LE(nameBytes.length, 26);
    local.writeUInt16LE(0, 28); // no extra field
    const entry = Buffer.alloc(46);
    entry.writeUInt32LE(SIGNATURE.central, 0);
    entry.writeUInt16LE(VERSION, 4); // made by
    entry.writeUInt16LE(VERSION, 6); // needed
    local.copy(entry, 8, 6, 30); // flags to the extra field's length
    entry.writeUInt16LE(0, 32); // no comment
    entry.writeUInt16LE(0, 34); // disk 0
    entry.writeUInt16LE(0, 36); // internal attributes
    entry.writeUInt32LE(0, 38); // external attributes
    entry.writeUInt32LE(offset, 42);
    parts.push(local, nameBytes, data);
    central.push(entry, nameBytes);
    offset += local.length + nameBytes.length + data.length;
  }
  const size = central.reduce((n, b) => n + b.length, 0);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(SIGNATURE.end, 0);
  end.writeUInt16LE(0, 4); // this disk
  end.writeUInt16LE(0, 6); // the directory's disk
  end.writeUInt16LE(files.length, 8);
  end.writeUInt16LE(files.length, 10);
  end.writeUInt32LE(size, 12);
  end.writeUInt32LE(offset, 16);
  end.writeUInt16LE(0, 20); // no comment
  return new Uint8Array(Buffer.concat([...parts, ...central, end]));
}

/** The files in ZIP, a stored archive as zipStore makes: [{ name, bytes, crc }]. */
export function unzipStore(zip) {
  const b = Buffer.from(zip);
  const endAt = b.length - 22;
  if (b.readUInt32LE(endAt) !== SIGNATURE.end) throw new Error("zip: no end record");
  const count = b.readUInt16LE(endAt + 10);
  let at = b.readUInt32LE(endAt + 16);
  const files = [];
  for (let i = 0; i < count; i += 1) {
    if (b.readUInt32LE(at) !== SIGNATURE.central) throw new Error("zip: bad directory entry");
    const method = b.readUInt16LE(at + 10);
    const crc = b.readUInt32LE(at + 16);
    const size = b.readUInt32LE(at + 24);
    const nameLength = b.readUInt16LE(at + 28);
    const extra = b.readUInt16LE(at + 30) + b.readUInt16LE(at + 32);
    const local = b.readUInt32LE(at + 42);
    const name = b.toString("ascii", at + 46, at + 46 + nameLength);
    if (method !== 0) throw new Error(`zip: ${name} is compressed`);
    const dataAt = local + 30 + b.readUInt16LE(local + 26) + b.readUInt16LE(local + 28);
    files.push({ name, crc, bytes: new Uint8Array(b.subarray(dataAt, dataAt + size)) });
    at += 46 + nameLength + extra;
  }
  return files;
}
