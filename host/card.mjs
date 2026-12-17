// What the web host needs of a card: the startup file's display pieces, the
// starter card's files where the card's are missing or an earlier starter
// card's (needsUpgrade, prepareCard), and a word for a card that can't drive
// the display chosen. The display is one of
// DISPLAYS: "lcd", the ROM's own console on the 20x4 LCD, for which the page
// writes no line, so a card with no display line boots to the LCD; "glcd",
// GLCD.SVC's, which a CON GLCD line loads and selects; and "tms", the VDP's,
// VDP.SVC's, which a CON VDP WIDTH line loads and sets. WIDTH is the VDP's
// alone (Origo P3 KD-488).

import { findVolume, parseContainer, volumePayload } from "../tools/lib/container.mjs";
import { CpmError, CpmVolume } from "../tools/lib/cpmfs.mjs";
import { DHLEN, entersOnInstall, FORMAT } from "../tools/lib/svc-format.mjs";
import { fromLatin1, toLatin1 } from "../tools/lib/bytes.mjs";
import { sha256Hex } from "./sha256.mjs";
import { STARTER_HISTORY } from "./starter-history.mjs";

// A display piece of a startup line, under either type: a card whose files were
// renamed by hand still has its .DRV lines, an older card its PICO.SVC, and a
// newer one VDP.SVC and GLCD.SVC; a width line, the page's own CON VDP (an
// older card's CON PICO) or a user's CON CRT, which would override the
// selector's width if it stayed; and a selection, the page's CON GLCD or a
// user's CON VDP, CRT, LCD or UC1, which would override the selector's display.
const DISPLAY_PIECE = /^:?((PICO(40|32)?|VDP|GLCD)\.(SVC|DRV)|CON +(PICO|VDP|CRT):? +\d+|CON +(VDP|CRT|GLCD|LCD|UC1):?)$/i;
const OLD_DISPLAY = /^(PICO(40|32)?|VDP|GLCD)\.DRV$/;
// A startup piece that starts a shell: the transient SHELL.COM, which the
// starter card names from revision 42, or the resident
// SHELL.SVC, which earlier cards name.
const SHELL_PIECE = /^(A:)?SHELL(?:\.(COM|SVC)?)?$/i;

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

// The starter card's files, on every volume the card shares with it by label,
// are the page's to bring up to date at power on; every other file is the
// user's. A shipped file the card lacks is added. One byte for byte an
// earlier starter card's, by its present name in STARTER_HISTORY, is one its
// user never changed, and is replaced. Any other, the current one aside, is
// one the user changed, or chose: it is kept, and the note says so. So is a
// read-only one, the user's mark, which write refuses. STARTUP.CMD is
// setDisplayLine's. Earlier resident shells are outside the current file set. A card from before the
// shell also has its MON3.SVC on A:, the historical non-auto-entering build,
// replaced, as a system file.

/** The files of each earlier starter card, by name: [{ bytes, sha256 }]. */
const EARLIER = (() => {
  const out = new Map();
  for (const { files } of STARTER_HISTORY.starters) {
    for (const [name, f] of Object.entries(files)) {
      const list = out.get(name) ?? [];
      if (!list.some((g) => g.sha256 === f.sha256 && g.bytes === f.bytes)) list.push(f);
      out.set(name, list);
    }
  }
  return out;
})();

/**
 * True if BYTES, a file read from a card, is the file F ({ bytes, sha256 })
 * as a starter card wrote it: its records, the last padded with zeros.
 */
function isFile(bytes, f) {
  if (bytes.length !== Math.ceil(f.bytes / 128) * 128) return false;
  for (let i = f.bytes; i < bytes.length; i += 1) if (bytes[i] !== 0) return false;
  return sha256Hex(bytes.subarray(0, f.bytes)) === f.sha256;
}

/**
 * True if the card is from before the shell: user 0 on A: has neither SHELL.COM nor SHELL.SVC,
 * and neither the auto-entering shell-era MON3.SVC nor standalone MON3.SVC.
 * This keeps deliberate SHELL.SVC removal intact on newer cards.
 */
export function predatesShell(image) {
  const a = driveA(image);
  const files = userZero(a);
  if (files.some((f) => f.name === "SHELL.SVC" || f.name === "SHELL.COM")) return false;
  if (!files.some((f) => f.name === "MON3.SVC")) return true;
  const mon3 = a.read("MON3.SVC");
  const standalone = mon3[0] === 0x44 && toLatin1(mon3.subarray(DHLEN, DHLEN + 3)) === "M3S";
  return !standalone && !entersOnInstall(mon3);
}

const sameBytes = (x, y) => x.length === y.length && x.every((b, i) => b === y[i]);

/** IMAGE's volumes: [{ label, volume }], each a CpmVolume, read-only as its descriptor says. */
function volumesOf(image) {
  const info = parseContainer(image);
  return info.volumes.map((v) => ({ label: v.label.toUpperCase(), mount: v.drive, volume: new CpmVolume(volumePayload(image, v), v.g, { readOnly: v.readOnly }) }));
}

/**
 * What the starter card holds, as plan reads it: label() lists its volumes'
 * labels, names(label) the files a volume ships, STARTUP.CMD aside, current
 * (label, name, bytes) says whether a card's file is the starter's own, and
 * bytes(label, name) gives it, for an image only.
 */
function fromImage(starter) {
  const vols = new Map(volumesOf(starter).map((v) => [v.label, v.volume]));
  return {
    labels: () => [...vols.keys()],
    names: (label) => userZero(vols.get(label)).map((f) => f.name).filter((n) => n !== "STARTUP.CMD"),
    current: (label, name, bytes) => sameBytes(bytes, vols.get(label).read(name)),
    bytes: (label, name) => vols.get(label).read(name),
  };
}

/** The same of a starter card's recipe, dist/starter.recipe.json: no bytes. */
function fromRecipe(recipe) {
  const vols = new Map();
  for (const c of recipe.components) {
    for (const f of c.files) {
      const label = String(f.drive ?? "A").toUpperCase();
      if (!vols.has(label)) vols.set(label, new Map());
      if (f.name !== "STARTUP.CMD" && (f.user ?? 0) === 0) vols.get(label).set(f.name, f);
    }
  }
  return {
    labels: () => [...vols.keys()],
    names: (label) => [...vols.get(label).keys()],
    current: (label, name, bytes) => isFile(bytes, vols.get(label).get(name)),
    bytes: () => {
      throw new Error("a recipe holds no bytes");
    },
  };
}

/**
 * The upgrade SOURCE, the starter card's image or recipe, would make to
 * IMAGE: { shell, added, replaced, kept }, shell true for a card from before
 * the shell, and each list of { label, name, volume, why } for kept, on the
 * card's volumes of the starter's labels. A read-only volume is the user's,
 * and nothing on it is planned.
 */
function plan(image, source) {
  const shell = predatesShell(image);
  const a = volumesOf(image).find((v) => v.mount === "A");
  const out = { shell, added: [], replaced: [], kept: [] };
  for (const { label, volume } of volumesOf(image)) {
    if (volume.readOnly || !source.labels().includes(label)) continue;
    const had = new Map(userZero(volume).map((f) => [f.name, f]));
    for (const name of source.names(label)) {
      // Never attach a sample companion to an existing user project.
      if ((name === "HELLO.COM" || name === "HELLO.TBG") &&
          (had.has("HELLO.COM") || had.has("HELLO.TBG"))) continue;
      const f = had.get(name);
      const at = { label, name, volume };
      if (!f) {
        out.added.push(at);
        continue;
      }
      const bytes = volume.read(name);
      if (source.current(label, name, bytes)) continue;
      const system = shell && name === "MON3.SVC" && label === a?.label;
      const earlier = system || (EARLIER.get(name) ?? []).some((e) => isFile(bytes, e));
      if (!earlier) out.kept.push({ ...at, why: "you changed it" });
      else if (f.readOnly) out.kept.push({ ...at, why: "it is read-only" });
      else out.replaced.push(at);
    }
  }
  return out;
}

const written = (p) => p.added.length + p.replaced.length > 0;

/**
 * True if the starter card would change IMAGE's files at power on, so the
 * page should build it and pass it to prepareCard; false for a card with no
 * drive A. STARTER is the current starter card's recipe, the page's
 * starter.recipe.json, or its image: a shipped file missing, or one an
 * earlier starter card's, makes it true, one the user changed doesn't. With
 * no STARTER, the card alone answers, for older callers: true for a card from
 * before the shell or one whose A: lacks VDP.SVC or GLCD.SVC, as every card
 * before starter card 40 does.
 */
export function needsUpgrade(image, starter = null) {
  try {
    if (starter === null) {
      if (predatesShell(image)) return true;
      const had = new Set(userZero(driveA(image)).map((f) => f.name));
      return !had.has("VDP.SVC") || !had.has("GLCD.SVC");
    }
    return written(plan(image, starter instanceof Uint8Array ? fromImage(starter) : fromRecipe(starter)));
  } catch {
    return false;
  }
}

/** needsUpgrade, by its first name, for older callers. */
export function needsStarter(image, starter = null) {
  return needsUpgrade(image, starter);
}

/**
 * Bring IMAGE, the staged copy, up to STARTER, the starter card's image:
 * plan's answer, its added and replaced files written. A full volume or
 * directory throws, and the copy is dropped whole.
 */
function upgradeSystem(image, starter) {
  const source = fromImage(starter);
  const p = plan(image, source);
  for (const { label, name, volume } of [...p.added, ...p.replaced]) volume.write(name, source.bytes(label, name));
  return p;
}

/** STARTUP.CMD's lines on IMAGE's A:. */
const startupLines = (image) => toLatin1(driveA(image).read("STARTUP.CMD")).split("\x1a")[0].split(/\r?\n/).filter((l) => l !== "");

/** NAMES as a phrase: "A", "A and B", "A, B and C". */
const phrase = (names) => (names.length < 2 ? names.join("") : `${names.slice(0, -1).join(", ")} and ${names.at(-1)}`);
const unique = (list) => [...new Set(list.map((f) => f.name))].sort();

/**
 * The note for an upgrade: the files added and replaced, by name, whatever
 * volumes they are on, and each one kept, with its volumes and why.
 */
function upgradedNote(p, image) {
  const out = [];
  let added = unique(p.added);
  let replaced = unique(p.replaced);
  if (p.shell) {
    const later = startupLines(image).length > 2 ? ", so its later lines, which the ROM alone never ran, now run under the shell" : "";
    const mine = ["SHELL.COM", ...(replaced.includes("MON3.SVC") ? ["MON3.SVC"] : [])];
    out.push(`This card is from before the shell: the page gave it the starter card's ${phrase(mine)}, and put SHELL.COM first in STARTUP.CMD${later}.`);
    added = added.filter((n) => !mine.includes(n));
    replaced = replaced.filter((n) => !mine.includes(n));
  } else out.push("This card is from an older starter card.");
  const done = [added.length && `added the starter card's ${phrase(added)}`, replaced.length && `replaced its ${phrase(replaced)} with the starter card's`].filter(Boolean);
  if (done.length) out.push(`The page ${p.shell ? "also " : ""}${done.join(" and ")}.`);
  const kept = new Map();
  for (const f of [...p.kept].sort((x, y) => (x.name < y.name ? -1 : x.name > y.name ? 1 : 0))) {
    const key = `${f.name}\n${f.why}`;
    kept.set(key, [...(kept.get(key) ?? []), f.label]);
  }
  for (const [key, labels] of kept) {
    const [name, why] = key.split("\n");
    const many = { "you changed it": "you changed them", "it is read-only": "they are read-only" };
    out.push(`${name} on ${phrase(labels)} kept: ${labels.length > 1 ? many[why] : why}.`);
  }
  out.push("Its other files are as they were.");
  return out.join(" ");
}

const failedNote = (shell, e) =>
  shell
    ? `This card is from before the shell, and the page couldn't add the shell to it (${e.message}), so it boots without the shell. A new starter card has it.`
    : `This card is from an older starter card, and the page couldn't bring its files up to date (${e.message}), so it keeps its own. A new starter card has the current ones.`;

/** True if IMAGE has a drive A:. */
function hasDriveA(image) {
  try {
    driveA(image);
    return true;
  } catch {
    return false;
  }
}

/**
 * Ready the card for DISPLAY at WIDTH: the problem, if any, a note, and whether
 * the card changed. The startup file's first line is set for the display.
 * Given STARTER, the current starter card's image, the card first gets the
 * starter's files where it needs them (plan): those it lacks are added, those
 * of an earlier starter card replaced, and those its user changed, or marked
 * read-only, kept; the note names them all. A card from before the shell
 * also gets SHELL.COM, first in STARTUP.CMD, and its MON3.SVC replaced. The
 * display's file is checked after that, so a card from starter card 39 gets
 * the GLCD.SVC that CON GLCD loads. If the files can't be written, a full
 * volume or directory, the display's line is set alone, as for a card with no
 * starter, and the note says why. Every other file is the user's and stays.
 */
export function prepareCard(image, display, width = 80, starter = null) {
  // The changes are made on a copy, and reach the card only when all are made:
  // a read-only A: or a full directory leaves the card as it was, and it boots so.
  let staged = image.slice();
  try {
    let p = null;
    let note = null;
    if (starter !== null && hasDriveA(image)) {
      const shell = predatesShell(image);
      try {
        p = upgradeSystem(staged, starter);
      } catch (e) {
        // A starter card that won't read leaves a card with the shell as it
        // was, as with no starter card.
        if (e instanceof CpmError) note = failedNote(shell, e);
        else if (shell) throw e;
        staged = image.slice();
      }
    }
    const problem = cardProblem(staged, display);
    if (problem) return { problem, note: null, changed: false };
    const wrote = p !== null && written(p);
    let changed;
    try {
      const label = findVolume(parseContainer(staged), "A").label;
      const added = p?.added.some(f => f.label === label && f.name === "SHELL.COM");
      changed = setDisplayLine(staged, display, width, { added, preShell: p?.shell }) || wrote;
      if (wrote) note = upgradedNote(p, staged);
    } catch (e) {
      // SHELL.COM needs its line first in STARTUP.CMD: without it, the card
      // gets the display's line alone. A card with the shell has the same line
      // either way, so it fails the same without its new files.
      if (!p?.shell || !(e instanceof CpmError)) throw e;
      staged = image.slice();
      note = failedNote(true, e);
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

/** Preserve the selected shell when the available files change. */
function shellPiece(lines, files, installed) {
  let legacyChain = false;
  for (const line of lines) {
    if (keepLine(line)) continue;
    for (const { text } of pieces(line)) {
      if (text.trimStart().startsWith(":")) legacyChain = true;
      const piece = text.trim().replace(/^:/, "");
      if (!SHELL_PIECE.test(piece)) continue;
      const name = piece.toUpperCase().replace(/^A:/, "");
      // A bare SHELL used to select the resident on a COM-less card.
      if (name === "SHELL" && files.has("SHELL.SVC") && installed) return piece + ".SVC";
      if (name === "SHELL" && !files.has("SHELL.COM") && files.has("SHELL.SVC")) return piece;
      if (files.has(name === "SHELL.SVC" ? name : "SHELL.COM")) return piece;
    }
  }
  // Earlier cards used colon chains before naming the shell in the file.
  return legacyChain && files.has("SHELL.SVC") ? "SHELL.SVC" : null;
}

/**
 * Make STARTUP.CMD's first lines the card's shell and DISPLAY's, leaving the
 * rest: none for the LCD, the ROM's console, CON GLCD for the GLCD and CON VDP
 * WIDTH for every VDP width. The shell is the one the file already names, so a
 * card keeps the choice it was saved with: SHELL.COM on a starter card from
 * revision 42, SHELL.SVC on an earlier one. A bare prompt stays bare unless
 * upgrading a pre-shell card or translating old colon chains. The ROM runs every line (ABI 6.7); SHELL.SVC
 * first keeps the resident shell the highest service, above the display's.
 * True if it changed.
 */
export function setDisplayLine(image, display, width = 80, { added, preShell } = {}) {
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
  const named = added && preShell ? "SHELL.COM"
    : shellPiece(lines, new Set(files.map(f => f.name)), added);
  const first = named ? [named, ...display1] : display1;
  const text = [...first, ...rest].map((l) => `${l}\r\n`).join("");
  if (text === old) return false;
  a.write("STARTUP.CMD", fromLatin1(`${text}\x1a`));
  return true;
}
