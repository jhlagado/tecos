// The starter card's source volumes (KD-537): one for each utility, named for
// it, with the sources that build the shipped program and BUILD.CMD, which
// builds it on the card. They are read from the trees the shipped programs
// are assembled from. No volume holds a program: the page brings programs up
// to date on the volumes of a saved card and would replace one built there.

import { createHash } from "node:crypto";
import { readFileSync, readdirSync } from "node:fs";
import { basename, resolve } from "node:path";

export const SOURCE_VOLUMES = [
  { label: "CMDR", entry: "TC", src: "apps/cmdr/src", includes: ["src/abi.inc"] },
  { label: "TED", entry: "TED", src: "apps/ted/src", includes: [] },
  { label: "TAS", entry: "TAS", src: "apps/tas/src", includes: [] },
];

/** LF text at PATH as a CP/M text file. */
const cpmText = (path) => Buffer.from(readFileSync(path, "latin1").replace(/\n/g, "\r\n") + "\x1a", "latin1");

/**
 * BUILD.CMD for LABEL: one command, since a script goes on after a line that
 * fails. It names A:'s TAS, so that a TAS.COM built on the volume isn't run.
 * The hash is of the program's own bytes: a file on the card is padded to a
 * whole record.
 */
function buildCmd(label, entry, revision, shipped) {
  const hash = createHash("sha256").update(shipped).digest("hex");
  return Buffer.from([
    `; ${label} source, Tecos starter ${revision}`,
    `; Unchanged, it builds A:'s ${label}.COM.`,
    `; SHA-256 of the program's ${shipped.length}`,
    `; bytes, without the padding after`,
    `; them in the card file:`,
    `; ${hash.slice(0, 32)}`,
    `; ${hash.slice(32)}`,
    `A:TAS ${entry} ${label}.COM`,
  ].map((l) => `${l}\r\n`).join("") + "\x1a", "latin1");
}

/** Every source volume's files for starter REVISION. SHIPPED(NAME) gives a shipped program's bytes. */
export function sourceFiles(root, revision, shipped) {
  return SOURCE_VOLUMES.flatMap(({ label, entry, src, includes }) => {
    const paths = [...readdirSync(resolve(root, src)).filter((n) => /\.(asm|inc)$/.test(n)).map((n) => `${src}/${n}`), ...includes];
    return [
      ...paths.map((p) => ({ volume: label, name: basename(p).toUpperCase(), description: `${label}'s source`, bytes: cpmText(resolve(root, p)) })),
      { volume: label, name: "BUILD.CMD", description: `BUILD on this volume makes ${label}.COM from its source`, bytes: buildCmd(label, entry, revision, shipped(`${label}.COM`)) },
    ];
  });
}
