// The viewer's and the editor's text on each display, worked out by a model of
// the keys, for comparing the whole screen after each one.

import { KEY, ctrl, press, type, waiting } from "./cmdr.mjs";

/** Columns, rows and the step sideways of each display. */
export const SHAPE = { LCD: [20, 4, 12], GLCD: [21, 7, 4], "VDP at 32": [32, 23, 12], "VDP at 40": [40, 23, 20], "VDP at 80": [80, 23, 60] };
const FIRST = "Esc Back     F1 Help";

/** What the viewer or the editor shows of TEXT at SHAPE after each of its keys. */
export function model(text, [cols, rows, step], first = FIRST) {
  const lines = text.split("\n");
  const s = { line: 0, at: 0, want: 0, top: 0, left: 0, row: 0, sel: undefined, msg: first };
  let clip;
  const next = (c, col) => (c === "\t" ? (col | 7) + 1 : col + 1);
  const column = (l, at) => [...lines[l].slice(0, at)].reduce((col, c) => next(c, col), 0);
  const holds = (l, want) => {
    let col = 0, i = 0;
    for (; i < lines[l].length && (col = next(lines[l][i], col)) <= want; i += 1);
    return i;
  };
  const up = () => s.line && (s.at = holds(--s.line, s.want));
  const down = () => s.line < lines.length - 1 && (s.at = holds(++s.line, s.want));
  const page = (f) => {
    for (let i = 0; i < rows; i += 1) f();
    if (rows !== 4) s.top = filled(s.line - s.row, lines.length);
  };
  // No row is empty under the end of N lines while there is text above.
  const filled = (top, n) => Math.max(0, Math.min(top, n - rows));
  const end = () => lines[s.line].length;
  const MOVES = {
    up, down,
    pgUp: () => page(up), pgDown: () => page(down),
    left: () => (s.at ? (s.at -= 1) : s.line && (s.at = lines[(s.line -= 1)].length)),
    right: () => (s.at < end() ? (s.at += 1) : s.line < lines.length - 1 && ((s.line += 1), (s.at = 0))),
    home: () => (s.at ? (s.at = 0) : (s.line = 0)),
    end: () => (s.at < end() ? (s.at = end()) : ((s.line = lines.length - 1), (s.at = end()))),
    fastL: () => (s.at = Math.max(0, s.at - 20)),
    fastR: () => (s.at = Math.min(end(), s.at + 20)),
    selUp: up, selDown: down,
    enter: () => {
      lines.splice(s.line, 1, lines[s.line].slice(0, s.at), lines[s.line].slice(s.at));
      s.line += 1;
      s.at = 0;
    },
    back: () => {
      if (s.at) lines[s.line] = lines[s.line].slice(0, s.at - 1) + lines[s.line].slice(s.at--);
      else if (s.line) {
        s.at = lines[s.line - 1].length;
        lines.splice(s.line - 1, 2, lines[s.line - 1] + lines[s.line]);
        s.line -= 1;
      }
    },
    cut: () => (copy(), remove(), (s.said = "Copied to TC.CLP")),
    copy: () => {
      const [, b] = copy();
      s.line = Math.min(b + 1, lines.length - 1);
      s.at = b + 1 < lines.length ? 0 : end();
      s.said = "Copied to TC.CLP";
    },
    del: () => remove(),
    paste: () => {
      s.at = 0;
      if (!clip) return void (s.said = "No clipboard");
      lines.splice(s.line, 0, ...clip);
      s.line += clip.length;
    },
  };
  const span = () => [s.was ?? s.line, s.line].sort((x, y) => x - y);
  const copy = () => {
    const [a, b] = span();
    clip = lines.slice(a, b + 1);
    if (b === lines.length - 1 && !lines[b]) clip.pop();
    return [a, b];
  };
  const remove = () => {
    const [a, b] = span();
    const last = b === lines.length - 1;
    lines.splice(a, b - a + 1, ...(last ? [""] : []));
    s.line = a;
    s.at = 0;
    if (a <= s.top) s.top = filled(a, lines.length);
  };
  const typed = (c) => {
    if (s.was !== undefined) {
      const [a, b] = span();
      lines.splice(a, b - a + 1, "", ...(b === lines.length - 1 ? [""] : []));
      s.line = a;
      s.at = 0;
      if (a <= s.top) s.top = filled(a, lines.length - 1); // before the new line
    }
    lines[s.line] = lines[s.line].slice(0, s.at) + c + lines[s.line].slice(s.at);
    s.at += 1;
  };
  return {
    s,
    key(name) {
      s.was = s.sel;
      s.said = undefined;
      if (!name.startsWith("sel")) s.sel = undefined;
      else s.sel ??= s.line;
      if (name.length === 1) typed(name);
      else if (name === "back" && s.was !== undefined) remove();
      else MOVES[name]();
      s.msg = s.said;
      const col = column(s.line, s.at);
      if (!/^(up|down|pg|sel)/.test(name)) s.want = col;
      if (col < s.left || col >= s.left + cols) s.left = Math.max(0, col - step) & ~7;
      s.top = Math.min(s.line, Math.max(s.top, s.line - rows + 1));
      s.row = s.line - s.top;
    },
    screen() {
      const out = Array.from({ length: rows }, (_, r) => {
        const l = s.top + r;
        if (l >= lines.length) return "";
        let t = "";
        for (const c of lines[l]) t = c === "\t" ? t.padEnd((t.length | 7) + 1) : t + c;
        t = t.slice(s.left, s.left + cols);
        const [a, b] = [s.sel, s.line].sort((x, y) => x - y);
        return s.sel !== undefined && l >= a && l <= b ? `${t.padEnd(cols - 1).slice(0, cols - 1)}*` : t.trimEnd();
      });
      if (rows === 4) return s.msg ? [...out.slice(0, 3), s.msg] : out;
      return [...out, s.msg ?? ""];
    },
    cursor: () => [s.row, column(s.line, s.at) - s.left],
  };
}

export const KEYS = {
  up: [KEY.UP], down: [KEY.DOWN], left: [KEY.LEFT], right: [KEY.RIGHT],
  pgUp: [KEY.UP, KEY.CTRL], pgDown: [KEY.DOWN, KEY.CTRL], home: [KEY.LEFT, KEY.CTRL], end: [KEY.RIGHT, KEY.CTRL],
  fastL: [KEY.LEFT, KEY.SHIFT], fastR: [KEY.RIGHT, KEY.SHIFT], selUp: [KEY.UP, KEY.SHIFT], selDown: [KEY.DOWN, KEY.SHIFT],
};
const EDITS = { enter: "\r", back: "\b" }, CTRL = { cut: "x", copy: "c", paste: "v", del: "y" };

/** The key NAME of the model on M. */
export function act(m, name) {
  if (KEYS[name]) press(m, KEYS[name][0], KEYS[name][1], waiting);
  else if (CTRL[name]) ctrl(m, CTRL[name]);
  else if (name === "~") press(m, 0x3f, KEY.FN, waiting);
  else if (name === "\t") press(m, KEY.TAB, undefined, waiting);
  else if (name === "enter") press(m, KEY.ENTER, undefined, waiting);
  else type(m, EDITS[name] ?? name);
}

/** The same numbers in every run. */
export const random = (seed) => () => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff;

