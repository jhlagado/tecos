// The documented Z80 instructions as one table, and bytes to text from it:
// Zilog operands with RST, IM and bit numbers in decimal and index
// displacements in signed decimal. With tas set, the text is as TAS reads it.

export const Field = Object.freeze({ word: 1, relative: 2, byte: 3, displacement: 4 });

const R = ['B', 'C', 'D', 'E', 'H', 'L', '(HL)', 'A'];
const RP = ['BC', 'DE', 'HL', 'SP'];
const RP2 = ['BC', 'DE', 'HL', 'AF'];
const CC = ['NZ', 'Z', 'NC', 'C', 'PO', 'PE', 'P', 'M'];
const ALU = ['ADD A,', 'ADC A,', 'SUB ', 'SBC A,', 'AND ', 'XOR ', 'OR ', 'CP '];
const ROT = ['RLC', 'RRC', 'RL', 'RR', 'SLA', 'SRA', null, 'SRL'];
const BLOCK = [['LDI', 'CPI', 'INI', 'OUTI'], ['LDD', 'CPD', 'IND', 'OUTD'],
  ['LDIR', 'CPIR', 'INIR', 'OTIR'], ['LDDR', 'CPDR', 'INDR', 'OTDR']];

function unprefixed() {
  const list = [];
  const add = (op, text) => list.push({ prefix: [], op, text });
  for (let op = 0; op < 256; op++) {
    const x = op >> 6; const y = (op >> 3) & 7; const z = op & 7; const p = y >> 1; const q = y & 1;
    if (x === 0) {
      if (z === 0) add(op, ['NOP', "EX AF,AF'", 'DJNZ e', 'JR e', 'JR NZ,e', 'JR Z,e', 'JR NC,e', 'JR C,e'][y]);
      if (z === 1) add(op, q ? `ADD HL,${RP[p]}` : `LD ${RP[p]},nn`);
      if (z === 2) add(op, q ? ['LD A,(BC)', 'LD A,(DE)', 'LD HL,(nn)', 'LD A,(nn)'][p] : ['LD (BC),A', 'LD (DE),A', 'LD (nn),HL', 'LD (nn),A'][p]);
      if (z === 3) add(op, `${q ? 'DEC' : 'INC'} ${RP[p]}`);
      if (z === 4) add(op, `INC ${R[y]}`);
      if (z === 5) add(op, `DEC ${R[y]}`);
      if (z === 6) add(op, `LD ${R[y]},n`);
      if (z === 7) add(op, ['RLCA', 'RRCA', 'RLA', 'RRA', 'DAA', 'CPL', 'SCF', 'CCF'][y]);
    } else if (x === 1) {
      add(op, y === 6 && z === 6 ? 'HALT' : `LD ${R[y]},${R[z]}`);
    } else if (x === 2) {
      add(op, `${ALU[y]}${R[z]}`);
    } else {
      if (z === 0) add(op, `RET ${CC[y]}`);
      if (z === 1) add(op, q ? ['RET', 'EXX', 'JP (HL)', 'LD SP,HL'][p] : `POP ${RP2[p]}`);
      if (z === 2) add(op, `JP ${CC[y]},nn`);
      if (z === 3 && y !== 1) add(op, ['JP nn', null, 'OUT (p),A', 'IN A,(p)', 'EX (SP),HL', 'EX DE,HL', 'DI', 'EI'][y]);
      if (z === 4) add(op, `CALL ${CC[y]},nn`);
      if (z === 5 && !q) add(op, `PUSH ${RP2[p]}`);
      if (z === 5 && q && p === 0) add(op, 'CALL nn');
      if (z === 6) add(op, `${ALU[y]}n`);
      if (z === 7) add(op, `RST ${y * 8}`);
    }
  }
  return list;
}

function prefixed() {
  const list = [];
  for (let op = 0; op < 256; op++) {
    const x = op >> 6; const y = (op >> 3) & 7; const z = op & 7;
    const text = x === 0 ? ROT[y] && `${ROT[y]} ${R[z]}` : `${['', 'BIT', 'RES', 'SET'][x]} ${y},${R[z]}`;
    if (text) list.push({ prefix: [0xcb], op, text });
  }
  for (let op = 0x40; op < 0xc0; op++) {
    const x = op >> 6; const y = (op >> 3) & 7; const z = op & 7; const p = y >> 1; const q = y & 1;
    let text = null;
    if (x === 1) {
      if (z === 0 && y !== 6) text = `IN ${R[y]},(C)`;
      if (z === 1 && y !== 6) text = `OUT (C),${R[y]}`;
      if (z === 2) text = `${q ? 'ADC' : 'SBC'} HL,${RP[p]}`;
      // ED 63 and ED 6B repeat 22h and 2Ah; TAS gives the short forms.
      if (z === 3 && p !== 2) text = q ? `LD ${RP[p]},(nn)` : `LD (nn),${RP[p]}`;
      if (z === 4 && y === 0) text = 'NEG';
      if (z === 5 && y < 2) text = ['RETN', 'RETI'][y];
      if (z === 6 && [0, 2, 3].includes(y)) text = `IM ${[0, null, 1, 2][y]}`;
      if (z === 7 && y < 6) text = ['LD I,A', 'LD R,A', 'LD A,I', 'LD A,R', 'RRD', 'RLD'][y];
    } else if (x === 2 && z < 4 && y >= 4) {
      text = BLOCK[y - 4][z];
    }
    if (text) list.push({ prefix: [0xed], op, text });
  }
  return list;
}

// IX and IY forms of the documented HL and (HL) instructions.
function indexed(base) {
  const list = [];
  for (const [prefix, reg] of [[0xdd, 'IX'], [0xfd, 'IY']]) {
    for (const { prefix: p, op, text } of base) {
      if (p.length) continue;
      if (text === 'EX DE,HL') continue;
      if (/\(HL\)/.test(text)) {
        // LD H,(HL) keeps H as H, so only the (HL) changes; JP (HL) has no d.
        if (text === 'JP (HL)') list.push({ prefix: [prefix], op, text: `JP (${reg})` });
        else list.push({ prefix: [prefix], op, text: text.replace('(HL)', `(${reg}+d)`) });
      } else if (/\bHL\b/.test(text)) {
        list.push({ prefix: [prefix], op, text: text.replace(/\bHL\b/g, reg) });
      }
    }
    for (let op = 0; op < 256; op++) {
      const x = op >> 6; const y = (op >> 3) & 7; const z = op & 7;
      if (z !== 6) continue;
      const text = x === 0 ? ROT[y] && `${ROT[y]} (${reg}+d)` : `${['', 'BIT', 'RES', 'SET'][x]} ${y},(${reg}+d)`;
      if (text) list.push({ prefix: [prefix, 0xcb], op, text, displacementFirst: true });
    }
  }
  return list;
}

function slots(text) {
  return text.split(/[ ,]/).flatMap(part => {
    const m = part.match(/^\(?(?:I[XY]\+)?(nn|n|e|d|p)\)?$/);
    return m ? [m[1]] : [];
  });
}

function layout(form) {
  // Byte order: prefixes, opcode, then operands; DD CB d op puts d first.
  const names = slots(form.text);
  const fields = [];
  let at = form.prefix.length + 1;
  if (form.displacementFirst) {
    fields.push({ slot: 'd', offset: form.prefix.length });
    return { ...form, length: form.prefix.length + 2, fields, opAt: form.prefix.length + 1 };
  }
  for (const slot of names) {
    fields.push({ slot, offset: at });
    at += slot === 'nn' ? 2 : 1;
  }
  return { ...form, length: at, fields, opAt: form.prefix.length };
}

const BASE = unprefixed();
export const FORMS = [...BASE, ...prefixed(), ...indexed(BASE)].map(layout);

export const hex = (value, digits, tas = false) => `${tas ? '$' : ''}${value.toString(16).toUpperCase().padStart(digits, '0')}`;
const signed = value => (value < 0 ? `-${-value}` : `+${value}`);
// A target as its distance from the instruction.
const distance = n => (n === 0 ? '$' : `$${signed(n)}`);
// JP and CALL show a near target as a distance; JR reaches -126 to +129.
const near = n => n >= -126 && n <= 129;

// The form at the start of BYTES, or undefined for a sequence TAS cannot write.
const lookup = new Map();
for (const form of FORMS) {
  lookup.set(form.prefix.length === 2 ? `${form.prefix.join(',')},cb:${form.op}` : [...form.prefix, form.op].join(','), form);
}

export function decode(bytes, at = 0) {
  const b0 = bytes[at];
  let form;
  if (b0 === 0xdd || b0 === 0xfd) {
    if (bytes[at + 1] === 0xcb) form = lookup.get(`${b0},203,cb:${bytes[at + 3]}`);
    else form = lookup.get(`${b0},${bytes[at + 1]}`);
  } else if (b0 === 0xcb || b0 === 0xed) {
    form = lookup.get(`${b0},${bytes[at + 1]}`);
  } else {
    form = lookup.get(`${b0}`);
  }
  if (!form || at + form.length > bytes.length) return undefined;
  return form;
}

// One line's text. NAMES maps a reference's field offset to the name it shows;
// ADDRESS is where the line's first byte sits. With DECIMAL set, a DB or DW
// line's numbers are in decimal, unsigned and without leading zeros. With
// ABSOLUTE, a jump to no name gives its target in hex, never a distance.
export function disassemble(bytes, { address = 0, names = new Map(), kind = 0, tas = false, decimal = false, absolute = false } = {}) {
  const datum = (n, digits) => (decimal ? String(n) : hex(n, digits, tas));
  if (kind === 5) {
    if (!tas && bytes.every(b => b >= 32 && b < 127 && b !== 34))
      return 'DB "' + String.fromCharCode(...bytes) + '"';
    kind = 1;
  }
  if (kind === 1) return `DB ${[...bytes].map((b, i) => names.get(i) ?? datum(b, 2)).join(',')}`;
  if (kind === 2) {
    const words = [];
    for (let i = 0; i < bytes.length; i += 2) words.push(names.get(i) ?? datum(bytes[i] | (bytes[i + 1] << 8), 4));
    return `DW ${words.join(',')}`;
  }
  const form = decode(bytes);
  if (!form || form.length !== bytes.length) return `DB ${[...bytes].map(b => hex(b, 2, tas)).join(',')}`;
  const flow = /^(JP|CALL) /.test(form.text);
  let text = form.text;
  for (const { slot, offset } of form.fields) {
    const name = names.get(offset);
    let shown;
    if (slot === 'nn') {
      const word = bytes[offset] | (bytes[offset + 1] << 8);
      const n = ((word - address + 0x8000) & 0xffff) - 0x8000;
      shown = name ?? (flow && near(n) && !absolute ? distance(n) : hex(word, 4, tas));
    } else if (slot === 'e') {
      const n = offset + 1 + ((bytes[offset] << 24) >> 24);
      shown = name ?? (absolute ? hex((address + n) & 0xffff, 4, tas) : distance(n));
    }
    else if (slot === 'd') shown = name ? `+${name}` : signed((bytes[offset] << 24) >> 24);
    else shown = name ?? hex(bytes[offset], 2, tas);
    text = text.replace(slot === 'd' ? /\+d\b/ : new RegExp(`\\b${slot}\\b`), shown);
  }
  return text;
}
