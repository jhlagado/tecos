// Assemble, check and pack the files of LIVE from src.
//
// TAS assembles every module. A service or bank runs at any page, so each
// is assembled at two origins a page apart: the bytes that differ are the
// high bytes to adjust when it loads.
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { assemble } from '../../tas/tools/tas.mjs';
import { symbols } from '../../tas/tools/dbg-sym.mjs';
import { packSvc, DHLEN } from '../../../tools/lib/svc.mjs';

const root = resolve(import.meta.dirname, '..');
const src = join(root, 'src'), examples = join(root, 'examples');

const WINDOW = 13;              // pages of the Editor's bank window
const SLOT = 66;                // pages for the largest child and its work
const FIRST = 0x7a, BASES = 18; // the pages the window may start at
const RECORD = 128;

const word = n => n & 65535;
const pages = n => Math.ceil(n / 256);

function check(name, tests) {
  for (const [what, ok] of Object.entries(tests)) if (!ok) throw Error(`${name}: ${what}`);
}

// CRC-16/XMODEM, as the Editor's bank loader computes it.
function crc(bytes) {
  let c = 0;
  for (const b of bytes) {
    c ^= b << 8;
    for (let i = 0; i < 8; i++) c = word((c << 1) ^ (c & 0x8000 ? 0x1021 : 0));
  }
  return c;
}

/** Every file of LIVE that goes on a card, by name, and each module's symbols. */
export async function live() {
  const work = mkdtempSync(join(tmpdir(), 'live-build-'));
  try {
    return await build(work);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
}

async function build(work) {
  const files = {}, maps = {};
  cpSync(src, work, { recursive: true });

  // FILE, whose source says ORG $0100, at ORIGIN: its bytes, symbols and debug file.
  async function at(file, origin, dir = src) {
    const text = readFileSync(join(dir, file), 'latin1');
    writeFileSync(join(work, file), origin === 256 ? text : text.replace(/^( +ORG +)\S+/m, `$1${origin}`), 'latin1');
    const r = await assemble({ dir: work, root: file, out: 'OUT.BIN' });
    if (r.code === 0xff00 || !r.bytes || !r.dbg) throw Error(file + ': ' + r.console.replace(/[|/\\ -]\x08/g, '').trim());
    const head = r.dbg.subarray(-RECORD), end = head[8] | head[9] << 8 || 65536;
    // TAS starts the file at 0100h when the origin is above it.
    const skip = r.bytes.length > end - origin ? origin - 256 : 0;
    return { bytes: Buffer.from(r.bytes.subarray(skip, skip + end - origin)), symbols: Object.fromEntries(symbols(r.dbg)), dbg: r.dbg };
  }

  // The image as it is at page 0, the places to adjust, and the symbols with
  // the header at 0100h.
  async function relocatable(name) {
    const low = await at(name + '.asm', 256), high = await at(name + '.asm', 512), fix = [];
    if (low.bytes.length !== high.bytes.length) throw Error(name + ': the length depends on the origin');
    low.bytes.forEach((b, i) => {
      if (b === high.bytes[i]) return;
      if ((b + 1 & 255) !== high.bytes[i]) throw Error(`${name}: byte ${i} cannot be relocated`);
      fix.push(i);
    });
    for (const i of fix) low.bytes[i]--;
    return { image: low.bytes, fix, s: low.symbols };
  }
  const pack = (image, fix, init, remove) => packSvc(image, { INIT: init, REMOVE: remove }, fix.map(i => i - DHLEN)).file;

  async function service(file, name) {
    const { image, fix, s } = await relocatable(name);
    files[file] = pack(image, fix, s.INIT, s.REMOVE);
    maps[name] = s;
    return { s, size: image.length + image.readUInt16LE(8) };
  }

  const below = (s, name) => word(s.HDR - s[name]); // bytes under the header

  {
    const { s } = await service('LIVE.SVC', 'live');
    check('live', { 'the session is 68 pages below LIVE': below(s, 'LIVEBASE') === 68 * 256 && s.LIVEEND === s.LIVEBASE + 256 });
  }
  {
    const { s, size } = await service('LIVEDBG.SVC', 'debug'), room = (SLOT - pages(size)) * 256;
    check('debug', {
      'the image and its work fit the slot': below(s, 'PROJBASE') <= room && below(s, 'PROJBASE') === s.PROJSIZE,
      'the session is below the slot': below(s, 'STOPEND') === room && s.SESSION === s.STOPEND - 512,
      'the find state is in order': s.HITS === s.CHOICE + 2 && s.PENDING === s.CHOICE + 3 && s.SKIPN === s.CHOICE + 4,
      'the session holds the arguments': s.SVCARENA === s.SARGS && s.SARGS === s.SESSION + 289 && s.EDITVIEW === s.SARGS + 164 && s.PICK === s.EDITVIEW + 5 && s.PICK < s.STOPEND,
      'the guest panel fits over the start routine': s.GUESTLCD === s.STARTIO && s.GUESTAT === s.GUESTLCD + 80 && s.CDLINE === s.GUESTAT + 1 && s.RUNEND <= s.OFFER,
      'the view history fits': s.HSN === s.RAWCOM && s.HSEND <= s.IOBEGIN && s.HSEND - s.HSN < 256,
      'the command stack is free at entry': s.CHECKRUN === s.ERRMODE + 1 && s.TDBSTK - s.CHECKRUN === 96 && s.LIVEINIT < s.CHECKRUN && s.TDBSTK === s.VAREND,
      'the work areas are apart': below(s, 'NAMEFCB') === s.ARTOP && below(s, 'MAPEND') >= s.ARTOP && below(s, 'SYMBUF') >= below(s, 'MAPEND') + 130,
      'the label values are below the map': s.VALS === s.STOPEND && below(s, 'VALS') >= below(s, 'MAPWORK') + 4096,
    });
  }
  for (const [file, name] of [['LIVEDSK.SVC', 'disk'], ['LIVESAV.SVC', 'save']]) {
    const { s, size } = await service(file, name);
    check(name, {
      'the image and its work fit the slot': pages(size) + pages(below(s, 'WKBASE')) <= SLOT,
      'the work ends at the header': s.WORKEND === s.HDR,
      ...(name === 'disk' && { 'the import tables end below the smallest slot': s.BATCHEND <= 0x6b00 }),
    });
  }

  // The Editor and its four banks are one program. Each bank has its own
  // stretch of WINDOW pages in it, and runs in the window below the common
  // part. So an address in a bank moves to the window, and one in the common
  // part, or in the work below it, keeps its place there.
  {
    const { image, fix, s } = await relocatable('editor');
    const starts = [1, 2, 3, 4].map(n => s['OV' + n] - 256), first = starts[0] / 256, end = s.EDEND - 256;
    check('editor', {
      'each bank has a window to itself': starts.every((x, i) => x === (first + i * WINDOW) * 256),
      'the image fits the slot': pages(end) + WINDOW <= 43,
      'the session is below the slot': below(s, 'SESSION') === 38 * 256,
    });
    const page = p => p >= first && p < first + 4 * WINDOW ? (p - first) % WINDOW : p + WINDOW & 255;
    const common = Buffer.from(image.subarray(0, end)), fixed = fix.filter(i => i < end);
    for (const i of fixed) common[i] = page(common[i]) - WINDOW;
    starts.forEach((start, n) => {
      const bank = Buffer.from(image.subarray(start, s[`OV${n + 1}X`] - 256));
      const inside = fix.filter(i => i >= start && i < start + bank.length).map(i => i - start);
      for (const i of inside) bank[i] = page(bank[i]);
      const units = (bank.length - 32) / 32;
      check('bank ' + (n + 1), { 'the length is in units of 32 bytes': Number.isInteger(units), 'it fits the window': bank.length <= WINDOW * 256 });
      // The loader checks a bank as it stands in memory: one CRC for each
      // page the window may start at.
      common[s.RECORDS - 256 + n] = units;
      for (let p = 0; p < BASES; p++) {
        const loaded = Buffer.from(bank);
        for (const i of inside) loaded[i] += FIRST + p;
        common.writeUInt16LE(crc(loaded.subarray(32)), s.CHECKS - 256 + (p * 4 + n) * 2);
      }
      bank.writeUInt16LE(WINDOW * 256 - bank.length, 8);
      files[`LIVEOV${n + 1}.SVC`] = pack(bank, inside, s[`OV${n + 1}I`] - start, s[`OV${n + 1}R`] - start);
    });
    common.writeUInt16LE(30 * 256 - common.length, 8);
    files['LIVEED.SVC'] = pack(common, fixed, s.INIT, s.REMOVE);
    maps.editor = s;
  }

  // LIVEX.COM is its loader, its body, then the address of each high byte
  // the loader adjusts, ended by a zero word.
  {
    const { image, fix, s } = await relocatable('livex');
    for (const i of fix) image[i]++;
    check('livex', { 'the body starts at 0200h': s.HDR === 512, 'the work is below the tables': s.WORKEND <= s.TBLBASE });
    const list = fix.filter(i => i >= 256).map(i => i + 256);
    files['LIVEX.COM'] = Buffer.concat([image, Buffer.from(Uint16Array.from([...list, 0]).buffer)]);
  }

  files['LIVE.HLP'] = (await at('help.asm', 256)).bytes;

  // The example, as TAS writes it on a card: a COM of whole records.
  const hello = await at('HELLO.ASM', 256, examples);
  files['HELLO.COM'] = Buffer.concat([hello.bytes, Buffer.alloc(-hello.bytes.length & RECORD - 1)]);
  files['HELLO.TBG'] = Buffer.from(hello.dbg);
  return { files, maps };
}
