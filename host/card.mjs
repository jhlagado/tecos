// What the web host needs of a card: the startup file's display pieces and a
// word for a card that can't drive the display chosen. The display is one of
// DISPLAYS: "lcd", the ROM's own console on the 20x4 LCD, for which the page
// writes no line, so a card with no display line boots to the LCD; "glcd",
// GLCD.SVC's, which a CON GLCD line loads and selects; and "tms", the VDP's,
// VDP.SVC's, which a CON VDP WIDTH line loads and sets. WIDTH is the VDP's
// alone (Origo P3 KD-488).

import { findVolume, parseContainer, volumePayload } from "../tools/lib/container.mjs";
import { CpmError, CpmVolume } from "../tools/lib/cpmfs.mjs";
import { DHLEN, entersOnInstall, FORMAT } from "../tools/lib/svc-format.mjs";
import { fromLatin1, toLatin1 } from "../tools/lib/bytes.mjs";

// A display piece of a startup line, under either type: a card whose files were
// renamed by hand still has its .DRV lines, an older card its PICO.SVC, and a
// newer one VDP.SVC and GLCD.SVC; a width line, the page's own CON VDP (an
// older card's CON PICO) or a user's CON CRT, which would override the
// selector's width if it stayed; and a selection, the page's CON GLCD or a
// user's CON VDP, CRT, LCD or UC1, which would override the selector's display.
const DISPLAY_PIECE = /^:?((PICO(40|32)?|VDP|GLCD)\.(SVC|DRV)|CON +(PICO|VDP|CRT):? +\d+|CON +(VDP|CRT|GLCD|LCD|UC1):?)$/i;
const OLD_DISPLAY = /^(PICO(40|32)?|VDP|GLCD)\.DRV$/;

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

// A card from before the shell has no SHELL.SVC, and its MON3.SVC, if any, is
// the historical non-auto-entering build. The starter card's copies of these
// bring it up to date; the card's other files are the user's and stay.
const SYSTEM_FILES = ["SHELL.SVC", "MON3.SVC"];

/**
 * True if the card is from before the shell: user 0 on A: has no SHELL.SVC,
 * and neither the auto-entering shell-era MON3.SVC nor standalone MON3.SVC.
 * This keeps deliberate SHELL.SVC removal intact on newer cards.
 */
export function predatesShell(image) {
  const a = driveA(image);
  const files = userZero(a);
  if (files.some((f) => f.name === "SHELL.SVC")) return false;
  if (!files.some((f) => f.name === "MON3.SVC")) return true;
  const mon3 = a.read("MON3.SVC");
  const standalone = mon3[0] === 0x44 && toLatin1(mon3.subarray(DHLEN, DHLEN + 3)) === "M3S";
  return !standalone && !entersOnInstall(mon3);
}

/** True if the page should fetch the starter card before preparing IMAGE: false for a card with no drive A. */
export function needsStarter(image) {
  try {
    return predatesShell(image);
  } catch {
    return false;
  }
}

/**
 * Give a card from before the shell STARTER's SHELL.SVC, and STARTER's MON3.SVC
 * in place of its own if it has one: an old MON3.SVC is a system file. The
 * names written, none for a card that is current. A read-only MON3.SVC is the
 * user's mark, and write refuses it, so the upgrade fails whole.
 */
function upgradeSystem(image, starter) {
  if (!predatesShell(image)) return [];
  const a = driveA(image);
  const from = driveA(starter);
  const had = new Set(userZero(a).map((f) => f.name));
  const names = SYSTEM_FILES.filter((name) => name === "SHELL.SVC" || had.has(name));
  for (const name of names) a.write(name, from.read(name));
  return names;
}

/** STARTUP.CMD's lines on IMAGE's A:. */
const startupLines = (image) => toLatin1(driveA(image).read("STARTUP.CMD")).split("\x1a")[0].split(/\r?\n/).filter((l) => l !== "");

function upgradedNote(names, image) {
  const later = startupLines(image).length > 2 ? ", so its later lines, which the ROM alone never ran, now run under the shell" : "";
  return `This card is from before the shell: the page gave it the starter card's ${names.join(" and ")}, and put SHELL.SVC first in STARTUP.CMD${later}. Its other files are as they were.`;
}

const failedNote = (e) => `This card is from before the shell, and the page couldn't add the shell to it (${e.message}), so it boots without the shell. A new starter card has it.`;

/**
 * Ready the card for DISPLAY at WIDTH: the problem, if any, a note, and whether
 * the card changed. The startup file's first line is set for the display. Given
 * STARTER, the current starter card's image, a card from before the shell also
 * gets the starter's system files, and the note says which. If they can't be
 * written, a full A: for one, the display's line is set alone, as for a card
 * with no starter, and the note says the shell wasn't added. Nothing else is
 * written; a card from an older Tecos keeps its own files.
 */
export function prepareCard(image, display, width = 80, starter = null) {
  // The changes are made on a copy, and reach the card only when all are made:
  // a read-only A: or a full directory leaves the card as it was, and it boots so.
  let staged = image.slice();
  try {
    const problem = cardProblem(staged, display);
    if (problem) return { problem, note: null, changed: false };
    let note = null;
    let changed;
    let names = [];
    try {
      names = starter === null ? [] : upgradeSystem(staged, starter);
      changed = setDisplayLine(staged, display, width) || names.length > 0;
      if (names.length) note = upgradedNote(names, staged);
    } catch (e) {
      if (starter === null || !(e instanceof CpmError) || !predatesShell(image)) throw e;
      staged = image.slice();
      note = failedNote(e);
      changed = setDisplayLine(staged, display, width);
    }
    if (changed) image.set(staged);
    return { problem: null, note, changed };
  } catch (e) {
    // The user's read-only mark on STARTUP.CMD stands: write refuses it (KE-AR10),
    // and the page says so rather than force it.
    if (e instanceof CpmError && /STARTUP\.CMD is read-only$/.test(e.message)) return { problem: "This card's STARTUP.CMD is read-only, so the page can't set its display line; it boots as it is", note: null, changed: false };
    return { problem: `This card couldn't be prepared for the page (${e.message}), so it boots as it is.`, note: null, changed: false };
  }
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

/**
 * STARTUP.CMD's lines without their display pieces and without SHELL.SVC, which
 * setDisplayLine writes first: the rest of each line kept and a line with
 * nothing left gone. A kept piece keeps the separator before it, so one that
 * followed a removed piece by & still runs only on success; one that now starts
 * its line starts unconditionally. An older card's ":" before a kept piece
 * becomes &, its new form.
 */
function withoutDisplay(lines) {
  const out = [];
  for (const line of lines) {
    const kept = [];
    for (const { sep, text } of pieces(line)) {
      const piece = text.trim().replace(/^:/, "");
      if (piece === "" || DISPLAY_PIECE.test(piece) || /^SHELL\.SVC$/i.test(piece)) continue;
      const own = /^\s*:/.test(text) ? "&" : sep;
      const body = text.replace(/^(\s*):/, "$1");
      kept.push(kept.length === 0 ? body.trimStart() : `${/[ \t]$/.test(kept.at(-1)) || own === "!" ? "" : " "}${own}${body}`);
    }
    if (kept.length) out.push(kept.join(""));
  }
  return out;
}

/**
 * Make STARTUP.CMD's first lines SHELL.SVC and DISPLAY's, leaving the rest:
 * none for the LCD, the ROM's console, CON GLCD for the GLCD and CON VDP WIDTH
 * for every VDP width.
 * The ROM runs the first line only and the shell the rest, so a card without
 * SHELL.SVC gets the display's line first. True if it changed.
 */
export function setDisplayLine(image, display, width = 80) {
  const a = driveA(image);
  const files = userZero(a);
  const had = files.some((f) => f.name === "STARTUP.CMD");
  const shell = files.some((f) => f.name === "SHELL.SVC");
  const old = had ? toLatin1(a.read("STARTUP.CMD")).split("\x1a")[0] : "";
  const rest = withoutDisplay(old.split(/\r?\n/));
  // The chosen display's line alone: CON VDP and CON GLCD load their services
  // themselves, and the other's .SVC line on a board with both would only give
  // way, or take the console from the LCD.
  const line = displayLine(display, width);
  const display1 = line ? [line] : [];
  const first = shell ? ["SHELL.SVC", ...display1] : display1;
  const text = [...first, ...rest].map((l) => `${l}\r\n`).join("");
  if (text === old) return false;
  a.write("STARTUP.CMD", fromLatin1(`${text}\x1a`));
  return true;
}
