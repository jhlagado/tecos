// The host-side rebuilder: an image and its debug file in, Atom source out,
// by the rebuilding rules of docs/format.md. It is the reference TDB's
// listing is held to, and its text is what the byte and text oracles test.
//
// rebuild(image, dbg, { mode }) where image is { origin, bytes, present? },
// bytes indexed from origin and present(address) true where the image has a
// byte (every address for a COM). mode "reassemble" follows A9: a name is
// printed only where it reassembles, a private label only inside its own
// scope; mode "listing" prints Owner.name for a private out of scope.
//
// Returns { text, lines, stats } where lines are { address, kind, label?,
// text, operands? } in address order, operands the printed operand texts
// with the decoder's descriptions, for the text oracle.

import { decode, hex2, hex4 } from "./z80dis.mjs";

const signed16 = (v) => (v & 0x8000 ? v - 0x10000 : v);

/** Symbols by value, owners inferred, scopes for printing. */
export function symbolTable(dbg) {
  const globals = dbg.globals.map((s) => ({ ...s }));
  const globalLabels = globals.filter((s) => s.label).sort((a, b) => a.value - b.value);
  const privates = [];
  for (const g of dbg.groups) {
    const labels = g.records.filter((r) => r.label);
    const low = labels.length ? Math.min(...labels.map((r) => r.value)) : null;
    let owner = null;
    if (low !== null) for (const gl of globalLabels) if (gl.value <= low) owner = gl;
    for (const r of g.records) privates.push({ ...r, owner });
  }
  const all = [...globals, ...privates];
  const byValue = new Map();
  for (const s of all) {
    if (!byValue.has(s.value)) byValue.set(s.value, []);
    byValue.get(s.value).push(s);
  }
  // Rule 6's order for unhinted operands: labels before equates, then
  // non-aliases, then the file's order.
  for (const list of byValue.values()) list.sort((a, b) => (b.label - a.label) || (a.alias - b.alias));
  // Collisions: two globals with one value and one hash.
  const collisions = new Set();
  for (const list of byValue.values()) {
    const seen = new Map();
    for (const s of list) {
      if (s.private) continue;
      if (seen.has(s.hash)) collisions.add(`${s.value}:${s.hash}`);
      seen.set(s.hash, s);
    }
  }
  return { all, globals, privates, byValue, collisions, globalLabels };
}

/** Atom's text for a value printed as a literal. */
const lit16 = (v) => hex4(v);
const lit8 = (v) => hex2(v);

/**
 * Rebuild the program. Returns the source text and the lines.
 */
export function rebuild(image, dbg, { mode = "reassemble" } = {}) {
  const table = symbolTable(dbg);
  const { origin, bytes } = image;
  const end = origin + bytes.length;
  const present = image.present ?? (() => true);
  const byte = (a) => bytes[a - origin];
  const read = (a) => (a >= origin && a < end ? bytes[a - origin] : 0);
  const reassemble = mode === "reassemble";
  const stats = { hinted: 0, unresolvedHints: 0, collisions: 0, outOfScope: 0, dataLines: 0, codeLines: 0, dbBytes: 0 };

  // Hints by address and operand.
  const hints = new Map();
  for (const h of dbg.hints) hints.set(`${h.address}:${h.operand}`, h);

  // Regions in address order; each runs to the next. Image bytes before the
  // first region, such as reserved space a HEX image fills, are bytes.
  const regions = [...dbg.regions].sort((a, b) => a.address - b.address);
  if (!regions.length || regions[0].address > origin) regions.unshift({ address: origin, kind: "bytes" });

  // Labels to print: every label whose address is in the image. The owner of
  // private symbols prints last among labels at one address, so that it is
  // the scope that the privates after it belong to.
  const owners = new Set(table.privates.map((p) => p.owner).filter(Boolean));
  const labelsAt = new Map();
  for (const s of table.all) {
    if (!s.label) continue;
    if (!labelsAt.has(s.value)) labelsAt.set(s.value, []);
    labelsAt.get(s.value).push(s);
  }
  for (const list of labelsAt.values()) list.sort((a, b) => (a.private - b.private) || (owners.has(a) - owners.has(b)));

  // The scope at an address: the last global label printed at or before it.
  const scopeAt = (a) => {
    let owner = null;
    for (const gl of table.globalLabels) {
      if (gl.value > a) break;
      if (labelsAt.has(gl.value) && gl.value >= origin && gl.value < end) owner = gl;
    }
    return owner;
  };

  const equatesUsed = new Set();
  /** Print a symbol, or null where it cannot be printed in this mode. */
  const nameOf = (s, at) => {
    if (!s.private) return s.name;
    const scope = scopeAt(at);
    if (scope && s.owner === scope) return s.name;
    if (reassemble) return null;
    return `${s.owner ? s.owner.name : "?"}${s.name}`;
  };
  const useSymbol = (s, at) => {
    const n = nameOf(s, at);
    if (n !== null && !s.label) equatesUsed.add(s);
    return n;
  };

  /** Value candidates for a field: a byte may stand for a negative equate. */
  const candidates = (op) => {
    if (op.kind === "imm8" || op.kind === "port") return [op.value & 0xff, (op.value - 256) & 0xffff];
    if (op.kind === "disp") return [op.value & 0xff, op.value & 0xffff];
    return [op.value & 0xffff];
  };
  const narrow = (op) => !(op.kind === "imm16" || op.kind === "addr" || op.kind === "rel");

  /** The printed text of operand op, at instruction address at, source operand index k. */
  function operandText(op, at, k, insn) {
    if (!op.kind) return { text: op.text };
    const h = hints.get(`${at}:${k}`);
    const wrap = (inner) => {
      if (op.kind === "addr" || op.kind === "port") return `(${inner})`;
      if (op.kind === "disp") return `(${op.base}${inner.startsWith("-") ? "" : "+"}${inner})`;
      return inner;
    };
    if (h && (h.form === "name" || h.form === "name+addend")) {
      stats.hinted += 1;
      const addend = h.addend ?? 0;
      const mask = narrow(op) ? 0xff : 0xffff;
      let found = null;
      for (const c of candidates(op)) {
        const want = (c - addend) & 0xffff;
        for (const s of table.all) {
          if (s.hash !== h.hash) continue;
          if ((s.value & mask) === (want & mask) && (mask === 0xffff ? s.value === want : true)) {
            found = s;
            break;
          }
        }
        if (found) break;
      }
      if (found && table.collisions.has(`${found.value}:${found.hash}`) && !found.private) {
        stats.collisions += 1;
        found = null;
      }
      if (!found) stats.unresolvedHints += 1;
      if (found) {
        const n = useSymbol(found, at);
        if (n !== null) {
          const t = addend ? `${n}${addend > 0 ? "+" : "-"}${Math.abs(addend)}` : n;
          return { text: wrap(t), symbol: found, addend };
        }
        stats.outOfScope += 1;
      }
    } else if (!h && !narrow(op)) {
      // Rule 5: a 16-bit value or target equal to a label's value.
      const list = table.byValue.get(op.value & 0xffff) ?? [];
      for (const s of list) {
        if (!s.label) continue;
        const n = nameOf(s, at);
        if (n === null) continue;
        return { text: wrap(n), symbol: s, addend: 0 };
      }
    }
    // A literal.
    if (op.kind === "disp") return { text: `(${op.base}${op.value < 0 ? "-" : "+"}${Math.abs(op.value)})` };
    if (op.kind === "rst") return { text: String(op.value) };
    const t = narrow(op) ? lit8(op.value) : lit16(op.value);
    return { text: wrap(t) };
  }

  const lines = [];
  // Where code decoding must stop: labels, hints' addresses are line starts too.
  const stops = new Set([...labelsAt.keys()]);
  for (const r of regions) stops.add(r.address);

  function emitLabels(a) {
    for (const s of labelsAt.get(a) ?? []) {
      const n = nameOf(s, a);
      if (n !== null) lines.push({ address: a, kind: "label", text: `${n}:`, symbol: s });
      else if (!reassemble) lines.push({ address: a, kind: "label", text: `${n}:` });
    }
  }

  const dataItem = (a, kind) => {
    const k = "0";
    const op = kind === "words"
      ? { kind: "imm16", value: read(a) | (read(a + 1) << 8) }
      : { kind: "imm8", value: read(a) };
    return operandText(op, a, 0);
  };

  let pc = null;
  for (let i = 0; i < regions.length; i += 1) {
    const r = regions[i];
    const stop = Math.min(regions[i + 1]?.address ?? end, end);
    let a = Math.max(r.address, origin);
    while (a < stop) {
      if (!present(a)) { a += 1; continue; }
      if (pc !== a) {
        lines.push({ address: a, kind: "org", text: `ORG ${hex4(a)}` });
        pc = a;
      }
      emitLabels(a);
      // The longest run of present bytes before the next stop.
      let limit = a + 1;
      while (limit < stop && present(limit) && !stops.has(limit)) limit += 1;
      if (r.kind === "code") {
        const insn = decode(read, a);
        if (insn && a + insn.length <= limit) {
          const operands = insn.operands.map((op, k) => ({ ...operandText(op, a, k, insn), op }));
          const ops = operands.map((o) => o.text).join(",");
          lines.push({ address: a, kind: "code", length: insn.length, mnemonic: insn.mnemonic, operands, text: ops ? `${insn.mnemonic.padEnd(4)} ${ops}` : insn.mnemonic });
          stats.codeLines += 1;
          a += insn.length;
          pc = a;
          continue;
        }
        lines.push({ address: a, kind: "bytes", length: 1, operands: [{ text: lit8(byte(a)) }], text: `DB   ${lit8(byte(a))}` });
        stats.dbBytes += 1;
        a += 1;
        pc = a;
        continue;
      }
      if (r.kind === "words" && limit - a >= 2) {
        const items = [];
        let b = a;
        while (b + 1 < limit && items.length < 16 && !(b > a && stops.has(b))) {
          items.push({ ...dataItem(b, "words"), address: b });
          b += 2;
        }
        lines.push({ address: a, kind: "words", length: b - a, operands: items, text: `DW   ${items.map((x) => x.text).join(",")}` });
        stats.dataLines += 1;
        a = b;
        pc = a;
        continue;
      }
      if (r.kind === "text") {
        const parts = [];
        let b = a;
        let run = "";
        let count = 0;
        const flush = () => {
          if (run) parts.push(`"${run}"`);
          run = "";
        };
        while (b < limit && count < 48) {
          const c = byte(b);
          if (c >= 0x20 && c < 0x7f && c !== 0x22 && c !== 0x5c) run += String.fromCharCode(c);
          else {
            flush();
            parts.push(lit8(c));
          }
          b += 1;
          count += 1;
        }
        flush();
        lines.push({ address: a, kind: "text", length: b - a, text: `DB   ${parts.join(",")}` });
        stats.dataLines += 1;
        a = b;
        pc = a;
        continue;
      }
      // Bytes, and words left with one byte.
      const items = [];
      let b = a;
      while (b < limit && items.length < 16) {
        items.push({ ...dataItem(b, "bytes"), address: b });
        b += 1;
      }
      lines.push({ address: a, kind: "bytes", length: b - a, operands: items, text: `DB   ${items.map((x) => x.text).join(",")}` });
      stats.dataLines += 1;
      a = b;
      pc = a;
    }
  }

  // Labels with no line of their own, and equates a hint named.
  const printed = new Set(lines.filter((l) => l.kind === "label" && l.symbol).map((l) => l.symbol));
  const equLines = [];
  const privateEqu = new Map();
  const define = (s) => {
    const v = s.signed ? signed16(s.value) : s.value;
    const t = `${s.name} EQU ${v < 0 ? v : hex4(v)}`;
    if (s.private) {
      if (!s.owner) return;
      if (!privateEqu.has(s.owner)) privateEqu.set(s.owner, []);
      privateEqu.get(s.owner).push(t);
    } else equLines.push(t);
  };
  for (const s of equatesUsed) define(s);
  for (const l of lines) for (const o of l.operands ?? []) if (o.symbol && o.symbol.label && !printed.has(o.symbol)) { define(o.symbol); printed.add(o.symbol); }

  // Text: equates first, then the lines, with private equates after their owner.
  const out = [...new Set(equLines)].map((t) => `${t}`);
  for (const l of lines) {
    if (l.kind === "label") {
      out.push(l.text);
      if (l.symbol && privateEqu.has(l.symbol)) out.push(...new Set(privateEqu.get(l.symbol)));
    } else out.push(`        ${l.text}`);
  }
  return { text: out.join("\n") + "\n", lines, stats };
}
