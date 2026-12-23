// What the web host needs of a card: the startup file's display pieces
// (prepareCard, setDisplayLine), a word for a card that can't drive the
// display chosen (cardProblem), and the starter card's programs and services
// kept current on it (refresh, KD-527). The display is
// one of DISPLAYS: "lcd", the ROM's own console on the 20x4 LCD, for which
// the page writes no line, so a card with no display line boots to the LCD;
// "glcd", GLCD.SVC's, which a CON GLCD line loads and selects; and "tms",
// the VDP's, VDP.SVC's, which a CON VDP WIDTH line loads and sets. WIDTH is
// the VDP's alone (Origo P3 KD-488).

import { findVolume, parseContainer, volumePayload } from "../tools/lib/container.mjs";
import { CpmError, CpmVolume } from "../tools/lib/cpmfs.mjs";
import { STOCK_TBG3 } from "./hello.mjs";
import { LIVE } from "../tools/lib/live.mjs";
import { FORMAT } from "../tools/lib/svc-format.mjs";
import { fromLatin1, toLatin1 } from "../tools/lib/bytes.mjs";

// A display piece of a startup line, under either type: a card whose files were
// renamed by hand still has its .DRV lines, an older card its PICO.SVC, and a
// newer one VDP.SVC and GLCD.SVC; a width line, the page's own CON VDP (an
// older card's CON PICO) or a user's CON CRT, which would override the
// selector's width if it stayed; and a selection, the page's CON GLCD or a
// user's CON VDP, CRT, LCD or UC1, which would override the selector's display.
const DISPLAY_PIECE = /^:?((PICO(40|32)?|VDP|GLCD)\.(SVC|DRV)|CON +(PICO|VDP|CRT):? +\d+|CON +(VDP|CRT|GLCD|LCD|UC1):?)$/i;
const OLD_DISPLAY = /^(PICO(40|32)?|VDP|GLCD)\.DRV$/;
// A startup piece that selects the shell, SHELL.COM.
const SHELL_PIECE = /^(A:)?SHELL(?:\.(COM)?)?$/i;

/** A:'s volume, read-only as its descriptor says. Its files are user 0's: the ROM loads from there. */
function driveA(image) {
  const info = parseContainer(image);
  const v = findVolume(info, "A");
  return new CpmVolume(volumePayload(image, v), v.g, { readOnly: v.readOnly });
}
const userZero = (a) => a.list({ user: 0 });

/** The page's displays: the ROM's LCD console, GLCD.SVC's and VDP.SVC's. */
export const DISPLAYS = ["lcd", "glcd", "tms"];

/** The file a card needs for DISPLAY: none for the LCD, the ROM's console. */
export const displayFile = (display) => ({ tms: "VDP.SVC", glcd: "GLCD.SVC" })[display] ?? null;

/** STARTUP.CMD's line for DISPLAY at WIDTH, the VDP's alone; none for the LCD. */
export const displayLine = (display, width = 80) => ({ tms: `CON VDP ${width}`, glcd: "CON GLCD" })[display] ?? null;

/** Why the card can't show DISPLAY, or null. */
export function cardProblem(image, display) {
  const name = displayFile(display);
  let a;
  let files;
  try {
    a = driveA(image);
    files = userZero(a);
  } catch {
    return "This card has no drive A: the diagnostic prompt is on the serial terminal below. A new starter card has one.";
  }
  if (!name) return null;
  if (!files.some((f) => f.name === name)) {
    const asked = name.replace(".SVC", ".DRV");
    const old = files.find((f) => f.name === asked) ?? files.find((f) => OLD_DISPLAY.test(f.name));
    if (old) return `This card is from an older Tecos: this ROM doesn't load ${old.name}, so the card boots as its STARTUP.CMD says. A new starter card has ${name}.`;
    return `This card has no ${name}: it boots as its STARTUP.CMD says. A new starter card has it.`;
  }
  const version = a.read(name)[1];
  if (version !== FORMAT) return `This card's ${name} is format ${version}, from an older Tecos, and this ROM refuses it. A new starter card has the driver.`;
  return null;
}

/** IMAGE's volumes by label, each a CpmVolume, and the labels that differ only in case. */
function volumesOf(image) {
  const out = new Map();
  const clash = [];
  for (const v of parseContainer(image).volumes) {
    const key = v.label.toUpperCase();
    if (out.has(key)) clash.push(v.label);
    out.set(key, new CpmVolume(volumePayload(image, v), v.g, { readOnly: v.readOnly }));
  }
  return { volumes: out, clash };
}

// The files the page keeps current: the starter card's programs and
// services, on user 0. Sources, text, STARTUP.CMD and LIVE's HELLO project,
// which its user edits, are the user's, as is every file the starter card
// doesn't ship, except retired Commander, BASIC and MON-3 tools. Mark a local
// build of TED.COM, say, read-only to keep it.
const PROGRAM = /\.(COM|SVC|HLP|RTL)$/;
const KEEP = new Set(["HELLO.COM"]);
const LIVE_TOOLS = ["TAS.COM", ...LIVE];
// Only the original, untouched TBG3 example can be upgraded without
// replacing a project. Its COM is identical in the TBG4 starter.
function stockHello(to, from) {
  return ["HELLO.COM", "HELLO.TBG"].every(name => to.find(name)?.readOnly === false) &&
    same(to.read("HELLO.COM"), from.read("HELLO.COM")) &&
    same(to.read("HELLO.TBG"), STOCK_TBG3);
}

const OLD_CMDR = ["TC.COM", "TECO.COM"];
const BASEC = ["BASE.COM", "BASEC.COM", "BASEC.RTL"];
const OLD_BASIC = ["BAZ.COM", "BAZC.COM", "BAZC.RTL", "BASET.COM"];

const same = (a, b) => a.length === b.length && a.every((x, i) => x === b[i]);

// A replacement and its retirements commit together. Reclaim space on a
// copy first, so a failed write leaves even a full volume intact.
function refreshPrograms(to, from, names, old) {
  const retired = old.filter((file) => to.find(file)?.readOnly === false);
  const changes = [];
  for (const name of names) {
    const bytes = from.read(name);
    const had = to.find(name);
    const current = had && same(to.read(name), bytes);
    if (current) continue;
    if (had?.readOnly) return false;
    changes.push({ name, bytes });
  }
  if (!changes.length && !retired.length) return false;
  const stage = retired.length > 0 || names.length > 1;
  const next = stage ? new CpmVolume(Uint8Array.from(to.data), to.g) : to;
  for (const file of retired) next.erase(file);
  for (const { name, bytes } of changes) next.write(name, bytes);
  if (stage) to.data.set(next.data);
  return true;
}

/**
 * Write STARTER's programs and services onto IMAGE, on each writable volume
 * of the same label, where the card lacks one or holds other bytes. A
 * read-only file or volume is left alone. A file that doesn't fit, or that
 * can't be read or written, is skipped and named, and the rest go on. A card
 * with two labels alike but for case is left alone. The count changed and
 * the note, if any.
 */
function refresh(image, starter) {
  const { volumes: card, clash } = volumesOf(image);
  if (clash.length) return { wrote: 0, note: `This card has two volumes named ${clash[0].toUpperCase()}, so its programs weren't updated.` };
  let wrote = 0;
  const full = [];
  const failed = [];
  for (const [label, from] of volumesOf(starter).volumes) {
    const to = card.get(label);
    if (!to || to.readOnly) continue;
    // Only a complete starter set on BASIC supersedes the old tools.
    let basicHandled = false;
    let liveHandled = false;
    for (const { name } of from.list({ user: 0 })) {
      if (!PROGRAM.test(name) || KEEP.has(name)) continue;
      const live = LIVE_TOOLS.includes(name);
      if (live) {
        if (liveHandled) continue;
        liveHandled = true;
      }
      const group = label === "BASIC" && BASEC.includes(name);
      if (group) {
        if (basicHandled) continue;
        basicHandled = true;
      }
      const old = group ? OLD_BASIC : live ? ["LIVEDBG.HLP"] : name === "CMDR.COM" ? OLD_CMDR : name === "MON3.SVC" ? ["MRUN.COM"] : [];
      try {
        let names = group ? BASEC : [name];
        if (live) {
          names = label === "SYSTEM" && stockHello(to, from)
            ? [...LIVE_TOOLS, "HELLO.TBG"] : LIVE_TOOLS;
        }
        if (refreshPrograms(to, from, names, old)) wrote += 1;
      } catch (e) {
        // A full volume or directory, or a damaged file: skip this update.
        if (!(e instanceof CpmError)) throw e;
        (/full$/.test(e.message) ? full : failed).push(`${label}:${group ? "BASEC" : live ? "LIVE" : name}`);
      }
    }
  }
  const notes = [];
  if (full.length) notes.push(`No room to update ${full.join(", ")}.`);
  if (failed.length) notes.push(`Couldn't update ${failed.join(", ")}.`);
  return { wrote, note: notes.join(" ") || null };
}

/**
 * Ready the card for DISPLAY at WIDTH: the problem, if any, a note, and
 * whether the card changed. Given STARTER, the current starter card, its
 * programs and services are brought up to date first (refresh), and the
 * note names any that weren't. Then STARTUP.CMD's first lines are set for
 * the display. The two steps stand apart: a card that can't take the
 * display's line still gets its programs. Nothing else on the card changes.
 */
export function prepareCard(image, display, width = 80, starter = null) {
  // Each step works on its own copy, never a view of IMAGE, which changes
  // only at the end and only if a step changed something.
  let card = Uint8Array.from(image);
  let wrote = 0;
  let note = null;
  if (starter) {
    const copy = Uint8Array.from(card);
    try {
      ({ wrote, note } = refresh(copy, starter));
      card = copy;
    } catch {
      // A card the refresh can't parse, or an error it doesn't expect: none
      // of its writes stand, and the display step says what it can.
    }
  }
  let problem = null;
  let line = false;
  const copy = Uint8Array.from(card);
  try {
    problem = cardProblem(copy, display);
    if (!problem && (line = setDisplayLine(copy, display, width))) card = copy;
  } catch (e) {
    // The user's read-only mark on STARTUP.CMD stands: write refuses it (KE-AR10),
    // and the page says so rather than force it.
    problem = e instanceof CpmError && /STARTUP\.CMD is read-only$/.test(e.message)
      ? "This card's STARTUP.CMD is read-only, so the page can't set its display line; it boots as it is"
      : `This card couldn't be prepared for the page (${e.message}), so it boots as it is.`;
  }
  const changed = wrote > 0 || line;
  if (changed) image.set(card);
  return { problem, note, changed };
}

/**
 * A line's pieces under the shell's rules: each with the separator before it,
 * "" for the first, "!" for a run of separators holding a !, and "&" for a run
 * of & alone. ! always separates; & does only after a space, a tab or another
 * separator, so an & inside a word is text. A blank before a separator stays
 * at the end of its piece.
 */
function pieces(line) {
  const out = [];
  let text = "";
  let sep = "";
  for (let i = 0; i < line.length; ) {
    const c = line[i];
    if (c === "!" || (c === "&" && (i === 0 || /[ \t]/.test(line[i - 1])))) {
      let bang = false;
      for (; i < line.length && /[ \t!&]/.test(line[i]); i += 1) bang ||= line[i] === "!";
      out.push({ sep, text });
      [text, sep] = ["", bang ? "!" : "&"];
    } else {
      text += c;
      i += 1;
    }
  }
  out.push({ sep, text });
  return out;
}

// Rewriting a conditional can change which commands run. Leave comments,
// shell chains and conditions intact. Older colon templates still migrate.
function keepLine(line) {
  if (/^\s*;|^[ \t!]*&/.test(line)) return true;
  const parts = pieces(line).filter(({ text }) => text.trim());
  if (parts.length < 2) return false;
  // A shell followed only by unconditional display commands is a
  // selector template. Keep its first shell ahead of later choices.
  if (SHELL_PIECE.test(parts[0].text.trim()) &&
      parts.slice(1).every(({ sep, text }) => sep === "!" && DISPLAY_PIECE.test(text.trim()))) return false;
  return parts.some(({ text, sep }) =>
    SHELL_PIECE.test(text.trim()) || (sep === "&" && !/^\s*:/.test(text)));
}

function withoutDisplay(lines) {
  const out = [];
  for (const line of lines) {
    if (keepLine(line)) {
      out.push(line);
      continue;
    }
    const kept = [];
    for (const { sep, text } of pieces(line)) {
      const piece = text.trim().replace(/^:/, "");
      if (piece === "" || DISPLAY_PIECE.test(piece) || SHELL_PIECE.test(piece)) continue;
      const own = /^\s*:/.test(text) ? "&" : sep;
      const body = text.replace(/^(\s*):/, "$1");
      kept.push(kept.length === 0 ? body.trimStart() : `${/[ \t]$/.test(kept.at(-1)) || own === "!" ? "" : " "}${own}${body}`);
    }
    if (kept.length) out.push(kept.join(""));
  }
  return out;
}

/** The shell piece the file already names, kept while A: holds SHELL.COM. */
function shellPiece(lines, files) {
  if (!files.has("SHELL.COM")) return null;
  for (const line of lines) {
    if (keepLine(line)) continue;
    for (const { text } of pieces(line)) {
      const piece = text.trim().replace(/^:/, "");
      if (SHELL_PIECE.test(piece)) return piece;
    }
  }
  return null;
}

/**
 * Make STARTUP.CMD's first lines the card's shell and DISPLAY's, leaving the
 * rest: none for the LCD, the ROM's console, CON GLCD for the GLCD and CON VDP
 * WIDTH for every VDP width. The shell is the one the file already names, so a
 * card keeps the choice it was saved with, and a bare prompt stays bare.
 * True if it changed.
 */
export function setDisplayLine(image, display, width = 80) {
  const a = driveA(image);
  const files = userZero(a);
  const had = files.some((f) => f.name === "STARTUP.CMD");

  const old = had ? toLatin1(a.read("STARTUP.CMD")).split("\x1a")[0] : "";
  const lines = old.split(/\r?\n/);
  const rest = withoutDisplay(lines);
  // The chosen display's line alone: CON VDP and CON GLCD load their services
  // themselves, and the other's .SVC line on a board with both would only give
  // way, or take the console from the LCD.
  const line = displayLine(display, width);
  const display1 = line ? [line] : [];
  const named = shellPiece(lines, new Set(files.map(f => f.name)));
  const first = named ? [named, ...display1] : display1;
  const text = [...first, ...rest].map((l) => `${l}\r\n`).join("");
  if (text === old) return false;
  a.write("STARTUP.CMD", fromLatin1(`${text}\x1a`));
  return true;
}
