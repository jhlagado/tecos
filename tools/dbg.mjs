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
  };
  const out = { header, regions: [], hints: [], comments: [], groups: [], parts: [], partLengths: [], globals: [], entries: 0, stream: [], sizes: { region: 0, hint: 0, comment: 0, group: 0, parts: 0, length: 0, end: 2 } };
  let p = 0;
  let last = 0;
  const end = header.globalsRecord * 128;
  let ended = false;
  while (p < end) {
    const start = p;
    const b = bytes[p++];
    if (b === 0xfe) {
      const tag = bytes[p++];
      if (tag === 0x20) {
        const count = word(bytes, p);
        p += 2;
        const records = [];
        for (let i = 0; i < count; i += 1) records.push(symbol(bytes, p + 8 * i, "private"));
        p += 8 * count;
        const g = { offset: p, records };
        out.groups.push(g);
        out.stream.push({ type: "group", records: bytes.slice(p - 8 * count, p) });
        out.sizes.group += p - start;
      } else if (tag === 0x50) {
        const count = bytes[p++];
        for (let i = 0; i < count; i += 1) {
          const n = bytes.subarray(p + 11 * i, p + 11 * i + 11);
          const name = String.fromCharCode(...n.subarray(0, 8)).trimEnd();
          const type = String.fromCharCode(...n.subarray(8, 11)).trimEnd();
          out.parts.push({ name, type, file: type ? `${name}.${type}` : name });
        }
        out.stream.push({ type: "parts", names: bytes.slice(p, p + 11 * count) });
        p += 11 * count;
        out.sizes.parts += p - start;
      } else if (tag === 0x60) {
        out.partLengths.push({ part: bytes[p], length: word(bytes, p + 1) });
        out.stream.push({ type: "length", part: bytes[p], length: word(bytes, p + 1) });
        p += 3;
        out.sizes.length += p - start;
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
      out.stream.push({ type: "region", address, flags: f });
      out.sizes.region += p - start;
    } else if (type === 1) {
      out.comments.push({ address, kind: COMMENT_KINDS[(f >> 4) & 3], part: bytes[p], offset: word(bytes, p + 1) });
      out.stream.push({ type: "comment", address, flags: f, part: bytes[p], offset: word(bytes, p + 1) });
      p += 3;
      out.sizes.comment += p - start;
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
      out.stream.push({ type: "hint", ...hint, flags: f });
      out.sizes.hint += p - start;
    } else throw new Error(`entry type 3 at ${p - 1}`);
  }
  if (!ended) throw new Error("no end mark");
  if (p > end || bytes.subarray(p, end).some((x) => x !== 0)) throw new Error(`stream ends at ${p}, globals at ${end}, padding not zero`);
  for (let i = 0; i < header.globals; i += 1) out.globals.push(symbol(bytes, end + 8 * i, "global"));
  const after = end + 8 * header.globals;
  if (Math.ceil(after / 128) * 128 !== bytes.length - 128) throw new Error(`globals end at ${after}, header at ${bytes.length - 128}`);
  return out;
}

/**
 * Write a debug file from a stream of entries, as parseDbg returns them, the
 * globals as 8-byte records, and the header's image fields. For tests that
 * need a file the writer would not make.
 */
export function writeDbg({ stream, globals, origin, end, sum }) {
  const out = [];
  let last = 0;
  const at = (a) => {
    const d = (a - last) & 0xffff;
    if (a >= last && d < 254) out.push(d);
    else out.push(0xff, a & 255, a >> 8);
    last = a;
  };
  for (const e of stream) {
    if (e.type === "region") { at(e.address); out.push(e.flags); }
    else if (e.type === "comment") { at(e.address); out.push(e.flags, e.part, e.offset & 255, e.offset >> 8); }
    else if (e.type === "hint") {
      at(e.address);
      const form = HINT_FORMS.indexOf(e.form);
      const wide = e.flags !== undefined ? (e.flags & 8) !== 0 : e.addend !== undefined && (e.addend < -128 || e.addend > 127);
      out.push((e.operand << 4) | (wide ? 8 : 0) | form);
      if (form === 1 || form === 2) out.push(e.hash & 255, e.hash >> 8);
      if (form === 2) { if (wide) out.push(e.addend & 255, (e.addend >> 8) & 255); else out.push(e.addend & 255); }
    } else if (e.type === "group") { const n = e.records.length / 8; out.push(0xfe, 0x20, n & 255, n >> 8, ...e.records); }
    else if (e.type === "parts") out.push(0xfe, 0x50, e.names.length / 11, ...e.names);
    else if (e.type === "length") out.push(0xfe, 0x60, e.part, e.length & 255, e.length >> 8);
  }
  out.push(0xfe, 0xff);
  while (out.length % 128) out.push(0);
  const gRecord = out.length / 128;
  for (const g of globals) out.push(...g);
  while (out.length % 128) out.push(0);
  const h = new Array(128).fill(0);
  h.splice(0, 6, 0x54, 0x44, 0x42, 0x47, 1, 0);
  const words = [origin, end, sum, gRecord, globals.length];
  words.forEach((w, i) => { h[6 + 2 * i] = w & 255; h[7 + 2 * i] = (w >> 8) & 255; });
  return Uint8Array.from([...out, ...h]);
}

/** The 8-byte records of a parsed file's globals, from its bytes. */
export function globalRecords(bytes, parsed) {
  const start = parsed.header.globalsRecord * 128;
  const out = [];
  for (let i = 0; i < parsed.header.globals; i += 1) out.push(bytes.slice(start + 8 * i, start + 8 * i + 8));
  return out;
}
