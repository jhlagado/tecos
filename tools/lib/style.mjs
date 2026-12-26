// The line reader for the assembly checks in style-compact.mjs.
// Rules: docs/assembly-style.md.

export const LIMITS = { share: 0.4, run: 4, bytes: 24_576, column: 33, end: 80 };

const DATA = new Set(["DB", "DW", "DS", "DEFB", "DEFW", "DEFS", "DEFM"]);
const DIRECTIVE = new Set(["EQU", "ORG", "END", "DEFL", "SET", "ALIGN", "PHASE", "DEPHASE", "ASSERT"]);

/** The column (1-based) each character of LINE starts at, tabs every 8. */
function columns(line) {
  const at = [];
  let col = 1;
  for (const ch of line) {
    at.push(col);
    col = ch === "\t" ? Math.floor((col - 1) / 8) * 8 + 9 : col + 1;
  }
  return { at, end: col - 1 };
}

/** The index of LINE's comment, the first ; outside a string, or -1. */
function commentAt(line) {
  let quote = null;
  for (let i = 0; i < line.length; i += 1) {
    const ch = line[i];
    if (quote) {
      if (ch === quote) quote = null;
    } else if (ch === '"' || ch === "'") {
      // 'X' is a character; AF' is a register: a quote follows a letter only there.
      if (ch === "'" && /[A-Za-z]/.test(line[i - 1] ?? "")) continue;
      quote = ch;
    } else if (ch === ";") return i;
  }
  return -1;
}

/** One line taken apart: its label, mnemonic, operand and comment, with columns. */
export function parseLine(line) {
  const c = commentAt(line);
  const code = c < 0 ? line : line.slice(0, c);
  const cols = columns(line);
  const m = /^([A-Za-z_.$?@][\w.$?@]*:?)?([ \t]+)?(\S+)?([ \t]+)?(.*?)\s*$/.exec(code);
  const label = m[1] ?? null;
  let mnemonic = m[3] ?? null;
  let operand = mnemonic ? (m[5] || null) : null;
  // A label with no colon followed by EQU: the name is the label.
  const word = mnemonic?.toUpperCase();
  // SET with a bit number and a register is the instruction, not the directive.
  const bitSet = word === "SET" && /^[0-7]\s*,/.test(operand ?? "");
  const kind = !mnemonic
    ? label ? "label" : c >= 0 ? "comment" : line.trim() === "" ? "blank" : "other"
    : mnemonic.startsWith("%") || (DIRECTIVE.has(word) && !bitSet) || (operand && /^EQU\b/i.test(operand))
      ? "directive"
      : DATA.has(word)
        ? "data"
        : "code";
  const mnemonicCol = mnemonic ? cols.at[code.indexOf(mnemonic, (label ?? "").length)] : null;
  const operandCol = operand ? cols.at[code.lastIndexOf(operand)] : null;
  return { label, mnemonic, operand, comment: c, commentCol: c >= 0 ? cols.at[c] : null, end: cols.end, kind, code, mnemonicCol, operandCol };
}
