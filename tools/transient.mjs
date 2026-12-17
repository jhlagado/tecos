// Put the transient shell on a starter card and select it on each bootable
// volume. The normal starter card has carried SHELL.COM since revision 42,
// and since 43 as its one shell, so for dist/starter.img this checks that
// SHELL.COM and copies the card unchanged. An earlier card, such as revision
// 41's, gets SHELL.COM and a STARTUP.CMD with its SHELL.SVC line replaced.
// Its SHELL.SVC stays: no file is taken off a card.
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { parseContainer, volumePayload } from "./lib/container.mjs";
import { CpmVolume } from "./lib/cpmfs.mjs";
import { isMain } from "./lib/main.mjs";
import { startupBytes, transientShell as assemble } from "./lib/starter.mjs";

const root = resolve(import.meta.dirname, "..");

export const transientShell = () => assemble(root);

const same = (x, y) => x.length === y.length && x.every((b, i) => b === y[i]);
/** The bytes of FILE as the card holds them, its last record padded with zeros. */
const padded = (file) => Uint8Array.from({ length: Math.ceil(file.length / 128) * 128 }, (_, i) => file[i] ?? 0);

export function transientStarter(image, shell) {
  const card = Uint8Array.from(image);
  for (const volume of parseContainer(card).volumes) {
    const disk = new CpmVolume(volumePayload(card, volume), volume.g, { readOnly: volume.readOnly });
    if (!disk.find("STARTUP.CMD")) continue;
    const old = disk.read("STARTUP.CMD");
    const lines = Buffer.from(old).toString("latin1").split("\x1a")[0].split(/\r?\n/).filter(Boolean);
    const startup = startupBytes(lines.map(line => /^\s*(?:A:)?SHELL\.SVC\s*$/i.test(line) ? "SHELL.COM" : line));
    if (!disk.find("SHELL.COM") || !same(disk.read("SHELL.COM"), padded(shell))) disk.write("SHELL.COM", shell);
    if (!same(old, padded(startup))) disk.write("STARTUP.CMD", startup);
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
