// The Editor's four banks, watched through every run that boots here.
// A bank must not be replaced while the stack holds a return into it,
// and the ticket's quick path must start on code that no directory walk
// has written over. Prints the swaps by bank and the least free stack.
import assert from 'node:assert/strict';
import { built, inBank, inEditor } from './built.mjs';

const TABLE = 216;                // the row directory's bytes
const isCall = op => op === 0xcd || (op & 0xc7) === 0xc4;

const seen = { swaps: [0, 0, 0, 0, 0], again: 0, free: Infinity, quick: 0 };
let used = false;
process.on('exit', () => {
  if (used) console.log(`Editor banks: swaps ${seen.swaps.slice(1).join(',')}, loads repeated ${seen.again}, quick paths ${seen.quick}, least free stack ${seen.free}`);
});

// The emulator reads the host's clock at each change of a display, to pace
// a screen that no check draws. A clock that stands still costs nothing.
const now = Date.now();
Date.now = () => now;

// Bank 2 as its file has it: the image at page 0 and the bytes the service
// loader adjusts, listed as the gap from each to the next.
function bank2() {
  const file = built('LIVEOV2.SVC'), size = file.readUInt16LE(6), fix = [];
  let at = 24;
  for (const gap of file.subarray(size, size + file.readUInt16LE(10))) {
    at += gap;
    if (gap < 255) fix.push(at);
  }
  return { image: file.subarray(0, size), fix };
}

/** Watch machine M. */
export function watchBanks(m) {
  const quick = inBank(2, 'SMFAST'), code = bank2(), common = inEditor('HDR'), active = inEditor('ACTIVE');
  const ram = m.cpu.hardware.memory, cpu = m.cpu.cpu, head = m.sym('SVCHEAD'), prior = m.mvWatch;
  const word = a => ram[a & 65535] | ram[a + 1 & 65535] << 8;
  let page = -1, ed = -1, gate, fetch, start, low, high, pending = 0;
  m.mvWatch = pc => {
    prior?.(pc);
    const t = ram[head] << 8;
    if (t !== page) {
      page = t;
      const name = String.fromCharCode(...ram.subarray(t + 17, t + 25));
      ed = name === 'LIVEED  ' ? t - common : /^LIVEOV\d /.test(name) ? t : -1;
      gate = ed + inEditor('GATE');
      fetch = ed + inEditor('FETCH');
      start = ed + quick;
      low = ed + inEditor('STACKLOW') & 65535;
      high = ed + inEditor('STACKTOP') & 65535;
    }
    if (ed < 0) return;
    const sp = cpu.sp;
    if (sp > low && sp <= high) {
      used = true;
      if (sp - low < seen.free) seen.free = sp - low;
    }
    if (pc === gate) {
      const from = ram[ed + active], to = ram[word(sp)];
      pending = 0;
      if (from === to) return;
      assert(to >= 1 && to <= 4, 'bank ' + to);
      seen.swaps[to]++;
      if (!from) return;
      for (let at = sp + 2; at < high; at += 2) {
        const back = word(at);
        assert(!(back >= ed + 35 && back < ed + common && isCall(ram[back - 3])),
          `bank ${from} replaced by ${to} with a return to ${(back - ed).toString(16)} on the stack`);
      }
    } else if (pc === fetch) {
      if (pending++) seen.again++;
    } else if (pc === start && ram[ed + active] === 2) {
      seen.quick++;
      const want = Buffer.from(code.image.subarray(quick, quick + TABLE));
      for (const p of code.fix) if (p >= quick && p < quick + TABLE) want[p - quick] = code.image[p] + (ed >> 8);
      assert.deepEqual(Buffer.from(ram.subarray(start, start + TABLE)), want, 'the quick path was written over');
    }
  };
  return m;
}
