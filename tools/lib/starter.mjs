// The starter card's startup files: the shell, the display services and the
// startup file that loads them. The ROM runs every line of STARTUP.CMD. The
// first starts the transient SHELL.COM, which takes no resident pages. It is
// the card's one shell: no new card carries the resident SHELL.SVC, which
// tests build for themselves and cards that already hold it keep. The LCD's
// console is the ROM's, so a board with neither display needs no file.
// VDP.SVC's line comes first: on a board with both displays the VDP takes the
// console and GLCD.SVC's line gives way quietly; with no VDP it passes over
// VDP.SVC and the GLCD takes it; with neither display both pass and the LCD
// keeps it.

import { resolve } from "node:path";
import { assembleProgram } from "./assemble.mjs";
import { makeSvc } from "./svc.mjs";

/** STARTUP.CMD's lines on the starter card: the transient shell first, then the VDP, then the GLCD. */
export const STARTUP_LINES = ["SHELL.COM", "VDP.SVC", "GLCD.SVC"];

/** The same lines with the resident shell, as starter cards 40 and 41 had them: for tests and upgrades of those cards. */
export const RESIDENT_LINES = ["SHELL.SVC", "VDP.SVC", "GLCD.SVC"];

/** A STARTUP.CMD of LINES, as the starter card holds it: CR LF after each, then ^Z. */
export const startupBytes = (lines) => Buffer.from(`${lines.map((l) => `${l}\r\n`).join("")}\x1a`, "latin1");

/** SHELL.COM, the transient shell, assembled by TAS from programs/shell.asm. */
export async function transientShell(root) {
  return (await assembleProgram(resolve(root, "programs/shell.asm"))).bytes;
}

// Tests build the services with makeSvc; media supplies its own writers.
export async function displayFiles(root, { assembleVdp, assembleGlcd, assembleTransient } = {}) {
  const work = resolve(root, "build/svc");
  const vdp = assembleVdp ? await assembleVdp() : (await makeSvc(resolve(root, "services/vdp.asm"), { work })).file;
  const glcd = assembleGlcd ? await assembleGlcd() : (await makeSvc(resolve(root, "services/glcd.asm"), { work })).file;
  const transient = assembleTransient ? await assembleTransient() : await transientShell(root);
  return [
    { name: "SHELL.COM", description: "the shell, started by STARTUP.CMD: ! and & lines, COPY, DEL, SERVICES and the rest in no resident pages; EXIT leaves it, A:SHELL.COM starts it again", bytes: transient },
    { name: "VDP.SVC", description: "the VDP console, a driver", bytes: vdp },
    { name: "GLCD.SVC", description: "the GLCD console, a driver", bytes: glcd },
    { name: "STARTUP.CMD", description: "the commands run at cold boot", bytes: startupBytes(STARTUP_LINES) },
  ];
}
