// The starter card's startup files: the shell, the VDP's driver and the
// startup file that loads them. The ROM runs STARTUP.CMD's first line, which
// installs SHELL.SVC, and the shell runs the rest. The GLCD's console is the
// ROM's, so a board with one needs no file, and the VDP's line there gives way
// quietly or, with no VDP, passes over it.

import { resolve } from "node:path";
import { makeSvc } from "./svc.mjs";

/** STARTUP.CMD's lines on the starter card: the shell first, then the VDP. */
export const STARTUP_LINES = ["SHELL.SVC", "VDP.SVC"];

// Tests build the services with makeSvc; media supplies its own writers.
export async function displayFiles(root, { assembleVdp, assembleShell } = {}) {
  const work = resolve(root, "build/svc");
  const vdp = assembleVdp ? await assembleVdp() : (await makeSvc(resolve(root, "services/vdp.asm"), { work })).file;
  const shell = assembleShell ? await assembleShell() : (await makeSvc(resolve(root, "services/shell.asm"), { work })).file;
  return [
    { name: "SHELL.SVC", description: "the shell: history, COPY, DEL, SERVICES, the pager, ! and & lines and .CMD scripts", bytes: shell },
    { name: "VDP.SVC", description: "the VDP console, a driver", bytes: vdp },
    { name: "STARTUP.CMD", description: "the commands run at cold boot", bytes: Buffer.from(`${STARTUP_LINES.map((l) => `${l}\r\n`).join("")}\x1a`, "latin1") },
  ];
}
