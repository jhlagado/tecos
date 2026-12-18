import { DHLEN, FORMAT, hasExecRecord } from './svc-format.mjs';

const RECORD = 128;
const word = (bytes, at) => bytes[at] | bytes[at + 1] << 8;
const put = (bytes, at, value) => {
  bytes[at] = value & 255;
  bytes[at + 1] = value >> 8;
};
const reject = message => { throw new Error(message); };
const address = (value, max = 65535) => Number.isInteger(value) && value >= 0 && value <= max;

/** Sequential BDOS-like record input: 0 success, 1 EOF, other status error.
 * Supply physical records, including disk padding. Short records are errors.
 */
export function recordReader(bytes) {
  let offset = 0;
  return target => {
    if (target.length !== RECORD) reject('DMA must be 128 bytes');
    if (offset === bytes.length) return 1;
    if (offset + RECORD > bytes.length) return 2;
    target.set(bytes.subarray(offset, offset + RECORD));
    offset += RECORD;
    return 0;
  };
}

/** Host allocation and transfer model. No callbacks or CPU execution.
 * protectedEnd is the exclusive upper bound of the live TPA image, stack
 * and workspace. The caller must include every live byte in that bound.
 */
export class DirectServiceLoader {
  constructor({ memory = new Uint8Array(65536), ceiling, protectedEnd,
    floor = 0x7a00, bentry, registryHead = 0, records = [],
    stackRoom = [8, 12, 12], rst7Busy = false }) {
    if (!(memory instanceof Uint8Array) || memory.length !== 65536 ||
        !address(ceiling) || !address(protectedEnd, 65536) ||
        !address(floor) || floor % 256 || floor > ceiling ||
        !address(bentry) || !address(registryHead) ||
        stackRoom.length !== 3 || stackRoom.some(n => !address(n, 255))) {
      reject('invalid model configuration');
    }
    this.memory = memory;
    this.ceiling = ceiling;
    this.protectedEnd = protectedEnd;
    this.floor = floor;
    this.bentry = bentry;
    this.registryHead = registryHead;
    this.records = records.map(record => ({ ...record }));
    this.stackRoom = [...stackRoom];
    this.rst7Busy = rst7Busy;
    this.owners = [];
  }

  load(readRecord) {
    const scratch = new Uint8Array(RECORD);
    let offset = 0, cached = -1;
    const io = { scratchRecords: 0, directRecords: 0, imageBytes: 0 };
    const read = (target, direct = false) => {
      const status = readRecord(target);
      if (status !== 0) reject(status === 1 ? 'truncated service' : `record read error ${status}`);
      if (direct) io.directRecords += 1;
      else io.scratchRecords += 1;
    };
    const cache = () => {
      const record = Math.floor(offset / RECORD);
      if (record !== cached) {
        read(scratch);
        cached = record;
      }
    };
    const byte = () => {
      cache();
      return scratch[offset++ % RECORD];
    };
    cache();
    if (scratch[0] !== 0x44 || scratch[1] !== FORMAT) reject('wrong magic or format');
    const image = word(scratch, 6), extra = word(scratch, 8);
    const relocations = word(scratch, 10), dependencies = scratch[2];
    const flags = scratch[3];
    const inside = value => value >= DHLEN && value < image;
    if (!inside(word(scratch, 4)) || !inside(word(scratch, 15))) reject('invalid INIT or REMOVE');
    if (flags & 0x7e || (flags & 0x80 && this.rst7Busy)) reject('restart claim refused');
    const room = this.stackRoom.map((n, i) => n - scratch[12 + i]);
    if (room.some(n => n < 0)) reject('stack allowance exceeded');
    const total = image + extra;
    if (total > 65535) reject('image plus extra overflows');
    const pages = Math.ceil(total / 256);
    const upper = Math.floor(this.ceiling / 256) * 256;
    const base = upper - pages * 256;
    if (base < this.floor) reject('below service floor');
    if (base < this.protectedEnd) reject('overlaps protected memory');
    const name = Buffer.from(scratch.subarray(17, 25)).toString('latin1');

    // Only complete image records use final memory as DMA. Mixed records
    // stay in scratch, including the image tail and its metadata suffix.
    while (offset < image) {
      if (offset % RECORD === 0 && Math.floor(offset / RECORD) !== cached && image - offset >= RECORD) {
        read(this.memory.subarray(base + offset, base + offset + RECORD), true);
        offset += RECORD;
        io.imageBytes += RECORD;
      } else {
        this.memory[base + offset] = byte();
        io.imageBytes += 1;
      }
    }
    const resident = this.memory.subarray(base, base + image);
    if (hasExecRecord(resident) && (image < DHLEN + 6 || !inside(word(resident, DHLEN + 4)))) {
      reject('invalid execution entry');
    }
    for (let i = 0; i < dependencies; i += 1) {
      const version = byte();
      let dependency = '';
      for (let j = 0; j < 8; j += 1) dependency += String.fromCharCode(byte());
      if (!this.records.some(record => record.name.padEnd(8) === dependency && record.version >= version)) {
        reject(`missing dependency ${dependency.trimEnd()} version ${version}`);
      }
    }
    let patch = DHLEN - 1;
    for (let i = 0; i < relocations; i += 1) {
      const gap = byte();
      patch += gap;
      if (patch >= image) reject('relocation outside image');
      if (gap !== 255) resident[patch] = (resident[patch] + base / 256) & 255;
    }

    // Match the resident header at the ROM's pre-INIT boundary. Committing
    // this host owner does not establish successful target initialisation.
    resident[0] = 0xc3;
    put(resident, 1, this.bentry);
    put(resident, 6, this.registryHead);
    resident[8] = (this.owners.at(-1)?.base ?? 0) / 256;
    resident.set(room, 12);
    const owner = { name, base, upper, image, extra, pages,
      pageWaste: pages * 256 - total, ceilingSlack: this.ceiling - upper,
      previousCeiling: this.ceiling, previousRoom: [...this.stackRoom],
      previousRst7Busy: this.rst7Busy, removable: Boolean(flags & 1), io };
    this.owners.push(owner);
    this.ceiling = base;
    this.stackRoom = room;
    this.rst7Busy ||= Boolean(flags & 0x80);
    return { ...owner, remainingTpa: base - 0x100,
      freeAboveProtected: base - this.protectedEnd, scratchBytes: RECORD };
  }

  /** LIFO allocation release only; REMOVE, hooks and registry are deferred. */
  unload(base = this.owners.at(-1)?.base) {
    const owner = this.owners.at(-1);
    if (!owner || owner.base !== base || this.ceiling !== base || !owner.removable) reject('unload refused');
    this.owners.pop();
    this.ceiling = owner.previousCeiling;
    this.stackRoom = owner.previousRoom;
    this.rst7Busy = owner.previousRst7Busy;
    return owner;
  }
}
