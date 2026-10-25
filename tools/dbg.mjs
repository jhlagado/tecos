// Read a NAME.DBG file, format version 1, as docs/format.md defines it.

export const RADIX40 = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_";
export const REGION_KINDS = ["code", "bytes", "words", "text"];
export const COMMENT_KINDS = ["line", "end", "nobytes"];
export const HINT_FORMS = [null, "name", "name+addend", "literal"];

const word = (b, i) => b[i] | (b[i + 1] << 8);

/** The name in a six-byte packed key, with "." for a private name. */
export function unpackName(key) {
  const first = word(key, 0);
  const second = word(key, 2);
  const third = key[4] | ((key[5] & 0x07) << 8);
  const t = (v) => [Math.floor(v / 1600), Math.floor(v / 40) % 40, v % 40];
  const codes = [...t(first), ...t(second), Math.floor(third / 40), third % 40];
  const name = codes.map((c) => RADIX40[c] ?? "?").join("").trimEnd();
  return (key[5] & 0x80) ? `.${name}` : name;
}

/** Pack a name (without a leading period) as Atom does; private sets $80. */
export function packName(name, { isPrivate = false } = {}) {
  const codes = [...name.toUpperCase()].map((ch) => RADIX40.indexOf(ch));
  if (codes.length < 1 || codes.length > 8 || codes.some((c) => c < 1)) throw new Error(`bad name ${name}`);
  const w = [];
  for (let o = 0; o < 6; o += 3) w.push((codes[o] ?? 0) * 1600 + (codes[o + 1] ?? 0) * 40 + (codes[o + 2] ?? 0));
  w.push((codes[6] ?? 0) * 40 + (codes[7] ?? 0));
  const key = [w[0] & 255, w[0] >> 8, w[1] & 255, w[1] >> 8, w[2] & 255, (w[2] >> 8) | (isPrivate ? 0x80 : 0)];
  return Uint8Array.from(key);
}

/** The writer's name hash: h = h*33 + byte from 5381, byte 5 masked to $87. */
export function nameHash(key) {
  let h = 5381;
  for (let i = 0; i < 6; i += 1) h = (h * 33 + (i === 5 ? key[i] & 0x87 : key[i])) & 0xffff;
  return h;
}

function symbol(bytes, at, scope) {
  const key = bytes.subarray(at, at + 6);
  const flags = bytes[at + 5];
  return {
    name: unpackName(key),
    value: word(bytes, at + 6),
    hash: nameHash(key),
    private: (flags & 0x80) !== 0,
    label: (flags & 0x10) !== 0,
    alias: (flags & 0x08) !== 0,
    signed: (flags & 0x20) !== 0,
    defined: (flags & 0x40) !== 0,
    scope,
  };
}

/** Parse a whole NAME.DBG. Throws on any malformed byte. */
export function parseDbg(file) {
  const bytes = file instanceof Uint8Array ? file : new Uint8Array(file);
  if (bytes.length < 128 || bytes.length % 128) throw new Error(`length ${bytes.length} is not whole records`);
  const h = bytes.subarray(bytes.length - 128);
  const sig = String.fromCharCode(...h.subarray(0, 4));
  if (sig !== "TDBG") throw new Error(`signature ${JSON.stringify(sig)}`);
  if (h[4] !== 1) throw new Error(`version ${h[4]}`);
  const w = (i) => word(h, 6 + 2 * i);
  const header = {
    version: h[4],
    flags: h[5],
    origin: w(0),
    end: w(1),
    sum: w(2),
    globalsRecord: w(3),
    globals: w(4),
    regions: w(6),
    hints: w(7),
    comments: w(8),
  };
  const out = { header, regions: [], hints: [], comments: [], groups: [], parts: [], partLengths: [], globals: [], entries: 0 };
  let p = 0;
  let last = 0;
  const end = header.globalsRecord * 128;
  let ended = false;
  while (p < end) {
    const b = bytes[p++];
    if (b === 0xfe) {
      const tag = bytes[p++];
      if (tag === 0x20) {
        const count = word(bytes, p);
        p += 2;
        const records = [];
        for (let i = 0; i < count; i += 1) records.push(symbol(bytes, p + 8 * i, "private"));
        p += 8 * count;
        out.groups.push({ offset: p, records });
      } else if (tag === 0x50) {
        const count = bytes[p++];
        for (let i = 0; i < count; i += 1) {
          const n = bytes.subarray(p + 11 * i, p + 11 * i + 11);
          const name = String.fromCharCode(...n.subarray(0, 8)).trimEnd();
          const type = String.fromCharCode(...n.subarray(8, 11)).trimEnd();
          out.parts.push({ name, type, file: type ? `${name}.${type}` : name });
        }
        p += 11 * count;
      } else if (tag === 0x60) {
        out.partLengths.push({ part: bytes[p], length: word(bytes, p + 1) });
        p += 3;
      } else if (tag === 0xff) {
        ended = true;
        break;
      } else throw new Error(`unknown tag ${tag} at ${p - 1}`);
      continue;
    }
    let address;
    if (b === 0xff) {
      address = word(bytes, p);
      p += 2;
    } else {
      address = (last + b) & 0xffff;
    }
    last = address;
    const f = bytes[p++];
    out.entries += 1;
    const type = f >> 6;
    if (type === 2) {
      out.regions.push({ address, kind: REGION_KINDS[f & 7] ?? `kind${f & 7}` });
    } else if (type === 1) {
      out.comments.push({ address, kind: COMMENT_KINDS[(f >> 4) & 3], part: bytes[p], offset: word(bytes, p + 1) });
      p += 3;
    } else if (type === 0) {
      const form = f & 7;
      const hint = { address, operand: (f >> 4) & 3, form: HINT_FORMS[form] ?? `form${form}` };
      if (form === 1 || form === 2) {
        hint.hash = word(bytes, p);
        p += 2;
      }
      if (form === 2) {
        if (f & 8) {
          hint.addend = (word(bytes, p) << 16) >> 16;
          p += 2;
        } else {
          hint.addend = (bytes[p] << 24) >> 24;
          p += 1;
        }
      }
      out.hints.push(hint);
    } else throw new Error(`entry type 3 at ${p - 1}`);
  }
  if (!ended) throw new Error("no end mark");
  if (p > end || bytes.subarray(p, end).some((x) => x !== 0)) throw new Error(`stream ends at ${p}, globals at ${end}, padding not zero`);
  for (let i = 0; i < header.globals; i += 1) out.globals.push(symbol(bytes, end + 8 * i, "global"));
  const after = end + 8 * header.globals;
  if (Math.ceil(after / 128) * 128 !== bytes.length - 128) throw new Error(`globals end at ${after}, header at ${bytes.length - 128}`);
  return out;
}
