// Make a separate starter image so the normal recipe and its revision stay intact.
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { assembleProgram } from "./lib/assemble.mjs";
import { parseContainer, volumePayload } from "./lib/container.mjs";
import { CpmVolume } from "./lib/cpmfs.mjs";
import { isMain } from "./lib/main.mjs";
import { STARTUP_LINES } from "./lib/starter.mjs";

const root = resolve(import.meta.dirname, "..");

export async function transientShell() {
  return (await assembleProgram(resolve(root, "programs/shell.asm"))).bytes;
}

export function transientStarter(image, shell) {
  const card = Uint8Array.from(image);
  for (const volume of parseContainer(card).volumes) {
    const disk = new CpmVolume(volumePayload(card, volume), volume.g);
    if (!disk.find("STARTUP.CMD")) continue;
    const lines = STARTUP_LINES.map(line => line === "SHELL.SVC" ? "SHELL.COM" : line);
    disk.write("SHELL.COM", shell);
    disk.write("STARTUP.CMD", Buffer.from(lines.join("\n") + "\n"), { text: true });
  }
  return card;
}

if (isMain(import.meta.url)) {
  const out = resolve(root, "build/transient");
  const shell = await transientShell();
  const card = transientStarter(readFileSync(resolve(root, "dist/starter.img")), shell);
  mkdirSync(out, { recursive: true });
  writeFileSync(resolve(out, "SHELL.COM"), shell);
  writeFileSync(resolve(out, "starter.img"), card);
  console.log(`build/transient: SHELL.COM (${shell.length} bytes) and starter.img`);
}
