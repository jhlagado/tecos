// The hardware tests' test card (docs/hwtest.md): an image a tester writes to
// any SD card with balenaEtcher or Raspberry Pi Imager. T4 checks its blocks
// byte for byte; T5 writes only to a card that carries it.
//
// Block 0 is a partition table with one small FAT16 partition from block
// 2048, so a computer sees an ordinary drive named TECOS TEST, holding
// README.TXT, and does not offer to format it. Blocks 1 to 2047, the gap
// before the partition, each hold the test pattern for their number. The rest
// of the card is left as it was: only the image's own blocks are written.

const BLOCK = 512;
export const PATTERN_BLOCKS = 2047; // blocks 1 to 2047
export const PART_START = 2048;
export const PART_BLOCKS = 16384; // 8 MiB
export const PART_END = PART_START + PART_BLOCKS;
export const TAG = "TECOSTST";
const RESERVED = 1;
const FAT_COPIES = 2;
const FAT_BLOCKS = 32;
const ROOT_ENTRIES = 512;
const ROOT_BLOCKS = (ROOT_ENTRIES * 32) / BLOCK;
const CLUSTER_BLOCKS = 2;
const LABEL = "TECOS TEST "; // eleven characters
const VOLUME_ID = 0x7ec05157;
const DISK_ID = 0x7ec05157;
// A FAT date and time: 1 January 2026, 00:00.
const FAT_DATE = ((2026 - 1980) << 9) | (1 << 5) | 1;

const README = [
  "Tecos hardware test card",
  "",
  "This card was made for the Tecos hardware tests T4 and T5,",
  "run on a TEC-1G. The tests read fixed patterns stored on it",
  "before this drive, and T5 writes to the card's last block,",
  "after this drive, and puts it back.",
  "",
  "Do not format the card or store files on it while testing.",
  "To use it for something else afterwards, format it as usual.",
  "",
].join("\r\n");

/** The 512 bytes block N (1 to 2047) holds: TAG, N, N inverted, the pattern. */
export function patternBlock(n) {
  const block = new Uint8Array(BLOCK);
  const base = ((n & 0xff) + 59 * (n >> 8)) & 0xff;
  for (let i = 0; i < BLOCK; i += 1) block[i] = (((i & 0xff) ^ (i & 0x100 ? 0xa5 : 0)) + base) & 0xff;
  block.set(Buffer.from(TAG, "latin1"), 0);
  block[8] = n & 0xff;
  block[9] = n >> 8;
  block[10] = ~n & 0xff;
  block[11] = (~n >> 8) & 0xff;
  return block;
}

function mbr() {
  const b = Buffer.alloc(BLOCK);
  b.writeUInt32LE(DISK_ID, 440);
  const e = 446; // the first entry
  b[e] = 0x00; // not active
  b.set([0xfe, 0xff, 0xff], e + 1); // CHS: use the LBA fields
  b[e + 4] = 0x0e; // FAT16, LBA
  b.set([0xfe, 0xff, 0xff], e + 5);
  b.writeUInt32LE(PART_START, e + 8);
  b.writeUInt32LE(PART_BLOCKS, e + 12);
  b[510] = 0x55;
  b[511] = 0xaa;
  return b;
}

function bootSector() {
  const b = Buffer.alloc(BLOCK);
  b.set([0xeb, 0x3c, 0x90], 0); // a jump, as DOS expects
  b.write("TECOS1.0", 3, "latin1");
  b.writeUInt16LE(BLOCK, 11);
  b[13] = CLUSTER_BLOCKS;
  b.writeUInt16LE(RESERVED, 14);
  b[16] = FAT_COPIES;
  b.writeUInt16LE(ROOT_ENTRIES, 17);
  b.writeUInt16LE(PART_BLOCKS, 19); // fits in 16 bits
  b[21] = 0xf8; // a fixed disk
  b.writeUInt16LE(FAT_BLOCKS, 22);
  b.writeUInt16LE(63, 24); // sectors a track
  b.writeUInt16LE(255, 26); // heads
  b.writeUInt32LE(PART_START, 28); // blocks before the partition
  b.writeUInt32LE(0, 32);
  b[36] = 0x80; // drive
  b[38] = 0x29; // the extended fields follow
  b.writeUInt32LE(VOLUME_ID, 39);
  b.write(LABEL, 43, "latin1");
  b.write("FAT16   ", 54, "latin1");
  b[510] = 0x55;
  b[511] = 0xaa;
  return b;
}

function dirEntry(name, attr, cluster, size) {
  const e = Buffer.alloc(32);
  e.write(name, 0, "latin1");
  e[11] = attr;
  e.writeUInt16LE(0, 14); // time
  e.writeUInt16LE(FAT_DATE, 16); // created
  e.writeUInt16LE(FAT_DATE, 18); // accessed
  e.writeUInt16LE(0, 22);
  e.writeUInt16LE(FAT_DATE, 24); // written
  e.writeUInt16LE(cluster, 26);
  e.writeUInt32LE(size, 28);
  return e;
}

/** The test card image: the partition table, the patterns and the drive's start. */
export function testCardImage() {
  const text = Buffer.from(README, "latin1");
  const clusters = Math.ceil(text.length / (CLUSTER_BLOCKS * BLOCK));
  const fatAt = PART_START + RESERVED;
  const rootAt = fatAt + FAT_COPIES * FAT_BLOCKS;
  const dataAt = rootAt + ROOT_BLOCKS;
  const image = new Uint8Array((dataAt + clusters * CLUSTER_BLOCKS) * BLOCK);
  const put = (block, bytes, offset = 0) => image.set(bytes, block * BLOCK + offset);
  put(0, mbr());
  for (let n = 1; n <= PATTERN_BLOCKS; n += 1) put(n, patternBlock(n));
  put(PART_START, bootSector());
  // The FAT: the media byte, end of chain, then README.TXT's chain.
  const fat = Buffer.alloc(FAT_BLOCKS * BLOCK);
  fat.writeUInt16LE(0xfff8, 0);
  fat.writeUInt16LE(0xffff, 2);
  for (let c = 0; c < clusters; c += 1) fat.writeUInt16LE(c === clusters - 1 ? 0xffff : 3 + c, 4 + 2 * c);
  for (let copy = 0; copy < FAT_COPIES; copy += 1) put(fatAt + copy * FAT_BLOCKS, fat);
  put(rootAt, dirEntry(LABEL, 0x08, 0, 0));
  put(rootAt, dirEntry("README  TXT", 0x01, 2, text.length), 32); // read-only
  put(dataAt, text);
  return image;
}
