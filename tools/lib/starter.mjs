// The starter card's startup files: the shell, the display services and the
// startup file that loads them. The ROM runs STARTUP.CMD's first line, which
// installs SHELL.SVC, and the shell runs the rest. The LCD's console is the
// ROM's, so a board with neither display needs no file. VDP.SVC's line comes
// first: on a board with both displays the VDP takes the console and
// GLCD.SVC's line gives way quietly; with no VDP it passes over VDP.SVC and
// the GLCD takes it; with neither display both pass and the LCD keeps it.

import { resolve } from "node:path";
import { makeSvc } from "./svc.mjs";

/** STARTUP.CMD's lines on the starter card: the shell first, then the VDP, then the GLCD. */
export const STARTUP_LINES = ["SHELL.SVC", "VDP.SVC", "GLCD.SVC"];

// Tests build the services with makeSvc; media supplies its own writers.
export async function displayFiles(root, { assembleVdp, assembleGlcd, assembleShell } = {}) {
  const work = resolve(root, "build/svc");
  const vdp = assembleVdp ? await assembleVdp() : (await makeSvc(resolve(root, "services/vdp.asm"), { work })).file;
  const glcd = assembleGlcd ? await assembleGlcd() : (await makeSvc(resolve(root, "services/glcd.asm"), { work })).file;
  const shell = assembleShell ? await assembleShell() : (await makeSvc(resolve(root, "services/shell.asm"), { work })).file;
  return [
    { name: "SHELL.SVC", description: "the shell: history, COPY, DEL, SERVICES, the pager, ! and & lines and .CMD scripts", bytes: shell },
    { name: "VDP.SVC", description: "the VDP console, a driver", bytes: vdp },
    { name: "GLCD.SVC", description: "the GLCD console, a driver", bytes: glcd },
    { name: "STARTUP.CMD", description: "the commands run at cold boot", bytes: Buffer.from(`${STARTUP_LINES.map((l) => `${l}\r\n`).join("")}\x1a`, "latin1") },
  ];
}
